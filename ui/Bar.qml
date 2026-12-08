import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Ui

// No imitation UI: reserve space and locate the genuine upstream Media item
// running in the independent ii namespace. It receives pointer input itself.
BarWidget {
    id: root
    moduleName: "trevor.ii-native-mpris"
    property real nativeWidth: 120
    implicitWidth: Math.max(28, Math.min(Number(setting("maxWidth", 240)), nativeWidth))
    implicitHeight: barSize
    readonly property string bridge: decodeURIComponent(Qt.resolvedUrl("../bin/media-ipc").toString().replace(/^file:\/\//, ""))
    function sync() {
        if (!root.visible || root.width < 1 || !root.QsWindow.window || heartbeat.running) return;
        const window = root.QsWindow.window;
        const screen = window.screen;
        if (!screen) return;
        // Wayland intentionally does not expose global QWindow coordinates.
        // Use layer anchors/margins plus the item's actual window-local point.
        const pos = root.mapToItem(window.contentItem, 0, 0);
        const windowX = window.anchors.left ? window.margins.left : screen.width - window.width - window.margins.right;
        const windowY = window.anchors.top ? window.margins.top : screen.height - window.height - window.margins.bottom;
        heartbeat.command = ["python3", bridge, "geometry", screen.name,
            String(Math.round(pos.x + windowX)), String(Math.round(pos.y + windowY)),
            String(Math.round(root.width)), String(Math.round(root.height))];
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
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.sync() }
    onWidthChanged: Qt.callLater(sync)
    onHeightChanged: Qt.callLater(sync)
}
