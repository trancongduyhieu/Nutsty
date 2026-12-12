#!/usr/bin/env python3
"""The Mixtape room's own tape deck: a second, small mpv on its own IPC endpoint.

A tape plays trimmed clips (start, end, fades) one after another, and the room reads the deck's
position to move the reels, the pencil line and the pinned notes. Doing that on the main mpv would
make the player bar think the clip is the song it is playing (wrong title and time, and an
auto-advance into the queue when the clip stops), so the deck is separate, like the crossfade tail.

player_daemon.py `tape_play` resolves the stream and starts a track here; the HTTP routes in
mixtape_store.py read and steer it through the functions below, which only talk IPC (cheap enough
to poll a few times a second from the resident route worker).
"""
import json
import os
import signal
import subprocess
import sys
import time

try:
    from . import platform_compat as pc
except (ImportError, ValueError):
    import platform_compat as pc


def profile_suffix() -> str:
    name = os.getenv("NUTSTY_PROFILE", "").strip().lower()
    return f"_{name}" if name else ""


def target(suffix: str = None):
    return pc.get_mpv_ipc_target((profile_suffix() if suffix is None else suffix) + "_tape")


def _pid_file(suffix: str) -> str:
    return os.path.join(pc.get_temp_dir(), f"nutsty_tape_deck{suffix}.pid")


def ipc_call(ipc_type, address, command, timeout=0.6):
    """One JSON IPC command; returns mpv's reply (broadcast events skipped) or {"error": ...}."""
    s = None
    try:
        s = pc.connect_mpv_socket(ipc_type, address, timeout=timeout)
        s.sendall((json.dumps({"command": command, "request_id": 11}) + "\n").encode("utf-8"))
        buf = ""
        deadline = time.time() + timeout
        while time.time() < deadline:
            data = s.recv(65536)
            if not data:
                break
            buf += data.decode("utf-8", errors="ignore")
            while "\n" in buf:
                line, buf = buf.split("\n", 1)
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                if obj.get("request_id") == 11:
                    return obj
        return {"error": "timeout"}
    except Exception as e:
        return {"error": str(e)}
    finally:
        if s is not None:
            try:
                s.close()
            except Exception:
                pass


def _get(prop, suffix=None):
    ipc_type, address = target(suffix)
    res = ipc_call(ipc_type, address, ["get_property", prop], timeout=0.4)
    return res.get("data") if res.get("error") == "success" else None


def command(cmd, suffix=None, timeout=0.6):
    ipc_type, address = target(suffix)
    return ipc_call(ipc_type, address, cmd, timeout=timeout)


def stop(suffix=None):
    """Quit the deck if it is running (safe to call any time)."""
    suffix = profile_suffix() if suffix is None else suffix
    ipc_type, address = target(suffix)
    pid_path = _pid_file(suffix)
    ipc_call(ipc_type, address, ["quit"], timeout=0.3)
    pid = 0
    try:
        with open(pid_path, "r", encoding="utf-8") as f:
            pid = int(f.read().strip() or "0")
    except Exception:
        pid = 0
    if pid > 0:
        try:
            if pc.IS_WINDOWS:
                subprocess.run(["taskkill", "/F", "/PID", str(pid)], capture_output=True, timeout=2,
                               creationflags=0x08000000)
            else:
                os.kill(pid, signal.SIGTERM)
        except Exception:
            pass
    for path in (pid_path, address if ipc_type == "unix" else None):
        if path and os.path.exists(path):
            try:
                os.remove(path)
            except Exception:
                pass


def _kill_strays(suffix: str) -> int:
    """Kill every mpv started as this profile's deck (its --title=nutsty-tape<suffix> argument),
    whoever started it: a deck left by a crashed run or by another copy of Nutsty (the installed
    one while testing from source) keeps the IPC name, and a new deck then cannot listen on it.
    stop() only knows the deck whose pid file it wrote. Returns how many were killed."""
    title_arg = f"--title=nutsty-tape{suffix}"
    killed = 0
    try:
        if pc.IS_WINDOWS:
            # no quotes at all: they get mangled on the way into -Command, so no WQL -Filter either
            script = ("Get-CimInstance Win32_Process | Where-Object Name -eq mpv.exe | "
                      "ForEach-Object { [string]$_.ProcessId + [char]9 + $_.CommandLine }")
            out = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", script],
                                 capture_output=True, text=True, timeout=8, creationflags=0x08000000).stdout
        else:
            out = subprocess.run(["pgrep", "-a", "mpv"], capture_output=True, text=True, timeout=4).stdout
            out = "\n".join(ln.replace(" ", "\t", 1) for ln in out.splitlines())
        for line in out.splitlines():
            pid_s, _, cmdline = line.partition("\t")
            # the exact argument, so the deck of profile "" never takes down "_user2"'s
            if not pid_s.strip().isdigit() or title_arg not in cmdline.replace('"', " ").split():
                continue
            pid = int(pid_s.strip())
            try:
                if pc.IS_WINDOWS:
                    subprocess.run(["taskkill", "/F", "/PID", str(pid)], capture_output=True, timeout=3,
                                   creationflags=0x08000000)
                else:
                    os.kill(pid, signal.SIGTERM)
                killed += 1
            except Exception:
                pass
    except Exception as e:
        sys.stderr.write(f"[mixtape_deck] could not look for old decks: {e}\n")
    if killed:
        time.sleep(0.3)   # let Windows release the pipe name
    return killed


def spawn(stream_args, volume=100.0, suffix=None) -> bool:
    """Start a fresh, paused, idle deck. Returns True once it answers on its IPC endpoint."""
    suffix = profile_suffix() if suffix is None else suffix
    if _spawn_once(stream_args, volume, suffix):
        return True
    # usually an old deck still holding the IPC name: clear it out and try once more
    if _kill_strays(suffix) and _spawn_once(stream_args, volume, suffix):
        return True
    sys.stderr.write("[mixtape_deck] the deck did not answer on its IPC endpoint\n")
    return False


def _spawn_once(stream_args, volume, suffix) -> bool:
    stop(suffix)
    ipc_type, address = target(suffix)
    cmd = [
        pc.get_binary_path("mpv"),
        "--no-config",
        "--idle=yes",
        "--pause=yes",
        *(["--media-controls=no"] if pc.IS_WINDOWS else []),
        "--no-video",
        "--no-terminal",
        "--force-window=no",
        pc.get_mpv_ipc_arg(ipc_type, address),
        "--cache=yes",
        "--demuxer-readahead-secs=30",
        "--audio-buffer=0.8",
        "--network-timeout=12",
        f"--title=nutsty-tape{suffix}",
        "--audio-client-name=Nutsty",
        f"--volume={max(0.0, min(130.0, float(volume)))}",
    ] + list(stream_args)
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                **pc.get_daemon_popen_kwargs())
    except Exception as e:
        sys.stderr.write(f"[mixtape_deck] could not start mpv: {e}\n")
        return False
    try:
        with open(_pid_file(suffix), "w", encoding="utf-8") as f:
            f.write(str(proc.pid))
    except Exception:
        pass
    for _ in range(40):
        time.sleep(0.05)
        if ipc_call(ipc_type, address, ["get_property", "idle-active"], timeout=0.3).get("error") == "success":
            return True
    stop(suffix)
    return False


def status(suffix=None) -> dict:
    """{"alive", "idle", "paused", "pos", "token"}: token is the request the deck is playing (or
    played last), so the room can tell "not started yet" from "this clip has ended"."""
    idle = _get("idle-active", suffix)
    if idle is None:
        return {"alive": False, "idle": True, "paused": False, "pos": 0.0, "token": ""}
    pos = _get("time-pos", suffix)
    token = _get("user-data/nutsty-token", suffix)
    return {
        "alive": True,
        "idle": bool(idle),
        "paused": bool(_get("pause", suffix)),
        "pos": float(pos) if isinstance(pos, (int, float)) else 0.0,
        "token": str(token or ""),
    }
