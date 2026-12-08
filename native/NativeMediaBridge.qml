pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.ii.bar as OriginalBar
import qs.modules.ii.mediaControls

// Geometry/lifecycle only. All painted media content and playback controls are
// original upstream QML, in its original qs namespace.
Scope {
    id: root
    property var slots: ({})
    property int tick: 0
    property real naturalWidth: 120
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.tick++ }
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            readonly property var slot: root.slots[modelData.name]
            visible: !!slot && (root.tick - slot.tick < 4)
            anchors { top: true; left: true }
            margins { left: slot?.x ?? 0; top: slot?.y ?? 0 }
            implicitWidth: slot?.w ?? 240
            implicitHeight: slot?.h ?? 32
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:nativeMedia"
            OriginalBar.Media {
                id: media
                anchors.fill: parent
                Component.onCompleted: root.naturalWidth = implicitWidth
                onImplicitWidthChanged: root.naturalWidth = implicitWidth
            }
            HoverHandler { id: hover; onHoveredChanged: hovered ? hoverOpen.restart() : hoverOpen.stop() }
            Timer { id: hoverOpen; interval: 400; onTriggered: GlobalStates.mediaControlsOpen = true }
        }
    }
    readonly property int visualizerPointCount: controls.visualizerPoints.length
    MediaControls { id: controls }
    IpcHandler {
        target: "nativeMedia"
        function geometry(name: string, x: int, y: int, w: int, h: int): int {
            const next = Object.assign({}, root.slots);
            next[name] = { x: Math.max(0, x), y: Math.max(0, y), w: Math.max(1, Math.min(800, w)), h: Math.max(1, Math.min(100, h)), tick: root.tick };
            root.slots = next;
            return Math.ceil(root.naturalWidth);
        }
        function status(): string { return JSON.stringify({slots: root.slots, open: GlobalStates.mediaControlsOpen, visualizerPoints: controls.visualizerPoints.length}); }
        function close(): void { GlobalStates.mediaControlsOpen = false; }
    }
}
