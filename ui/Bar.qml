import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons as Commons

// No imitation UI: reserve space and locate the genuine upstream Media item
// running in the independent ii namespace. Host-owned input preserves dragging.
BarWidget {
    id: root
    Component.onCompleted: console.info("Omarchical Impulse mpris adapter runtime-split-v1")
    moduleName: "omarchical-impulse.mpris"
    property real nativeWidth: 120
    // Song titles must not resize this slot or push adjacent bar widgets.
    implicitWidth: Math.max(28, Math.min(800, Number(setting("width", setting("maxWidth", 180)))))
    implicitHeight: barSize
    clip: true
    property string lastGeometry: ""
    property real lastSent: 0
    // The generic alias can resolve differently in Omarchy (quickshell) and
    // the native runtime (qs), especially with process-scoped fontconfig rules.
    FontInfo {
        id: hostFont
        font: Qt.font({family: root.bar ? root.bar.fontFamily : Commons.Style.font.family,
            pixelSize: Commons.Style.font.body})
    }
    readonly property string bridge: decodeURIComponent(Qt.resolvedUrl("../bin/media-ipc").toString().replace(/^file:\/\//, ""))
    property var pendingActions: []
    function sendAction(action) {
        // Separate from geometry keepalives, so they cannot swallow a click.
        pendingActions = pendingActions.concat([action]);
        pumpActions();
    }
    function pumpActions() {
        if (actionProcess.running || pendingActions.length === 0) return;
        const action = pendingActions[0];
        pendingActions = pendingActions.slice(1);
        actionProcess.command = ["python3", bridge, "action", action];
        actionProcess.running = true;
    }
    Process { id: actionProcess; onExited: Qt.callLater(root.pumpActions) }
    WidgetButton {
        id: input
        anchors.fill: parent
        bar: root.bar
        labelVisible: false
        hasVisualContent: true
        onPressed: button => root.sendAction(button === Qt.MiddleButton ? "middle" : button === Qt.RightButton ? "right" : "left")
        onTooltipHoveredChanged: tooltipHovered ? hoverOpen.restart() : hoverOpen.stop()
    }
    Timer { id: hoverOpen; interval: 400; onTriggered: root.sendAction("hover") }
    function sync() {
        if (!root.QsWindow.window || heartbeat.running) return;
        const window = root.QsWindow.window;
        const screen = window.screen;
        if (!screen) return;
        // The host keeps its bar window mapped under fullscreen, but drops
        // its input. A separate overlay must explicitly follow that policy.
        if (!root.visible || root.width < 1 || window.visible === false || window.underFullscreen === true) {
            const key = "hidden:" + screen.name;
            if (lastGeometry === key && Date.now() - lastSent < 1000) return;
            lastGeometry = key;
            lastSent = Date.now();
            heartbeat.command = ["python3", bridge, "hide", screen.name];
            heartbeat.running = true;
            return;
        }

        // Wayland intentionally does not expose global QWindow coordinates.
        // Use layer anchors/margins plus the item's actual window-local point.
        const pos = root.mapToItem(window.contentItem, 0, 0);
        const windowX = window.anchors.left ? window.margins.left : screen.width - window.width - window.margins.right;
        const windowY = window.anchors.top ? window.margins.top : screen.height - window.height - window.margins.bottom;
        const args = ["python3", bridge, "geometryThemed", screen.name,
            String(Math.round(pos.x + windowX)), String(Math.round(pos.y + windowY)),
            String(Math.round(root.width)), String(Math.round(root.height)),
            hostFont.family, String(Commons.Style.font.body),
            String(root.bar ? root.bar.barForeground : Commons.Color.foreground)];
        const key = JSON.stringify(args);
        const now = Date.now();
        if (key === lastGeometry && now - lastSent < 1000) return;
        lastGeometry = key;
        lastSent = now;
        heartbeat.command = args;
        heartbeat.running = true;
    }
    Process {
        id: heartbeat
        stdout: StdioCollector {
            onStreamFinished: {
                const result = Number(text.trim());
                if (Number.isFinite(result) && result > 0) root.nativeWidth = result;
            }
        }
    }
    // Poll cheap local geometry; IPC runs only on change or the 1s keepalive.
    Timer { interval: 50; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.sync() }
    onXChanged: Qt.callLater(sync)
    onYChanged: Qt.callLater(sync)
    onWidthChanged: Qt.callLater(sync)
    onHeightChanged: Qt.callLater(sync)
}
