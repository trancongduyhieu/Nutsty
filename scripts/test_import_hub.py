"""python scripts/test_import_hub.py: link import from SoundCloud and Apple Music (no network).

Covers link parsing, SoundCloud playback policy (ALLOW plays from SoundCloud, SNIP / BLOCK / private
go to YouTube Music), the stub lookup keeping the set's order, the Apple page parser, the matcher's
rules (version words, ISRC, offline vs not found) and the job: order kept, nothing saved on cancel,
offline reported as offline, a dead worker's job reported as interrupted.
"""
import json
import os
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "backend"))
import import_apple as ap        # noqa: E402
import import_hub as hub         # noqa: E402
import import_matcher as im      # noqa: E402
import import_soundcloud as sc   # noqa: E402

TMP = tempfile.mkdtemp(prefix="nutsty_import_test_")
hub.STATUS_FILE = os.path.join(TMP, "status.json")
hub.CANCEL_FILE = os.path.join(TMP, "cancel")
hub.CACHE_DIR = os.path.join(TMP, "cache")

# --- links ---------------------------------------------------------------------------------
assert hub.extract_url("nghe nè https://soundcloud.com/a/sets/b?si=1.") == "https://soundcloud.com/a/sets/b?si=1"
assert hub.detect("https://on.soundcloud.com/xyz") == "soundcloud"
assert hub.detect("https://music.apple.com/vn/album/x/1") == "apple"
assert hub.detect("https://open.spotify.com/playlist/abc") == "spotify"
assert hub.detect("https://example.com") is None
assert hub.read_link("không có link")[1] == "invalid_link"
assert hub.read_link("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M")[1] == "spotify"

assert sc.parse_link("https://soundcloud.com/u/sets/my-set/s-AbC12") == ("set", "https://soundcloud.com/u/sets/my-set/s-AbC12")
assert sc.parse_link("https://m.soundcloud.com/u/song-name?in=x") == ("track", "https://soundcloud.com/u/song-name")
assert sc.parse_link("https://soundcloud.com/u/likes") is None
assert sc.parse_link("https://soundcloud.com/discover/sets/charts") is None or \
    sc.parse_link("https://soundcloud.com/discover/sets/charts")[0] == "set"
assert sc.parse_link("https://soundcloud.com/u") is None

assert ap.parse_link("https://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb") == \
    ("us", "playlist", "pl.f4d106fed2bd41149aaacabb233eb5eb")
assert ap.parse_link("https://music.apple.com/vn/album/nitrous/6842594048?i=6842594052") == ("vn", "song", "6842594052")
assert ap.parse_link("https://music.apple.com/album/nitrous/6842594048") == (None, "album", "6842594048")
assert ap.parse_link("https://example.com/album/1") is None

# --- SoundCloud: what plays from SoundCloud and what goes to YouTube Music -------------------
user = {"username": "Uploader", "avatar_url": "https://i1.sndcdn.com/avatars-1-large.jpg"}
allow = sc.to_track({"id": 1, "title": "Song", "policy": "ALLOW", "duration": 200000, "full_duration": 200100,
                     "permalink_url": "https://soundcloud.com/u/song", "artwork_url": "https://i1.sndcdn.com/artworks-1-large.jpg",
                     "user": user, "publisher_metadata": {"artist": "Real Artist", "isrc": "USUM71312279"}})
assert allow["path"] == "https://soundcloud.com/u/song" and "needsMatch" not in allow, allow
assert allow["artist"] == "Real Artist" and allow["image"].endswith("-t500x500.jpg") and allow["durationMs"] == 200100
snip = sc.to_track({"id": 2, "title": "Go+", "policy": "SNIP", "duration": 30000, "full_duration": 199959,
                    "permalink_url": "https://soundcloud.com/u/go", "user": user})
assert snip["needsMatch"] and snip["scReason"] == "preview_only" and snip["durationMs"] == 199959 and "path" not in snip
blocked = sc.to_track({"id": 3, "title": "B", "policy": "BLOCK", "permalink_url": "https://soundcloud.com/u/b", "user": user})
assert blocked["scReason"] == "blocked"
private = sc.to_track({"id": 4, "title": "P", "policy": "ALLOW", "sharing": "private",
                       "permalink_url": "https://soundcloud.com/u/p", "user": user})
assert private["scReason"] == "private"
private_ok = sc.to_track({"id": 5, "title": "P", "policy": "ALLOW", "sharing": "private",
                          "permalink_url": "https://soundcloud.com/u/p", "user": user}, playlist_secret="s-tok")
assert private_ok["path"] == "https://soundcloud.com/u/p/s-tok"
assert "id" not in allow and "videoId" not in allow   # the player would take an id for a YouTube song


class FakeIE:
    _API_V2_BASE = "https://api-v2.soundcloud.com/"

    def __init__(self):
        self.calls = []

    def _call_api(self, url, _vid, query=None, headers=None):
        self.calls.append(query)
        ids = query["ids"].split(",")
        return [{"id": int(i), "title": f"t{i}"} for i in reversed(ids) if i != "9"]   # any order, 9 removed


ie = FakeIE()
entries = [{"id": 1, "title": "t1"}] + [{"id": i} for i in range(2, 60)]
full = sc._fill_stubs(ie, entries, playlist_id=7, secret="s-x")
assert [t["id"] for t in full] == [i for i in range(1, 60) if i != 9], [t["id"] for t in full][:12]
assert len(ie.calls) == 2 and ie.calls[0]["playlistSecretToken"] == "s-x" and ie.calls[0]["playlistId"] == "7"

# --- Apple page (server-side rendering JSON) ----------------------------------------------
ssr = {"data": [{"data": {"sections": [
    {"itemKind": "containerDetailHeaderLockup", "items": [{"title": "My List", "trackCount": 3,
     "subtitleLinks": [{"title": "Curator"}], "artwork": {"dictionary": {"url": "https://a/{w}x{h}{c}.{f}"}}}]},
    {"itemKind": "trackLockup", "items": [
        {"title": "One", "artistName": "A", "duration": 180000, "tertiaryLinks": [{"title": "Alb"}]},
        {"title": "Two", "subtitleLinks": [{"title": "B"}, {"title": "C"}], "duration": 200000},
        {"artistName": "no title"}]},
]}}]}
html = '<html><script type="application/json" id="serialized-server-data">' + json.dumps(ssr) + "</script></html>"
page = ap.parse_page(html, "playlist")
assert page["title"] == "My List" and page["owner"] == "Curator" and page["image"] == "https://a/600x600bb.jpg"
assert [(t["title"], t["artist"], t["album"]) for t in page["tracks"]] == [("One", "A", "Alb"), ("Two", "B, C", "")]
assert page["warnings"] == ["partial"] and all(t["needsMatch"] for t in page["tracks"])
assert ap.parse_page("<html></html>", "playlist") is None
item = {"id": "123", "attributes": {"name": "X", "artistName": "Y", "albumName": "Z", "durationInMillis": 1000,
                                     "isrc": "ABC1234567890", "artwork": {"url": "https://i/{w}x{h}{c}.{f}"}}}
t = ap.track_from_api(item)
assert t["isrc"] == "ABC1234567890" and t["image"] == "https://i/600x600bb.jpg" and t["appleId"] == "123"
tok = "eyJhbGciOiJFUzI1NiJ9." + __import__("base64").urlsafe_b64encode(b'{"exp": 4102444800}').decode().rstrip("=") + ".sig"
assert ap.jwt_expiry(tok) == 4102444800.0 and ap.jwt_expiry("garbage") == 0.0

# --- matcher ------------------------------------------------------------------------------
def cand(title, artist, sec, vid, vtype=None, album=None):
    c = {"title": title, "artists": [{"name": a} for a in artist.split(", ")], "duration_seconds": sec, "videoId": vid}
    if vtype:
        c["videoType"] = vtype
    if album:
        c["album"] = {"name": album}
    return c


src = {"title": "Told You So", "artist": "Martin Garrix, Jex", "durationMs": 187000, "album": "Told You So"}
remix = cand("Told You So (Brooks Remix)", "Martin Garrix, Jex", 184, "remix")
orig = cand("Told You So", "Martin Garrix, Jex", 187, "orig", im.ATV)
assert im.score(src, remix) == 0.0                       # a remix is another recording, however close
assert im.score(src, orig) > im.SONG_ACCEPT
cover = cand("Told You So", "Someone Else", 187, "cover")
assert im.score(src, cover) < im.SONG_ACCEPT            # same title by another artist
assert im.normalize_text("Sơn Tùng M-TP") == "son tung m tp"
assert im.split_artists("KAROL G, Judeline & rusowsky") == ["KAROL G", "Judeline", "rusowsky"]
assert im.clean_title("Song (feat. X) - 2011 Remaster") == "Song"

calls = []


def search_table(table):
    def search(q, kind):
        calls.append((q, kind))
        return table.get((q, kind), [])
    return search


# ISRC finds an official audio whose title is written in another script
jp = {"title": "Plastic Love", "artist": "Mariya Takeuchi", "durationMs": 294000, "isrc": "JPB600760301"}
m = im.TrackMatcher(search=search_table({
    ("Plastic Love Mariya Takeuchi", "songs"): [cand("Something Else", "Other", 120, "x")],
    ("JPB600760301", "songs"): [cand("プラスティック・ラブ", "竹内まりや", 295, "jpid", im.ATV)],
}))
assert m.match(jp)["videoId"] == "jpid"
calls.clear()
assert m.match(jp)["videoId"] == "jpid" and calls == []   # a repeat is not searched again

# offline is not "not found"
def offline(q, kind):
    raise im.MatchNetworkError("down")


try:
    im.TrackMatcher(search=offline).match(src)
    raise AssertionError("offline must raise")
except im.MatchNetworkError:
    pass
assert im.TrackMatcher(search=search_table({})).match(src) is None

nt = im.to_nutsty_track({"title": "T", "artist": "A", "image": "https://apple/600.jpg", "appleId": "9", "isrc": "I"},
                        cand("T", "A", 200, "vid1"), "apple")
assert nt["path"] == "ytdl://vid1" and nt["source"] == "apple_import" and nt["image"] == "https://apple/600.jpg"
assert nt["appleId"] == "9" and nt["isrc"] == "I"

# --- job ----------------------------------------------------------------------------------
class StubMatcher:
    def __init__(self, table, delay=0.0):
        self.table, self.delay = table, delay

    def match(self, t):
        time.sleep(self.delay)
        v = self.table.get(t["title"])
        if v == "offline":
            raise im.MatchNetworkError("x")
        return cand(t["title"], t["artist"], 200, v) if v else None


parsed = {"source": "soundcloud", "link": "https://soundcloud.com/u/sets/s", "title": "Set", "image": "",
          "tracks": [dict(allow, title="A"), dict(snip, title="B"), dict(snip, title="C"), dict(allow, title="D")]}
saved = {}


def save(p, tracks, profile=""):
    saved.update(tracks=tracks, profile=profile)
    return "custom_pl_test"


job = hub.ImportJob(parsed, profile="work", matcher=StubMatcher({"B": "vidB"}), save=save)
job.start(background=False)
st = hub.read_status()
assert st["completed"] and st["stage"] == "done" and st["importedPlaylistId"] == "custom_pl_test", st
assert [t["title"] for t in saved["tracks"]] == ["A", "B", "D"] and saved["profile"] == "work"
assert saved["tracks"][0]["path"].startswith("https://soundcloud.com/") and saved["tracks"][1]["path"] == "ytdl://vidB"
assert st["direct"] == 2 and st["matched"] == 1 and st["unmatched"] == [{"title": "C", "artist": "Uploader", "reason": "preview_only"}]
assert "id" not in saved["tracks"][0]

# offline when every match failed on the network
saved.clear()
off = dict(parsed, tracks=[dict(snip, title="B"), dict(snip, title="C")])
hub.ImportJob(off, matcher=StubMatcher({"B": "offline", "C": "offline"}), save=save).start(background=False)
st = hub.read_status()
assert st["error"] == "network" and not saved, st
hub.ImportJob(off, matcher=StubMatcher({}), save=save).start(background=False)
assert hub.read_status()["error"] == "nothing_found"

# cancel: nothing is written
saved.clear()
big = dict(parsed, tracks=[dict(snip, title=f"S{i}") for i in range(40)])
job = hub.ImportJob(big, matcher=StubMatcher({f"S{i}": f"v{i}" for i in range(40)}, delay=0.02), save=save, workers=2)
job.start(background=True)
time.sleep(0.15)
hub.cancel()
for _ in range(100):
    if not job.active:
        break
    time.sleep(0.05)
st = hub.read_status()
assert st["stage"] == "cancelled" and not saved and st["matched"] < 40, st

# a job whose worker died stops counting as active
st = hub.read_status(now=time.time() + hub.STALE_SEC + 5)
with open(hub.STATUS_FILE, "w") as f:
    json.dump({"active": True, "heartbeat": time.time() - hub.STALE_SEC - 5}, f)
st = hub.read_status()
assert not st["active"] and st["error"] == "interrupted"
# and a running one blocks a second start
with open(hub.STATUS_FILE, "w") as f:
    json.dump({"active": True, "heartbeat": time.time()}, f)
assert hub.start("https://soundcloud.com/u/sets/s") == {"success": False, "error": "busy"}

prev = hub.preview(parsed)
assert prev["trackCount"] == 4 and prev["directCount"] == 2 and prev["matchCount"] == 2 and prev["source"] == "soundcloud"

# --- YouTube, Deezer, TIDAL, CSV -------------------------------------------------------------
import import_csv as icsv        # noqa: E402
import import_deezer as dz       # noqa: E402
import import_tidal as td        # noqa: E402
import import_youtube as yt      # noqa: E402

assert hub.detect("https://music.youtube.com/playlist?list=PLx") == "youtube"
assert hub.detect("https://www.deezer.com/en/playlist/1") == "deezer"
assert hub.detect("https://tidal.com/browse/album/1") == "tidal"
assert yt.parse_link("https://music.youtube.com/playlist?list=PLabc&si=x") == ("playlist", "PLabc")
assert yt.parse_link("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabc") == ("playlist", "PLabc")
assert yt.parse_link("https://music.youtube.com/playlist?list=RDCLAK5uy_abc") == ("playlist", "RDCLAK5uy_abc")
assert yt.parse_link("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=RDdQw4w9WgXcQ")[0] == "radio"
assert yt.parse_link("https://youtu.be/dQw4w9WgXcQ?si=1") == ("video", "dQw4w9WgXcQ")
assert yt.parse_link("https://www.youtube.com/shorts/dQw4w9WgXcQ") == ("video", "dQw4w9WgXcQ")
assert yt.parse_link("https://music.youtube.com/browse/MPREb_abc") == ("album", "MPREb_abc")
assert yt.parse_link("https://www.youtube.com/@someone") is None


class FakeYT:
    def get_playlist(self, pid, limit=None):
        return {"title": "Mix", "author": {"name": "Me"}, "thumbnails": [{"url": "https://lh3/x=w60-h60"}], "tracks": [
            {"videoId": "aaaaaaaaaaa", "title": "One", "artists": [{"name": "A"}], "album": {"name": "Al"}, "duration": "3:05",
             "thumbnails": [{"url": "https://lh3/y=w60-h60-l90"}]},
            {"videoId": None, "title": "Gone"},
            {"videoId": "bbbbbbbbbbb", "title": "Two", "artists": [], "author": "Uploader", "duration_seconds": 61, "isAvailable": True}]}


ytp = yt.fetch("https://music.youtube.com/playlist?list=PLx", client=FakeYT())
assert [t["path"] for t in ytp["tracks"]] == ["ytdl://aaaaaaaaaaa", "ytdl://bbbbbbbbbbb"] and ytp["warnings"] == ["some_unavailable"]
assert ytp["tracks"][0]["durationMs"] == 185000 and ytp["tracks"][0]["image"].endswith("=w1200-h1200-l90-rj")
assert ytp["tracks"][1]["artist"] == "Uploader" and not ytp["tracks"][0].get("needsMatch")

assert dz.parse_link("https://www.deezer.com/en/playlist/908622995?utm=x") == ("playlist", "908622995")
assert dz.parse_link("https://deezer.com/album/302127") == ("album", "302127")
dt = dz.track_from_api({"id": 3, "title": "Hey Jude", "duration": 429, "isrc": "GBUM71505902",
                        "artist": {"name": "The Beatles"}, "album": {"title": "1", "cover_xl": "https://c/xl.jpg"}})
assert dt["isrc"] == "GBUM71505902" and dt["durationMs"] == 429000 and dt["needsMatch"] and dt["image"] == "https://c/xl.jpg"

_dz_row = {"id": 3, "title": "Hey Jude", "duration": 429, "isrc": "GBUM71505902",
           "artist": {"name": "The Beatles"}, "album": {"title": "1", "cover_xl": "https://c/xl.jpg"}}


def _fake_dz_get(url):
    if url.endswith("/album/7"):
        return {"title": "A", "artist": {"name": "X"}, "nb_tracks": 3, "tracks": {"data": [_dz_row]}}
    if url.endswith("/album/8"):
        return {"title": "A", "artist": {"name": "X"}, "nb_tracks": 5, "tracks": {"data": [_dz_row]}}
    if "/album/8/" in url or url == "loop":
        return {"data": [_dz_row], "next": "loop"}
    return {"data": [], "next": None}


_orig_dz_get = dz._get
dz._get = _fake_dz_get
try:
    dz_empty = dz.fetch("https://www.deezer.com/album/7")
    dz_loop = dz.fetch("https://www.deezer.com/album/8")
finally:
    dz._get = _orig_dz_get
assert dz_empty["warnings"] == ["partial"], dz_empty["warnings"]
assert dz_loop["warnings"] == ["partial"] and len(dz_loop["tracks"]) == 3, dz_loop["warnings"]

assert td.parse_link("https://tidal.com/browse/playlist/36ea71a8-445e-41a4-82ab-6628c581535d") == ("playlist", "36ea71a8-445e-41a4-82ab-6628c581535d")
assert td.parse_link("https://listen.tidal.com/album/123/track/456") == ("track", "456")
assert td.parse_link("https://tidal.com/browse/album/123") == ("album", "123")
try:
    td.fetch("https://tidal.com/browse/album/1", session=None, profile="nobody_test_profile")
except td.TidalError as e:
    assert e.code in ("tidal_login", "network"), e.code


class _Named:
    def __init__(self, **kw):
        self.__dict__.update(kw)

    def image(self, size):
        return f"https://t/{size}.jpg"


class FakeTidal:
    def album(self, rid):
        trk = _Named(id=9, name="Song", version="Live", artists=[_Named(name="X")], album=_Named(name="Alb"), duration=100, isrc="USX123456789")
        return _Named(name="Alb", artist=_Named(name="X"), num_tracks=1, tracks=lambda limit, offset: [trk] if offset == 0 else [],
                      image=lambda size: f"https://t/{size}.jpg")


tdp = td.fetch("https://tidal.com/browse/album/5", session=FakeTidal())
assert tdp["tracks"][0]["title"] == "Song (Live)" and tdp["tracks"][0]["isrc"] == "USX123456789" and tdp["image"] == "https://t/1280.jpg"
assert tdp["warnings"] == [], tdp["warnings"]


class FakeTidalTotal(FakeTidal):
    def album(self, rid):
        alb = FakeTidal.album(self, rid)
        alb.num_tracks = rid
        return alb


assert td.fetch("https://tidal.com/browse/album/3", session=FakeTidalTotal())["warnings"] == ["partial"]
assert td.fetch("https://tidal.com/browse/album/0", session=FakeTidalTotal())["warnings"] == []

exportify = ("Track URI,Track Name,Album Name,Artist Name(s),Duration (ms),ISRC\n"
             "spotify:track:1,N\u01a1i N\u00e0y C\u00f3 Anh,Album,S\u01a1n T\u00f9ng M-TP;Snoop Dogg,260000,VNA061700001\n")
c = icsv.parse_text(exportify, name="mine")
assert c["tracks"][0]["artist"] == "S\u01a1n T\u00f9ng M-TP, Snoop Dogg" and c["tracks"][0]["durationMs"] == 260000
assert c["tracks"][0]["isrc"] == "VNA061700001" and c["title"] == "mine"
tmm = icsv.parse_text("Track name;Artist name;Album;Playlist name;Type;ISRC\nOne;A;B;Road trip;Playlist;\n")
assert tmm["title"] == "Road trip" and tmm["tracks"][0]["artist"] == "A" and "isrc" not in tmm["tracks"][0]
plain = icsv.parse_text("\u0110en - \u0110i V\u1ec1 Nh\u00e0\nSomeone, Some Song\n")
assert [(t["artist"], t["title"]) for t in plain["tracks"]] == [("\u0110en", "\u0110i V\u1ec1 Nh\u00e0"), ("Some Song", "Someone")] or \
       [(t["title"], t["artist"]) for t in plain["tracks"]][0] == ("\u0110i V\u1ec1 Nh\u00e0", "\u0110en")
apple_txt = "Name\tArtist\tComposer\tAlbum\tTime\nSong\tBand\t\tRecord\t245\n".encode("utf-16")
assert icsv.parse_text(icsv._decode(apple_txt))["tracks"][0]["durationMs"] == 245000
csv_path = os.path.join(TMP, "road trip.csv")
with open(csv_path, "w", encoding="utf-8") as f:
    f.write("title,artist\nOne,A\n")
assert icsv.local_path("file://" + csv_path.replace(" ", "%20")) == csv_path
p_csv, err = hub.read_link("file://" + csv_path.replace(" ", "%20"))
assert err is None and p_csv["source"] == "csv" and p_csv["title"] == "road trip"
assert hub.read_link(os.path.join(TMP, "missing.csv"))[1] == "not_found"

print("test_import_hub: ok")
