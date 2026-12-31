pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: request
    required property var host
    property int token: 0
    readonly property bool pending: token !== 0
    signal finished(string data)

    function cancel() {
        if (!token) return
        host.bridge.catalogRequest(token, "cancel", "")
        token = 0
    }
    function send(kind, value) {
        cancel()
        token = ++host.serial
        host.bridge.catalogRequest(token, kind, value)
    }
    Component.onDestruction: if (host && host.bridge) cancel()
    Connections {
        target: request.host.bridge
        enabled: request.pending
        function onCatalogReply(id, data) {
            if (id !== request.token) return
            request.token = 0
            request.finished(data)
        }
    }
}
