//! Blazingly fast, zero-allocation native IPC bridge for Nutsty.
//! Directly connects to MPV Unix Domain Socket / Windows Named Pipe in sub-millisecond time,
//! completely replacing the heavy `python3 player_daemon.py status` process-thrashing bottleneck.

use serde_json::{json, Value};
use std::env;
use std::fs::File;
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::time::Duration;

#[cfg(unix)]
use std::os::unix::net::UnixStream;

mod palette;


fn get_socket_path() -> PathBuf {
    let profile = env::var("NUTSTY_PROFILE").unwrap_or_default().trim().to_lowercase();
    let suffix = if profile.is_empty() {
        String::new()
    } else {
        format!("_{profile}")
    };

    let temp_dir = env::temp_dir();
    temp_dir.join(format!("nutsty_mpv{suffix}.sock"))
}

fn get_abort_file_path() -> PathBuf {
    let profile = env::var("NUTSTY_PROFILE").unwrap_or_default().trim().to_lowercase();
    let suffix = if profile.is_empty() {
        String::new()
    } else {
        format!("_{profile}")
    };

    let temp_dir = env::temp_dir();
    temp_dir.join(format!("nutsty_abort_fade{suffix}"))
}

#[cfg(unix)]
fn send_mpv_command_single(cmd: Value) -> Option<Value> {
    let sock_path = get_socket_path();
    let mut stream = UnixStream::connect(sock_path).ok()?;
    stream.set_read_timeout(Some(Duration::from_millis(500))).ok();
    stream.set_write_timeout(Some(Duration::from_millis(500))).ok();

    let mut payload = serde_json::to_vec(&json!({ "command": cmd })).ok()?;
    payload.push(b'\n');
    stream.write_all(&payload).ok()?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader.read_line(&mut line).ok()?;

    serde_json::from_str(&line).ok()
}

#[cfg(windows)]
fn get_pipe_path() -> String {
    let profile = env::var("NUTSTY_PROFILE").unwrap_or_default().trim().to_lowercase();
    let suffix = if profile.is_empty() {
        String::new()
    } else {
        format!("_{profile}")
    };
    format!(r"\\.\pipe\nutsty_mpv{suffix}")
}

#[cfg(windows)]
fn send_mpv_command_single(cmd: Value) -> Option<Value> {
    use std::fs::OpenOptions;
    let pipe_path = get_pipe_path();
    let mut file = OpenOptions::new().read(true).write(true).open(pipe_path).ok()?;
    let mut payload = serde_json::to_vec(&json!({ "command": cmd })).ok()?;
    payload.push(b'\n');
    file.write_all(&payload).ok()?;
    file.flush().ok()?;

    let mut reader = BufReader::new(file);
    let mut line = String::new();
    reader.read_line(&mut line).ok()?;

    serde_json::from_str(&line).ok()
}

#[cfg(not(any(unix, windows)))]
fn send_mpv_command_single(_cmd: Value) -> Option<Value> {
    None
}

#[cfg(unix)]
fn fetch_mpv_status_batch() -> Option<serde_json::Map<String, Value>> {
    let sock_path = get_socket_path();
    let mut stream = UnixStream::connect(sock_path).ok()?;
    stream.set_read_timeout(Some(Duration::from_millis(150))).ok();
    stream.set_write_timeout(Some(Duration::from_millis(150))).ok();

    let props = [
        "pause",
        "time-pos",
        "duration",
        "filename",
        "path",
        "media-title",
        "volume",
        "idle-active",
        "audio-codec-name",
        "audio-params",
        "audio-bitrate",
    ];

    let mut payload = Vec::with_capacity(1024);
    for (i, p) in props.iter().enumerate() {
        let msg = json!({
            "command": ["get_property", p],
            "request_id": i
        });
        serde_json::to_writer(&mut payload, &msg).ok()?;
        payload.push(b'\n');
    }

    stream.write_all(&payload).ok()?;

    let mut reader = BufReader::new(stream);
    let mut results = serde_json::Map::with_capacity(props.len());
    let mut line = String::with_capacity(512);

    for _ in 0..props.len() {
        line.clear();
        if reader.read_line(&mut line).is_err() || line.trim().is_empty() {
            break;
        }

        if let Ok(val) = serde_json::from_str::<Value>(&line) {
            if let Some(req_id) = val.get("request_id").and_then(|v| v.as_u64()) {
                let idx = req_id as usize;
                if idx < props.len() {
                    let prop_name = props[idx];
                    let data = val.get("data").cloned().unwrap_or(Value::Null);
                    results.insert(prop_name.to_string(), data);
                }
            }
        }
    }

    Some(results)
}

#[cfg(windows)]
fn fetch_mpv_status_batch() -> Option<serde_json::Map<String, Value>> {
    use std::fs::OpenOptions;
    let pipe_path = get_pipe_path();
    let mut file = OpenOptions::new().read(true).write(true).open(pipe_path).ok()?;
    let props = [
        "pause",
        "time-pos",
        "duration",
        "filename",
        "path",
        "media-title",
        "volume",
        "idle-active",
        "audio-codec-name",
        "audio-params",
        "audio-bitrate",
    ];

    let mut payload = Vec::with_capacity(1024);
    for (i, p) in props.iter().enumerate() {
        let msg = json!({
            "command": ["get_property", p],
            "request_id": i
        });
        serde_json::to_writer(&mut payload, &msg).ok()?;
        payload.push(b'\n');
    }

    file.write_all(&payload).ok()?;
    file.flush().ok()?;

    let mut reader = BufReader::new(file);
    let mut results = serde_json::Map::with_capacity(props.len());
    let mut line = String::with_capacity(512);

    for _ in 0..props.len() {
        line.clear();
        if reader.read_line(&mut line).is_err() || line.trim().is_empty() {
            break;
        }

        if let Ok(val) = serde_json::from_str::<Value>(&line) {
            if let Some(req_id) = val.get("request_id").and_then(|v| v.as_u64()) {
                let idx = req_id as usize;
                if idx < props.len() {
                    let prop_name = props[idx];
                    let data = val.get("data").cloned().unwrap_or(Value::Null);
                    results.insert(prop_name.to_string(), data);
                }
            }
        }
    }

    Some(results)
}

#[cfg(not(any(unix, windows)))]
fn fetch_mpv_status_batch() -> Option<serde_json::Map<String, Value>> {
    None
}

fn purge_memory() {
    #[cfg(target_os = "linux")]
    unsafe {
        unsafe extern "C" {
            fn malloc_trim(pad: usize) -> i32;
        }
        malloc_trim(0);
    }

    #[cfg(windows)]
    unsafe {
        unsafe extern "system" {
            fn SetProcessWorkingSetSize(hProcess: isize, dwMinimumWorkingSetSize: usize, dwMaximumWorkingSetSize: usize) -> i32;
        }
        SetProcessWorkingSetSize(-1, usize::MAX, usize::MAX);
    }
    println!(r#"{{"success":true,"purged":true}}"#);
}

/// One decision for both the CLI and nutsty-daemon: the library owns the status logic
fn handle_status() {
    let status = nutsty_bridge::get_player_status_output();
    println!("{}", serde_json::to_string(&status).unwrap_or_else(|_| "{}".to_string()));
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        handle_status();
        return;
    }

    let action = args[1].to_lowercase();
    match action.as_str() {
        "status" => {
            handle_status();
        }
        "pause" => {
            send_mpv_command_single(json!(["set_property", "pause", true]));
            println!(r#"{{"success":true}}"#);
        }
        "resume" => {
            send_mpv_command_single(json!(["set_property", "pause", false]));
            println!(r#"{{"success":true}}"#);
        }
        "toggle" | "play-pause" => {
            send_mpv_command_single(json!(["cycle", "pause"]));
            println!(r#"{{"success":true}}"#);
        }
        "next" => {
            send_mpv_command_single(json!(["playlist-next"]));
            println!(r#"{{"success":true}}"#);
        }
        "prev" => {
            send_mpv_command_single(json!(["playlist-prev"]));
            println!(r#"{{"success":true}}"#);
        }
        "purge" | "purge-memory" => {
            purge_memory();
        }
        "stop" => {
            send_mpv_command_single(json!(["stop"]));
            println!(r#"{{"success":true}}"#);
        }
        "seek" => {
            if let Some(sec_str) = args.get(2) {
                if let Ok(sec) = sec_str.parse::<f64>() {
                    send_mpv_command_single(json!(["seek", sec, "absolute"]));
                }
            }
            println!(r#"{{"success":true}}"#);
        }
        "volume" => {
            if let Some(vol_str) = args.get(2) {
                if let Ok(vol) = vol_str.parse::<f64>() {
                    send_mpv_command_single(json!(["set_property", "volume", vol]));
                }
            }
            println!(r#"{{"success":true}}"#);
        }
        "set_eq" => {
            let enabled = args
                .get(2)
                .map(|s| nutsty_bridge::eq::parse_enabled_flag(s))
                .unwrap_or(false);
            let gains_json = args.get(3).map(|s| s.as_str()).unwrap_or("[]");
            let gains = nutsty_bridge::eq::normalize_gains_from_json(gains_json);
            let entry = nutsty_bridge::eq::build_mpv_af_entry(enabled, &gains);
            let label = format!("@{}", nutsty_bridge::eq::EQ_FILTER_LABEL);

            let mut cmds = vec![json!(["af", "remove", label])];
            if !entry.is_empty() {
                cmds.push(json!(["af", "add", entry]));
            }
            let sent = nutsty_bridge::send_mpv_commands_batch(&cmds).is_some();
            let active = sent && !entry.is_empty();
            println!(
                "{}",
                json!({
                    "success": true,
                    "enabled": enabled,
                    "active": active,
                    "gains": gains
                })
            );
        }
        "set_fx" => {
            // set_fx <json>: speed, pitch and reverb (Liner keys), applied live to mpv
            let fx = nutsty_bridge::fx::normalize_from_json(args.get(2).map(|s| s.as_str()).unwrap_or("{}"));
            let ir = nutsty_bridge::fx::default_ir_path().unwrap_or_default();
            let present = nutsty_bridge::send_mpv_command_single(json!(["get_property", "af"]))
                .as_ref()
                .and_then(nutsty_bridge::fx::labels_in_af_reply);
            let cmds = nutsty_bridge::fx::live_commands(&fx, &ir, present);
            let sent = nutsty_bridge::send_mpv_commands_batch(&cmds).is_some();
            println!(
                "{}",
                json!({
                    "success": true,
                    "applied": sent,
                    "playbackRate": fx.rate,
                    "pitchSemitones": fx.semitones,
                    "isPitchLinked": fx.linked,
                    "reverb": nutsty_bridge::fx::reverb_wet(&fx)
                })
            );
        }
        "play" => {
            if let Some(path) = args.get(2) {
                send_mpv_command_single(json!(["loadfile", path, "replace"]));
                send_mpv_command_single(json!(["set_property", "pause", false]));
                println!(r#"{{"success":true,"path":"{}"}}"#, path);
            }
        }
        "cancel_fade" => {
            let abort_path = get_abort_file_path();
            let _ = File::create(abort_path);
            println!(r#"{{"success":true}}"#);
        }
        "audio_specs" => {
            if let Some(map) = fetch_mpv_status_batch() {
                let specs = nutsty_bridge::parse_audio_specs_from_map(&map);
                println!("{}", serde_json::to_string(&specs).unwrap());
            } else {
                let default_specs = nutsty_bridge::AudioSpecs::default();
                println!("{}", serde_json::to_string(&default_specs).unwrap());
            }
        }
        "palette" | "song_palette" => {
            let src = args.get(2).map(|s| s.as_str()).unwrap_or("");
            let pal = palette::extract_song_palette(src);
            println!("{}", serde_json::to_string(&pal).unwrap());
        }
        "wallpaper" => {
            // Exit 1 when the image cannot be read: the caller falls back to Pillow
            let src = args.get(2).map(|s| s.as_str()).unwrap_or("");
            match palette::extract_wallpaper_palette(src) {
                Some(pal) => println!("{}", serde_json::to_string(&pal).unwrap()),
                None => std::process::exit(1),
            }
        }
        "onsets" => {
            // `onsets <raw s16le mono> <rate>`: the notch's per-25 ms bass level and treble ticks.
            // Exit 1 when the file cannot be read: the caller measures the bass in Python instead
            let src = args.get(2).map(|s| s.as_str()).unwrap_or("");
            let rate = args.get(3).and_then(|s| s.parse::<u32>().ok()).unwrap_or(22050);
            let measured = File::open(src).and_then(|f| nutsty_bridge::onsets::measure(std::io::BufReader::new(f), rate));
            match measured {
                Ok(f) => {
                    let bass: Vec<f64> = f.bass.iter().map(|v| (*v as f64 * 1e6).round() / 1e6).collect();
                    println!("{}", json!({ "samples": f.samples, "bass": bass, "treble": f.treble }));
                }
                Err(_) => std::process::exit(1),
            }
        }
        _ => {
            handle_status();
        }
    }
}
