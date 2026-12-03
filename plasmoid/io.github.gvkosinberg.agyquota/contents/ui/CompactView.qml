pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

Item {
    id: compactRoot

    required property var mainRoot

    readonly property bool isVertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property string panelStyle: Plasmoid.configuration.panelStyle || "rings"
    readonly property bool showGeminiIcon: Plasmoid.configuration.showGeminiIcon !== false
    readonly property bool isTightHorizontal: !isVertical && height > 0 && height < 34
    readonly property url geminiIconUrl: Qt.resolvedUrl("../images/gemini-sparkle.svg")

    // Tell the Plasma panel exactly how much space we need
    Layout.minimumWidth: isVertical
        ? Kirigami.Units.iconSizes.small
        : Math.max(48, (mainRoot.hasData ? contentRow.implicitWidth : loadingRow.implicitWidth) + 14)
    Layout.preferredWidth: isVertical
        ? -1
        : Math.max(48, (mainRoot.hasData ? contentRow.implicitWidth : loadingRow.implicitWidth) + 14)
    Layout.minimumHeight: isVertical
        ? Math.max(48, (mainRoot.hasData ? contentCol.implicitHeight : loadingRow.implicitHeight) + 14)
        : Kirigami.Units.iconSizes.small
    Layout.preferredHeight: isVertical
        ? Math.max(48, (mainRoot.hasData ? contentCol.implicitHeight : loadingRow.implicitHeight) + 14)
        : -1

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Kirigami.Units.cornerRadius
        color: mouseArea.containsMouse
            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
            : "transparent"
        Behavior on color {
            ColorAnimation { duration: 120 }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.MiddleButton) {
                compactRoot.mainRoot.triggerRefresh()
            } else {
                compactRoot.mainRoot.expanded = !compactRoot.mainRoot.expanded
            }
        }
    }

    // Loading / no-data placeholder
    RowLayout {
        id: loadingRow
        visible: !compactRoot.mainRoot.hasData
        anchors.centerIn: parent
        spacing: 5

        Image {
            visible: compactRoot.showGeminiIcon
            Layout.preferredWidth: Math.max(14, Math.min(20, (compactRoot.height > 0 ? compactRoot.height : 36) - 12))
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
            source: compactRoot.geminiIconUrl
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }

        QuotaRing {
            Layout.preferredWidth: Math.max(16, Math.min(22, (compactRoot.height > 0 ? compactRoot.height : 36) - 8))
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
            value: 0.0
            ringColor: Kirigami.Theme.disabledTextColor
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            visible: !compactRoot.isVertical
            text: compactRoot.mainRoot.isRefreshing ? "…" : "--%"
            color: Kirigami.Theme.disabledTextColor
            font.pixelSize: Math.max(10, Kirigami.Theme.smallFont.pixelSize)
            renderType: Text.NativeRendering
        }
    }

    // HORIZONTAL PANEL LAYOUT
    RowLayout {
        id: contentRow
        visible: compactRoot.mainRoot.hasData && !compactRoot.isVertical
        anchors.centerIn: parent
        spacing: compactRoot.panelStyle === "bars" ? 8 : 9
        opacity: compactRoot.mainRoot.isOk ? 1.0 : 0.72

        // Crisp Gemini sparkle logo for instant provider identification
        Image {
            visible: compactRoot.showGeminiIcon
            readonly property real iconSize: Math.max(14, Math.min(20, (compactRoot.height > 0 ? compactRoot.height : 36) - 12))
            Layout.preferredWidth: iconSize
            Layout.preferredHeight: iconSize
            Layout.alignment: Qt.AlignVCenter
            source: compactRoot.geminiIconUrl
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }

        // MODE 1 & 3: Rings + % (or Compact rings)
        Repeater {
            model: compactRoot.panelStyle !== "bars" ? compactRoot.mainRoot.panelBuckets : []

            delegate: RowLayout {
                id: ringDelegate
                required property var modelData
                spacing: 5

                readonly property real ringDiameter: {
                    const h = compactRoot.height > 0 ? compactRoot.height : 36
                    return Math.max(18, Math.min(28, h - 6))
                }
                readonly property color statusColor: compactRoot.mainRoot.colorForRemaining(modelData.remainingPercent)

                QuotaRing {
                    Layout.preferredWidth: ringDelegate.ringDiameter
                    Layout.preferredHeight: ringDelegate.ringDiameter
                    Layout.alignment: Qt.AlignVCenter
                    value: ringDelegate.modelData.displayFraction
                    ringColor: ringDelegate.statusColor
                    strokeWidth: Math.max(2.4, ringDelegate.ringDiameter * 0.14)
                    centerText: compactRoot.panelStyle === "compact"
                        ? ringDelegate.modelData.shortLabel
                        : ""
                    centerPixelSize: Math.max(7, Math.round(ringDelegate.ringDiameter * 0.30))
                }

                // Stacked label + % (for normal/tall panels >= 34px)
                Column {
                    visible: compactRoot.panelStyle === "rings" && !compactRoot.isTightHorizontal
                    Layout.alignment: Qt.AlignVCenter
                    spacing: -1

                    Text {
                        text: ringDelegate.modelData.panelTag
                        color: Kirigami.Theme.disabledTextColor
                        font.pixelSize: Math.max(8, Math.round(Kirigami.Theme.smallFont.pixelSize * 0.82))
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }

                    Text {
                        text: ringDelegate.modelData.displayPercent + "%"
                        color: Kirigami.Theme.textColor
                        font.pixelSize: Math.max(10, Math.round(Kirigami.Theme.defaultFont.pixelSize * 0.88))
                        font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                    }
                }

                // Single-line compact text (for slim panels < 34px)
                Text {
                    visible: compactRoot.panelStyle === "rings" && compactRoot.isTightHorizontal
                    Layout.alignment: Qt.AlignVCenter
                    text: ringDelegate.modelData.panelTag + " " + ringDelegate.modelData.displayPercent + "%"
                    color: Kirigami.Theme.textColor
                    font.pixelSize: Math.max(9, Math.round(Kirigami.Theme.smallFont.pixelSize * 0.95))
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }
            }
        }

        // MODE 2: Stacked Progress Bars + %
        GridLayout {
            visible: compactRoot.panelStyle === "bars"
            columns: compactRoot.mainRoot.panelBuckets.length > 2 ? 2 : 1
            rowSpacing: 3
            columnSpacing: 10

            Repeater {
                model: compactRoot.panelStyle === "bars" ? compactRoot.mainRoot.panelBuckets : []

                delegate: RowLayout {
                    id: barDelegate
                    required property var modelData
                    spacing: 5

                    readonly property color statusColor: compactRoot.mainRoot.colorForRemaining(modelData.remainingPercent)

                    Text {
                        Layout.preferredWidth: barDelegate.modelData.panelTag.length > 2 ? 32 : 18
                        text: barDelegate.modelData.panelTag
                        color: Kirigami.Theme.disabledTextColor
                        font.pixelSize: Math.max(8, Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85))
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }

                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 6
                        Layout.alignment: Qt.AlignVCenter
                        radius: 3
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)

                        Rectangle {
                            width: Math.max(barDelegate.modelData.displayFraction > 0.01 ? 4 : 0, Math.round(parent.width * barDelegate.modelData.displayFraction))
                            height: parent.height
                            radius: parent.radius
                            color: barDelegate.statusColor
                        }
                    }

                    Text {
                        Layout.preferredWidth: 30
                        horizontalAlignment: Text.AlignRight
                        text: barDelegate.modelData.displayPercent + "%"
                        color: Kirigami.Theme.textColor
                        font.pixelSize: Math.max(9, Math.round(Kirigami.Theme.smallFont.pixelSize * 0.95))
                        font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                    }
                }
            }
        }

        // Small amber indicator dot when showing cached/stale data
        Rectangle {
            visible: compactRoot.mainRoot.hasData && !compactRoot.mainRoot.isOk
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            Layout.alignment: Qt.AlignTop
            radius: 3
            color: Kirigami.Theme.neutralTextColor
        }
    }

    // VERTICAL PANEL LAYOUT
    ColumnLayout {
        id: contentCol
        visible: compactRoot.mainRoot.hasData && compactRoot.isVertical
        anchors.centerIn: parent
        spacing: 6
        opacity: compactRoot.mainRoot.isOk ? 1.0 : 0.72

        Image {
            visible: compactRoot.showGeminiIcon
            readonly property real iconSize: Math.max(16, Math.min(22, (compactRoot.width > 0 ? compactRoot.width : 36) - 12))
            Layout.preferredWidth: iconSize
            Layout.preferredHeight: iconSize
            Layout.alignment: Qt.AlignHCenter
            source: compactRoot.geminiIconUrl
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }

        Repeater {
            model: compactRoot.isVertical ? compactRoot.mainRoot.panelBuckets : []

            delegate: ColumnLayout {
                id: vDelegate
                required property var modelData
                Layout.alignment: Qt.AlignHCenter
                spacing: 2

                readonly property real ringSize: Math.max(20, Math.min(30, compactRoot.width - 10))
                readonly property color statusColor: compactRoot.mainRoot.colorForRemaining(modelData.remainingPercent)

                QuotaRing {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: vDelegate.ringSize
                    Layout.preferredHeight: vDelegate.ringSize
                    value: vDelegate.modelData.displayFraction
                    ringColor: vDelegate.statusColor
                    centerText: vDelegate.modelData.shortLabel
                    centerPixelSize: Math.max(7, Math.round(vDelegate.ringSize * 0.28))
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: compactRoot.panelStyle !== "compact"
                    text: vDelegate.modelData.displayPercent + "%"
                    color: Kirigami.Theme.textColor
                    font.pixelSize: Math.max(9, Math.round(Kirigami.Theme.smallFont.pixelSize * 0.9))
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}
