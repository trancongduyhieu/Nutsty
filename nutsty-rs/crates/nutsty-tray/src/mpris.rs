//! MPRIS server: makes Nutsty a media player the desktop can see, so headset buttons
//! (wired or Bluetooth, through bluez/mpris-proxy or playerctl key binds) reach it.
//!
//! Commands go through the QML IpcHandler (`togglePlay` / `playNext` / `playPrev`) so
//! Listen Along and the host's lock behave exactly like the on-screen buttons.
//! State comes from mpv (pause, duration, idle) and the current-track file that
//! player_daemon.py writes on every song change.

use super::*;
use std::collections::HashMap;
use std::io::{BufRead, BufReader};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};
use zbus::object_server::{InterfaceRef, SignalEmitter};
use zbus::zvariant::{ObjectPath, OwnedObjectPath, OwnedValue, Value};

const OBJ_PATH: &str = "/org/mpris/MediaPlayer2";

#[derive(Default, Clone, PartialEq)]
struct State {
    has_track: bool,
    paused: bool,
    duration_us: i64,
    title: String,
    artist: String,
    art_url: String,
    path: String,
}

type Shared = Arc<Mutex<State>>;

fn profile_suffix() -> String {
    env::var("NUTSTY_PROFILE").unwrap_or_default().trim().to_lowercase()
}

fn current_track_file() -> PathBuf {
    let p = profile_suffix();
    let suffix = if p.is_empty() { String::new() } else { format!("_{p}") };
    env::temp_dir().join(format!("nutsty_current_track{suffix}.json"))
}

fn bus_name() -> String {
    let p = profile_suffix();
    if p.is_empty() {
        return "org.mpris.MediaPlayer2.nutsty".into();
    }
    let clean: String = p.chars().map(|c| if c.is_ascii_alphanumeric() { c } else { '_' }).collect();
    format!("org.mpris.MediaPlayer2.nutsty.profile_{clean}")
}

/// Runs `quickshell ipc call nutsty <method>` and reaps the child off-thread.
fn ipc(app_dir: &Path, method: &'static str) {
    let app_dir = app_dir.to_path_buf();
    std::thread::spawn(move || call_quickshell_ipc_wait(&app_dir, method));
}

struct Root {
    app_dir: PathBuf,
}

#[zbus::interface(name = "org.mpris.MediaPlayer2")]
impl Root {
    fn raise(&self) {
        ipc(&self.app_dir, "openWindow");
    }
    fn quit(&self) {}
    #[zbus(property)]
    fn can_quit(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_raise(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn has_track_list(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn identity(&self) -> String {
        "Nutsty".into()
    }
    #[zbus(property)]
    fn desktop_entry(&self) -> String {
        "nutsty".into()
    }
    #[zbus(property)]
    fn supported_uri_schemes(&self) -> Vec<String> {
        Vec::new()
    }
    #[zbus(property)]
    fn supported_mime_types(&self) -> Vec<String> {
        Vec::new()
    }
}

struct Player {
    app_dir: PathBuf,
    state: Shared,
}

impl Player {
    fn snapshot(&self) -> State {
        self.state.lock().map(|s| s.clone()).unwrap_or_default()
    }
}

#[zbus::interface(name = "org.mpris.MediaPlayer2.Player")]
impl Player {
    fn next(&self) {
        ipc(&self.app_dir, "playNext");
    }
    fn previous(&self) {
        ipc(&self.app_dir, "playPrev");
    }
    fn play_pause(&self) {
        ipc(&self.app_dir, "togglePlay");
    }
    fn pause(&self) {
        let s = self.snapshot();
        if s.has_track && !s.paused {
            ipc(&self.app_dir, "togglePlay");
        }
    }
    fn play(&self) {
        // Stopped (mpv idle after a restart) also resumes the song the app restored.
        let s = self.snapshot();
        if !s.has_track || s.paused {
            ipc(&self.app_dir, "togglePlay");
        }
    }
    fn stop(&self) {
        self.pause();
    }
    // Seeking stays in the app so Listen Along can follow it; CanSeek is false.
    fn seek(&self, _offset: i64) {}
    fn set_position(&self, _track_id: ObjectPath<'_>, _position: i64) {}
    fn open_uri(&self, _uri: String) {}

    #[zbus(property)]
    fn playback_status(&self) -> String {
        let s = self.snapshot();
        if !s.has_track {
            "Stopped".into()
        } else if s.paused {
            "Paused".into()
        } else {
            "Playing".into()
        }
    }
    #[zbus(property)]
    fn rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn minimum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn maximum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn volume(&self) -> f64 {
        1.0
    }
    #[zbus(property(emits_changed_signal = "false"))]
    fn position(&self) -> i64 {
        mpv_get_f64("time-pos").map(|t| (t * 1_000_000.0) as i64).unwrap_or(0)
    }
    #[zbus(property)]
    fn metadata(&self) -> HashMap<String, OwnedValue> {
        metadata_of(&self.snapshot())
    }
    #[zbus(property)]
    fn can_go_next(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn can_go_previous(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn can_play(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn can_pause(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn can_seek(&self) -> bool {
        false
    }
    #[zbus(property(emits_changed_signal = "const"))]
    fn can_control(&self) -> bool {
        true
    }
}

fn track_id_for(path: &str) -> OwnedObjectPath {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    path.hash(&mut h);
    let raw = format!("/org/nutsty/track/t{:x}", h.finish());
    OwnedObjectPath::try_from(raw).unwrap_or_else(|_| {
        OwnedObjectPath::try_from("/org/mpris/MediaPlayer2/TrackList/NoTrack").unwrap()
    })
}

fn metadata_of(s: &State) -> HashMap<String, OwnedValue> {
    let mut m: HashMap<String, OwnedValue> = HashMap::new();
    // The last song stays visible while mpv is idle, like the app's player bar.
    if s.title.is_empty() && s.path.is_empty() {
        if let Ok(v) = OwnedValue::try_from(Value::from(
            ObjectPath::try_from("/org/mpris/MediaPlayer2/TrackList/NoTrack").unwrap(),
        )) {
            m.insert("mpris:trackid".into(), v);
        }
        return m;
    }
    let mut put = |k: &str, v: Value<'_>| {
        if let Ok(ov) = OwnedValue::try_from(v) {
            m.insert(k.into(), ov);
        }
    };
    put("mpris:trackid", Value::from(track_id_for(&s.path).into_inner()));
    if s.duration_us > 0 {
        put("mpris:length", Value::from(s.duration_us));
    }
    if !s.title.is_empty() {
        put("xesam:title", Value::from(s.title.clone()));
    }
    if !s.artist.is_empty() {
        put("xesam:artist", Value::from(vec![s.artist.clone()]));
    }
    if !s.art_url.is_empty() {
        let url = if s.art_url.starts_with('/') {
            format!("file://{}", s.art_url)
        } else {
            s.art_url.clone()
        };
        put("mpris:artUrl", Value::from(url));
    }
    if !s.path.is_empty() {
        let url = if s.path.starts_with('/') {
            format!("file://{}", s.path)
        } else {
            s.path.clone()
        };
        put("xesam:url", Value::from(url));
    }
    m
}

/// One-shot `get_property` on the mpv socket (used for Position, which clients poll).
fn mpv_get_f64(prop: &str) -> Option<f64> {
    let mut stream = std::os::unix::net::UnixStream::connect(get_socket_path()).ok()?;
    stream.set_read_timeout(Some(Duration::from_millis(300))).ok()?;
    stream.set_write_timeout(Some(Duration::from_millis(300))).ok()?;
    let req = serde_json::json!({ "command": ["get_property", prop], "request_id": 7 });
    let mut line = serde_json::to_vec(&req).ok()?;
    line.push(b'\n');
    stream.write_all(&line).ok()?;
    let reader = BufReader::new(stream);
    for l in reader.lines().take(32) {
        let v: serde_json::Value = serde_json::from_str(&l.ok()?).ok()?;
        if v.get("request_id").and_then(|r| r.as_i64()) == Some(7) {
            return v.get("data").and_then(|d| d.as_f64());
        }
    }
    None
}

fn read_track_file(s: &mut State) {
    let Ok(text) = std::fs::read_to_string(current_track_file()) else { return };
    let Ok(v) = serde_json::from_str::<serde_json::Value>(&text) else { return };
    let get = |k: &str| v.get(k).and_then(|x| x.as_str()).unwrap_or("").to_string();
    s.title = get("title");
    s.artist = get("artist");
    s.art_url = {
        let a = get("artUrl");
        if a.is_empty() { get("image") } else { a }
    };
    let p = get("path");
    if !p.is_empty() {
        s.path = p;
    }
}

fn file_mtime(p: &Path) -> Option<SystemTime> {
    std::fs::metadata(p).and_then(|m| m.modified()).ok()
}

/// Publishes a changed state: PlaybackStatus, Metadata and the Can* flags.
fn publish(iface: &InterfaceRef<Player>, old: &State, new: &State) {
    async_io::block_on(async {
        let guard = iface.get().await;
        let em: &SignalEmitter<'_> = iface.signal_emitter();
        if old.has_track != new.has_track || old.paused != new.paused {
            let _ = guard.playback_status_changed(em).await;
        }
        if old.title != new.title
            || old.artist != new.artist
            || old.art_url != new.art_url
            || old.path != new.path
            || old.duration_us != new.duration_us
        {
            let _ = guard.metadata_changed(em).await;
        }
    });
}

fn apply(state: &Shared, iface: &InterfaceRef<Player>, f: impl FnOnce(&mut State)) {
    let (old, new) = {
        let Ok(mut s) = state.lock() else { return };
        let old = s.clone();
        f(&mut s);
        (old, s.clone())
    };
    if old != new {
        publish(iface, &old, &new);
    }
}

/// Follows mpv through `observe_property`; reconnects when mpv restarts.
fn watch_mpv(state: Shared, iface: InterfaceRef<Player>) {
    let track_file = current_track_file();
    let mut seen_mtime: Option<SystemTime> = None;
    loop {
        let Ok(stream) = std::os::unix::net::UnixStream::connect(get_socket_path()) else {
            apply(&state, &iface, |s| s.has_track = false);
            std::thread::sleep(Duration::from_secs(2));
            continue;
        };
        let _ = stream.set_read_timeout(Some(Duration::from_secs(1)));
        let mut writer = match stream.try_clone() {
            Ok(w) => w,
            Err(_) => continue,
        };
        for (id, prop) in [(1, "pause"), (2, "duration"), (3, "idle-active"), (4, "path")] {
            let req = serde_json::json!({ "command": ["observe_property", id, prop] });
            if let Ok(mut line) = serde_json::to_vec(&req) {
                line.push(b'\n');
                let _ = writer.write_all(&line);
            }
        }
        let mut reader = BufReader::new(stream);
        let mut buf = String::new();
        loop {
            buf.clear();
            match reader.read_line(&mut buf) {
                Ok(0) => break, // mpv closed the socket
                Ok(_) => {
                    let Ok(v) = serde_json::from_str::<serde_json::Value>(&buf) else { continue };
                    if v.get("event").and_then(|e| e.as_str()) != Some("property-change") {
                        continue;
                    }
                    let name = v.get("name").and_then(|n| n.as_str()).unwrap_or("");
                    let data = v.get("data").cloned().unwrap_or(serde_json::Value::Null);
                    apply(&state, &iface, |s| match name {
                        "pause" => s.paused = data.as_bool().unwrap_or(false),
                        "duration" => {
                            s.duration_us = data.as_f64().map(|d| (d * 1_000_000.0) as i64).unwrap_or(0)
                        }
                        "idle-active" => s.has_track = !data.as_bool().unwrap_or(true),
                        "path" => {
                            if data.is_string() {
                                read_track_file(s);
                            }
                        }
                        _ => {}
                    });
                }
                Err(e)
                    if e.kind() == std::io::ErrorKind::WouldBlock
                        || e.kind() == std::io::ErrorKind::TimedOut => {}
                Err(_) => break,
            }
            // The track file can land after mpv's path change; pick it up when it moves.
            let m = file_mtime(&track_file);
            if m.is_some() && m != seen_mtime {
                seen_mtime = m;
                apply(&state, &iface, read_track_file);
            }
        }
        apply(&state, &iface, |s| s.has_track = false);
        std::thread::sleep(Duration::from_millis(500));
    }
}

/// Starts the MPRIS server on its own thread. Failure is logged, never fatal.
pub fn spawn(app_dir: PathBuf) {
    std::thread::spawn(move || {
        let state: Shared = Arc::new(Mutex::new(State::default()));
        let built = async_io::block_on(async {
            zbus::connection::Builder::session()?
                .name(bus_name())?
                .serve_at(OBJ_PATH, Root { app_dir: app_dir.clone() })?
                .serve_at(OBJ_PATH, Player { app_dir: app_dir.clone(), state: state.clone() })?
                .build()
                .await
        });
        let conn = match built {
            Ok(c) => c,
            Err(e) => {
                eprintln!("MPRIS unavailable: {e}");
                return;
            }
        };
        let iface = match async_io::block_on(conn.object_server().interface::<_, Player>(OBJ_PATH)) {
            Ok(i) => i,
            Err(e) => {
                eprintln!("MPRIS interface missing: {e}");
                return;
            }
        };
        watch_mpv(state, iface);
        drop(conn);
    });
}
