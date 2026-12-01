//! 10-band graphic equalizer graph builder for mpv (matches `backend/equalizer.py`).

use serde_json::Value;

pub const EQ_BANDS: [u32; 10] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
pub const EQ_MIN_DB: f64 = -12.0;
pub const EQ_MAX_DB: f64 = 12.0;
pub const EQ_BAND_Q: f64 = 1.4;
pub const EQ_FILTER_LABEL: &str = "nutsty_eq";
pub const FLAT_EQ: [f64; 10] = [0.0; 10];

/// Parse boolean-like CLI flag (`1`, `true`, `on`, `yes`).
pub fn parse_enabled_flag(raw: &str) -> bool {
    matches!(
        raw.trim().to_ascii_lowercase().as_str(),
        "1" | "true" | "on" | "yes"
    )
}

/// Clamp gain to `[-12, +12]` dB and snap to `0.5` dB steps.
pub fn clamp_gain(db: f64) -> f64 {
    if !db.is_finite() {
        return 0.0;
    }
    let snapped = (db * 2.0).round() / 2.0;
    let clamped = snapped.clamp(EQ_MIN_DB, EQ_MAX_DB);
    if clamped.abs() < 0.01 { 0.0 } else { clamped }
}

/// Normalize a 10-band gain slice, falling back to flat on invalid length.
pub fn normalize_gains(gains: &[f64]) -> [f64; 10] {
    if gains.len() != EQ_BANDS.len() {
        return FLAT_EQ;
    }
    let mut out = FLAT_EQ;
    for (slot, &val) in out.iter_mut().zip(gains.iter()) {
        *slot = clamp_gain(val);
    }
    out
}

/// Parse a JSON array of 10 band gains, falling back to flat on malformed input.
pub fn normalize_gains_from_json(raw: &str) -> [f64; 10] {
    let Ok(Value::Array(arr)) = serde_json::from_str::<Value>(raw) else {
        return FLAT_EQ;
    };
    if arr.len() != EQ_BANDS.len() {
        return FLAT_EQ;
    }
    let mut out = FLAT_EQ;
    for (slot, item) in out.iter_mut().zip(arr.iter()) {
        *slot = item.as_f64().map(clamp_gain).unwrap_or(0.0);
    }
    out
}

/// Return true when every band is effectively `0 dB`.
pub fn is_flat(gains: &[f64; 10]) -> bool {
    gains.iter().all(|g| g.abs() < 0.01)
}

/// Pull the whole chain down by the loudest boost so boosted tracks never clip.
pub fn eq_preamp_db(gains: &[f64; 10]) -> f64 {
    let peak = gains.iter().copied().fold(0.0_f64, f64::max);
    if peak > 0.0 { -peak } else { 0.0 }
}

fn format_gain_compact(gain: f64) -> String {
    let g = clamp_gain(gain);
    if (g - g.round()).abs() < 0.01 {
        format!("{}", g.round() as i64)
    } else {
        format!("{:.1}", g)
    }
}

/// Build an FFmpeg `lavfi` graph matching Liner's Web Audio biquad chain: S=1 shelf slopes
/// and Liner's preamp (the chain is pulled down by the loudest boost, no limiter) so boosts
/// never clip or compress a mastered track.
pub fn build_lavfi_graph(enabled: bool, gains: &[f64; 10]) -> String {
    if !enabled {
        return String::new();
    }
    let norm = normalize_gains(gains);
    if is_flat(&norm) {
        return String::new();
    }

    let mut parts: Vec<String> = Vec::with_capacity(EQ_BANDS.len() + 1);
    let preamp = eq_preamp_db(&norm);
    if preamp < 0.0 {
        parts.push(format!("volume=volume={}dB", format_gain_compact(preamp)));
    }
    let last_idx = EQ_BANDS.len() - 1;
    for (idx, (&hz, &gain)) in EQ_BANDS.iter().zip(norm.iter()).enumerate() {
        if gain.abs() < 0.01 {
            continue;
        }
        if idx == 0 {
            parts.push(format!("lowshelf=f={hz}:t=s:w=1:g={}", format_gain_compact(gain)));
        } else if idx == last_idx {
            parts.push(format!("highshelf=f={hz}:t=s:w=1:g={}", format_gain_compact(gain)));
        } else {
            parts.push(format!(
                "equalizer=f={hz}:t=q:w={EQ_BAND_Q}:g={}",
                format_gain_compact(gain)
            ));
        }
    }
    parts.join(",")
}

/// Return a labeled mpv `--af` / `af add` entry, or empty string when bypassed.
pub fn build_mpv_af_entry(enabled: bool, gains: &[f64; 10]) -> String {
    let graph = build_lavfi_graph(enabled, gains);
    if graph.is_empty() {
        String::new()
    } else {
        format!("@{EQ_FILTER_LABEL}:lavfi=[{graph}]")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clamp_and_snap_half_db() {
        assert_eq!(clamp_gain(20.0), 12.0);
        assert_eq!(clamp_gain(-20.0), -12.0);
        assert_eq!(clamp_gain(3.3), 3.5);
        assert_eq!(clamp_gain(-0.0), 0.0);
        assert_eq!(clamp_gain(f64::NAN), 0.0);
        assert_eq!(clamp_gain(f64::INFINITY), 0.0);
    }

    #[test]
    fn json_normalization_falls_back_to_flat() {
        assert_eq!(normalize_gains_from_json("bad"), FLAT_EQ);
        assert_eq!(normalize_gains_from_json("[1, 2]"), FLAT_EQ);
        assert_eq!(
            normalize_gains_from_json("[6, 5, 4, 2, 0, 0, 0, 0, 0, 0]"),
            [6.0, 5.0, 4.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        );
        assert_eq!(
            normalize_gains_from_json("[20, -20, 3.3, \"x\", 0, 0, 0, 0, 0, 0]"),
            [12.0, -12.0, 3.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        );
    }

    #[test]
    fn preamp_pulls_down_by_loudest_boost() {
        assert_eq!(eq_preamp_db(&[6.0, 5.0, 4.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]), -6.0);
        assert_eq!(eq_preamp_db(&[-6.0, -5.0, -3.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]), 0.0);
        assert_eq!(eq_preamp_db(&FLAT_EQ), 0.0);
    }

    #[test]
    fn lavfi_graph_empty_when_disabled_or_flat() {
        assert_eq!(build_lavfi_graph(false, &[6.0, 5.0, 4.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]), "");
        assert_eq!(build_lavfi_graph(true, &FLAT_EQ), "");
        assert_eq!(build_mpv_af_entry(true, &FLAT_EQ), "");
    }

    #[test]
    fn lavfi_graph_matches_python_exactly() {
        let entry = build_mpv_af_entry(true, &[6.0, 0.0, 0.0, 0.0, 0.0, 2.5, 0.0, 0.0, 0.0, 4.0]);
        assert_eq!(
            entry,
            "@nutsty_eq:lavfi=[volume=volume=-6dB,lowshelf=f=32:t=s:w=1:g=6,equalizer=f=1000:t=q:w=1.4:g=2.5,highshelf=f=16000:t=s:w=1:g=4]"
        );
        let cut_only = build_mpv_af_entry(true, &[-6.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
        assert_eq!(cut_only, "@nutsty_eq:lavfi=[lowshelf=f=32:t=s:w=1:g=-6]");
        let half = build_mpv_af_entry(true, &[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.5]);
        assert_eq!(half, "@nutsty_eq:lavfi=[volume=volume=-2.5dB,highshelf=f=16000:t=s:w=1:g=2.5]");
    }

    #[test]
    fn enabled_flag_parses_expected_values() {
        assert!(parse_enabled_flag("1"));
        assert!(parse_enabled_flag("true"));
        assert!(parse_enabled_flag("ON"));
        assert!(parse_enabled_flag("yes"));
        assert!(!parse_enabled_flag("0"));
        assert!(!parse_enabled_flag("false"));
        assert!(!parse_enabled_flag(""));
    }
}
