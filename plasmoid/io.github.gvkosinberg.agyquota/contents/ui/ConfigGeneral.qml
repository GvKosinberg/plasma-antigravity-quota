import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

KCM.SimpleKCM {
    id: cfgRoot

    property string cfg_panelStyle: Plasmoid.configuration.panelStyle
    property alias cfg_showGeminiIcon: showGeminiIconCheck.checked
    property string cfg_metricMode: Plasmoid.configuration.metricMode
    property alias cfg_refreshIntervalMinutes: refreshSpin.value
    property alias cfg_show3pInPanel: show3pPanelCheck.checked
    property alias cfg_show3pInPopup: show3pPopupCheck.checked
    property alias cfg_warnThreshold: warnSpin.value
    property alias cfg_criticalThreshold: critSpin.value

    readonly property var styleValues: ["rings", "bars", "compact"]
    readonly property var metricValues: ["remaining", "used"]

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: panelStyleCombo
            Kirigami.FormData.label: "Panel display style:"
            model: [
                "Progress rings + percentages",
                "Progress bars + percentages",
                "Compact rings only"
            ]
            currentIndex: Math.max(0, cfgRoot.styleValues.indexOf(cfgRoot.cfg_panelStyle))
            onActivated: function(idx) {
                cfgRoot.cfg_panelStyle = cfgRoot.styleValues[idx] || "rings"
            }
        }

        QQC2.CheckBox {
            id: showGeminiIconCheck
            Kirigami.FormData.label: "Provider badge:"
            text: "Show Gemini logo in panel"
        }

        QQC2.ComboBox {
            id: metricModeCombo
            Kirigami.FormData.label: "Percentage mode:"
            model: [
                "Remaining quota (%)",
                "Used quota (%)"
            ]
            currentIndex: Math.max(0, cfgRoot.metricValues.indexOf(cfgRoot.cfg_metricMode))
            onActivated: function(idx) {
                cfgRoot.cfg_metricMode = cfgRoot.metricValues[idx] || "remaining"
            }
        }

        QQC2.SpinBox {
            id: refreshSpin
            Kirigami.FormData.label: "Auto-refresh interval:"
            from: 2
            to: 120
            stepSize: 1
            editable: true
            textFromValue: function(value) { return value + " min" }
            valueFromText: function(text) {
                const parsed = parseInt(text, 10)
                return isNaN(parsed) ? 5 : parsed
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Pools"
        }

        QQC2.CheckBox {
            id: show3pPanelCheck
            Kirigami.FormData.label: "Panel:"
            text: "Also show Claude/GPT (3P) pool in panel"
        }

        QQC2.CheckBox {
            id: show3pPopupCheck
            Kirigami.FormData.label: "Popup:"
            text: "Show Claude/GPT (3P) pool in popup"
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Color thresholds (by remaining %)"
        }

        QQC2.SpinBox {
            id: warnSpin
            Kirigami.FormData.label: "Warning (amber) at ≤:"
            from: 5
            to: 80
            textFromValue: function(value) { return value + "%" }
        }

        QQC2.SpinBox {
            id: critSpin
            Kirigami.FormData.label: "Critical (red) at ≤:"
            from: 1
            to: 50
            textFromValue: function(value) { return value + "%" }
        }
    }
}
