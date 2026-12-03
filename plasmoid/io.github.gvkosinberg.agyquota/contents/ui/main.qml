pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Qt.labs.folderlistmodel
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    property var statusData: null
    property var groups: []
    property var panelBuckets: []
    property var creditsData: null
    property bool hasData: false
    property bool isOk: false
    property bool isRefreshing: false
    property bool modeChecked: false
    property bool usingSystemdTimer: false
    property int fetchedEpoch: 0
    property int checkedEpoch: 0
    property int nowEpoch: Math.floor(Date.now() / 1000)
    property int lastManualRefreshEpoch: 0
    property int refreshStartedEpoch: 0
    property int refreshBaselineCheckedEpoch: 0
    property string errorText: ""

    readonly property int refreshIntervalMinutes: {
        const raw = Number(Plasmoid.configuration.refreshIntervalMinutes)
        return Math.max(2, Math.min(120, isNaN(raw) || raw <= 0 ? 5 : Math.round(raw)))
    }
    readonly property bool canManualRefresh: !isRefreshing && (nowEpoch - lastManualRefreshEpoch) >= 30

    readonly property string bundledCollectorPath: {
        const resolved = Qt.resolvedUrl("../scripts/agy-quota-collect.py").toString()
        const stripped = resolved.replace(/^file:\/\//, "")
        try {
            return decodeURIComponent(stripped)
        } catch (e) {
            return stripped
        }
    }

    readonly property string readCacheCmd: "sh -c 'cat \"${XDG_CACHE_HOME:-$HOME/.cache}/agy-quota/status.json\" 2>/dev/null || true'"
    readonly property string modeCheckCmd: "sh -c 'systemctl --user is-active agy-quota.timer >/dev/null 2>&1 && echo systemd || echo standalone'"
    readonly property string refreshServiceCmd: "systemctl --user start --no-block agy-quota.service"
    readonly property string standaloneCollectCmd: "python3 " + shellQuote(bundledCollectorPath)

    switchWidth: Kirigami.Units.gridUnit * 16
    switchHeight: Kirigami.Units.gridUnit * 12

    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    toolTipMainText: "Antigravity Quota"
    toolTipSubText: {
        if (!hasData) {
            return isRefreshing ? "Fetching quota via agy CLI…" : (errorText.length > 0 ? errorText : "No cached quota data yet")
        }
        const lines = []
        const showUsed = (Plasmoid.configuration.metricMode || "remaining") === "used"
        for (let i = 0; i < groups.length; ++i) {
            const g = groups[i]
            if (!g.is_primary && !Plasmoid.configuration.show3pInPopup) {
                continue
            }
            const parts = []
            const bList = g.buckets || []
            for (let j = 0; j < bList.length; ++j) {
                const b = bList[j]
                const pct = showUsed ? b.used_percent : b.remaining_percent
                const suffix = showUsed ? " used" : " left"
                let chunk = b.short_label + ": " + pct + "%" + suffix
                if (b.has_active_reset && b.reset_epoch) {
                    const diff = b.reset_epoch - nowEpoch
                    if (diff > 0) {
                        chunk += " (" + formatDuration(diff) + ")"
                    }
                }
                parts.push(chunk)
            }
            if (parts.length > 0) {
                lines.push(g.short_name + " — " + parts.join(" · "))
            }
        }
        lines.push((isOk ? "Live" : "Cached") + " · " + formatUpdatedAgo())
        return lines.join("\n")
    }

    compactRepresentation: CompactView {
        mainRoot: root
    }

    fullRepresentation: FullView {
        mainRoot: root
    }

    function shellQuote(str) {
        return "'" + String(str).replace(/'/g, "'\\''") + "'"
    }

    function colorForRemaining(remainingPercent) {
        const crit = Plasmoid.configuration.criticalThreshold !== undefined ? Plasmoid.configuration.criticalThreshold : 10
        const warn = Plasmoid.configuration.warnThreshold !== undefined ? Plasmoid.configuration.warnThreshold : 25
        if (remainingPercent <= crit) {
            return Kirigami.Theme.negativeTextColor
        }
        if (remainingPercent <= warn) {
            return Kirigami.Theme.neutralTextColor
        }
        return Kirigami.Theme.positiveTextColor
    }

    function formatDuration(totalSeconds) {
        const secs = Math.max(0, Math.floor(totalSeconds))
        if (secs < 60) {
            return "<1m"
        }
        const days = Math.floor(secs / 86400)
        const hours = Math.floor((secs % 86400) / 3600)
        const mins = Math.floor((secs % 3600) / 60)
        if (days > 0) {
            return days + "d " + hours + "h"
        }
        if (hours > 0) {
            return hours + "h " + mins + "m"
        }
        return mins + "m"
    }

    function formatLocalClock(epochSec) {
        const d = new Date(epochSec * 1000)
        const now = new Date(root.nowEpoch * 1000)
        const sameDay = d.getFullYear() === now.getFullYear()
            && d.getMonth() === now.getMonth()
            && d.getDate() === now.getDate()
        const hh = String(d.getHours()).padStart(2, "0")
        const mm = String(d.getMinutes()).padStart(2, "0")
        if (sameDay) {
            return hh + ":" + mm
        }
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return months[d.getMonth()] + " " + d.getDate() + ", " + hh + ":" + mm
    }

    function formatShortReset(bucket) {
        if (!bucket || !bucket.has_active_reset || !bucket.reset_epoch) {
            return "Full · ready"
        }
        const diff = bucket.reset_epoch - root.nowEpoch
        if (diff <= 0) {
            return "Resetting soon…"
        }
        return "Resets in " + formatDuration(diff)
    }

    function formatResetDetail(bucket) {
        if (!bucket || !bucket.has_active_reset || !bucket.reset_epoch) {
            return "Full capacity — reset timer starts on first use"
        }
        const diff = bucket.reset_epoch - root.nowEpoch
        if (diff <= 0) {
            return "Window elapsed — refreshing on next check"
        }
        return "Resets in " + formatDuration(diff) + " (" + formatLocalClock(bucket.reset_epoch) + ")"
    }

    function formatUpdatedAgo() {
        if (!root.fetchedEpoch) {
            return "never updated"
        }
        const diff = Math.max(0, root.nowEpoch - root.fetchedEpoch)
        if (diff < 60) {
            return "updated just now"
        }
        return "updated " + formatDuration(diff) + " ago"
    }

    function rebuildPanelBuckets() {
        const show3p = !!Plasmoid.configuration.show3pInPanel
        const showUsed = (Plasmoid.configuration.metricMode || "remaining") === "used"
        const out = []

        for (let i = 0; i < root.groups.length; ++i) {
            const g = root.groups[i]
            if (!g.is_primary && !show3p) {
                continue
            }
            const bList = g.buckets || []
            for (let j = 0; j < bList.length; ++j) {
                const b = bList[j]
                const remFrac = Math.max(0.0, Math.min(1.0, Number(b.remaining_fraction || 0)))
                const remPct = b.remaining_percent !== undefined ? Number(b.remaining_percent) : Math.round(remFrac * 100)
                const usedPct = b.used_percent !== undefined ? Number(b.used_percent) : (100 - remPct)
                const tag = show3p
                    ? ((g.is_primary ? "G" : "3P") + " " + (b.short_label || ""))
                    : (b.short_label || "")
                out.push({
                    id: b.id || (g.id + "-" + j),
                    panelTag: tag,
                    shortLabel: b.short_label || "",
                    remainingFraction: remFrac,
                    remainingPercent: remPct,
                    usedPercent: usedPct,
                    displayFraction: showUsed ? (1.0 - remFrac) : remFrac,
                    displayPercent: showUsed ? usedPct : remPct,
                    isPrimary: !!g.is_primary
                })
            }
        }
        root.panelBuckets = out
    }

    function applyStatusJson(rawText) {
        const trimmed = (rawText || "").trim()
        if (trimmed.length === 0) {
            return
        }
        let parsed = null
        try {
            parsed = JSON.parse(trimmed)
        } catch (e) {
            root.errorText = "Unable to parse cached quota JSON"
            return
        }
        if (!parsed || typeof parsed !== "object") {
            return
        }

        root.statusData = parsed
        root.groups = Array.isArray(parsed.groups) ? parsed.groups : []
        root.creditsData = parsed.credits && typeof parsed.credits === "object" ? parsed.credits : null
        root.isOk = !!parsed.ok
        root.errorText = parsed.error ? String(parsed.error) : ""
        root.fetchedEpoch = Number(parsed.fetched_epoch || 0)
        root.checkedEpoch = Number(parsed.checked_epoch || parsed.fetched_epoch || 0)
        root.hasData = root.groups.length > 0
        root.rebuildPanelBuckets()

        if (root.isRefreshing && root.checkedEpoch > root.refreshBaselineCheckedEpoch) {
            root.isRefreshing = false
            refreshPollTimer.stop()
        }
    }

    function readCache() {
        execSource.disconnectSource(root.readCacheCmd)
        execSource.connectSource(root.readCacheCmd)
    }

    function runStandaloneCollect(showSpinner) {
        if (root.isRefreshing) {
            return
        }
        root.nowEpoch = Math.floor(Date.now() / 1000)
        root.refreshStartedEpoch = root.nowEpoch
        root.refreshBaselineCheckedEpoch = root.checkedEpoch
        if (showSpinner) {
            root.isRefreshing = true
        }
        execSource.disconnectSource(root.standaloneCollectCmd)
        execSource.connectSource(root.standaloneCollectCmd)
        refreshPollTimer.restart()
    }

    function triggerRefresh() {
        if (!root.canManualRefresh) {
            return
        }
        root.nowEpoch = Math.floor(Date.now() / 1000)
        root.lastManualRefreshEpoch = root.nowEpoch
        root.refreshStartedEpoch = root.nowEpoch
        root.refreshBaselineCheckedEpoch = root.checkedEpoch
        root.isRefreshing = true

        const cmd = root.usingSystemdTimer ? root.refreshServiceCmd : root.standaloneCollectCmd
        execSource.disconnectSource(cmd)
        execSource.connectSource(cmd)
        refreshPollTimer.restart()
    }

    function applyRefreshInterval() {
        const mins = root.refreshIntervalMinutes
        const cmd = "python3 " + shellQuote(root.bundledCollectorPath) + " --set-interval " + mins
        execSource.disconnectSource(cmd)
        execSource.connectSource(cmd)
    }

    Connections {
        target: Plasmoid.configuration
        function onMetricModeChanged() { root.rebuildPanelBuckets() }
        function onShow3pInPanelChanged() { root.rebuildPanelBuckets() }
        function onRefreshIntervalMinutesChanged() { root.applyRefreshInterval() }
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []

        onNewData: function(source, data) {
            const out = data["stdout"] !== undefined ? String(data["stdout"]) : ""
            if (source === root.readCacheCmd) {
                root.applyStatusJson(out)
            } else if (source === root.modeCheckCmd) {
                root.usingSystemdTimer = out.trim() === "systemd"
                root.modeChecked = true
                if (!root.usingSystemdTimer) {
                    startupFallbackTimer.restart()
                }
            } else if (source === root.standaloneCollectCmd) {
                root.isRefreshing = false
                refreshPollTimer.stop()
                root.readCache()
            }
            disconnectSource(source)
        }
    }

    // Watch cache directory for atomic status.json updates (temp file + rename)
    FolderListModel {
        id: cacheWatcher
        folder: StandardPaths.writableLocation(StandardPaths.GenericCacheLocation) + "/agy-quota"
        showDirs: false
        showDotAndDotDot: false
        showFiles: true
        showHidden: true
        onCountChanged: readDebounce.restart()
        onStatusChanged: readDebounce.restart()
    }

    Timer {
        id: readDebounce
        interval: 250
        repeat: false
        onTriggered: root.readCache()
    }

    // In standalone (KDE Discover) mode, perform an initial refresh if cache is absent or stale
    Timer {
        id: startupFallbackTimer
        interval: 800
        repeat: false
        onTriggered: {
            if (root.usingSystemdTimer) {
                return
            }
            root.nowEpoch = Math.floor(Date.now() / 1000)
            const ageSec = root.checkedEpoch > 0 ? (root.nowEpoch - root.checkedEpoch) : 999999
            if (!root.hasData || ageSec >= root.refreshIntervalMinutes * 60) {
                root.runStandaloneCollect(!root.hasData)
            }
        }
    }

    // Standalone periodic refresh timer (only active when systemd --user timer is not installed)
    Timer {
        id: standaloneTimer
        interval: root.refreshIntervalMinutes * 60 * 1000
        running: root.modeChecked && !root.usingSystemdTimer
        repeat: true
        onTriggered: root.runStandaloneCollect(false)
    }

    // Live countdown tick (every 30s, purely local JS)
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            root.nowEpoch = Math.floor(Date.now() / 1000)
        }
    }

    // Fallback cache file re-read every 60s (in case atomic rename didn't fire watcher)
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.readCache()
    }

    // Fast poll while waiting for manual refresh to finish (auto-stops after 40s)
    Timer {
        id: refreshPollTimer
        interval: 2000
        running: false
        repeat: true
        onTriggered: {
            root.nowEpoch = Math.floor(Date.now() / 1000)
            root.readCache()
            if ((root.nowEpoch - root.refreshStartedEpoch) >= 40) {
                root.isRefreshing = false
                stop()
            }
        }
    }

    Component.onCompleted: {
        root.readCache()
        execSource.connectSource(root.modeCheckCmd)
    }
}
