import QtQuick
import QtQuick.Controls
import "."
import "notch_status_logic.js" as Status
import "quality_label.js" as QualityLabel

// "HI-RES" (24-bit or above 48 kHz) or "LOSSLESS" (CD quality) in the center notch while a song
// plays lossless from Tidal (#16). Just the word, quiet white like the codec label under the
// player; the full quality is in its tooltip. It fades up when a lossless song starts.
Item {
    id: badge
    property var specs: null
    property color accentColor: Theme.accent
    property bool liteMode: false
    property bool playing: true
    readonly property string tier: Status.hiResTier(specs)

    implicitWidth: word.implicitWidth + 8
    implicitHeight: 24
    Accessible.role: Accessible.StaticText
    Accessible.name: word.text

    HoverHandler { id: hover }

    Text {
        id: word
        anchors.centerIn: parent
        text: badge.tier === "hires" ? "HI-RES" : "LOSSLESS"
        color: Qt.rgba(1, 1, 1, hover.hovered ? 1 : 0.92)
        Behavior on color { ColorAnimation { duration: 140 } }
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Medium
        font.letterSpacing: 0.6
        opacity: 0
    }

    onTierChanged: {
        if (tier === "") return;
        if (liteMode) { word.opacity = 1; return; }
        fadeIn.restart();
    }
    Component.onCompleted: if (tier !== "") word.opacity = 1
    NumberAnimation { id: fadeIn; target: word; property: "opacity"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }

    ToolTip {
        visible: hover.hovered
        delay: 400
        text: I18n.tr("Đang phát từ Tidal: ", "Playing from Tidal: ") + QualityLabel.formatQualityLabel(badge.specs, I18n.tr)
    }
}
