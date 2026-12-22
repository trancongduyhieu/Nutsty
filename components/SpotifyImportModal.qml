import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Dialogs
import QtCore
import Quickshell
import "."

Rectangle {
    id: root
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.65)
    visible: opacity > 0.001
    opacity: 0.0
    z: 10008

    property Item backgroundSourceItem: null
    property color accentColor: Theme.accent

    // State properties
    property string spotifySpdc: (typeof win !== "undefined" && win.spotifySpdc) ? win.spotifySpdc : ""
    property bool isImporting: false
    property string errorMessage: ""

    // Import progress properties
    property string importPlaylistTitle: ""
    property string importPlaylistId: ""
    property string importPlaylistCover: ""
    property int importCurrent: 0
    property int importTotal: 0
    property int importPercent: 0
    property string importCurrentTrack: ""
    property bool importCompleted: false
    property string importedPlaylistId: ""

    // Transfer ticker: every song of the list in order. The song being worked on sits in the
    // second row, songs already done roll up above it, the next ones wait below.
    property var tickerItems: []
    property int tickerIndex: 0
    // filled by shell.qml's test hook (testSpotifyImporting) and by the backend's status
    property var arcQueueTracks: []
    property var allPlaylistTracks: []
    property int nextQueueTrackIndex: 0
    property string lastFiredTrack: ""
    readonly property bool motionLite: typeof win !== "undefined" && !!win.liteMode

    function formatTrackTitle(t) {
        if (!t) return "";
        if (typeof t === "string") return t;
        var name = t.name || t.title || "";
        var artist = t.artist || "";
        return (name && artist) ? (name + " - " + artist) : (name || artist);
    }

    function resetTicker(items) {
        var list = [];
        for (var i = 0; items && i < items.length; i++) {
            var s = root.formatTrackTitle(items[i]);
            if (s) list.push(s);
        }
        root.tickerItems = list;
        root.tickerIndex = 0;
    }

    // songs the backend names that the preview did not include (it sends only the first 50)
    function mergeTicker(names) {
        if (!names || !names.length) return;
        var list = root.tickerItems.slice(0);
        var changed = false;
        for (var i = 0; i < names.length; i++) {
            var s = root.formatTrackTitle(names[i]);
            if (s && list.indexOf(s) === -1) { list.push(s); changed = true; }
        }
        if (changed) root.tickerItems = list;
    }

    function advanceTicker(name) {
        if (!name) return;
        var list = root.tickerItems.slice(0);
        var at = list.indexOf(name, root.tickerIndex);
        if (at === -1) at = list.indexOf(name);
        if (at === -1) {
            at = Math.min(root.tickerIndex + (list.length > 0 ? 1 : 0), list.length);
            list.splice(at, 0, name);
            root.tickerItems = list;
        }
        // several songs are matched at once, so the reported one can be behind: never roll back
        if (at >= root.tickerIndex) root.tickerIndex = at;
    }

    // kept for shell.qml's test hooks
    function triggerCenterSlide() {
        root.resetTicker(root.allPlaylistTracks.length > 0 ? root.allPlaylistTracks : root.arcQueueTracks);
    }
    function testGunshot(track) {
        root.advanceTicker(track || root.tickerItems[root.tickerIndex + 1] || "");
    }

    onImportCurrentTrackChanged: root.advanceTicker(root.importCurrentTrack)

    // the counter rolls to each new number instead of jumping
    property real shownCurrent: importReadingGuest ? importGuestCount : importCurrent
    Behavior on shownCurrent { enabled: !root.motionLite; NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }

    // the done count rolls up from zero to what came across
    readonly property int movedCount: root.importCurrent
    property real doneShown: importCompleted ? movedCount : 0
    Behavior on doneShown { enabled: !root.motionLite && root.importCompleted; NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    // the one authored moment: the transfer view settles in when the transfer starts
    property real enterT: 1.0
    NumberAnimation { id: enterAnim; target: root; property: "enterT"; from: 0.0; to: 1.0; duration: 560; easing.type: Easing.OutExpo }
    onImportCompletedChanged: {
        if (!importCompleted) return;
        if (root.motionLite) { root.enterT = 1.0; return; }
        enterAnim.restart();
    }
    onIsImportingChanged: {
        if (!isImporting) return;
        if (root.motionLite) { root.enterT = 1.0; return; }
        enterAnim.restart();
    }

    // Resolved link preview
    property var resolvedPlaylist: null
    property bool isResolvingLink: false
    property int previewGeneration: 0
    property int transferGeneration: 0
    property string jobId: ""
    property bool cancelPending: false
    property bool cancelInFlight: false
    property int statusFailures: 0
    property int networkMisses: 0
    property bool modalOpen: false
    property bool importReadingGuest: false
    property int importGuestCount: 0
    readonly property bool spotifyIncomplete: root.linkSource === "spotify" && !!root.resolvedPlaylist && root.resolvedPlaylist.incomplete === true
    readonly property string spotifyPartialText: {
        if (!root.spotifyIncomplete) return "";
        var available = Number(root.resolvedPlaylist.availableCount) || 0;
        var total = root.resolvedPlaylist.sourceTotal;
        if (typeof total === "number" && isFinite(total) && total > 0)
            return I18n.tr("Đọc được " + available + "/" + total + " bài", "Read " + available + "/" + total + " tracks");
        return I18n.tr("Chỉ đọc được " + available + " bài", "Only " + available + " tracks could be read");
    }
    property bool pendingResult: false
    property int importSession: 0

    function noteResult() {
        if (!root.modalOpen) root.pendingResult = true;
    }

    function invalidatePreview() {
        ++root.previewGeneration;
        root.isResolvingLink = false;
        root.resolvedPlaylist = null;
        root.errorMessage = "";
    }

    // Which service the link is from: "spotify" keeps its own backend flow (/api/spotify/*),
    // every other source (isHubSource) goes through backend/import_hub.py (/api/import/*)
    property string linkSource: ""
    property int importUnmatched: 0
    property var importUnmatchedTitles: []
    property int importDirect: 0
    readonly property string hubUrl: "http://127.0.0.1:17890/api/import/"
    readonly property string profileName: (Quickshell.env("NUTSTY_PROFILE") || "").toLowerCase()

    function detectSource(text) {
        var t = String(text || "").toLowerCase();
        if (t.indexOf("soundcloud.com") !== -1) return "soundcloud";
        if (t.indexOf("music.apple.com") !== -1 || t.indexOf("itunes.apple.com") !== -1 || t.indexOf("apple.co/") !== -1) return "apple";
        if (t.indexOf("spotify.com") !== -1 || t.indexOf("spotify:") !== -1 || t.indexOf("spoti.fi") !== -1) return "spotify";
        if (t.indexOf("youtube.com/") !== -1 || t.indexOf("youtu.be/") !== -1) return "youtube";
        if (t.indexOf("deezer.com/") !== -1 || t.indexOf("deezer.page.link") !== -1 || t.indexOf("dzr.page.link") !== -1) return "deezer";
        if (t.indexOf("tidal.com/") !== -1 || t.indexOf("tidal.link/") !== -1) return "tidal";
        if (t.indexOf("file:") === 0 || (/\.(csv|tsv|txt)$/.test(t) && t.indexOf("http") !== 0)) return "csv";
        return "";
    }

    function isHubSource(src) {
        return src !== "" && src !== "spotify";
    }

    function sourceLabel(src) {
        switch (src) {
        case "soundcloud": return "SoundCloud";
        case "apple": return "Apple Music";
        case "spotify": return "Spotify";
        case "youtube": return "YouTube Music";
        case "deezer": return "Deezer";
        case "tidal": return "TIDAL";
        case "csv": return I18n.tr("File CSV", "CSV file");
        default: return I18n.tr("Danh sách phát", "Playlist");
        }
    }

    // import_hub answers with codes; every sentence is worded here, in both languages
    function hubErrorText(code) {
        switch (code) {
        case "save_failed": return I18n.tr("Không lưu được danh sách. Hãy kiểm tra dung lượng và quyền ghi.", "Could not save the playlist. Check disk space and write permissions.");
        case "failed": return I18n.tr("Chuyển giao thất bại. Hãy thử lại.", "Transfer failed. Please try again.");
        case "invalid_link": return I18n.tr("Đường dẫn không hợp lệ.", "That link is not valid.");
        case "unsupported": return I18n.tr("Chưa hỗ trợ loại đường dẫn này. Hãy dán link danh sách phát, album hoặc bài hát.", "This kind of link is not supported yet. Paste a playlist, album or song link.");
        case "not_found": return I18n.tr("Không tìm thấy nội dung, có thể link đã bị xóa hoặc đang ở chế độ riêng tư.", "Nothing found there: the link may be removed or private.");
        case "private": return I18n.tr("Danh sách phát này đang ở chế độ riêng tư.", "This playlist is private.");
        case "empty": return I18n.tr("Danh sách phát này không có bài nào đọc được.", "This playlist has no songs that can be read.");
        case "network": return I18n.tr("Không kết nối được, hãy kiểm tra mạng rồi thử lại.", "Could not connect. Check your network and try again.");
        case "busy": return I18n.tr("Một lượt chuyển giao khác đang chạy.", "Another transfer is already running.");
        case "nothing_found": return I18n.tr("Không tìm được bài nào trên YouTube Music.", "None of the songs were found on YouTube Music.");
        case "interrupted": return I18n.tr("Lượt chuyển giao bị gián đoạn, hãy thử lại.", "The transfer was interrupted. Please try again.");
        case "tidal_login": return I18n.tr("Cần đăng nhập TIDAL trong Cài đặt để đọc link TIDAL.", "Sign in to TIDAL in Settings to read TIDAL links.");
        case "unreadable": return I18n.tr("Không đọc được file này. Hãy chọn file CSV hoặc TXT dưới 20 MB.", "Could not read this file. Pick a CSV or TXT file under 20 MB.");
        case "preview_changed": return I18n.tr("Nội dung đã thay đổi kể từ lúc xem trước. Hãy mở lại file rồi thử lại.", "The content changed since the preview. Open the file again and try again.");
        case "incomplete": return I18n.tr("Không đọc được toàn bộ danh sách. Hãy thử trình duyệt Chromium hoặc tệp CSV.", "Couldn't read the whole playlist. Try a Chromium browser or a CSV file.");
        default: return I18n.tr("Không thể đọc đường dẫn này.", "Could not read this link.");
        }
    }

    function hubWarningText(list) {
        if (!list || !list.length) return "";
        if (list.indexOf("malformed_rows") !== -1) return I18n.tr("Đã bỏ qua các dòng sai định dạng.", "Skipped malformed rows.");
        if (list.indexOf("partial") !== -1) return I18n.tr("Dịch vụ chỉ cho đọc một phần danh sách này.", "The service only shared part of this list.");
        if (list.indexOf("some_unavailable") !== -1) return I18n.tr("Một vài bài đã bị gỡ hoặc bị chặn, sẽ được bỏ qua.", "A few songs were removed or blocked and will be left out.");
        if (list.indexOf("truncated") !== -1) return I18n.tr("Danh sách quá dài, chỉ lấy 5.000 bài đầu.", "The list is very long: only the first 5,000 songs are taken.");
        return "";
    }

    function previewDetailText(p) {
        if (!p) return "";
        var line = p.trackCount + " " + I18n.tr("bài hát", "tracks");
        if (p.source === "soundcloud" && p.matchCount > 0) {
            line += " · " + I18n.tr("%1 bài nghe thử, lấy từ YouTube Music", "%1 previews, taken from YouTube Music").arg(p.matchCount);
        } else if (p.source === "youtube") {
            line += " · " + I18n.tr("phát thẳng từ YouTube", "played straight from YouTube");
        } else if (p.source !== "soundcloud") {
            line += " · " + I18n.tr("phát qua YouTube Music", "played through YouTube Music");
        }
        return line;
    }

    signal closeRequested()
    signal playlistImported(string playlistId)
    signal openPlaylistRequested(string playlistId)
    signal openSettingsRequested()
    signal launchSpotifyBrowserLoginRequested()

    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    function openModal() {
        root.opacity = 1.0;
        root.modalOpen = true;
        if (root.pendingResult) {
            root.pendingResult = false;
            return;
        }
        if (root.isImporting) {
            if (root.jobId) root.checkImportStatus();
            return;
        }
        root.invalidatePreview();
        root.errorMessage = "";
        root.isImporting = false;
        root.tickerItems = [];
        root.tickerIndex = 0;
        root.importCompleted = false;
        root.importedPlaylistId = "";
        root.importPlaylistCover = "";
        root.resolvedPlaylist = null;
        if (linkInput) {
            linkInput.text = "";
        }
        root.importUnmatched = 0;
        root.importUnmatchedTitles = [];
        checkClipboardLink();
        reattachImport();
    }

    function closeModal() {
        root.invalidatePreview();
        root.modalOpen = false;
        if (!root.isImporting) ++root.transferGeneration;
        root.opacity = 0.0;
        statusPollTimer.stop();
        root.closeRequested();
    }

    function checkClipboardLink() {
        var generation = root.previewGeneration;
        if (typeof __NutstyBridge !== "undefined" && __NutstyBridge && __NutstyBridge.getClipboardText) {
            try {
                var bridgeText = (__NutstyBridge.getClipboardText() || "").trim();
                if (bridgeText && /^https?:\/\//.test(bridgeText) && (bridgeText.includes("spotify.com/playlist") || bridgeText.includes("spotify:playlist") || (root.isHubSource(root.detectSource(bridgeText)) && root.detectSource(bridgeText) !== "csv"))) {
                    if (linkInput && !linkInput.text) {
                        linkInput.text = bridgeText;
                        root.resolveUrl(bridgeText);
                        return;
                    }
                }
            } catch(e) {}
        }
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:17890/api/clipboard", true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var res = JSON.parse(xhr.responseText);
                    if (generation !== root.previewGeneration || root.isImporting) return;
                    var text = (res.text || "").trim();
                    if (text && /^https?:\/\//.test(text) && (text.includes("spotify.com/playlist") || text.includes("spotify:playlist") || (root.isHubSource(root.detectSource(text)) && root.detectSource(text) !== "csv"))) {
                        if (linkInput && !linkInput.text) {
                            linkInput.text = text;
                            root.resolveUrl(text);
                        }
                    }
                } catch(e) {}
            }
        };
        xhr.send();
    }

    function resolveUrl(urlStr) {
        var clean = (urlStr || "").trim();
        if (!clean) return;
        var src = root.detectSource(clean);
        if (root.isHubSource(src)) {
            root.resolveHubUrl(clean);
            return;
        }
        root.linkSource = "spotify";
        var generation = ++root.previewGeneration;
        root.isResolvingLink = true;
        root.errorMessage = "";
        root.resolvedPlaylist = null;

        var xhr = new XMLHttpRequest();
        xhr.open("POST", "http://127.0.0.1:17890/api/spotify/resolve_url", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (generation !== root.previewGeneration) return;
                root.isResolvingLink = false;
                if (xhr.status === 200) {
                    try {
                        var res = JSON.parse(xhr.responseText);
                        if (res.success) {
                            root.resolvedPlaylist = res;
                        } else {
                            root.errorMessage = res.error || I18n.tr("Không thể phân giải link Spotify.", "Unable to resolve Spotify URL.");
                        }
                    } catch(e) {
                        root.errorMessage = I18n.tr("Lỗi đọc dữ liệu phân giải.", "Error parsing resolution data.");
                    }
                } else {
                    root.errorMessage = I18n.tr("Đường dẫn Spotify không hợp lệ hoặc bị khóa.", "Invalid or private Spotify link.");
                }
            }
        };
        var effectiveSpdc = root.spotifySpdc || (typeof win !== "undefined" ? win.spotifySpdc : "");
        xhr.send(JSON.stringify({ "url": clean, "spdc": effectiveSpdc }));
    }

    function resolveHubUrl(clean) {
        var generation = ++root.previewGeneration;
        root.isResolvingLink = true;
        root.errorMessage = "";
        root.resolvedPlaylist = null;
        root.linkSource = root.detectSource(clean);
        var xhr = new XMLHttpRequest();
        xhr.open("POST", root.hubUrl + "resolve", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (generation !== root.previewGeneration) return;
            root.isResolvingLink = false;
            var res = null;
            try { res = JSON.parse(xhr.responseText); } catch (e) {}
            if (!res) {
                root.errorMessage = I18n.tr("Dịch vụ nền chưa chạy.", "The background service is not running.");
                return;
            }
            if (res.success) {
                root.linkSource = res.source || root.linkSource;
                root.resolvedPlaylist = res;
            } else if (res.error === "spotify") {
                root.linkSource = "spotify";   // a short link that turned out to be Spotify
            } else {
                root.errorMessage = root.hubErrorText(res.error);
            }
        };
        xhr.send(JSON.stringify({ "url": clean, "profile": root.profileName }));
    }

    function startImport(playlistId, playlistTitle, coverUrl, guestRead) {
        if (!playlistId || root.isImporting) return;
        if (root.spotifyIncomplete && playlistId === root.resolvedPlaylist.id && guestRead !== true) return;
        var generation = ++root.transferGeneration;
        ++root.importSession;
        root.pendingResult = false;
        ++root.previewGeneration;
        root.isResolvingLink = false;
        root.jobId = "";
        root.cancelPending = false;
        root.cancelInFlight = false;
        root.statusFailures = 0;
        root.importReadingGuest = false;
        root.importGuestCount = 0;
        root.networkMisses = 0;
        root.isImporting = true;
        root.importCompleted = false;
        root.errorMessage = "";
        root.importPlaylistId = playlistId || "";
        root.importPlaylistTitle = playlistTitle || root.sourceLabel(root.linkSource) || "";
        root.importUnmatched = 0;
        root.importUnmatchedTitles = [];
        root.importDirect = 0;
        root.importPlaylistCover = coverUrl || (root.resolvedPlaylist && root.resolvedPlaylist.image) || "";
        root.importCurrent = 0;
        root.importTotal = (root.resolvedPlaylist && root.resolvedPlaylist.trackCount) ? root.resolvedPlaylist.trackCount : 0;
        root.importPercent = 0;
        root.allPlaylistTracks = (root.resolvedPlaylist && root.resolvedPlaylist.tracks) ? root.resolvedPlaylist.tracks : [];
        root.resetTicker(root.allPlaylistTracks);

        var hub = root.isHubSource(root.linkSource);
        var xhr = new XMLHttpRequest();
        xhr.open("POST", hub ? root.hubUrl + "start" : "http://127.0.0.1:17890/api/spotify/import_playlist", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || generation !== root.transferGeneration) return;
            var res = null;
            try { res = JSON.parse(xhr.responseText); } catch (e) {}
            if (!res || !res.success || !res.jobId) {
                var code = res && res.error ? res.error : "failed";
                root.isImporting = false;
                if (code === "preview_changed") root.invalidatePreview();
                root.errorMessage = root.hubErrorText(code);
                root.noteResult();
                return;
            }
            root.jobId = res.jobId;
            if (root.cancelPending) {
                root.cancelPending = false;
                root.cancelImport();
            }
            root.checkImportStatus();
        };
        var body = {profile: root.profileName};
        if (hub) {
            body.url = playlistId;
            if (root.resolvedPlaylist && root.resolvedPlaylist.previewToken)
                body.previewToken = root.resolvedPlaylist.previewToken;
        }
        else {
            body.playlist_id = playlistId;
            body.playlist_title = playlistTitle;
            body.image = root.importPlaylistCover;
            body.spdc = root.spotifySpdc || (typeof win !== "undefined" ? win.spotifySpdc : "");
        }
        if (guestRead === true) body.guestRead = true;
        xhr.send(JSON.stringify(body));
    }

    function cancelImport() {
        if (root.importPlaylistId === "test_mock_playlist" && !root.jobId) {
            root.isImporting = false;
            root.importPlaylistId = "";
            root.closeModal();
            return;
        }
        if (!root.isImporting || root.cancelInFlight || (root.cancelPending && root.jobId)) return;
        root.cancelPending = true;
        if (!root.jobId) return;
        root.cancelInFlight = true;
        var job = root.jobId;
        var session = root.importSession;
        var xhr = new XMLHttpRequest();
        var hub = root.isHubSource(root.linkSource);
        xhr.open("POST", hub ? root.hubUrl + "cancel" : "http://127.0.0.1:17890/api/spotify/cancel_import", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (session !== root.importSession || job !== root.jobId || !root.isImporting) return;
            root.cancelInFlight = false;
            var res = null;
            try { res = JSON.parse(xhr.responseText); } catch (e) {}
            if (res && res.success) return;
            root.cancelPending = false;
            root.errorMessage = I18n.tr("Không thể hủy, vui lòng thử lại", "Could not cancel, please try again");
        };
        xhr.send(JSON.stringify({jobId: root.jobId, profile: root.profileName}));
        // Keep polling until the worker confirms cancellation or finishes a save already in progress.
    }

    function reattachImport() {
        ++root.transferGeneration;
        root.checkImportStatus(true, true);
    }

    function checkImportStatus(reattach, probeHub) {
        var generation = ++root.transferGeneration;
        var hub = reattach ? probeHub : root.isHubSource(root.linkSource);
        var url = hub ? root.hubUrl + "status" : "http://127.0.0.1:17890/api/spotify/import_status";
        var xhr = new XMLHttpRequest();
        xhr.open("GET", url + "?profile=" + encodeURIComponent(root.profileName), true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || generation !== root.transferGeneration) return;
            var st = null;
            try { st = JSON.parse(xhr.responseText); } catch (e) {}
            if (reattach) {
                if (!st || !st.active || !st.jobId) {
                    if (hub) root.checkImportStatus(true, false);
                    return;
                }
                root.invalidatePreview();
                if (linkInput) linkInput.text = "";
                root.linkSource = hub ? st.source : "spotify";
                root.jobId = st.jobId;
                ++root.importSession;
                root.cancelPending = false;
                root.cancelInFlight = false;
                root.statusFailures = 0;
                root.isImporting = true;
            }
            if (!st) {
                if (++root.statusFailures >= 8) {
                    statusPollTimer.stop();
                    root.isImporting = false;
                    root.jobId = "";
                    root.errorMessage = root.hubErrorText("interrupted");
                    root.noteResult();
                    return;
                }
                statusPollTimer.restart();
                return;
            }
            root.statusFailures = 0;
            if (st.jobId !== root.jobId) {
                statusPollTimer.stop();
                root.isImporting = false;
                root.jobId = "";
                root.cancelPending = false;
                root.errorMessage = root.hubErrorText("interrupted");
                root.noteResult();
                return;
            }
            root.importDirect = st.direct || 0;
            var um = st.unmatched || [];
            root.importUnmatched = um.length;
            root.networkMisses = um.filter(function(u) { return u.reason === "network"; }).length;
            root.importUnmatchedTitles = um.slice(0, 3).map(function(u) { return u.title || ""; });
            root.importPlaylistId = st.playlistId || root.importPlaylistId;
            root.importPlaylistTitle = st.playlistTitle || root.importPlaylistTitle;
            if (st.image) root.importPlaylistCover = st.image;
            root.importTotal = st.total || root.importTotal;
            if (st.active) {
                root.importCurrent = st.current || 0;
                root.importPercent = st.percent || 0;
                root.importReadingGuest = st.readingGuest === true;
                root.importGuestCount = Number(st.guestCount) || 0;
                root.importCurrentTrack = root.importReadingGuest ? "" : (st.currentTrack || "");
                if (!root.importReadingGuest && Array.isArray(st.upcomingTracks)) root.mergeTicker(st.upcomingTracks);
                statusPollTimer.restart();
                return;
            }
            statusPollTimer.stop();
            root.importReadingGuest = false;
            root.isImporting = false;
            root.jobId = "";
            root.cancelPending = false;
            if (st.completed && st.importedPlaylistId) {
                root.importCurrent = st.imported || 0;
                root.importPercent = 100;
                root.importedPlaylistId = st.importedPlaylistId;
                root.importCompleted = true;
                root.playlistImported(root.importedPlaylistId);
                root.noteResult();
            } else if (st.error !== "cancelled") {
                root.errorMessage = root.hubErrorText(st.error || "interrupted");
                root.noteResult();
            }
        };
        xhr.send();
    }

    Timer {
        id: statusPollTimer
        interval: 800
        repeat: false
        onTriggered: root.checkImportStatus()
    }

    // Dismiss on background click
    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (!root.isImporting) {
                root.closeModal();
            }
        }
    }


    // Modal Main Container: Keo 502 Optical Resin (LiquidGlass, 20px Radius matching PostNoteModal)
    LiquidGlass {
        id: dialogCard
        width: 440
        height: root.importCompleted ? (304 + (root.importUnmatched > 0 ? 30 + 22 * Math.min(4, root.importUnmatched) : 0) + ((root.linkSource === "soundcloud" && root.importDirect > 0) ? 30 : 0)) : (root.isImporting ? 404 : (root.resolvedPlaylist ? (root.spotifyIncomplete ? 454 : 392) : 262))
        anchors.centerIn: parent
        radius: 20
        displacement: 22.0
        aberration: 0.03
        bevelWidth: 26.0
        tintColor: Qt.rgba(0.04, 0.05, 0.08, 0.88)
        backgroundSourceItem: root.backgroundSourceItem
        isFlowActive: (typeof win !== "undefined" && win.isPlaying && win.currentTrack !== null)
        clip: true
        z: 2

        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        // Shaded Tint Overlay: Ensures effortless text contrast (matching PostNoteModal)
        Rectangle {
            anchors.fill: parent
            radius: dialogCard.radius
            color: Qt.rgba(0.04, 0.05, 0.08, 0.75)
            z: 1
        }

        // 1px Hairline Border: Keo 502 Surface Tension Rim
        Rectangle {
            anchors.fill: parent
            radius: dialogCard.radius
            color: "transparent"
            border.color: Qt.rgba(255, 255, 255, 0.18)
            border.width: 1
            z: 20
        }

        MouseArea {
            anchors.fill: parent
            z: 2
            onClicked: (mouse) => { mouse.accepted = true; } // Block clicks from passing to scrim
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14
            z: 5

            // --- HEADER ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    width: 36
                    height: 36
                    radius: 10
                    color: root.accentColor   // solid badge, dark glyph

                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/media-playlist-consecutive-symbolic.svg"
                        iconSize: 18
                        color: "#14100a"
                    }
                }

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true

                    Text {
                        text: I18n.tr("Chuyển giao danh sách phát", "Transfer Playlists")
                        color: "#ffffff"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        text: I18n.tr("Spotify, Apple Music, SoundCloud, YouTube, Deezer, TIDAL", "Spotify, Apple Music, SoundCloud, YouTube, Deezer, TIDAL")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Close Button (aligned to far right)
                Rectangle {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    width: 28
                    height: 28
                    radius: 8
                    color: closeBtnArea.containsMouse ? Qt.rgba(244, 63, 94, 0.14) : "transparent"
                    visible: !root.importCompleted && !root.isImporting
                    Behavior on color { ColorAnimation { duration: 120 } }

                    AppIcon {
                        anchors.centerIn: parent
                        source: "../assets/icons/window-close-symbolic.svg"
                        iconSize: 13
                        color: closeBtnArea.containsMouse ? "#f43f5e" : Qt.rgba(255, 255, 255, 0.70)
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    MouseArea {
                        id: closeBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeModal()
                    }
                }
            }

            // --- ERROR BANNER ---
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: (root.errorMessage !== "") ? (errorText.implicitHeight + 16) : 0
                implicitHeight: Layout.preferredHeight
                radius: 10
                color: Qt.rgba(244, 63, 94, 0.15)
                border.color: Qt.rgba(244, 63, 94, 0.35)
                border.width: 1
                visible: root.errorMessage !== ""
                clip: true

                Behavior on Layout.preferredHeight { NumberAnimation { duration: 150 } }

                Text {
                    id: errorText
                    anchors.centerIn: parent
                    width: parent.width - 24
                    wrapMode: Text.Wrap
                    text: root.errorMessage
                    color: "#fca5a5"
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            // --- VIEW 1: TRANSFER IN PROGRESS ---
            // The cover and name of what is moving, then a ticker of its songs: the one being
            // worked on is framed in accent, done songs roll up with a check, the rest wait below.
            ColumnLayout {
                id: transferView
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16
                visible: root.isImporting

                readonly property bool viaSoundCloud: root.linkSource === "soundcloud"

                // 1. What is moving
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    opacity: root.enterT
                    transform: Translate { y: (1.0 - root.enterT) * 8 }

                    Item {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 88
                        scale: 0.94 + 0.06 * root.enterT

                        RoundedImage {
                            anchors.fill: parent
                            radius: 12
                            source: root.importPlaylistCover || (root.resolvedPlaylist ? root.resolvedPlaylist.image : "")
                            fallbackIcon: "../assets/icons/media-playlist-consecutive-symbolic.svg"
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: "transparent"
                            border.color: Qt.rgba(1, 1, 1, 0.16)
                            border.width: 1
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        Text {
                            id: transferTitle
                            readonly property bool hasVietnamese: /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(text)
                            Layout.fillWidth: true
                            text: root.importPlaylistTitle || root.sourceLabel(root.linkSource)
                            color: "#ffffff"
                            font.family: hasVietnamese ? "Noto Serif" : "Instrument Serif"
                            font.pixelSize: hasVietnamese ? 21 : 26
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            lineHeight: 0.95
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.importReadingGuest
                                  ? I18n.tr("Đang đọc danh sách Spotify", "Reading Spotify playlist")
                                  : transferView.viaSoundCloud
                                  ? I18n.tr("Giữ bài trên SoundCloud, tìm phần còn lại trên YouTube Music", "Keeping SoundCloud songs, finding the rest on YouTube Music")
                                  : (root.linkSource === "youtube"
                                     ? I18n.tr("Chép từng bài từ YouTube", "Copying each song from YouTube")
                                     : I18n.tr("Tìm từng bài trên YouTube Music", "Finding each song on YouTube Music"))
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }

                    // the count, set large: the one number the user waits on
                    RowLayout {
                        Layout.alignment: Qt.AlignBottom
                        spacing: 3

                        Text {
                            text: Math.round(root.shownCurrent)
                            color: root.accentColor
                            font.family: "Instrument Serif"
                            font.pixelSize: 38
                            font.features: { "tnum": 1 }
                        }

                        Text {
                            Layout.alignment: Qt.AlignBaseline
                            visible: root.importTotal > 0
                            text: "/" + root.importTotal
                            color: Theme.textSecondary
                            font.family: "Instrument Serif"
                            font.pixelSize: 18
                        }
                    }
                }

                // 2. The songs, rolling past
                Item {
                    id: ticker
                    Layout.fillWidth: true
                    Layout.preferredHeight: rowH * 4
                    readonly property int rowH: 34
                    clip: true
                    opacity: root.enterT
                    transform: Translate { y: (1.0 - root.enterT) * 14 }

                    ListView {
                        id: tickerList
                        anchors.fill: parent
                        interactive: false
                        model: root.tickerItems.length > 0 ? root.tickerItems : [I18n.tr("Đang đọc danh sách bài hát", "Reading the song list")]
                        currentIndex: Math.max(0, Math.min(root.tickerIndex, count - 1))
                        // the first song starts at the top; from the second on, the current song stays in
                        // the second row with the last done song above it
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        preferredHighlightBegin: currentIndex > 0 ? ticker.rowH : 0
                        preferredHighlightEnd: preferredHighlightBegin + ticker.rowH
                        highlightFollowsCurrentItem: true
                        highlightMoveVelocity: -1
                        highlightMoveDuration: root.motionLite ? 0 : 420
                        highlightResizeDuration: 0

                        highlight: Rectangle {
                            width: tickerList.width
                            height: ticker.rowH
                            radius: 8
                            color: "transparent"
                            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                            border.width: 1
                        }

                        delegate: Item {
                            id: tickRow
                            width: tickerList.width
                            height: ticker.rowH
                            readonly property int rel: index - tickerList.currentIndex   // < 0 done, 0 now, > 0 waiting
                            readonly property string full: String(modelData || "")
                            readonly property int cut: full.lastIndexOf(" - ")
                            readonly property string songTitle: cut > 0 ? full.slice(0, cut) : full
                            readonly property string songArtist: cut > 0 ? full.slice(cut + 3) : ""

                            opacity: rel < 0 ? 0.45 : (rel === 0 ? 1.0 : Math.max(0.3, 0.75 - (rel - 1) * 0.22))
                            Behavior on opacity { enabled: !root.motionLite; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                // marker: a check once done, moving bars while it is worked on, its number while waiting
                                Item {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16

                                    AppIcon {
                                        anchors.centerIn: parent
                                        source: "../assets/icons/emblem-ok-symbolic.svg"
                                        iconSize: 12
                                        color: root.accentColor
                                        opacity: tickRow.rel < 0 ? 1.0 : 0.0
                                        scale: tickRow.rel < 0 ? 1.0 : 0.6
                                        Behavior on opacity { enabled: !root.motionLite; NumberAnimation { duration: 220 } }
                                        Behavior on scale { enabled: !root.motionLite; NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
                                    }

                                    Item {
                                        anchors.centerIn: parent
                                        width: 10
                                        height: 12
                                        opacity: tickRow.rel === 0 ? 1.0 : 0.0
                                        Behavior on opacity { enabled: !root.motionLite; NumberAnimation { duration: 180 } }

                                        Repeater {
                                            model: 3
                                            delegate: Rectangle {
                                                x: index * 4
                                                y: 12 - height
                                                width: 2
                                                height: 5
                                                color: root.accentColor
                                                SequentialAnimation on height {
                                                    running: tickRow.rel === 0 && root.isImporting && !root.motionLite
                                                    loops: Animation.Infinite
                                                    NumberAnimation { to: 12; duration: 260 + index * 90; easing.type: Easing.OutCubic }
                                                    NumberAnimation { to: 4; duration: 300 + index * 70; easing.type: Easing.InOutCubic }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: tickRow.rel > 0 && root.tickerItems.length > 0
                                        text: index + 1
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.features: { "tnum": 1 }
                                    }
                                }

                                Text {
                                    Layout.maximumWidth: tickRow.width * 0.6
                                    text: tickRow.songTitle
                                    color: tickRow.rel === 0 ? "#ffffff" : Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: tickRow.rel === 0 ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: tickRow.songArtist
                                    visible: text !== ""
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }

                                Item { Layout.fillWidth: tickRow.songArtist === "" }
                            }
                        }
                    }
                }

                // 3. How far along: a hairline, filled in accent
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 2
                    color: Qt.rgba(1, 1, 1, 0.10)
                    opacity: root.enterT

                    Rectangle {
                        height: parent.height
                        width: parent.width * (Math.max(0, Math.min(100, root.importReadingGuest
                               ? (root.importTotal > 0 ? root.importGuestCount * 100 / root.importTotal : 0)
                               : root.importPercent)) / 100.0)
                        color: root.accentColor
                        Behavior on width { enabled: !root.motionLite; NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                    }
                }

                // 4. Songs not found so far, and stopping
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    opacity: root.enterT

                    Text {
                        Layout.fillWidth: true
                        text: root.importReadingGuest
                              ? (root.importGuestCount > 0 ? I18n.tr("Đã đọc %1 bài", "%1 tracks read").arg(root.importGuestCount) : I18n.tr("Đang mở trình duyệt tạm", "Opening a temporary browser"))
                              : root.importUnmatched > 0
                              ? I18n.tr("Đã bỏ qua %1 bài", "%1 skipped so far").arg(root.importUnmatched)
                              : (root.importTotal > 0 ? I18n.tr("%1% xong", "%1% done").arg(root.importPercent) : "")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.preferredWidth: stopLabel.implicitWidth + 28
                        Layout.preferredHeight: 30
                        radius: 8
                        color: cancelMouse.containsMouse ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.12) : "transparent"
                        border.color: cancelMouse.containsMouse ? Qt.rgba(244 / 255, 63 / 255, 94 / 255, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        Text {
                            id: stopLabel
                            anchors.centerIn: parent
                            text: I18n.tr("Dừng chuyển giao", "Stop transfer")
                            color: cancelMouse.containsMouse ? "#fda4af" : Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cancelImport()
                        }
                    }
                }
            }

            // --- VIEW 2: TRANSFER DONE ---
            // Same layout as the transfer: the cover, the name and the final count, then what came
            // across and what did not, so the songs left out are named instead of silently missing.
            ColumnLayout {
                id: doneView
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16
                visible: root.importCompleted && !root.isImporting

                readonly property int movedCount: root.movedCount
                readonly property string doneTitle: root.importPlaylistTitle || (root.resolvedPlaylist ? (root.resolvedPlaylist.title || root.resolvedPlaylist.name || "") : "") || root.sourceLabel(root.linkSource)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    opacity: root.enterT
                    transform: Translate { y: (1.0 - root.enterT) * 8 }

                    Item {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 88
                        scale: 0.94 + 0.06 * root.enterT

                        RoundedImage {
                            anchors.fill: parent
                            radius: 12
                            source: root.importPlaylistCover || (root.resolvedPlaylist ? root.resolvedPlaylist.image : "")
                            fallbackIcon: "../assets/icons/media-playlist-consecutive-symbolic.svg"
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: "transparent"
                            border.color: Qt.rgba(1, 1, 1, 0.16)
                            border.width: 1
                        }

                        // solid accent badge with a dark glyph, sitting on the cover's corner
                        Rectangle {
                            width: 24
                            height: 24
                            radius: 7
                            x: parent.width - width + 6
                            y: parent.height - height + 6
                            color: root.accentColor
                            border.color: "#0b0c10"
                            border.width: 2
                            scale: root.enterT
                            AppIcon {
                                anchors.centerIn: parent
                                source: "../assets/icons/emblem-ok-symbolic.svg"
                                iconSize: 12
                                color: "#14100a"
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        Text {
                            readonly property bool hasVietnamese: /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(text)
                            Layout.fillWidth: true
                            text: doneView.doneTitle
                            color: "#ffffff"
                            font.family: hasVietnamese ? "Noto Serif" : "Instrument Serif"
                            font.pixelSize: hasVietnamese ? 21 : 26
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            lineHeight: 0.95
                        }

                        Text {
                            Layout.fillWidth: true
                            text: I18n.pick("spotify.done", ["Chuyển giao xong", "Chuyển nhà xong rồi", "Xong xuôi, nhẹ cả người", "Nhạc đã dọn sang nhà mới", "Ngon lành cành đào", "Xong rồi nha", "Xong! Giờ thì bật nhạc thôi"], ["Transfer complete", "Moved in", "All done, what a relief", "Your music has a new home", "Smooth as butter", "Done and dusted", "Done! Now hit play"])
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignBottom
                        spacing: 3

                        Text {
                            text: Math.round(root.doneShown)
                            color: root.accentColor
                            font.family: "Instrument Serif"
                            font.pixelSize: 38
                            font.features: { "tnum": 1 }
                        }

                        Text {
                            Layout.alignment: Qt.AlignBaseline
                            text: I18n.tr("bài", doneView.movedCount === 1 ? "song" : "songs")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }
                    }
                }

                // what came across, and the songs left out by name
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    opacity: root.enterT
                    transform: Translate { y: (1.0 - root.enterT) * 14 }

                    Repeater {
                        model: {
                            var rows = [];
                            if (root.linkSource === "soundcloud" && root.importDirect > 0) {
                                rows.push({ kind: "ok", text: I18n.tr("%1 bài phát thẳng từ SoundCloud", "%1 play straight from SoundCloud").arg(root.importDirect) });
                                var found = doneView.movedCount - root.importDirect;
                                if (found > 0) rows.push({ kind: "ok", text: I18n.tr("%1 bài lấy từ YouTube Music", "%1 come from YouTube Music").arg(found) });
                            } else {
                                rows.push({ kind: "ok", text: I18n.tr("Đã có trong Thư viện, mục danh sách phát", "Now in your Library, under playlists") });
                            }
                            if (root.importUnmatched > 0) {
                                rows.push({ kind: "miss", text: root.networkMisses
                                    ? I18n.tr("Bỏ qua %1 bài, %2 do lỗi mạng", "%1 skipped, %2 due to network errors").arg(root.importUnmatched).arg(root.networkMisses)
                                    : I18n.tr("%1 bài không tìm thấy, đã bỏ qua", "%1 not found, left out").arg(root.importUnmatched) });
                                for (var i = 0; i < root.importUnmatchedTitles.length; i++) {
                                    if (root.importUnmatchedTitles[i]) rows.push({ kind: "name", text: root.importUnmatchedTitles[i] });
                                }
                                var more = root.importUnmatched - root.importUnmatchedTitles.length;
                                if (more > 0) rows.push({ kind: "name", text: I18n.tr("và %1 bài khác", "and %1 more").arg(more) });
                            }
                            return rows;
                        }

                        delegate: RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: modelData.kind === "name" ? 22 : 30
                            spacing: 10

                            Item {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                Layout.leftMargin: 12

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: modelData.kind === "ok"
                                    source: "../assets/icons/emblem-ok-symbolic.svg"
                                    iconSize: 12
                                    color: root.accentColor
                                }

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: modelData.kind === "miss"
                                    source: "../assets/icons/window-close-symbolic.svg"
                                    iconSize: 10
                                    color: "#fda4af"
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.text
                                color: modelData.kind === "name" ? Theme.textSecondary : "#ffffff"
                                font.family: Theme.fontFamily
                                font.pixelSize: modelData.kind === "name" ? 11 : 12
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    opacity: root.enterT

                    Item { Layout.fillWidth: true }

                    // secondary: hairline, accent edge on hover
                    Rectangle {
                        Layout.preferredWidth: closeDoneLabel.implicitWidth + 28
                        Layout.preferredHeight: 34
                        radius: 8
                        color: "transparent"
                        border.color: doneMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        Text {
                            id: closeDoneLabel
                            anchors.centerIn: parent
                            text: I18n.tr("Đóng", "Close")
                            color: doneMouse.containsMouse ? "#ffffff" : Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        MouseArea {
                            id: doneMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeModal()
                        }
                    }

                    // primary: solid accent, dark text
                    Rectangle {
                        visible: root.importedPlaylistId !== ""
                        Layout.preferredWidth: openDoneLabel.implicitWidth + 32
                        Layout.preferredHeight: 34
                        radius: 8
                        color: openDoneMouse.containsMouse ? Qt.lighter(root.accentColor, 1.10) : root.accentColor
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: openDoneLabel
                            anchors.centerIn: parent
                            text: I18n.tr("Mở danh sách", "Open playlist")
                            color: "#14100a"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: openDoneMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var pid = root.importedPlaylistId;
                                root.closeModal();
                                root.openPlaylistRequested(pid);
                            }
                        }
                    }
                }
            }

            // --- VIEW 3: LINK INPUT & PREVIEW VIEW ---
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12
                visible: !root.isImporting && !root.importCompleted

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.tr("Dán link danh sách phát, album hoặc bài hát:", "Paste a playlist, album or song link:")
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }

                // Input Box Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        height: 42
                        radius: 12
                        color: "transparent"
                        border.color: linkInput.activeFocus ? root.accentColor : Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        TextInput {
                            id: linkInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            clip: true
                            selectByMouse: true

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: I18n.tr("https://...", "https://...")
                                color: Qt.rgba(255, 255, 255, 0.35)
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                visible: !linkInput.text && !linkInput.activeFocus
                            }

                            onTextChanged: root.invalidatePreview()
                            onAccepted: root.resolveUrl(linkInput.text)
                        }
                    }

                    // Check/Resolve Button
                    Rectangle {
                        width: 88
                        height: 42
                        radius: 12
                        color: "transparent"   // secondary: a hairline, accent edge on hover
                        border.color: checkMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55) : Qt.rgba(1, 1, 1, 0.18)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            CircularSpinner {
                                size: 14
                                color: root.accentColor
                                visible: root.isResolvingLink
                                running: root.isResolvingLink
                            }

                            Text {
                                text: I18n.tr("Kiểm tra", "Check")
                                color: checkMouse.containsMouse ? "#ffffff" : root.accentColor
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                visible: !root.isResolvingLink
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                        }

                        MouseArea {
                            id: checkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.resolveUrl(linkInput.text)
                        }
                    }
                }

                // A file exported by another tool (Exportify, TuneMyMusic, Apple Music's text export)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: root.resolvedPlaylist === null

                    Text {
                        text: I18n.tr("Không có link?", "No link?")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    Rectangle {
                        Layout.preferredWidth: csvRow.implicitWidth + 20
                        Layout.preferredHeight: 28
                        radius: 8
                        color: "transparent"
                        border.color: csvMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            id: csvRow
                            anchors.centerIn: parent
                            spacing: 6

                            AppIcon {
                                source: "../assets/icons/folder-music-symbolic.svg"
                                iconSize: 12
                                color: csvMouse.containsMouse ? "#ffffff" : root.accentColor
                            }

                            Text {
                                text: I18n.tr("Chọn file CSV", "Choose a CSV file")
                                color: csvMouse.containsMouse ? "#ffffff" : Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            id: csvMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: csvFileDialog.open()
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                // Preview Card for resolved playlist
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.spotifyIncomplete ? 176 : 114
                    radius: 12
                    color: "transparent"
                    border.color: Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1
                    visible: root.resolvedPlaylist !== null

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            RoundedImage {
                                width: 48
                                height: 48
                                radius: 10
                                source: root.resolvedPlaylist ? (root.resolvedPlaylist.image || "") : ""
                                fallbackIcon: "../assets/icons/folder-music-symbolic.svg"
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: root.resolvedPlaylist ? (root.resolvedPlaylist.title || "") : ""
                                    color: "#ffffff"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.bold: true
                                }

                                Text {
                                    text: root.resolvedPlaylist ? (root.linkSource === "spotify" ? (root.spotifyIncomplete ? root.spotifyPartialText : (root.resolvedPlaylist.trackCount + " " + I18n.tr("bài hát", "tracks"))) : root.previewDetailText(root.resolvedPlaylist)) : ""
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                }

                                Text {
                                    readonly property string warn: (root.resolvedPlaylist && root.linkSource !== "spotify") ? root.hubWarningText(root.resolvedPlaylist.warnings) : ""
                                    visible: warn !== ""
                                    text: warn
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }
                        }

                        Text {
                            visible: root.spotifyIncomplete
                            Layout.fillWidth: true
                            text: I18n.tr("Nutsty có thể đọc toàn bộ danh sách công khai bằng trình duyệt tạm mà không cần đăng nhập.", "Nutsty can read the full public playlist in a temporary browser without signing in.")
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            lineHeight: 1.15
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            visible: !root.spotifyIncomplete
                            radius: 10
                            color: importLinkMouse.containsMouse ? Qt.lighter(root.accentColor, 1.12) : root.accentColor
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: I18n.tr("Bắt Đầu Chuyển Giao", "Start Transfer")
                                color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#000000" : "#ffffff"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                            }

                            MouseArea {
                                id: importLinkMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: root.isImporting ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: {
                                    if (root.isImporting) return;
                                    if (root.spotifyIncomplete) return;
                                    if (root.resolvedPlaylist && root.resolvedPlaylist.id) {
                                        root.startImport(root.resolvedPlaylist.id, root.resolvedPlaylist.title, root.resolvedPlaylist.image);
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.spotifyIncomplete
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                height: 36
                                radius: 10
                                color: importAllMouse.containsMouse ? Qt.lighter(root.accentColor, 1.12) : root.accentColor
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: I18n.tr("Nhập toàn bộ", "Import all")
                                    color: (root.accentColor.r * 0.299 + root.accentColor.g * 0.587 + root.accentColor.b * 0.114) > 0.6 ? "#000000" : "#ffffff"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                MouseArea {
                                    id: importAllMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.startImport(root.resolvedPlaylist.id, root.resolvedPlaylist.title || "", root.resolvedPlaylist.image || "", true)
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                height: 36
                                radius: 10
                                color: chooseCsvMouse.containsMouse ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.12) : "transparent"
                                border.color: Qt.rgba(1, 1, 1, 0.16)
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: I18n.tr("Chọn tệp CSV", "Choose CSV")
                                    color: "#ffffff"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                MouseArea {
                                    id: chooseCsvMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: csvFileDialog.open()
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                    visible: root.resolvedPlaylist === null
                }
            }
        }
    }

    // Once the music has moved in, the mascot rises from behind the card's top edge hugging a
    // moving box of records (assets/mascot/import-done.png, made with the nutsty-mascot skill). Her own moment, only on a finished transfer; entrance only, no bounce, no
    // idle loop (nutsty-mascot skill). A click on her gets a small wiggle.
    Item {
        id: doneMascot
        readonly property bool show: root.importCompleted && !root.isImporting && mascotImage.status === Image.Ready
        readonly property real peek: 158   // down to the box, her hands stay behind the card
        width: 184
        height: peek
        x: dialogCard.x + dialogCard.width - width - 18
        y: dialogCard.y - peek
        z: 1
        clip: true
        visible: root.importCompleted

        Image {
            id: mascotImage
            width: parent.width
            height: width
            y: doneMascot.show ? 0 : 34
            opacity: doneMascot.show ? 1.0 : 0.0
            source: "../assets/mascot/import-done.png"
            sourceSize.width: 368
            sourceSize.height: 368
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            asynchronous: true
            transformOrigin: Item.Bottom

            Behavior on y {
                enabled: !root.motionLite
                SequentialAnimation {
                    PauseAnimation { duration: doneMascot.show ? 220 : 0 }
                    NumberAnimation { duration: 640; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] }
                }
            }
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: doneMascot.show && !root.motionLite ? 220 : 0 }
                    NumberAnimation { duration: root.motionLite ? 0 : 640; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] }
                }
            }

            SequentialAnimation {
                id: wiggleAnim
                NumberAnimation { target: mascotImage; property: "rotation"; to: -4; duration: 90; easing.type: Easing.OutQuad }
                NumberAnimation { target: mascotImage; property: "rotation"; to: 3; duration: 140; easing.type: Easing.InOutQuad }
                NumberAnimation { target: mascotImage; property: "rotation"; to: 0; duration: 160; easing.type: Easing.OutQuad }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: 20
            enabled: doneMascot.show
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                mouse.accepted = true;
                if (!root.motionLite) wiggleAnim.restart();
            }
        }
    }

    FileDialog {
        id: csvFileDialog
        title: I18n.tr("Chọn file danh sách bài hát", "Choose a song list file")
        fileMode: FileDialog.OpenFile
        nameFilters: [I18n.tr("Danh sách bài hát (*.csv *.tsv *.txt)", "Song lists (*.csv *.tsv *.txt)")]
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        // a file:// URL on both Linux and Windows: import_csv.py turns it back into a path
        onAccepted: {
            var ref = String(selectedFile);
            linkInput.text = ref;
            root.resolveHubUrl(ref);
        }
    }
}
