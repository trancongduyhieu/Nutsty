//! Speed, pitch and reverb for mpv (matches `backend/audio_fx.py`, modeled on Liner's
//! SpeedPitchPicker). Filter order follows Liner: pitch -> reverb -> EQ.

use serde_json::{Value, json};
use std::path::{Path, PathBuf};

pub const SPEED_MIN: f64 = 0.5;
pub const SPEED_MAX: f64 = 2.0;
pub const PITCH_MIN: f64 = -12.0;
pub const PITCH_MAX: f64 = 12.0;
pub const REVERB_MAX: f64 = 1.0;
pub const REVERB_WET_MAX: f64 = 1.2;
pub const REVERB_DEFAULT: f64 = 0.35;
pub const PITCH_LABEL: &str = "nutsty_pitch";
pub const REVERB_LABEL: &str = "nutsty_reverb";

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Fx {
    pub rate: f64,
    pub semitones: f64,
    pub linked: bool,
    pub reverb_on: bool,
    pub reverb_level: f64,
}

impl Default for Fx {
    fn default() -> Self {
        Self { rate: 1.0, semitones: 0.0, linked: true, reverb_on: false, reverb_level: REVERB_DEFAULT }
    }
}

fn round_to(v: f64, places: i32) -> f64 {
    let m = 10f64.powi(places);
    (v * m).round() / m
}

fn finite_or(v: Option<f64>, fallback: f64) -> f64 {
    match v {
        Some(x) if x.is_finite() => x,
        _ => fallback,
    }
}

/// Parse the Liner keys from a JSON object, falling back to Liner's defaults.
pub fn normalize_from_json(raw: &str) -> Fx {
    let Ok(Value::Object(map)) = serde_json::from_str::<Value>(raw) else {
        return Fx::default();
    };
    let num = |k: &str| map.get(k).and_then(Value::as_f64);
    Fx {
        rate: round_to(finite_or(num("playbackRate"), 1.0), 2).clamp(SPEED_MIN, SPEED_MAX),
        semitones: round_to(finite_or(num("pitchSemitones"), 0.0), 1).clamp(PITCH_MIN, PITCH_MAX),
        linked: map.get("isPitchLinked").and_then(Value::as_bool).unwrap_or(true),
        reverb_on: map.get("isReverbEnabled").and_then(Value::as_bool).unwrap_or(false),
        reverb_level: finite_or(num("reverbLevel"), REVERB_DEFAULT).clamp(0.0, REVERB_MAX),
    }
}

/// Rubberband pitch factor, or 0.0 when no separate pitch stage is needed.
pub fn pitch_scale(fx: &Fx) -> f64 {
    if fx.linked || fx.semitones.abs() < 0.05 {
        return 0.0;
    }
    2f64.powf(fx.semitones / 12.0)
}

/// Wet gain like Liner's setReverbStage.
pub fn reverb_wet(fx: &Fx) -> f64 {
    if !fx.reverb_on || fx.reverb_level <= 0.01 {
        return 0.0;
    }
    fx.reverb_level.clamp(0.0, REVERB_WET_MAX)
}

/// `<app>/assets/audio/reverb_ir.wav`, with the bridge living in `<app>/bin/`.
pub fn default_ir_path() -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?;
    Some(exe.parent()?.parent()?.join("assets").join("audio").join("reverb_ir.wav"))
}

fn escape_filter_path(path: &Path) -> String {
    let mut p = path.to_string_lossy().replace('\\', "/");
    for ch in ['\\', '\'', ':'] {
        p = p.replace(ch, &format!("\\{ch}"));
    }
    for ch in ['\\', '\'', '[', ']', ',', ';'] {
        p = p.replace(ch, &format!("\\{ch}"));
    }
    p
}

pub fn reverb_weights(wet: f64) -> String {
    format!("1 {wet:.4}")
}

pub fn build_pitch_af(fx: &Fx) -> String {
    let scale = pitch_scale(fx);
    if scale <= 0.0 {
        return String::new();
    }
    format!("@{PITCH_LABEL}:rubberband=pitch-scale={scale:.6}")
}

pub fn build_reverb_af(fx: &Fx, ir_path: &Path) -> String {
    let wet = reverb_wet(fx);
    if wet <= 0.0 || !ir_path.is_file() {
        return String::new();
    }
    let graph = format!(
        "aformat=channel_layouts=stereo,asplit=2[nfx_dry][nfx_send];\
         amovie=filename={}[nfx_ir];\
         [nfx_send][nfx_ir]afir=irnorm=-1:irgain=1:minp=512:maxp=8192,\
         highpass=f=120:t=q:w=0.7[nfx_wet];\
         [nfx_dry][nfx_wet]amix=inputs=2:normalize=0:weights='{}'",
        escape_filter_path(ir_path),
        reverb_weights(wet)
    );
    format!("@{REVERB_LABEL}:lavfi=graph=%{}%{}", graph.len(), graph)
}

/// IPC commands that bring a running mpv to `fx`. `present` is the set of labels the
/// current `af` chain carries (None when unknown, which forces a rebuild of both stages).
pub fn live_commands(fx: &Fx, ir_path: &Path, present: Option<(bool, bool)>) -> Vec<Value> {
    let mut cmds = vec![
        json!(["set_property", "speed", fx.rate]),
        json!(["set_property", "audio-pitch-correction", !fx.linked]),
    ];
    let pitch = build_pitch_af(fx);
    let reverb = build_reverb_af(fx, ir_path);
    if let Some((has_pitch, has_reverb)) = present {
        let pitch_same = pitch.is_empty() != has_pitch;
        let reverb_same = reverb.is_empty() != has_reverb;
        if pitch_same && reverb_same {
            // Stages already in place: retune them without rebuilding the chain (no dropout).
            if has_pitch {
                cmds.push(json!(["af-command", PITCH_LABEL, "set-pitch", format!("{:.6}", pitch_scale(fx))]));
            }
            if has_reverb {
                cmds.push(json!(["af-command", REVERB_LABEL, "weights", reverb_weights(reverb_wet(fx))]));
            }
            return cmds;
        }
    }
    cmds.push(json!(["af", "remove", format!("@{PITCH_LABEL}")]));
    cmds.push(json!(["af", "remove", format!("@{REVERB_LABEL}")]));
    // `pre` prepends, so add reverb first to end up with pitch -> reverb -> (EQ ...)
    if !reverb.is_empty() {
        cmds.push(json!(["af", "pre", reverb]));
    }
    if !pitch.is_empty() {
        cmds.push(json!(["af", "pre", pitch]));
    }
    cmds
}

/// Which of our labels an mpv `af` property reply carries.
pub fn labels_in_af_reply(reply: &Value) -> Option<(bool, bool)> {
    let list = reply.get("data")?.as_array()?;
    let has = |label: &str| list.iter().any(|f| f.get("label").and_then(Value::as_str) == Some(label));
    Some((has(PITCH_LABEL), has(REVERB_LABEL)))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ir() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../assets/audio/reverb_ir.wav")
    }

    #[test]
    fn normalizes_and_clamps() {
        let fx = normalize_from_json(r#"{"playbackRate":3,"pitchSemitones":-20,"isPitchLinked":false,"isReverbEnabled":true,"reverbLevel":2}"#);
        assert_eq!(fx, Fx { rate: 2.0, semitones: -12.0, linked: false, reverb_on: true, reverb_level: 1.0 });
        assert_eq!(normalize_from_json("bad"), Fx::default());
    }

    #[test]
    fn pitch_stage_only_when_unlinked_and_moved() {
        let mut fx = Fx { semitones: 3.0, ..Fx::default() };
        assert_eq!(build_pitch_af(&fx), "");
        fx.linked = false;
        assert_eq!(build_pitch_af(&fx), "@nutsty_pitch:rubberband=pitch-scale=1.189207");
        fx.semitones = 0.0;
        assert_eq!(build_pitch_af(&fx), "");
    }

    #[test]
    fn reverb_graph_matches_python() {
        let fx = Fx { reverb_on: true, reverb_level: 0.4, ..Fx::default() };
        let entry = build_reverb_af(&fx, Path::new("/x/ir.wav"));
        assert_eq!(entry, "");
        let entry = build_reverb_af(&fx, &ir());
        assert!(entry.starts_with("@nutsty_reverb:lavfi=graph=%"));
        assert!(entry.ends_with("amix=inputs=2:normalize=0:weights='1 0.4000'"));
    }

    #[test]
    fn escapes_windows_paths() {
        assert_eq!(escape_filter_path(Path::new("C:\\Users\\A B\\ir.wav")), "C\\\\:/Users/A B/ir.wav");
    }

    #[test]
    fn live_commands_retune_in_place() {
        let fx = Fx { linked: false, semitones: 2.0, reverb_on: true, reverb_level: 0.5, ..Fx::default() };
        let cmds = live_commands(&fx, &ir(), Some((true, true)));
        assert_eq!(cmds.len(), 4);
        assert_eq!(cmds[3], json!(["af-command", "nutsty_reverb", "weights", "1 0.5000"]));
        let rebuilt = live_commands(&fx, &ir(), Some((false, true)));
        assert_eq!(rebuilt[2], json!(["af", "remove", "@nutsty_pitch"]));
        assert!(rebuilt[4][2].as_str().unwrap().starts_with("@nutsty_reverb"));
        assert!(rebuilt[5][2].as_str().unwrap().starts_with("@nutsty_pitch"));
    }
}
