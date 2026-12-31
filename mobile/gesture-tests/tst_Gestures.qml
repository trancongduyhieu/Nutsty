import QtQuick
import QtTest
import "../android"

TestCase {
    name: "MobileGestures"
    when: windowShown && app.visible

    Main {
        id: app
        width: 390
        height: 760
        bridge: QtObject {
            property var playback: ({ index: 0, playing: false, liked: false, duration: 100, position: 0 })
            property var screen: ({ top: 24, bottom: 20 })
            signal catalogReply(int token, string data)
            function catalogRequest(token, kind, value) {}
            signal back(int phase, real amount)
            function command(action, value) {}
        }
    }

    function init() {
        app.page = 0
        wait(350)
    }

    function test_rail() {
        const y = app.height - app.bottomInset - 30
        const target = app.contentItem
        mousePress(target, 60, y)
        mouseMove(target, 120, y, 40)
        mouseMove(target, 322, y, 80)
        compare(app.page, 0)
        mouseMove(target, 60, y, 80)
        mouseRelease(target, 60, y)
        compare(app.page, 0)
        mouseDrag(target, 60, y, 260, 0, Qt.LeftButton, Qt.NoModifier, 24)
        tryCompare(app, "page", 3)
        wait(450)
        compare(app.page, 3)
        mouseClick(target, 145, y)
        tryCompare(app, "page", 1)
    }

    function test_playerDragCancel() {
        app.opened = true
        wait(650)
        const target = app.contentItem
        mousePress(target, 180, 140)
        mouseMove(target, 180, 210, 20)
        mouseMove(target, 180, 500, 140)
        mouseMove(target, 180, 155, 140)
        mouseRelease(target, 180, 155)
        wait(500)
        verify(app.opened)
        compare(app.page, 0)
        app.goBack()
        wait(600)
    }

    function test_pages() {
        mouseDrag(app.contentItem, 180, 470, 5, -200, Qt.LeftButton, Qt.NoModifier, 24)
        const feed = findChild(app.contentItem, "homeFeed")
        tryCompare(feed, "moving", false)
        const scrolled = feed.contentY
        verify(scrolled > 0)
        compare(app.page, 0)
        mousePress(app.contentItem, 330, 345)
        for (let i = 1; i <= 18; ++i)
            mouseMove(app.contentItem, 330 - 16 * i, 345, 12)
        mouseRelease(app.contentItem, 42, 345)
        tryCompare(app, "page", 1)
        wait(350)
        app.goBack()
        tryCompare(app, "page", 0)
        wait(350)
        compare(app.page, 0)
        fuzzyCompare(feed.contentY, scrolled, 1)
    }
}
