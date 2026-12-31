pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../../components" as Shared

Item {
    id: view
    required property var host
    readonly property bool active: host.page === 1 && !host.opened && host.active
    readonly property var results: search.text.trim() ? custom : host.discovery

    SongResults {
        id: custom
        host: view.host
        query: search.text.trim()
        wanted: view.active
    }
    Text {
        id: title
        x: 20
        y: 10
        text: Shared.I18n.tr("Tìm kiếm", "Search")
        color: "white"
        font.family: "Inter"
        font.bold: true
        font.pixelSize: 28 * view.host.textScale
    }
    TextField {
        id: search
        objectName: "musicQuery"
        x: 18
        y: title.y + title.height + 14
        width: parent.width - 36
        height: 50
        leftPadding: 16
        rightPadding: 14
        maximumLength: 120
        placeholderText: Shared.I18n.tr("Bài hát, nghệ sĩ", "Songs, artists")
        placeholderTextColor: "#a6a6ae"
        color: "white"
        font.family: "Inter"
        font.pixelSize: 16
        inputMethodHints: Qt.ImhNoPredictiveText
        background: Rectangle { radius: 25; color: Qt.rgba(1, 1, 1, 0.085) }
        onAccepted: Qt.inputMethod.hide()
        onTextChanged: list.positionViewAtBeginning()
    }
    Text {
        id: source
        x: 20
        y: search.y + search.height + 16
        text: "YouTube Music"
        font.family: "Inter"
        font.pixelSize: 16
        font.bold: true
        color: "#c4c4ca"
    }
    ListView {
        id: list
        objectName: "musicResults"
        anchors.top: source.bottom
        anchors.topMargin: 8
        anchors.bottom: parent.bottom
        x: 18
        width: parent.width - 36
        clip: true
        bottomMargin: view.host.miniSpace
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 0
        onMovementStarted: Qt.inputMethod.hide()
        model: view.results.loading ? Math.max(0, Math.ceil(height / 64)) : view.results.songs.length
        delegate: OnlineSong {
            required property int index
            width: list.width
            host: view.host
            order: index
            song: view.results.songs[index] ?? null
            exposed: view.active && y + height > list.contentY
                     && y < list.contentY + list.height - view.host.miniSpace
        }
    }
    Button {
        anchors.centerIn: list
        visible: !view.results.loading && !list.count
        flat: true
        text: view.results.failed ? Shared.I18n.tr("Không tải được. Thử lại", "Couldn’t load. Retry")
                                  : Shared.I18n.tr("Không tìm thấy bài hát", "No songs found")
        enabled: view.results.failed
        palette.buttonText: "white"
        onClicked: view.results.retry()
    }
}
