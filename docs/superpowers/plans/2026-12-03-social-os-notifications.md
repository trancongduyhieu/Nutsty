# Social OS Notifications Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Đẩy 4 sự kiện bạn bè ra thông báo hệ thống khi Nutsty không được focus; bấm vào mở Nutsty.

**Architecture:** Logic thuần trong `components/os_notify.js` (test bằng node). `components/OsNotifier.qml` lo phần nền tảng: Linux chạy `notify-send --wait --action` mỗi thông báo một `Process`, đọc action rồi phát `openRequested`; Windows gọi `__NutstyBridge.showTrayNotification`. `shell.qml` có `win.osNotify(kind, title, body)` + `win.openFromNotification()`; `social_engine.js` gọi ở 4 nhánh event.

**Tech Stack:** QML/Quickshell (`Quickshell.Io.Process`, `SplitParser`), libnotify `notify-send` 0.8.9, `niri msg`, PySide6 `QSystemTrayIcon`.

**Spec:** `docs/superpowers/specs/2026-12-03-social-os-notifications-design.md`

## Global Constraints
- Không emoji; mọi chuỗi hiển thị qua `I18n.tr(vi, en)`.
- Không hardcode đường dẫn người dùng; icon theo `win.appDir`.
- Parity Linux (Niri) + Windows (`launcher_win.py`, `compat/Quickshell`) — `OsNotifier.qml` phải nạp được qua compat.
- Chỉ thông báo khi `!win.isWindowEffectivelyActive`.

## Review Focus
- Tin nhắn chứa ký tự đặc biệt / bắt đầu bằng `-` → không bị `notify-send` hiểu nhầm là cờ (`--` trước title/body).
- Tin rất dài → cắt ≤ 200 ký tự.
- Nhiều tin dồn dập → tối đa 4 `Process` chờ; quá thì gửi không `--wait` (vẫn hiện, không bấm-mở).
- `notify-send` không có / Niri không chạy → không crash, không lỗi đỏ; `niri msg` chỉ gọi khi có `NIRI_SOCKET`.
- Cửa sổ đang focus → không thông báo (UI trong app đã lo).

---

### Task 1: Logic thuần `os_notify.js`
**Files:** Create `components/os_notify.js`, `scripts/test_os_notify.cjs`
**Produces:**
- `shouldPost(windowActive: bool) -> bool`
- `clip(text: string, max: int) -> string` (thêm "…" khi cắt)
- `notifySendArgs(o: {title, body, icon, actionLabel, wait: bool}) -> string[]` — `["notify-send","-a","Nutsty","-i",icon, ...(wait ? ["--wait","--action=default="+actionLabel] : []), "--", title, body]`
- `isOpenAction(line: string) -> bool` — true cho `default` (trim)
- `niriWindowIdFor(windowsJson: string, title: string) -> int` (-1 nếu không thấy/JSON hỏng)

- [ ] Viết test: `shouldPost(true)===false`; args có `--` ngay trước title; title `-x` nằm sau `--`; không wait thì không có `--wait`; `clip("a".repeat(250),200).length===200`; `isOpenAction("default\n")`; `niriWindowIdFor('[{"id":17,"title":"Nutsty"}]',"Nutsty")===17`, JSON hỏng → -1.
- [ ] `node scripts/test_os_notify.cjs` → FAIL; cài đặt; chạy lại → in `ok`.

### Task 2: `OsNotifier.qml` + nối `shell.qml`
**Files:** Create `components/OsNotifier.qml`; Modify `shell.qml` (instance, `osNotify`, `openFromNotification`); Modify `launcher_win.py` (`messageClicked` → `_open_full_window`).
**Interfaces:** `OsNotifier { appDir; isWindows; signal openRequested(); function post(kind, title, body) }`; `win.osNotify(kind, title, body)`; `win.openFromNotification()` = logic `frostifyIpc.openWindow()` + raise/requestActivate + (Linux, có `NIRI_SOCKET`) `niri msg -j windows` → `niri msg action focus-window --id N` theo `win.title`.
- [ ] Cài đặt; icon lấy từ `notification_kinds.js` (`chat`, `friend`, `listen`) chuyển thành đường dẫn tuyệt đối `appDir + "/assets/..."`.
- [ ] `python scripts/verify_codebase.py && python scripts/verify_qml_compat.py` → pass.

### Task 3: Gọi ở 4 nhánh event
**Files:** Modify `components/social_engine.js` (`chat_message`, `friend_request`, `track_suggest`, `handleListenInvite`).
- [ ] Gọi `win.osNotify(kind, tiêu đề = tên bạn, body)` sau khi qua chống trùng; chuỗi qua `I18n.tr`.
- [ ] Kiểm thực tế: cho cửa sổ mất focus, `quickshell ipc -p shell.qml call frostify testChatMessage An "hi"` → thông báo hiện; bấm → Nutsty focus. Đang focus → không hiện.
- [ ] Verify scripts + commit `feat(social): system notifications for friend events when Nutsty is unfocused`.
