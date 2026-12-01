"""10-band graphic equalizer graph builder for mpv (Liner-compatible biquad chain)."""

EQ_BANDS = (32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000)
EQ_MIN_DB = -12.0
EQ_MAX_DB = 12.0
EQ_BAND_Q = 1.4
EQ_FILTER_LABEL = "nutsty_eq"
FLAT_EQ = [0.0] * len(EQ_BANDS)


def clamp_gain(db):
    """Clamp gain to [-12, +12] dB and snap to 0.5 dB steps."""
    try:
        val = float(db)
    except (TypeError, ValueError):
        return 0.0
    if val != val or val in (float("inf"), float("-inf")):
        return 0.0
    snapped = round(val * 2.0) / 2.0
    return max(EQ_MIN_DB, min(EQ_MAX_DB, snapped))


def normalize_gains(value):
    """Normalize a 10-band gain list, falling back to flat on invalid input."""
    if not isinstance(value, (list, tuple)) or len(value) != len(EQ_BANDS):
        return list(FLAT_EQ)
    return [clamp_gain(v) for v in value]


def is_flat(gains):
    """Return True when every band is effectively 0 dB."""
    return all(abs(float(g)) < 0.01 for g in normalize_gains(gains))


def eq_preamp_db(gains):
    """Pull the whole chain down by the loudest boost so boosted tracks never clip."""
    norm = normalize_gains(gains)
    peak = max([0.0] + [g for g in norm if g > 0.0])
    return -peak if peak > 0.0 else 0.0


def build_lavfi_graph(enabled, gains):
    """Build an FFmpeg lavfi graph matching Liner's Web Audio biquad chain.

    Uses shelf slope S=1 (t=s:w=1) on 32 Hz/16 kHz like Web Audio BiquadFilterNode,
    and Liner's preamp: when boosting, the whole chain is first pulled down by the loudest
    boost (linear, no limiter), so a mastered track never clips or gets compressed.
    """
    if not enabled:
        return ""
    norm = normalize_gains(gains)
    if is_flat(norm):
        return ""
    parts = []
    preamp = eq_preamp_db(norm)
    if preamp < 0.0:
        parts.append(f"volume=volume={preamp:g}dB")
    last_idx = len(EQ_BANDS) - 1
    for idx, (hz, gain) in enumerate(zip(EQ_BANDS, norm)):
        if abs(gain) < 0.01:
            continue
        if idx == 0:
            parts.append(f"lowshelf=f={hz}:t=s:w=1:g={gain:g}")
        elif idx == last_idx:
            parts.append(f"highshelf=f={hz}:t=s:w=1:g={gain:g}")
        else:
            parts.append(f"equalizer=f={hz}:t=q:w={EQ_BAND_Q:g}:g={gain:g}")
    return ",".join(parts)


def build_mpv_af_entry(enabled, gains):
    """Return a labeled mpv --af / af-add entry, or empty string when bypassed."""
    graph = build_lavfi_graph(enabled, gains)
    if not graph:
        return ""
    return f"@{EQ_FILTER_LABEL}:lavfi=[{graph}]"


def combine_af(*entries):
    """Combine multiple non-empty mpv af entries without clobbering existing filters."""
    return ",".join(e for e in entries if e)
