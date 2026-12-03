pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

Item {
    id: ring

    // Fraction in [0.0, 1.0] to draw along the ring arc
    property real value: 0.0
    property real strokeWidth: Math.max(2.5, Math.min(width, height) * 0.14)
    property color ringColor: Kirigami.Theme.positiveTextColor
    property color trackColor: Qt.rgba(
        Kirigami.Theme.textColor.r,
        Kirigami.Theme.textColor.g,
        Kirigami.Theme.textColor.b,
        0.16
    )
    property string centerText: ""
    property string centerSubText: ""
    property real centerPixelSize: Math.max(8, Math.round(Math.min(width, height) * 0.27))

    readonly property real clampedValue: Math.max(0.0, Math.min(1.0, isNaN(value) ? 0.0 : value))
    readonly property real radius: Math.max(2, Math.min(width, height) / 2 - strokeWidth / 2 - 0.5)

    implicitWidth: 26
    implicitHeight: 26

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: false

        // Background track ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.trackColor
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.FlatCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: 0
                sweepAngle: 360
            }
        }

        // Foreground active arc starting at 12 o'clock (-90 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.clampedValue > 0.002 ? ring.ringColor : "transparent"
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: -90
                sweepAngle: ring.clampedValue >= 0.999 ? 359.99 : (360.0 * ring.clampedValue)
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 0
        visible: ring.centerText.length > 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.centerText
            color: Kirigami.Theme.textColor
            font.pixelSize: ring.centerPixelSize
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ring.centerSubText.length > 0
            text: ring.centerSubText
            color: Kirigami.Theme.disabledTextColor
            font.pixelSize: Math.max(7, Math.round(ring.centerPixelSize * 0.68))
            renderType: Text.NativeRendering
        }
    }
}
