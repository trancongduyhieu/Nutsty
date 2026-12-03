.pragma library
// Small status chips in the center notch: the sleep timer countdown (#15) and the Hi-Res badge (#16).
// Tested by scripts/test_notch_status.cjs.

// "m:ss" under an hour, "h:mm:ss" past it; never negative
function countdown(seconds) {
    var s = Math.max(0, Math.round(seconds || 0));
    var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
    var ss = (r < 10 ? "0" : "") + r;
    if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + ss;
    return m + ":" + ss;
}

// What is left of the timer, 1 -> 0. A duration timer against its own length; "end of track"
// against the song's length.
function sleepLeft(remaining, total) {
    if (!(total > 0)) return 1;
    return Math.max(0, Math.min(1, remaining / total));
}

// 0 -> 1 over the timer's last minute (or its last half, for a short one): the notch dozes off
function drowsy(remaining, total) {
    if (!(total > 0)) return 0;
    var span = Math.min(60, total / 2);
    if (span <= 0) return 0;
    return Math.max(0, Math.min(1, (span - remaining) / span));
}

// "hires" (24-bit or above 48 kHz), "lossless" (CD quality), or "" for a song not lossless from Tidal.
// specs: the player status' audio_specs.
function hiResTier(specs) {
    if (!specs || specs.source !== "tidal" || !specs.lossless || specs.lossless_suspended) return "";
    if ((specs.bit_depth || 0) >= 24 || (specs.sample_rate || 0) > 48000) return "hires";
    return "lossless";
}

