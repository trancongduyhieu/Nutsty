"""Windows media session (SystemMediaTransportControls) for Nutsty.

Headset buttons (wired or Bluetooth) and keyboard media keys go to whichever app owns the
current SMTC session, which is how Spotify receives them. This registers Nutsty as that app.

Everything WinRT runs on one worker thread (its own MTA), away from Qt's STA main thread.
Button presses arrive on a WinRT thread pool and are handed to `on_command(name)`, which the
launcher turns into a queued Qt signal. Without the pywinrt packages this module does nothing.
"""

import queue
import sys
import threading

_COMMANDS = {
    "PLAY": "play",
    "PAUSE": "pause",
    "NEXT": "next",
    "PREVIOUS": "previous",
    "STOP": "pause",
}


class WinMediaSession:
    def __init__(self, on_command):
        self._on_command = on_command
        self._jobs = queue.Queue()
        self._last = None
        threading.Thread(target=self._run, name="nutsty-smtc", daemon=True).start()

    def update(self, title, artist, art_url, status):
        """status: "playing", "paused" or "stopped". Repeats of the same state are dropped."""
        state = (str(title or ""), str(artist or ""), str(art_url or ""), str(status or "stopped"))
        if state == self._last:
            return
        self._last = state
        self._jobs.put(state)

    def _run(self):
        try:
            from winrt.windows.foundation import Uri
            from winrt.windows.media import (
                MediaPlaybackStatus,
                MediaPlaybackType,
                SystemMediaTransportControlsButton,
            )
            from winrt.windows.media.playback import MediaPlayer
            from winrt.windows.storage.streams import RandomAccessStreamReference
        except Exception as e:
            sys.stderr.write(f"media session unavailable (pywinrt missing): {e}\n")
            return

        try:
            # A MediaPlayer with its command manager off hands its SMTC to us (Microsoft's
            # "manual control" path); it never plays anything, mpv does.
            player = MediaPlayer()
            player.command_manager.is_enabled = False
            smtc = player.system_media_transport_controls
            smtc.is_play_enabled = True
            smtc.is_pause_enabled = True
            smtc.is_next_enabled = True
            smtc.is_previous_enabled = True
            smtc.is_stop_enabled = True
            smtc.is_enabled = True

            names = {}
            for key, cmd in _COMMANDS.items():
                btn = getattr(SystemMediaTransportControlsButton, key, None)
                if btn is not None:
                    names[int(btn)] = cmd

            def on_pressed(_sender, args):
                cmd = names.get(int(args.button))
                if cmd:
                    try:
                        self._on_command(cmd)
                    except Exception as err:
                        sys.stderr.write(f"media session command failed: {err}\n")

            smtc.add_button_pressed(on_pressed)
            statuses = {
                "playing": MediaPlaybackStatus.PLAYING,
                "paused": MediaPlaybackStatus.PAUSED,
                "stopped": MediaPlaybackStatus.STOPPED,
            }
        except Exception as e:
            sys.stderr.write(f"media session init failed: {e}\n")
            return

        self._player = player  # keeps the session alive
        last_art = None
        while True:
            title, artist, art_url, status = self._jobs.get()
            try:
                updater = smtc.display_updater
                updater.type = MediaPlaybackType.MUSIC
                updater.music_properties.title = title
                updater.music_properties.artist = artist
                if art_url != last_art:
                    last_art = art_url
                    # Only web covers: a desktop app cannot hand SMTC a bare file:// URI.
                    if art_url.startswith(("http://", "https://")):
                        updater.thumbnail = RandomAccessStreamReference.create_from_uri(Uri(art_url))
                    else:
                        updater.thumbnail = None
                updater.update()
                smtc.playback_status = statuses.get(status, MediaPlaybackStatus.STOPPED)
            except Exception as e:
                sys.stderr.write(f"media session update failed: {e}\n")
