"""Check that speculative media never publishes a partial or oversized cache entry."""
import io
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
import stream_resolver as streams

vid = "abcdefghijk"
with tempfile.TemporaryDirectory() as tmp, patch.object(streams, "AUDIO_CACHE_DIR", tmp), \
        patch.object(streams, "trim_audio_cache"), patch.object(streams, "resolve_stream_url") as resolve, \
        patch.object(streams.urllib.request, "urlopen") as fetch:
    streams.prebuffer_audio("../wrong")
    resolve.assert_not_called()
    resolve.return_value = {"stream_url": "https://media.invalid/?clen=90000"}
    fetch.return_value = io.BytesIO(b"a" * 80000)
    streams.prebuffer_audio(vid)
    assert not list(Path(tmp).iterdir())
    resolve.return_value = {"stream_url": "https://media.invalid/?clen=99000000"}
    streams.prebuffer_audio(vid)
    assert fetch.call_count == 1
    resolve.return_value = {"stream_url": "https://media.invalid/?clen=90000"}
    fetch.return_value = io.BytesIO(b"a" * 90000)
    streams.prebuffer_audio(vid)
    resolve.assert_called_with(vid, cache_audio=False)
    assert Path(streams.find_audio_disk_cache(vid)).stat().st_size == 90000
    streams.prebuffer_audio(vid)
    assert fetch.call_count == 2
print("Listen Along prebuffer passed")
