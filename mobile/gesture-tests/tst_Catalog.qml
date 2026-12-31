import QtQuick
import QtTest
import "../android"

TestCase {
    name: "MobileCatalog"
    when: windowShown

    Main {
        id: app
        width: 390
        height: 760
        bridge: QtObject {
            property var playback: ({ index: 0, playing: false, liked: false, duration: 100, position: 0 })
            property var screen: ({ top: 24, bottom: 20 })
            property var calls: []
            signal back(int phase, real amount)
            signal catalogReply(int token, string data)
            function catalogRequest(token, kind, value) { calls.push({token, kind, value}) }
            function command(action, value) {}
        }
    }

    function requests(kind) { return app.bridge.calls.filter(c => c.kind === kind) }

    function test_search() {
        app.selectPage(1)
        wait(450)
        const field = findChild(app.contentItem, "musicQuery")
        const list = findChild(app.contentItem, "musicResults")
        app.bridge.calls = []
        field.text = "s"
        wait(180)
        field.text = "son"
        wait(180)
        compare(requests("songs").length, 0)
        tryVerify(() => requests("songs").length === 1)
        const stale = requests("songs")[0].token
        field.text = "son tung"
        tryVerify(() => requests("songs").length === 2)
        const latest = requests("songs")[1].token
        const rows = Array.from({length: 20}, (_, i) => ({title: "Test " + i, art: "cover" + i}))
        app.bridge.catalogReply(latest, JSON.stringify(rows))
        app.bridge.catalogReply(stale, "[]")
        tryCompare(list, "count", 20)
        wait(180)
        const count = requests("art").length
        verify(count > 0)
        verify(count <= Math.ceil((list.height - app.miniSpace) / 64))
        list.positionViewAtEnd()
        wait(220)
        verify(requests("art").length > count)
        verify(requests("cancel").length > 1)
        field.text = "offline"
        tryVerify(() => requests("songs").length === 3)
        app.bridge.catalogReply(requests("songs")[2].token, "")
        tryCompare(list, "count", 0)
    }
}
