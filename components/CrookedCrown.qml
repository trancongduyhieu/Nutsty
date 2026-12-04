import QtQuick
import QtQuick.Shapes

// The mascot's golden crown, drawn as a shape so it can drop onto words and pictures.
// Give it a width; the height follows. Tilt it with `rotation` around the bottom edge.
Shape {
    id: root
    height: width * 0.72
    transformOrigin: Item.Bottom
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: "#DEB06C"
        strokeColor: "#2A1D0E"
        strokeWidth: Math.max(2, root.width * 0.045)
        joinStyle: ShapePath.RoundJoin
        scale: Qt.size(root.width / 100, root.height / 72)
        PathSvg { path: "M10 66 L6 20 L30 40 L50 8 L70 40 L94 20 L90 66 Z" }
    }
    ShapePath {
        fillColor: "#DEB06C"
        strokeColor: "#2A1D0E"
        strokeWidth: Math.max(2, root.width * 0.045)
        scale: Qt.size(root.width / 100, root.height / 72)
        PathSvg { path: "M0 20 a6 6 0 1 0 12 0 a6 6 0 1 0 -12 0 M44 8 a6 6 0 1 0 12 0 a6 6 0 1 0 -12 0 M88 20 a6 6 0 1 0 12 0 a6 6 0 1 0 -12 0" }
    }
}
