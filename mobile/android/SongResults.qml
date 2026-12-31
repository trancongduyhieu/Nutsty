pragma ComponentBehavior: Bound
import QtQuick

CatalogRequest {
    id: results
    required property string query
    required property bool wanted
    property var songs: []
    property bool failed: false
    property bool loaded: false
    readonly property bool loading: !loaded && !failed
    function schedule() {
        debounce.stop()
        if (wanted && query && loading && !pending) debounce.start()
    }
    onWantedChanged: {
        if (!wanted) cancel()
        schedule()
    }
    onQueryChanged: {
        cancel()
        songs = []
        failed = false
        loaded = false
        schedule()
    }
    function retry() {
        failed = false
        schedule()
    }
    Component.onCompleted: schedule()
    Timer {
        id: debounce
        interval: 320
        onTriggered: results.send("songs", results.query)
    }
    onFinished: data => {
        failed = !data
        if (data) {
            songs = JSON.parse(data)
            loaded = true
        }
    }
}
