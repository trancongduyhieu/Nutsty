"""Exercise actual modal bindings with a delayed loopback service and no real account."""
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine, QQmlExpression
from PySide6.QtQuick import QQuickView

ROOT = Path(__file__).resolve().parents[1]
status = {}
requests = []


class Mock(BaseHTTPRequestHandler):
    def reply(self, data):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def do_GET(self):
        self.reply(status)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or "{}")
        requests.append(body)
        time.sleep(.1)
        if "resolve" in self.path:
            self.reply(dict(success=True, id=body["url"], title="Nhạc", trackCount=2,
                            tracks=[{"title": "A"}, {"title": "B"}]))
        else:
            self.reply(dict(success=True, jobId="test"))

    def log_message(self, *args):
        pass


def js(code):
    expression = QQmlExpression(QQmlEngine.contextForObject(root), root, code)
    value = expression.evaluate()[0]
    assert not expression.hasError(), expression.error()
    return value


def wait(seconds):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        app.processEvents()
        time.sleep(.01)


def capture(name):
    if os.getenv("NUTSTY_TEST_SCREENSHOTS"):
        view.grabWindow().save(str(Path(os.environ["NUTSTY_TEST_SCREENSHOTS"]) / (name + ".png")))


app = QGuiApplication([])
server = ThreadingHTTPServer(("127.0.0.1", 0), Mock)
threading.Thread(target=server.serve_forever, daemon=True).start()
view = QQuickView()
view.engine().addImportPath(str(ROOT / "compat"))
view.resize(640, 720)
view.setColor("#212131")
path = ROOT / "components/SpotifyImportModal.qml"
component = QQmlComponent(view.engine())
url = QUrl.fromLocalFile(str(path))
component.setData(path.read_bytes().replace(b"17890", str(server.server_port).encode()), url)
root = component.create()
assert root, component.errors()
view.setContent(url, component, root)
view.setResizeMode(QQuickView.SizeRootObjectToView)
view.resize(640, 720)
view.show()
root.setOpacity(1)
wait(.4)
capture("entry")
for link in ("https://youtu.be/abcdefghijk", "https://open.spotify.com/playlist/xyz"):
    js(f'linkInput.text="{link}";root.resolveUrl(linkInput.text)')
    wait(.03)
    js('linkInput.text="changed"')
    wait(.3)
    assert js("!root.isResolvingLink && root.resolvedPlaylist === null"), link
    js(f'linkInput.text="{link}";root.resolveUrl(linkInput.text)')
    wait(.35)
    assert js("root.resolvedPlaylist.id") == link
    js('linkInput.text="changed again"')
    assert js("root.resolvedPlaylist === null")
status.update(jobId="test", active=True, playlistTitle="Nhạc", total=2, current=1,
              currentTrack="A", upcomingTracks=["B"], percent=50)
js('root.linkSource="csv";root.startImport("file:///list.csv","Nhạc","")')
wait(1.2)
assert js("root.isImporting && root.importCurrent === 1")
capture("progress")
js("root.closeModal()")
status.update(active=False, completed=True, imported=1, importedPlaylistId="saved",
              unmatched=[{"title": "B", "reason": "network"}])
js("root.openModal()")
wait(1.4)
assert js('root.importCompleted && root.importedPlaylistId === "saved" && root.movedCount === 1')
capture("done")
js('root.closeModal();root.openModal()')
wait(.4)
assert js("!root.importCompleted")
js('root.linkSource="csv";root.startImport("file:///next.csv","Next","");root.cancelImport()')
wait(.6)
assert requests[-1].get("jobId") == "test"
server.shutdown()
print("test_import_modal: ok")
