pragma ComponentBehavior: Bound
import QtQuick
import "../../components" as Shared

Item {
    id: row
    required property var host
    required property var song
    required property bool exposed
    required property int order
    readonly property bool fetching: !song || (!!song.art && !art.settled)
    readonly property real zoom: Math.min(1.3, host.textScale)
    property real wave: 0
    property real reveal: 0
    height: Math.max(64, 50 * zoom)
    Accessible.role: Accessible.Button
    Accessible.name: song ? song.title + " · " + (song.artist || "") + " · YouTube Music" : ""
    Accessible.onPressAction: if (song) host.openMusic(song.id)

    function resetCover() {
        art.cancel()
        delay.stop()
        art.source = ""
        art.settled = false
        appear.stop()
        reveal = 0
        if (exposed && song && song.art) delay.start()
    }
    onSongChanged: Qt.callLater(resetCover)
    onExposedChanged: {
        if (!exposed) {
            delay.stop()
            art.cancel()
        } else if (song && song.art && !art.settled) delay.start()
    }
    Timer {
        id: delay
        interval: 80
        onTriggered: if (row.exposed && row.song && row.song.art)
                         art.send("art", row.song.art)
    }
    CatalogRequest {
        id: art
        host: row.host
        property string source: ""
        property bool settled: false
        onFinished: data => {
            source = data
            if (!data) settled = true
        }
    }
    SequentialAnimation on wave {
        running: row.exposed && row.fetching
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 800 }
        PauseAnimation { duration: 250 }
    }
    readonly property real pulse: Math.pow(Math.sin(Math.PI * (wave - order * 0.09)), 4)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 48
        height: 48
        radius: 10
        color: "white"
        visible: row.fetching
        opacity: 0.09 + row.pulse * 0.13
        scale: 1 + row.pulse * 0.04
    }
    Shared.RoundedImage {
        width: 48
        height: width
        anchors.verticalCenter: parent.verticalCenter
        source: art.source
        sourceSize: Qt.size(144, 144)
        radius: 10
        fallbackIcon: Qt.resolvedUrl("../../assets/icons/audio-only-symbolic.svg")
        visible: !row.fetching
        opacity: status === Image.Ready ? Math.min(1, row.reveal) : 1
        scale: status === Image.Ready ? 0.86 + 0.14 * row.reveal : 1
        anchors.verticalCenterOffset: status === Image.Ready ? (1 - row.reveal) * 9 : 0
        onStatusChanged: {
            if (status === Image.Ready || status === Image.Error) art.settled = true
            if (status === Image.Ready) appear.restart()
        }
    }
    NumberAnimation {
        id: appear
        target: row
        property: "reveal"
        from: 0
        to: 1
        duration: 300
        easing.type: Easing.OutBack
    }
    Column {
        x: 61
        width: parent.width - x - 34
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7
        visible: !row.song
        opacity: 0.1 + 0.12 * row.pulse
        Rectangle { width: parent.width * (0.62 + row.order % 3 * 0.1); height: 13; radius: 6 }
        Rectangle { width: parent.width * 0.42; height: 10; radius: 5 }
    }
    Column {
        x: 61
        width: parent.width - x - 34
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        visible: !!row.song
        Text {
            width: parent.width
            text: row.song?.title ?? ""
            textFormat: Text.PlainText
            font.family: "Inter"
            font.bold: true
            font.pixelSize: 15 * row.zoom
            elide: Text.ElideRight
            color: "white"
        }
        Text {
            width: parent.width
            text: row.song?.artist || "YouTube Music"
            textFormat: Text.PlainText
            font.family: "Inter"
            font.pixelSize: 13 * row.zoom
            elide: Text.ElideRight
            color: "#aaaab3"
        }
    }
    Shared.AppIcon {
        visible: !!row.song
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        source: Qt.resolvedUrl("../../assets/icons/media-playback-start-symbolic.svg")
        iconSize: 18
        color: "#d5d6dd"
    }
    TapHandler {
        id: press
        enabled: row.exposed && !!row.song
        onTapped: row.host.openMusic(row.song.id)
    }
    opacity: press.pressed ? 0.65 : 1
}
