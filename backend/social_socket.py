"""Window wakeups and optional timing cues. The social tick remains authoritative."""
import os
import sys
import threading
from urllib.parse import urlsplit, urlunsplit

from cloud_relay_client import GLOBAL_RELAY_CLIENT, load_cloud_identity, resolve_profile_suffix


def socket_url(relay):
    url = urlsplit(relay)
    if url.scheme != "https" or not url.hostname:
        return None
    return urlunsplit(("wss", url.netloc, url.path.rstrip("/") + "/api/social/socket", "", ""))


def listen(stop, url, suffix):
    from websockets.sync.client import connect

    delay = 2
    while not stop.is_set():
        identity = load_cloud_identity(suffix)
        if not identity:
            stop.wait(5)
            continue
        headers = {"X-Playback-Cues": "1", "X-User-Id": identity["user_id"], "Authorization": "Bearer " + identity["secret_key"]}
        try:
            with connect(url, additional_headers=headers, open_timeout=6, close_timeout=1,
                         max_size=1024, compression=None) as ws:
                print("ready", flush=True)
                for message in ws:
                    if stop.is_set():
                        return
                    if isinstance(message, str) and message.startswith("{") and "\n" not in message:
                        print(message, flush=True)
                    elif message == "wake":
                        delay = 2
                        print("wake", flush=True)
        except Exception:
            # Old relays and offline devices retain polling. Never print auth headers.
            pass
        print("offline", flush=True)
        stop.wait(delay)
        delay = min(delay * 2, 60)


def main():
    url = socket_url(GLOBAL_RELAY_CLIENT.relay_url)
    if not url:
        return
    profile = os.environ.get("NUTSTY_PROFILE", "")
    suffix = resolve_profile_suffix(profile, sys.argv[1] if len(sys.argv) > 1 else "")
    stop = threading.Event()
    threading.Thread(target=listen, args=(stop, url, suffix), daemon=True).start()
    # Both Quickshell and the Windows stream bridge close stdin on window teardown.
    sys.stdin.read()
    stop.set()


if __name__ == "__main__":
    main()
