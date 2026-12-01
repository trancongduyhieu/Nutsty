.pragma library

// Search in the center notch (NotchSearchBar / NotchSearchResults in TopHeaderBar): which
// source to ask, and the local library filter. Labels live in QML (I18n.tr); here only ids.
//
// "auto" asks YouTube Music, the catalog Nutsty plays from. Spotify, Apple Music and Tidal
// search their own catalogs, then a picked song is matched on YouTube Music to play
// (Tidal Lossless upgrades it when on). SoundCloud songs play from SoundCloud itself.

var SOURCES = [
    // logo: the source's own app icon (assets/icons/); glyph: drawn on the color dot instead
    { id: "auto",       glyph: "material/ms-sparkle.svg",            color: "#a78bfa", backend: "ytmusic" },
    { id: "ytmusic",    logo: "sources/ytmusic.svg",    color: "#ff3d3d", backend: "ytmusic" },
    { id: "soundcloud", logo: "sources/soundcloud.svg", color: "#ff7a1a", backend: "soundcloud" },
    { id: "spotify",    logo: "sources/spotify.svg",    color: "#1ed760", backend: "spotify" },
    { id: "apple",      logo: "sources/apple.svg",      color: "#fa2d55", backend: "apple" },
    { id: "tidal",      logo: "sources/tidal.svg",      color: "#e6e6e6", backend: "tidal" },
    { id: "local",      glyph: "material/ms-library_music-fill.svg", color: "#60a5fa", backend: "" }
];

var DEBOUNCE_MS = 320;
var LOCAL_LIMIT = 10;

function sourceOf(id) {
    for (var i = 0; i < SOURCES.length; i++) if (SOURCES[i].id === id) return SOURCES[i];
    return SOURCES[0];
}

// the full search page only knows YouTube Music and the library
function canSeeAll(id) {
    return id === "auto" || id === "ytmusic" || id === "local";
}

function apiPath(q, id, profile) {
    return "/api/source_search?q=" + encodeURIComponent(q) + "&source=" + sourceOf(id).backend
        + "&profile=" + encodeURIComponent(profile || "");
}

function fold(s) {
    return String(s || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/đ/g, "d");
}

// every word of the query in the title or artist, accents ignored; title hits first
function filterLocal(tracks, q, limit) {
    var words = fold(q).split(/\s+/).filter(function(w) { return w.length > 0; });
    if (!words.length || !tracks) return [];
    var max = limit || LOCAL_LIMIT;
    var titleHits = [], otherHits = [];
    for (var i = 0; i < tracks.length; i++) {
        var t = tracks[i];
        if (!t) continue;
        var title = fold(t.title || t.name), hay = title + " " + fold(t.artist) + " " + fold(t.album);
        var all = true;
        for (var w = 0; w < words.length; w++) if (hay.indexOf(words[w]) < 0) { all = false; break; }
        if (!all) continue;
        (title.indexOf(words[0]) >= 0 ? titleHits : otherHits).push(t);
        if (titleHits.length >= max) break;
    }
    return titleHits.concat(otherHits).slice(0, max);
}

// a response belongs to the box only while it still shows that query and source
function isCurrent(resp, q, id) {
    if (!resp) return false;
    return String(resp.query || "").trim().toLowerCase() === String(q || "").trim().toLowerCase()
        && resp.source === sourceOf(id).backend;
}
