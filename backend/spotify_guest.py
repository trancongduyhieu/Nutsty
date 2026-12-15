"""Read a public Spotify playlist through an isolated headless Chromium (CDP)."""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

from websockets.sync.client import connect

try:
    from .browser_login import find_system_browser
except ImportError:
    from browser_login import find_system_browser

_TRANSIENT = ("Execution context was destroyed", "Cannot find context",
              "Inspected target navigated", "Execution context is not available")


def _wait_port(profile, proc, deadline, cancelled):
    path = os.path.join(profile, "DevToolsActivePort")
    while (time.monotonic() < deadline and proc.poll() is None
           and not cancelled()):
        try:
            with open(path, encoding="ascii") as f:
                port = int(f.readline().strip())
            if 0 < port < 65536:
                return port
        except (OSError, ValueError):
            pass
        time.sleep(0.1)
    return None


def _page_ws(port, deadline, cancelled):
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    while time.monotonic() < deadline and not cancelled():
        try:
            with opener.open(f"http://127.0.0.1:{port}/json/list", timeout=3) as r:
                for p in json.load(r):
                    ws = p.get("webSocketDebuggerUrl", "")
                    if (p.get("type") == "page" and p.get("url") == "about:blank"
                            and ws.startswith(f"ws://127.0.0.1:{port}/")):
                        return ws
        except (OSError, ValueError, AttributeError):
            pass
        time.sleep(0.2)
    return None


def read_public_playlist(pid, expected, cancelled, progress):
    if not isinstance(pid, str) or not re.fullmatch(r"[A-Za-z0-9]{22}", pid):
        return None
    browser = find_system_browser()
    if not browser:
        return None
    if cancelled():
        return None
    profile = tempfile.mkdtemp(prefix="spotify-guest-")
    proc = ws = None
    try:
        flags = subprocess.CREATE_NO_WINDOW if sys.platform == "win32" else 0
        proc = subprocess.Popen(
            [browser, "--headless=new", f"--user-data-dir={profile}",
             "--remote-debugging-port=0", "--remote-debugging-address=127.0.0.1",
             "--no-first-run", "--no-default-browser-check",
             "--disable-background-networking", "--window-size=1500,1800",
             "--lang=en-US", "about:blank"],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, creationflags=flags)
        deadline = time.monotonic() + 30
        port = _wait_port(profile, proc, deadline, cancelled)
        url = _page_ws(port, deadline, cancelled) if port else None
        if not url or cancelled():
            return None
        try:
            ws = connect(url, max_size=2 * 1024 * 1024, open_timeout=5, proxy=None)
        except TypeError:
            ws = connect(url, max_size=2 * 1024 * 1024, open_timeout=5)
        ids = iter(range(1, 1 << 30))

        def call(method, params, timeout=20.0):
            msg_id = next(ids)
            ws.send(json.dumps({"id": msg_id, "method": method, "params": params}))
            end = time.monotonic() + timeout
            while True:
                left = end - time.monotonic()
                if left <= 0 or cancelled():
                    raise TimeoutError(method)
                try:
                    msg = json.loads(ws.recv(timeout=min(left, 0.5)))
                except TimeoutError:
                    continue
                if isinstance(msg, dict) and msg.get("id") == msg_id:
                    if "error" in msg:
                        raise RuntimeError(str(msg["error"].get("message", "CDP error")))
                    return msg.get("result") or {}

        def evaluate(js):
            for attempt in range(4):
                try:
                    res = call("Runtime.evaluate", {"expression": js,
                               "returnByValue": True, "awaitPromise": True})
                    exc = res.get("exceptionDetails")
                    if not exc:
                        return res.get("result", {}).get("value")
                    err = str(exc.get("text", "")) + str(exc.get("exception", {}).get("description", ""))
                except RuntimeError as e:
                    err = str(e)
                if attempt == 3 or not any(t in err for t in _TRANSIENT):
                    return None
                time.sleep(0.5)

        nav = call("Page.navigate", {"url": f"https://open.spotify.com/playlist/{pid}"})
        if nav.get("errorText") or cancelled():
            return None
        rows = collect_rows(evaluate, expected, cancelled, progress)
        return rows if isinstance(rows, list) and not cancelled() else None
    except Exception:
        return None
    finally:
        if ws is not None:
            if proc is not None and proc.poll() is None:
                try:
                    ws.send(json.dumps({"id": 0, "method": "Browser.close", "params": {}}))
                    proc.wait(3)
                except Exception:
                    pass
            try:
                ws.close()
            except Exception:
                pass
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(5)
            except subprocess.TimeoutExpired:
                try:
                    proc.kill()
                    proc.wait(5)
                except (OSError, subprocess.TimeoutExpired):
                    pass
            except OSError:
                pass
        for _ in range(10):
            shutil.rmtree(profile, ignore_errors=True)
            if not os.path.exists(profile):
                break
            time.sleep(0.2)


MAX_TRACKS = 5000
TIMEOUT_S = 180.0
SETTLE_S = 0.4
STALL_LIMIT = 30
_ID = re.compile(r"[A-Za-z0-9]{22}")
_DUR = re.compile(r"(?:(\d+):)?(\d{1,2}):([0-5]\d)")
_FIND = ("const r0=document.querySelector('main [data-testid=\"tracklist-row\"]');"
         "const g=r0&&r0.closest('[role=\"grid\"]');if(!g)return null;"
         "let s=g.parentElement;while(s&&!(s.scrollHeight>s.clientHeight&&"
         "/^(auto|scroll)$/.test(getComputedStyle(s).overflowY)))s=s.parentElement;"
         "if(!s)return null;")
SNAP_JS = ("(()=>{" + _FIND +
    "const v=s.getBoundingClientRect(),rows=[];"
    "for(const r of g.querySelectorAll('[data-testid=\"tracklist-row\"]')){"
    "const b=r.getBoundingClientRect(),x=r.closest('[aria-rowindex]'),"
    "a=r.querySelector('a[href*=\"/track/\"]'),c=r.querySelectorAll('[role=\"gridcell\"]'),"
    "m=a&&(a.getAttribute('href')||'').match(/\\/track\\/([A-Za-z0-9]{22})(?![A-Za-z0-9])/);"
    "rows.push({i:x?parseInt(x.getAttribute('aria-rowindex'),10)-1:-1,"
    "id:m?m[1]:'',name:a?a.textContent.trim():'',"
    "artist:[...r.querySelectorAll('[aria-colindex=\"2\"] a[href*=\"/artist/\"]')]"
    ".map(e=>e.textContent.trim()).filter(Boolean).join(', '),"
    "dur:c.length?c[c.length-1].textContent.trim():'',"
    "vis:b.bottom>v.top&&b.top<v.bottom});}"
    "return{total:parseInt(g.getAttribute('aria-rowcount'),10)-1,rows,"
    "top:s.scrollTop,max:s.scrollHeight-s.clientHeight,view:s.clientHeight};})()")


def scroll_js(y):
    return "((y)=>{" + _FIND + "s.scrollTop=y;return true;})(%d)" % max(0, int(y))


def _num(v, whole=True):
    if isinstance(v, bool) or not isinstance(v, (int, float)) or v != v:
        return None
    if whole:
        return int(v) if float(v).is_integer() else None
    return float(v) if v >= 0 else None


def _row(r, total):
    if not isinstance(r, dict):
        return None
    i, sid, name, art, dur = (r.get(k) for k in ("i", "id", "name", "artist", "dur"))
    i = _num(i)
    if i is None or not 1 <= i <= total or not isinstance(sid, str) or not _ID.fullmatch(sid):
        return None
    if not all(isinstance(x, str) and x.strip() for x in (name, art, dur)):
        return None
    m = _DUR.search(dur)
    if not m or (m.group(1) and int(m.group(2)) > 59):
        return None
    ms = ((int(m.group(1) or 0) * 60 + int(m.group(2))) * 60 + int(m.group(3))) * 1000
    return i, {"name": name.strip(), "artist": art.strip(), "duration_ms": ms,
               "spotifyId": sid, "album": "", "image": ""}


def collect_rows(evaluate, expected, cancelled, progress):
    if expected is not None and (_num(expected) is None or not 0 < expected <= MAX_TRACKS):
        return None
    deadline = time.monotonic() + TIMEOUT_S
    got, total, stall, last = {}, None, 0, -1
    try:
        while time.monotonic() < deadline and not cancelled():
            snap, target = evaluate(SNAP_JS), None
            if isinstance(snap, dict):
                t, rows = _num(snap.get("total")), snap.get("rows")
                if (t is None or not 1 <= t <= MAX_TRACKS or (expected and t != expected)
                        or (total and t != total) or not isinstance(rows, list)):
                    return None
                total, vis = t, set()
                for r in rows:
                    p = _row(r, total)
                    if p is None:
                        continue
                    if p[0] in got and got[p[0]]["spotifyId"] != p[1]["spotifyId"]:
                        return None
                    got.setdefault(*p)
                    if r.get("vis") is True:
                        vis.add(p[0])
                progress(len(got), total)
                if len(got) == total and set(got) == set(range(1, total + 1)):
                    return [got[i] for i in range(1, total + 1)]
                top, mx, view = (_num(snap.get(k), False) for k in ("top", "max", "view"))
                hole = next(i for i in range(1, total + 1) if i not in got)
                if vis and None not in (top, mx, view) and view > 0:
                    lo, hi = min(vis), max(vis)
                    if hole < lo and top > 0:
                        target = top - 0.65 * view
                    elif hi - lo + 1 == len(vis) and hole > hi and top < mx:
                        target = min(mx, top + 0.65 * view)
            stall, last = (0, len(got)) if len(got) != last else (stall + 1, last)
            if stall > STALL_LIMIT:
                return None
            if target is not None:
                evaluate(scroll_js(target))
            end = time.monotonic() + SETTLE_S
            while time.monotonic() < end and not cancelled():
                time.sleep(0.05)
    except Exception:
        return None
    return None
