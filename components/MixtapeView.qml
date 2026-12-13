import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import "."

// Full-window Mixtape experience (Mode B, matching RecapStory's concentric window overlay).
// Handles on-demand WebP asset pack download (~9.6 MB on first open, 0 MB in base installer),
// responsive stage scaling with warm room/desk bleed, and real-time backend & mpv integration.
Item {
    id: root
    anchors.fill: parent
    z: 510
    visible: opacity > 0.001
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    focus: isOpen

    Behavior on opacity {
        NumberAnimation { duration: root.liteMode ? 1 : 280; easing.type: Easing.OutCubic }
    }

    property bool isOpen: false
    property real cornerRadius: 24
    property color accentColor: Theme.accent
    property bool liteMode: false
    property string apiUrl: "http://127.0.0.1:17890"
    property string userName: ""
    property string userEmail: ""
    property string profileName: ""
    property var friendsList: []
    property var localTracks: []

    // Asset pack state
    property bool assetsReady: false
    property string assetBase: ""
    property string assetExt: ".webp"
    property string assetState: "idle"      // idle | downloading | extracting | ready | error | cancelled
    property real assetProgress: 0
    property double bytesDone: 0
    property double bytesTotal: 0
    property string assetError: ""

    property var pendingFriend: null
    property bool pendingRecordMode: false

    signal closeRequested()
    signal inboxChanged(int newCount, string leadColor)
    signal seekLockChanged(bool locked)

    // the room's lights: off while the view is away, switched on a beat after it opens
    property bool lit: false
    Timer { id: lightsOn; interval: root.liteMode ? 0 : 140; onTriggered: root.lit = root.isOpen }
    onIsOpenChanged: if (isOpen) lightsOn.restart(); else { lightsOn.stop(); lit = false }

    function openShelf() {
        pendingFriend = null;
        pendingRecordMode = false;
        isOpen = true;
        forceActiveFocus();
        checkAssetsAndInit();
        markFirstRunSeen();
    }

    function openRecordForFriend(friendObj) {
        pendingFriend = friendObj || null;
        pendingRecordMode = true;
        isOpen = true;
        forceActiveFocus();
        checkAssetsAndInit();
        markFirstRunSeen();
    }

    function close() {
        isOpen = false;
        if (stageLoader.item) stageLoader.item.leaveRoom();   // the tape stops (paused) when you leave the room
        pollTimer.stop();
        seekLockChanged(false);
        closeRequested();
    }

    function markFirstRunSeen() {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", root.apiUrl + "/api/mixtapes/shelf", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ first_run_seen: true, user_email: root.userEmail, profile: root.profileName }));
    }

    function checkAssetsAndInit() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", root.apiUrl + "/api/mixtape/assets/status", true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) return;
            try {
                var st = JSON.parse(xhr.responseText);
                root.assetState = st.state || "idle";
                root.assetProgress = Number(st.progress || 0);
                root.bytesDone = Number(st.bytes_done || 0);
                root.bytesTotal = Number(st.bytes_total || 0);
                root.assetError = st.error || "";
                root.perf("assets status");
                if (st.ready && st.base_url) {
                    root.assetBase = st.base_url;
                    root.assetExt = st.ext || ".webp";
                    root.assetsReady = true;
                    pollTimer.stop();
                    Qt.callLater(root.activateStage);
                } else {
                    root.assetsReady = false;
                    if (st.state === "downloading" || st.state === "extracting") {
                        pollTimer.start();
                    } else if (st.state === "idle") {
                        root.startAssetDownload();
                    }
                }
            } catch (e) {}
        };
        xhr.send();
    }

    function startAssetDownload() {
        root.assetState = "downloading";
        root.assetError = "";
        var xhr = new XMLHttpRequest();
        xhr.open("POST", root.apiUrl + "/api/mixtape/assets/download", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            pollTimer.start();
        };
        xhr.send("{}");
    }

    function cancelAssetDownload() {
        pollTimer.stop();
        var xhr = new XMLHttpRequest();
        xhr.open("POST", root.apiUrl + "/api/mixtape/assets/cancel", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send("{}");
        root.assetState = "cancelled";
    }

    // set by the shell when NUTSTY_PERF=1: when the room was asked for, to time its steps
    property real perfT0: 0
    function perf(tag) { if (perfT0 > 0) console.log("MXPERF", tag, Date.now() - perfT0); }
    function activateStage() {
        if (!stageLoader.item) return;
        stageLoader.item.refreshAll();
        if (root.pendingRecordMode) {
            stageLoader.item.openForFriend(root.pendingFriend);
            root.pendingRecordMode = false;
            root.pendingFriend = null;
        } else {
            stageLoader.item.enterRoom();
        }
    }

    Timer {
        id: pollTimer
        interval: 250
        repeat: true
        onTriggered: root.checkAssetsAndInit()
    }

    // the room answers its own keys first (arrows/Tab pick a tape, Enter opens it, Space pauses,
    // Esc steps back to the shelf); Esc on the shelf leaves the room. While it is open the app's
    // Space/arrow shortcuts stay off (shortcuts.js claimsKeys), else Space would play the player bar
    readonly property bool claimsKeys: isOpen
    function takeKey(key) {
        if (root.assetState === "ready" && stageLoader.item && stageLoader.item.handleKey(key)) return true;
        if (key === Qt.Key_Escape) { root.close(); return true; }
        return false;
    }
    Keys.onPressed: (e) => { if (root.takeKey(e.key)) e.accepted = true; }

    // Full-window container clipped concentrically to masterContainer.radius
    Item {
        id: clippedFrame
        anchors.fill: parent
        layer.enabled: root.cornerRadius > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: frameMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        // the room before the pack is here, and under the stage while it loads: a warm near-black
        Rectangle { anchors.fill: parent; color: "#15110d" }

        // while the room's pictures decode (a second on a slow machine): a small tape winding in the
        // dark where the room will light up. Waits a beat so a fast open never flashes it, and goes
        // out as the room fades in
        Item {
            id: roomWait
            anchors.fill: parent
            readonly property bool waiting: root.assetsReady && root.visible
                                            && !(stageLoader.item && stageLoader.item.firstPaintReady)
            property bool shown: false
            onWaitingChanged: if (waiting) waitDelay.restart(); else { waitDelay.stop(); shown = false }
            Timer { id: waitDelay; interval: 180; onTriggered: roomWait.shown = roomWait.waiting }
            opacity: shown ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { enabled: !root.liteMode; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            property real spin: 0
            NumberAnimation on spin {
                from: 0; to: -360; duration: 2400; loops: Animation.Infinite
                running: roomWait.visible && !root.liteMode
            }
            // the room's own warm lamp light, faint, so the wait already sits in the room
            Shape {
                id: waitGlow
                anchors.centerIn: waitTape
                width: waitTape.width * 2.8; height: width
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillGradient: RadialGradient {
                        centerX: waitGlow.width / 2; centerY: waitGlow.height / 2; centerRadius: waitGlow.width / 2
                        focalX: centerX; focalY: centerY
                        GradientStop { position: 0.0; color: Qt.rgba(0.87, 0.69, 0.42, 0.10) }
                        GradientStop { position: 0.55; color: Qt.rgba(0.87, 0.69, 0.42, 0.035) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.87, 0.69, 0.42, 0.0) }
                    }
                    PathRectangle { x: 0; y: 0; width: waitGlow.width; height: waitGlow.height }
                }
            }
            Item {
                id: waitTape
                width: Math.min(220, parent.width * 0.22)
                height: width * 712 / 1112
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(parent.height * 0.46 - height / 2)
                rotation: -3
                opacity: 0.9
                readonly property real k: width / 1112
                Image {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("../assets/mixtape/dl-cassette.webp")
                    sourceSize.width: 480
                    smooth: true; mipmap: true; asynchronous: true
                }
                Repeater {
                    model: [{ src: "dl-hub-l.webp", x: 249, rate: 0.82 }, { src: "dl-hub-r.webp", x: 640, rate: 1.0 }]
                    Image {
                        x: modelData.x * waitTape.k
                        y: 208 * waitTape.k
                        width: 171 * waitTape.k
                        height: width
                        source: Qt.resolvedUrl("../assets/mixtape/" + modelData.src)
                        sourceSize.width: 80
                        smooth: true; mipmap: true; antialiasing: true; asynchronous: true
                        rotation: roomWait.spin * modelData.rate
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: waitTape.y + waitTape.height + 14
                text: I18n.tr("Đang bật đèn trong phòng…", "Turning the lights on…")
                font.family: dlScene.handFace
                font.pixelSize: 20
                color: "#f4ecdf"
                opacity: 0.72
            }
        }

        // Swallow clicks so nothing leaks to underlying app views
        MouseArea { anchors.fill: parent }

        // Responsive 1000x780 analog stage centered inside the window
        Item {
            id: stageHost
            anchors.fill: parent
            visible: root.assetsReady
            readonly property real fitScale: Math.min(width / 1000, height / 780)
            // how sharp the room's pictures decode: the stage's on-screen scale on this screen, in quarter
            // steps, never below 0.75 or above the 2x the packs are drawn at. It only grows while the room
            // lives (a window made smaller keeps the sharper pictures instead of reloading them all)
            property real texScale: 0.75
            onTexScaleChanged: root.perf("tex scale " + texScale)
            readonly property real texWanted: Math.min(2, Math.max(0.75, Math.ceil(fitScale * Screen.devicePixelRatio * 4) / 4))
            onTexWantedChanged: if (width > 0 && texWanted > texScale) texScale = texWanted
            Component.onCompleted: if (width > 0) texScale = texWanted
            // where the scaled stage lands; the rest of the window is filled by its own edges
            readonly property real sw: 1000 * fitScale
            readonly property real sh: 780 * fitScale
            readonly property real sx: (width - sw) / 2
            readonly property real sy: (height - sh) / 2

            // The stage keeps its 1000x780 proportions. A wider window sees more of the same room:
            // the empty wall and desk were rendered wider (render_assets.py --wide; orthographic
            // cameras, so the middle 1000 px match the stage's own plates pixel for pixel), and they
            // move with the stage's camera between the shelf and the desk. A pack without them leaves
            // the warm near-black of the room behind the stage. The stage clips itself, so nothing it
            // keeps parked just outside its frame shows in the margins.
            Item {
                id: wideRoom
                x: 0; y: stageHost.sy
                opacity: stageClip.opacity
                width: parent.width; height: stageHost.sh
                clip: true
                visible: stageHost.sx > 0.5 && stageLoader.status === Loader.Ready
                readonly property bool plateReady: wallPlate.status === Image.Ready && deskPlate.status === Image.Ready
                onPlateReadyChanged: root.perf("wide plates " + plateReady)
                Item {
                    id: plates
                    x: stageHost.sx
                    width: 1000; height: 780
                    scale: stageHost.fitScale
                    transformOrigin: Item.TopLeft
                    readonly property real worldY: stageLoader.item ? stageLoader.item.worldY : 0
                    Image {
                        id: wallPlate
                        x: -400; y: plates.worldY
                        width: 1800; height: 780
                        source: stageLoader.item ? stageLoader.item.asset("render/wall_bg_wide.png") : ""
                        sourceSize.width: Math.ceil(1800 * (stageHost.texScale > 0 ? stageHost.texScale : 2))
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }
                    Image {
                        id: deskPlate
                        x: -400; y: plates.worldY + 780
                        width: 1800; height: 780
                        source: stageLoader.item ? stageLoader.item.asset("render/desk_bg_wide.png") : ""
                        sourceSize.width: Math.ceil(1800 * (stageHost.texScale > 0 ? stageHost.texScale : 2))
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }
                    Rectangle {
                        x: -400; width: 1800; height: 780
                        color: "#000000"
                        opacity: stageLoader.item ? stageLoader.item.sideDim : 0
                    }
                }
            }

            // top and bottom are cut at the stage; left and right the stage spills onto the wide room
            Item {
                id: stageClip
                y: stageHost.sy
                width: parent.width; height: stageHost.sh
                clip: true
                // the room is built and its pictures decode off the UI thread (opening it used to freeze
                // the window ~1 s): it fades in once its wall is ready instead of popping in piece by piece
                // the lights come on every time the room is entered, not only the first: a room kept
                // built from the last visit would otherwise just be there the moment the view shows
                opacity: root.lit && stageLoader.item && stageLoader.item.firstPaintReady ? 1 : 0
                onOpacityChanged: if (root.perfT0 > 0 && (opacity === 0 || opacity === 1)) root.perf("room opacity " + opacity + (opacity === 1 && stageLoader.item ? ", still loading " + stageLoader.item.loadingImages() : ""))
                Behavior on opacity { enabled: !root.liteMode; NumberAnimation { duration: 480; easing.type: Easing.InOutSine } }
            Loader {
                id: stageLoader
                asynchronous: true
                // stays built while the view lives (the shell drops the whole view 30 s after it closes),
                // so opening it again within that time costs nothing
                // waits for the screen scale too, so its pictures are not decoded at 2x and then again
                active: root.assetsReady && stageHost.fitScale > 0
                // where the pictures live is handed over while the room is built in the background:
                // set after it is built, every image of the room reloaded at once (a ~150 ms freeze)
                function load() {
                    setSource("MixtapeStage.qml", {
                        assetBase: root.assetBase, assetExt: root.assetExt, apiUrl: root.apiUrl,
                        userEmail: root.userEmail, profileName: root.profileName,
                        accentColor: root.accentColor, lite: root.liteMode, ownEdges: false,
                        texScale: stageHost.texScale > 0 ? stageHost.texScale : 2
                    });
                }
                onActiveChanged: { root.perf("stage active " + active); if (active) load() }
                Component.onCompleted: if (active) load()
                width: 1000
                height: 780
                x: stageHost.sx
                transformOrigin: Item.TopLeft
                scale: stageHost.fitScale
                onLoaded: {
                    root.perf("stage loaded tex " + stageHost.texScale + " fit " + stageHost.fitScale.toFixed(2) + " dpr " + Screen.devicePixelRatio);
                    item.assetExt = Qt.binding(function() { return root.assetExt; });
                    item.assetBase = Qt.binding(function() { return root.assetBase; });
                    item.apiUrl = Qt.binding(function() { return root.apiUrl; });
                    item.accentColor = Qt.binding(function() { return root.accentColor; });
                    item.lite = Qt.binding(function() { return root.liteMode; });
                    item.ownEdges = false;
                    item.texScale = Qt.binding(function() { return stageHost.texScale > 0 ? stageHost.texScale : 2; });
                    item.spillX = Qt.binding(function() { return wideRoom.plateReady; });
                    item.userName = Qt.binding(function() { return root.userName; });
                    item.userEmail = Qt.binding(function() { return root.userEmail; });
                    item.profileName = Qt.binding(function() { return root.profileName; });
                    item.realFriends = Qt.binding(function() { return root.friendsList; });
                    item.realLocalTracks = Qt.binding(function() { return root.localTracks; });
                    item.active = Qt.binding(function() { return root.isOpen; });
                    item.inboxChanged.connect(function(n, col) { root.inboxChanged(n, col); });
                    item.seekLockChanged.connect(function(lk) { root.seekLockChanged(lk); });
                    item.closeRequested.connect(function() { root.close(); });
                    // a slip done with typing hands the keys back to the room (Space, Esc)
                    item.focusBack.connect(function() { root.forceActiveFocus(); });
                    root.activateStage();
                    root.perf("stage wired");
                }
            }
            }

            // Film grain and the vignette over the whole window, not just the stage, so the light
            // falls off at the window's edges and the grain runs on past the stage. Same textures
            // and strength as the stage's own (it hands them over through ownEdges).
            Item {
                id: edgeFx
                visible: stageLoader.status === Loader.Ready
                width: stageHost.width / stageHost.fitScale
                height: stageHost.height / stageHost.fitScale
                scale: stageHost.fitScale
                transformOrigin: Item.TopLeft
                clip: true
                Image {
                    id: fxGrain
                    x: -64; y: -64
                    width: parent.width + 128; height: parent.height + 128
                    source: stageLoader.item ? stageLoader.item.asset("tex/grain.png") : ""
                    fillMode: Image.Tile
                    opacity: 0.05
                    smooth: false
                }
                Timer {
                    interval: 90; repeat: true
                    running: edgeFx.visible && root.visible && !root.liteMode
                    onTriggered: { fxGrain.x = -Math.floor(Math.random() * 64); fxGrain.y = -Math.floor(Math.random() * 64); }
                }
                Image {
                    anchors.fill: parent
                    source: stageLoader.item ? stageLoader.item.asset("tex/vignette.png") : ""
                    smooth: true
                }
            }
        }

        // ---- first open: the room's pictures come down once (~9.6 MB) ----
        // Already in the room: its desk under the lamp and the Nutsty blank tape lying on it, both
        // the same Blender renders as the room (shipped small in assets/mixtape/). While the pack
        // comes down the tape's two hubs turn; the notes beside it are handwritten like every note
        // on the room's desk. Nothing here is drawn flat, so nothing switches look when it arrives.
        Item {
            id: dlScene
            anchors.fill: parent
            visible: !root.assetsReady
            readonly property real frac: Math.max(0, Math.min(1, root.assetProgress / 100))
            readonly property bool busy: root.assetState === "downloading" || root.assetState === "extracting"
            property real spin: 0
            // the desk covers the window (no letterbox here); the tape lies on it at the room's scale
            readonly property real cover: Math.max(width / 1000, height / 780)
            readonly property real tapeW: Math.min(556 * cover * 0.92, width * 0.54, (height - 250) * 1112 / 712)

            FontLoader { id: dlHand; source: Qt.resolvedUrl("../assets/fonts/BadScript-Regular.ttf") }
            readonly property string handFace: dlHand.status === FontLoader.Ready ? dlHand.name : "Bad Script"

            FrameAnimation {
                running: dlScene.visible && dlScene.busy && !root.liteMode
                // the take-up reel runs a little faster than the full one, as on a real deck
                onTriggered: dlScene.spin = (dlScene.spin + frameTime * 150) % 3600
            }

            Image {
                anchors.centerIn: parent
                width: 1000 * dlScene.cover
                height: 780 * dlScene.cover
                source: Qt.resolvedUrl("../assets/mixtape/dl-desk.webp")
                smooth: true
                asynchronous: true
            }
            // the lamp's pool stays on the tape; the room falls into shadow toward the window's edges
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.03, 0.02, 0.55) }
                    GradientStop { position: 0.35; color: Qt.rgba(0.05, 0.03, 0.02, 0.12) }
                    GradientStop { position: 0.62; color: Qt.rgba(0.05, 0.03, 0.02, 0.30) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.03, 0.02, 0.86) }
                }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.03, 0.02, 0.55) }
                    GradientStop { position: 0.3; color: Qt.rgba(0.05, 0.03, 0.02, 0.0) }
                    GradientStop { position: 0.7; color: Qt.rgba(0.05, 0.03, 0.02, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.03, 0.02, 0.55) }
                }
            }

            // the tape, as it lies on the record desk, with its own contact shadow from the render
            Item {
                id: dlTape
                width: dlScene.tapeW
                height: width * 712 / 1112
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(parent.height * 0.44 - height / 2)
                rotation: -3
                readonly property real k: width / 1112
                Image {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("../assets/mixtape/dl-cassette.webp")
                    smooth: true
                    mipmap: true
                    asynchronous: true
                }
                Repeater {
                    model: [{ src: "dl-hub-l.webp", x: 249, rate: 0.82 }, { src: "dl-hub-r.webp", x: 640, rate: 1.0 }]
                    Image {
                        x: modelData.x * dlTape.k
                        y: 208 * dlTape.k
                        width: 171 * dlTape.k
                        height: width
                        source: Qt.resolvedUrl("../assets/mixtape/" + modelData.src)
                        smooth: true
                        mipmap: true
                        antialiasing: true
                        rotation: dlScene.spin * modelData.rate
                    }
                }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: dlTape.y + dlTape.height + 6
                width: Math.min(560, parent.width - 64)
                spacing: 6

                Text {
                    id: dlTitle
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.assetState === "error"
                        ? I18n.tr("Chưa bày được góc phòng Mixtape", "Couldn't set up the Mixtape room")
                        : root.assetState === "cancelled"
                            ? I18n.tr("Góc phòng Mixtape cần tải một lần", "The Mixtape room downloads once")
                            : root.assetState === "extracting"
                                ? I18n.tr("Đang bày kệ gỗ và hộp băng…", "Setting out the shelf and the cases…")
                                : dlScene.busy
                                    ? I18n.tr("Đang cuộn băng vào kệ…", "Winding your mixtape shelf…")
                                    : I18n.tr("Góc phòng Mixtape cần tải một lần", "The Mixtape room downloads once")
                    font.family: dlScene.handFace
                    font.pixelSize: 34
                    color: "#f4ecdf"
                    layer.enabled: !root.liteMode
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#000000"; shadowOpacity: 0.7; shadowBlur: 0.5; shadowVerticalOffset: 2 }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                        if (root.assetState === "error")
                            return I18n.tr("Chưa tải được. Kiểm tra lại kết nối mạng rồi thử lại nhé.", "That didn't come through. Check your connection and try again.");
                        if (dlScene.busy) {
                            var pct = Math.round(root.assetProgress) + "%";
                            if (root.bytesTotal > 0 && root.assetState === "downloading") {
                                // megabytes as the copy above counts them (10^6), with the locale's decimal mark
                                var mbDone = I18n.tr((root.bytesDone / 1e6).toFixed(1).replace(".", ","), (root.bytesDone / 1e6).toFixed(1));
                                var mbTot = I18n.tr((root.bytesTotal / 1e6).toFixed(1).replace(".", ","), (root.bytesTotal / 1e6).toFixed(1));
                                return pct + "   ·   " + mbDone + " / " + mbTot + " MB   ·   " + I18n.tr("chỉ tải một lần", "only this once");
                            }
                            return pct + "   ·   " + I18n.tr("chỉ tải một lần", "only this once");
                        }
                        return I18n.tr("Ảnh của căn phòng tải riêng, chừng 10 MB, để bộ cài Nutsty luôn nhẹ.",
                                       "The room's pictures come separately, about 10 MB, so Nutsty itself stays light.");
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.features: { "tnum": 1 }
                    color: Qt.rgba(0.96, 0.92, 0.86, 0.66)
                }

                // the one action, written like the room's slip actions: underlined while pointed at
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: actLabel.implicitWidth + 24
                    height: 44
                    Text {
                        id: actLabel
                        anchors.centerIn: parent
                        text: dlScene.busy
                            ? I18n.tr("dừng lại", "stop")
                            : (root.assetState === "error"
                                ? I18n.tr("thử tải lại", "try again")
                                : I18n.tr("tải về · chừng 10 MB", "download · about 10 MB"))
                        font.family: dlScene.handFace
                        font.pixelSize: 22
                        font.underline: actMa.containsMouse
                        color: dlScene.busy
                            ? Qt.rgba(0.96, 0.92, 0.86, actMa.containsMouse ? 0.95 : 0.7)
                            : Qt.lighter(root.accentColor, 1.12)
                    }
                    MouseArea {
                        id: actMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (dlScene.busy) root.cancelAssetDownload();
                            else root.startAssetDownload();
                        }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: actLabel.text
                }
            }
        }

        // The window's frame band carries on around the room, without its notch: the way back is a
        // torn strip of masking tape stuck near the top, written on in pencil, the same tape that
        // holds things to the room's wall. Pointed at, it lifts a little off the surface. Esc
        // does the same.
        WindowFrameNotches {
            id: roomFrame
            anchors.fill: parent
            centerContentWidth: 0
            cornerRadius: root.cornerRadius > 0 ? root.cornerRadius - band : 12
            fillColor: Qt.rgba(0.04, 0.03, 0.02, 0.62)
            hairlineColor: Qt.rgba(1, 0.95, 0.88, 0.11)
        }
        Item {
            id: exitBtn
            width: 180
            height: 46
            x: Math.round((parent.width - width) / 2)
            // stuck just inside the window's frame band, never over it
            y: roomFrame.band + (exitHover.hovered ? 9 : 12)
            rotation: exitHover.hovered ? -0.6 : -2.4
            scale: exitHover.hovered ? 1.04 : 1.0
            Behavior on y { enabled: !root.liteMode; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on rotation { enabled: !root.liteMode; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { enabled: !root.liteMode; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Về Nutsty", "Back to Nutsty")

            FontLoader { id: exitHand; source: Qt.resolvedUrl("../assets/fonts/BadScript-Regular.ttf") }
            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../assets/mixtape/exit-tape.webp")
                smooth: true
                mipmap: true
                // stuck flat it barely shadows; lifted, the shadow opens up
                layer.enabled: !root.liteMode
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: exitHover.hovered ? 0.55 : 0.38
                    shadowBlur: exitHover.hovered ? 0.5 : 0.25
                    shadowVerticalOffset: exitHover.hovered ? 5 : 2
                    shadowHorizontalOffset: 1
                }
            }
            Row {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 3
                spacing: 6
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("../assets/icons/go-previous-symbolic.svg")
                    iconSize: 13
                    color: "#3b2b1d"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("về Nutsty", "back to Nutsty")
                    font.family: exitHand.status === FontLoader.Ready ? exitHand.name : "Bad Script"
                    font.pixelSize: 18
                    color: "#3b2b1d"
                }
            }
            HoverHandler { id: exitHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.close() }
        }
        // pointing at the way out mid-tape: a pencilled promise that the tape keeps its place
        Text {
            readonly property var st: stageLoader.item
            readonly property bool midTape: st !== null && st.mode === "listen" && st.realTape && !st.finished
                                            && (st.trackIdx > 0 || st.pos > 3)
            anchors.horizontalCenter: exitBtn.horizontalCenter
            y: exitBtn.y + exitBtn.height + 2
            rotation: -1.5
            opacity: midTape && exitHover.hovered ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { enabled: !root.liteMode; NumberAnimation { duration: 180 } }
            text: midTape ? I18n.tr("băng sẽ đợi bạn ở bài " + (st.trackIdx + 1), "the tape will wait at song " + (st.trackIdx + 1)) : ""
            font.family: exitHand.status === FontLoader.Ready ? exitHand.name : "Bad Script"
            font.pixelSize: 16
            color: Qt.rgba(0.96, 0.92, 0.85, 0.9)
            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.45)
        }
    }

    Rectangle {
        id: frameMask
        anchors.fill: parent
        radius: root.cornerRadius
        visible: false
        layer.enabled: true
    }
}
