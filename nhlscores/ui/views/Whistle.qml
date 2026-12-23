import QtQuick
import QtQuick.Shapes

// Referee's whistle, shown next to the clock while play is stopped.
Item {
    id: whistle
    property int size: 10              // height; the whistle is wider than tall
    property color color: Theme.text
    implicitWidth: Math.round(size * 1.6)
    implicitHeight: size
    Shape {
        width: 32; height: 20
        scale: whistle.size / 20
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: whistle.color
            fillRule: ShapePath.OddEvenFill
            // Round body and mouthpiece in one outline, then the hole.
            PathSvg { path: "M 10 2 H 32 V 9 H 18.6 A 9 9 0 1 1 10 2 Z M 10 7.5 A 3.5 3.5 0 1 0 10 14.5 A 3.5 3.5 0 1 0 10 7.5 Z" }
        }
    }
}
