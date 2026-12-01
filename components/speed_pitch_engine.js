.pragma library
// Speed, pitch and reverb state rules ported from Liner (playerEngine.setPlaybackRate /
// setPitchSemitones / setIsPitchLinked, SpeedPitchPicker). Pure functions over a plain state
// object { playbackRate, pitchSemitones, isPitchLinked, keepSpeedAcrossTracks,
// isReverbEnabled, reverbLevel }; mpv mapping lives in backend/audio_fx.py and the bridge.

var SPEED_MIN = 0.5;
var SPEED_MAX = 2.0;
var SPEED_STEP = 0.05;
var PITCH_MIN = -12;
var PITCH_MAX = 12;
var PITCH_STEP = 0.5;
var REVERB_MIN = 0.05;
var REVERB_MAX = 1.0;
var REVERB_STEP = 0.05;
var REVERB_DEFAULT = 0.35;
var REVERB_ON_DEFAULT = 0.4;
var REVERB_MIN_ON_ENABLE = 0.1;

var SPEED_PRESETS = [
    { label: "x0.8", value: 0.8, vi: "Chậm (slowed)", en: "Slowed" },
    { label: "x0.9", value: 0.9, vi: "x0.9", en: "x0.9" },
    { label: "x1.0", value: 1.0, vi: "Bình thường", en: "Normal" },
    { label: "x1.15", value: 1.15, vi: "x1.15", en: "x1.15" },
    { label: "x1.25", value: 1.25, vi: "Tăng tốc (sped up)", en: "Sped up" },
    { label: "x1.35", value: 1.35, vi: "Nightcore", en: "Nightcore" }
];

function num(v, fallback) {
    var n = Number(v);
    return (v === null || v === undefined || v === "" || !isFinite(n)) ? fallback : n;
}

function round(v, places) {
    return Number(Number(v).toFixed(places));
}

function clampRate(rate) {
    return Math.min(SPEED_MAX, Math.max(SPEED_MIN, round(num(rate, 1), 2)));
}

function clampPitch(semitones) {
    return Math.min(PITCH_MAX, Math.max(PITCH_MIN, round(num(semitones, 0), 1)));
}

function clampReverb(level) {
    return Math.min(REVERB_MAX, Math.max(0, num(level, REVERB_DEFAULT)));
}

function normalize(s) {
    s = s || {};
    return {
        playbackRate: clampRate(s.playbackRate),
        pitchSemitones: clampPitch(s.pitchSemitones),
        isPitchLinked: typeof s.isPitchLinked === "boolean" ? s.isPitchLinked : true,
        keepSpeedAcrossTracks: typeof s.keepSpeedAcrossTracks === "boolean" ? s.keepSpeedAcrossTracks : true,
        isReverbEnabled: s.isReverbEnabled === true,
        reverbLevel: clampReverb(s.reverbLevel)
    };
}

function semitonesForRate(rate) {
    return round(12 * Math.log(rate) / Math.LN2, 1);
}

function rateForSemitones(semitones) {
    return Math.min(SPEED_MAX, Math.max(SPEED_MIN, round(Math.pow(2, semitones / 12), 2)));
}

function withRate(state, rate) {
    var s = normalize(state);
    s.playbackRate = clampRate(rate);
    if (s.isPitchLinked) s.pitchSemitones = semitonesForRate(s.playbackRate);
    return s;
}

function withPitch(state, semitones) {
    var s = normalize(state);
    s.pitchSemitones = clampPitch(semitones);
    if (s.isPitchLinked) s.playbackRate = rateForSemitones(s.pitchSemitones);
    return s;
}

function withLinked(state, linked) {
    var s = normalize(state);
    s.isPitchLinked = !!linked;
    if (s.isPitchLinked) s.pitchSemitones = semitonesForRate(s.playbackRate);
    return s;
}

function withReverbEnabled(state, enabled) {
    var s = normalize(state);
    if (enabled && s.reverbLevel < REVERB_MIN_ON_ENABLE) s.reverbLevel = REVERB_ON_DEFAULT;
    s.isReverbEnabled = !!enabled;
    return s;
}

function withReverbLevel(state, level) {
    var s = normalize(state);
    s.reverbLevel = clampReverb(level);
    return s;
}

function resetSpeedAndPitch(state) {
    var s = normalize(state);
    s.playbackRate = 1;
    s.pitchSemitones = 0;
    return s;
}

// The six keys the bridge and the settings file carry
function toPayload(state) {
    return normalize(state);
}

function isPresetActive(rate, presetValue) {
    return Math.abs(num(rate, 1) - presetValue) < 0.02;
}

function formatRate(rate) {
    return "x" + num(rate, 1).toFixed(2);
}

function formatPitch(semitones) {
    var n = num(semitones, 0);
    return (n > 0 ? "+" : "") + n.toFixed(1) + " st";
}

function formatPercent(level) {
    return Math.round(num(level, 0) * 100) + "%";
}

// Snap a raw ruler value to the step grid, like Liner's TickRuler.snap
function snap(value, min, max, step) {
    var stepped = Math.round((value - min) / step) * step + min;
    return Math.min(max, Math.max(min, round(stepped, 3)));
}
