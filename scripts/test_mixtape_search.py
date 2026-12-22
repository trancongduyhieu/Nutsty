"""Regression for the catalogue used by the Mixtape picker."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "backend"))
import source_search as ss

# Mixtape searches a neutral catalogue, includes music videos and ranks the
# popular matching recording ahead of same-title uploads and unasked remixes.
from unittest.mock import patch
import ytmusic_helper

def mixtape_catalog(q, kind, limit=30, strict=False, public=False):
    assert public and strict and limit >= 30
    if kind == "songs":
        covers = [
            {"videoId": f"cover{i:06}", "title": "Leave The Door Open",
             "artist": f"Cover artist {i}", "views": "30 lượt phát"}
            for i in range(15)
        ]
        return covers + [
            {"videoId": "original001", "title": "Leave The Door Open",
             "artist": "Bruno Mars, Anderson .Paak, Silk Sonic", "views": "1.3B lượt phát"},
            {"videoId": "remix000001", "title": "Leave The Door Open (Remix)",
             "artist": "Remix artist", "views": "2B lượt phát"},
        ]
    assert kind == "videos"
    return [
        {"videoId": "original001", "title": "Leave The Door Open",
         "artist": "Bruno Mars, Anderson .Paak, Silk Sonic", "views": "1.3B lượt phát"},
        {"videoId": "official001", "title": "Leave the Door Open",
         "artist": "Bruno Mars, Anderson .Paak, Silk Sonic", "views": "986M lượt phát"},
    ]

with patch.object(ytmusic_helper, "filter_search", side_effect=mixtape_catalog):
    found = ss.search("Leave The Door Open", purpose="mixtape", now=100)
    assert found["songs"][0]["videoId"] == "original001", found["songs"][:3]
    assert found["songs"][1]["videoId"] == "official001"
    assert len({s["videoId"] for s in found["songs"]}) == len(found["songs"])
    assert len(found["songs"]) > 10
print("mixtape catalogue ranking OK")
