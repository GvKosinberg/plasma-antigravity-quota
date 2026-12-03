pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid

PlasmaExtras.Representation {
    id: fullRoot

    required property var mainRoot

    readonly property bool showUsed: (Plasmoid.configuration.metricMode || "remaining") === "used"
    readonly property bool show3p: Plasmoid.configuration.show3pInPopup !== false
    readonly property int refreshMinutes: Plasmoid.configuration.refreshIntervalMinutes || 5
    readonly property url geminiIconUrl: Qt.resolvedUrl("../images/gemini-sparkle.svg")

    // Generous Breeze spacing tokens (Kirigami.Units.largeSpacing is 8px)
    readonly property int outerPadding: Kirigami.Units.largeSpacing * 2      // 16px
    readonly property int sectionGap: Math.round(Kirigami.Units.largeSpacing * 1.75) // 14px
    readonly property int cardPadding: Math.round(Kirigami.Units.largeSpacing * 1.75) // 14px
    readonly property int bucketGap: Math.round(Kirigami.Units.largeSpacing * 1.5)   // 12px

    readonly property var visibleGroups: {
        const all = mainRoot.groups || []
        if (show3p) {
            return all
        }
        return all.filter(function(g) { return !!g.is_primary })
    }

    readonly property var primaryBuckets: {
        const all = mainRoot.groups || []
        for (let i = 0; i < all.length; ++i) {
            if (all[i].is_primary) {
                return all[i].buckets || []
            }
        }
        return all.length > 0 ? (all[0].buckets || []) : []
    }

    collapseMarginsHint: true

    Layout.minimumWidth: Kirigami.Units.gridUnit * 20
    Layout.preferredWidth: Kirigami.Units.gridUnit * 23
    Layout.minimumHeight: Kirigami.Units.gridUnit * 16
    Layout.preferredHeight: Math.min(
        Kirigami.Units.gridUnit * 38,
        contentWrapper.implicitHeight + (header ? header.implicitHeight : Kirigami.Units.gridUnit * 3) + Kirigami.Units.largeSpacing
    )

    header: PlasmaExtras.PlasmoidHeading {
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing
            anchors.rightMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.largeSpacing

            Image {
                source: fullRoot.geminiIconUrl
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Kirigami.Heading {
                    level: 4
                    text: "Antigravity Quota"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                RowLayout {
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: {
                            if (fullRoot.mainRoot.isRefreshing) {
                                return Kirigami.Theme.highlightColor
                            }
                            if (!fullRoot.mainRoot.hasData) {
                                return Kirigami.Theme.disabledTextColor
                            }
                            return fullRoot.mainRoot.isOk
                                ? Kirigami.Theme.positiveTextColor
                                : Kirigami.Theme.neutralTextColor
                        }
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            if (fullRoot.mainRoot.isRefreshing) {
                                return "Refreshing via agy…"
                            }
                            if (!fullRoot.mainRoot.hasData) {
                                return "Waiting for initial check…"
                            }
                            const ago = fullRoot.mainRoot.formatUpdatedAgo()
                            return fullRoot.mainRoot.isOk ? ("Live · " + ago) : ("Cached · " + ago)
                        }
                        font: Kirigami.Theme.smallFont
                        opacity: 0.78
                    }
                }
            }

            PlasmaComponents3.BusyIndicator {
                visible: fullRoot.mainRoot.isRefreshing
                running: visible
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }

            PlasmaComponents3.ToolButton {
                icon.name: "view-refresh"
                enabled: fullRoot.mainRoot.canManualRefresh
                display: PlasmaComponents3.AbstractButton.IconOnly
                onClicked: fullRoot.mainRoot.triggerRefresh()
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.text: fullRoot.mainRoot.canManualRefresh
                    ? "Refresh quota now"
                    : "Please wait a few seconds before refreshing again"
            }

            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                display: PlasmaComponents3.AbstractButton.IconOnly
                onClicked: {
                    const act = Plasmoid.internalAction("configure")
                    if (act) {
                        act.trigger()
                    }
                }
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.text: "Configure Antigravity Quota"
            }
        }
    }

    PlasmaComponents3.ScrollView {
        id: scrollView
        anchors.fill: parent

        // Prevent horizontal scrollbar (workaround for QTBUG-83890)
        PlasmaComponents3.ScrollBar.horizontal.policy: PlasmaComponents3.ScrollBar.AlwaysOff

        contentItem: Flickable {
            id: flickable
            clip: true
            contentWidth: width
            contentHeight: contentWrapper.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Item {
                id: contentWrapper
                width: flickable.width
                implicitHeight: contentCol.implicitHeight + fullRoot.outerPadding * 2

                ColumnLayout {
                    id: contentCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: fullRoot.outerPadding
                    spacing: fullRoot.sectionGap

                    // Error banner (when offline or agy error)
                    Rectangle {
                        visible: fullRoot.mainRoot.errorText.length > 0
                        Layout.fillWidth: true
                        implicitHeight: errRow.implicitHeight + fullRoot.cardPadding * 2
                        radius: Kirigami.Units.cornerRadius + 2
                        color: Qt.rgba(Kirigami.Theme.neutralTextColor.r, Kirigami.Theme.neutralTextColor.g, Kirigami.Theme.neutralTextColor.b, 0.14)
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.neutralTextColor.r, Kirigami.Theme.neutralTextColor.g, Kirigami.Theme.neutralTextColor.b, 0.35)

                        RowLayout {
                            id: errRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: fullRoot.cardPadding
                            spacing: Kirigami.Units.largeSpacing

                            Kirigami.Icon {
                                source: "dialog-warning"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            }

                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font: Kirigami.Theme.smallFont
                                text: fullRoot.mainRoot.errorText
                            }
                        }
                    }

                    // Empty / initial loading state
                    PlasmaExtras.PlaceholderMessage {
                        visible: !fullRoot.mainRoot.hasData
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.largeSpacing * 3
                        Layout.bottomMargin: Kirigami.Units.largeSpacing * 3
                        iconName: "utilities-system-monitor"
                        text: fullRoot.mainRoot.isRefreshing ? "Fetching Antigravity quota…" : "No quota data cached yet"
                        explanation: fullRoot.mainRoot.errorText.indexOf("agy") !== -1
                            ? "Install the official Antigravity CLI (agy) and sign in once:\ncurl -fsSL https://antigravity.google/cli/install.sh | bash"
                            : "Uses the official Antigravity CLI (/usage) with zero tokens consumed."
                    }

                    // Primary Gemini Rings Summary Card (full-width 2 equal columns, centered per column)
                    Rectangle {
                        visible: fullRoot.mainRoot.hasData && fullRoot.primaryBuckets.length > 0
                        Layout.fillWidth: true
                        implicitHeight: ringStripGrid.implicitHeight + fullRoot.cardPadding * 2
                        radius: Kirigami.Units.cornerRadius + 3
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)

                        // Subtle center divider when displaying 2 columns
                        Rectangle {
                            visible: fullRoot.primaryBuckets.length === 2
                            width: 1
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: fullRoot.cardPadding + 4
                            anchors.bottomMargin: fullRoot.cardPadding + 4
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                        }

                        RowLayout {
                            id: ringStripGrid
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: fullRoot.cardPadding
                            spacing: fullRoot.cardPadding

                            Repeater {
                                model: fullRoot.primaryBuckets

                                delegate: Item {
                                    id: summaryCell
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.alignment: Qt.AlignTop
                                    implicitHeight: summaryCol.implicitHeight

                                    readonly property int remPct: modelData.remaining_percent !== undefined ? modelData.remaining_percent : 0
                                    readonly property int usedPct: modelData.used_percent !== undefined ? modelData.used_percent : (100 - remPct)
                                    readonly property int shownPct: fullRoot.showUsed ? usedPct : remPct
                                    readonly property real shownFrac: fullRoot.showUsed
                                        ? Math.max(0.0, Math.min(1.0, 1.0 - (modelData.remaining_fraction || 0)))
                                        : Math.max(0.0, Math.min(1.0, modelData.remaining_fraction || 0))
                                    readonly property color statusColor: fullRoot.mainRoot.colorForRemaining(remPct)

                                    ColumnLayout {
                                        id: summaryCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        spacing: 6

                                        QuotaRing {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 78
                                            Layout.preferredHeight: 78
                                            value: summaryCell.shownFrac
                                            strokeWidth: 7.5
                                            ringColor: summaryCell.statusColor
                                            centerText: summaryCell.shownPct + "%"
                                            centerSubText: fullRoot.showUsed ? "used" : "left"
                                            centerPixelSize: 17
                                        }

                                        PlasmaComponents3.Label {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                            text: "Gemini " + (summaryCell.modelData.short_label || "")
                                            font.weight: Font.DemiBold
                                            font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
                                        }

                                        PlasmaComponents3.Label {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                            text: fullRoot.mainRoot.formatShortReset(summaryCell.modelData)
                                            font: Kirigami.Theme.smallFont
                                            opacity: 0.72
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Detailed Group Cards (Progress bars + % + reset details)
                    Repeater {
                        model: fullRoot.mainRoot.hasData ? fullRoot.visibleGroups : []

                        delegate: Rectangle {
                            id: groupCard
                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: groupCol.implicitHeight + fullRoot.cardPadding * 2
                            radius: Kirigami.Units.cornerRadius + 3
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                            border.width: 1
                            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.09)

                            ColumnLayout {
                                id: groupCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: fullRoot.cardPadding
                                spacing: fullRoot.bucketGap

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Kirigami.Units.largeSpacing

                                        PlasmaComponents3.Label {
                                            text: groupCard.modelData.name || ""
                                            font.weight: Font.DemiBold
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        PlasmaComponents3.Label {
                                            visible: !groupCard.modelData.is_primary
                                            text: "Antigravity 3P"
                                            font: Kirigami.Theme.smallFont
                                            opacity: 0.6
                                        }
                                    }

                                    PlasmaComponents3.Label {
                                        visible: (groupCard.modelData.description || "").length > 0
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        font: Kirigami.Theme.smallFont
                                        opacity: 0.65
                                        text: (groupCard.modelData.description || "").replace(/^Models within this group:\s*/i, "")
                                    }
                                }

                                Repeater {
                                    model: groupCard.modelData.buckets || []

                                    delegate: ColumnLayout {
                                        id: bucketRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 6

                                        readonly property int remPct: modelData.remaining_percent !== undefined ? modelData.remaining_percent : 0
                                        readonly property int usedPct: modelData.used_percent !== undefined ? modelData.used_percent : (100 - remPct)
                                        readonly property int shownPct: fullRoot.showUsed ? usedPct : remPct
                                        readonly property real shownFrac: fullRoot.showUsed
                                            ? Math.max(0.0, Math.min(1.0, 1.0 - (modelData.remaining_fraction || 0)))
                                            : Math.max(0.0, Math.min(1.0, modelData.remaining_fraction || 0))
                                        readonly property color statusColor: fullRoot.mainRoot.colorForRemaining(remPct)

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: Kirigami.Units.largeSpacing

                                            PlasmaComponents3.Label {
                                                text: bucketRow.modelData.short_label === "5h"
                                                    ? "5-hour window"
                                                    : (bucketRow.modelData.short_label === "7d" ? "Weekly window" : (bucketRow.modelData.name || ""))
                                                font: Kirigami.Theme.smallFont
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }

                                            PlasmaComponents3.Label {
                                                text: bucketRow.shownPct + "% " + (fullRoot.showUsed ? "used" : "remaining")
                                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                                font.weight: Font.DemiBold
                                                color: bucketRow.statusColor
                                            }
                                        }

                                        // Sleek progress bar
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 8
                                            radius: 4
                                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                                            Rectangle {
                                                width: Math.max(bucketRow.shownFrac > 0.01 ? 6 : 0, Math.round(parent.width * bucketRow.shownFrac))
                                                height: parent.height
                                                radius: parent.radius
                                                color: bucketRow.statusColor
                                                Behavior on width {
                                                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                                }
                                            }
                                        }

                                        PlasmaComponents3.Label {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: fullRoot.mainRoot.formatResetDetail(bucketRow.modelData)
                                            font: Kirigami.Theme.smallFont
                                            opacity: 0.68
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Footer strip: AI Credits + refresh cadence info
                    RowLayout {
                        visible: fullRoot.mainRoot.hasData
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        spacing: Kirigami.Units.largeSpacing

                        PlasmaComponents3.Label {
                            visible: fullRoot.mainRoot.creditsData !== null
                            text: "AI Credits: " + (fullRoot.mainRoot.creditsData ? fullRoot.mainRoot.creditsData.remaining : 0)
                            font: Kirigami.Theme.smallFont
                            opacity: 0.72
                        }

                        Item { Layout.fillWidth: true }

                        PlasmaComponents3.Label {
                            text: "Auto-refresh: " + fullRoot.refreshMinutes + " min"
                            font: Kirigami.Theme.smallFont
                            opacity: 0.62
                        }
                    }
                }
            }
        }
    }
}
