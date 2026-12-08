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
        if (!root.visible || root.width < 1 || !root.Window.window || heartbeat.running) return;
        const pos = root.mapToGlobal(0, 0);
        const screen = root.Window.window.screen;
        heartbeat.command = ["python3", bridge, "geometry", screen.name,
            String(Math.round(pos.x - screen.virtualX)), String(Math.round(pos.y - screen.virtualY)),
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
