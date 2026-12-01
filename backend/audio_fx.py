"""Speed, pitch and reverb for mpv, matching Liner's SpeedPitchPicker and effects graph.

Liner (Web Audio) -> mpv mapping:
- speed: HTMLAudioElement.playbackRate -> mpv `speed`.
- linked (vinyl): preservesPitch=false -> `audio-pitch-correction=no`; pitch follows speed.
- unlinked (key lock): preservesPitch=true -> `audio-pitch-correction=yes`, plus a
  rubberband pitch shift when the pitch is moved on its own.
- reverb: ConvolverNode (2.8 s noise IR, peak 0.95) -> highpass 120 Hz (Q 0.7) -> wet gain,
  summed with the dry signal -> lavfi asplit/afir/highpass/amix with the same IR on disk.
Filter order follows Liner: pitch -> reverb -> EQ.
"""
import math
from pathlib import Path

SPEED_MIN = 0.5
SPEED_MAX = 2.0
PITCH_MIN = -12.0
PITCH_MAX = 12.0
REVERB_MIN = 0.05
REVERB_MAX = 1.0
REVERB_WET_MAX = 1.2
REVERB_DEFAULT = 0.35
PITCH_LABEL = "nutsty_pitch"
REVERB_LABEL = "nutsty_reverb"
REVERB_IR_PATH = Path(__file__).resolve().parent.parent / "assets" / "audio" / "reverb_ir.wav"

DEFAULT_FX = {
    "playbackRate": 1.0,
    "pitchSemitones": 0.0,
    "isPitchLinked": True,
    "keepSpeedAcrossTracks": True,
    "isReverbEnabled": False,
    "reverbLevel": REVERB_DEFAULT,
}


def _num(value, fallback):
    try:
        val = float(value)
    except (TypeError, ValueError):
        return fallback
    return val if math.isfinite(val) else fallback


def clamp_rate(rate):
    return min(SPEED_MAX, max(SPEED_MIN, round(_num(rate, 1.0), 2)))


def clamp_pitch(semitones):
    return min(PITCH_MAX, max(PITCH_MIN, round(_num(semitones, 0.0), 1)))


def clamp_reverb(level):
    return min(REVERB_MAX, max(0.0, _num(level, REVERB_DEFAULT)))


def normalize_fx(settings):
    """Read the six Liner keys from a settings dict, falling back to Liner's defaults."""
    s = settings if isinstance(settings, dict) else {}
    linked = s.get("isPitchLinked")
    keep = s.get("keepSpeedAcrossTracks")
    return {
        "playbackRate": clamp_rate(s.get("playbackRate", 1.0)),
        "pitchSemitones": clamp_pitch(s.get("pitchSemitones", 0.0)),
        "isPitchLinked": linked if isinstance(linked, bool) else True,
        "keepSpeedAcrossTracks": keep if isinstance(keep, bool) else True,
        "isReverbEnabled": s.get("isReverbEnabled") is True,
        "reverbLevel": clamp_reverb(s.get("reverbLevel", REVERB_DEFAULT)),
    }


def pitch_scale(fx):
    """Rubberband pitch factor, or 0.0 when no separate pitch stage is needed (Liner: >= 0.05 st)."""
    if fx["isPitchLinked"] or abs(fx["pitchSemitones"]) < 0.05:
        return 0.0
    return 2.0 ** (fx["pitchSemitones"] / 12.0)


def reverb_wet(fx):
    """Wet gain like Liner's setReverbStage: 0 when off, else level clamped to 1.2."""
    if not fx["isReverbEnabled"] or fx["reverbLevel"] <= 0.01:
        return 0.0
    return min(REVERB_WET_MAX, max(0.0, fx["reverbLevel"]))


def mpv_property_args(fx):
    """Command line flags for a freshly started mpv."""
    return [
        f"--speed={fx['playbackRate']:g}",
        f"--audio-pitch-correction={'no' if fx['isPitchLinked'] else 'yes'}",
    ]


def mpv_property_cmds(fx):
    """IPC commands for a running mpv."""
    return [
        ["set_property", "speed", fx["playbackRate"]],
        ["set_property", "audio-pitch-correction", not fx["isPitchLinked"]],
    ]


def _escape_filter_path(path):
    """Escape a file path for an lavfi option value inside a filtergraph (two escaping levels)."""
    p = str(path).replace("\\", "/")
    for ch in ("\\", "'", ":"):
        p = p.replace(ch, "\\" + ch)
    for ch in ("\\", "'", "[", "]", ",", ";"):
        p = p.replace(ch, "\\" + ch)
    return p


def _quoted(graph):
    """mpv length-prefixed quoting, so brackets and colons inside the graph pass through untouched."""
    return f"%{len(graph.encode('utf-8'))}%{graph}"


def build_pitch_af(fx):
    scale = pitch_scale(fx)
    if scale <= 0.0:
        return ""
    return f"@{PITCH_LABEL}:rubberband=pitch-scale={scale:.6f}"


def reverb_weights(wet):
    return f"1 {wet:.4f}"


def build_reverb_af(fx, ir_path=REVERB_IR_PATH):
    wet = reverb_wet(fx)
    if wet <= 0.0 or not Path(ir_path).is_file():
        return ""
    graph = (
        "aformat=channel_layouts=stereo,asplit=2[nfx_dry][nfx_send];"
        f"amovie=filename={_escape_filter_path(ir_path)}[nfx_ir];"
        "[nfx_send][nfx_ir]afir=irnorm=-1:irgain=1:minp=512:maxp=8192,"
        "highpass=f=120:t=q:w=0.7[nfx_wet];"
        f"[nfx_dry][nfx_wet]amix=inputs=2:normalize=0:weights='{reverb_weights(wet)}'"
    )
    return f"@{REVERB_LABEL}:lavfi=graph={_quoted(graph)}"


def build_af_entries(fx, ir_path=REVERB_IR_PATH):
    """Pitch then reverb entries (EQ is appended after them by the caller)."""
    return [e for e in (build_pitch_af(fx), build_reverb_af(fx, ir_path)) if e]
