pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.ii.bar as OriginalBar
import qs.modules.ii.mediaControls

// Original upstream media UI, with host typography/color applied at the adapter
// boundary. The popup and original source files remain untouched.
Scope {
    id: root
    property var slots: ({})
    property int tick: 0
    property real naturalWidth: 120
    property var renderedStyle: null
    // The host owns bar pointer gestures so its click/drag arbitration works.
    // The popup remains original and receives input in its own native window.
    function dispatchAction(action: string): void {
        const player = MprisController.activePlayer;
        if (action === "left") GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen;
        else if (action === "hover") GlobalStates.mediaControlsOpen = true;
        else if (player) {
            if (action === "middle") player.togglePlaying();
            else if (action === "back") player.previous();
            else if (action === "forward" || action === "right") player.next();
        }
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.tick++ }
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            readonly property var slot: root.slots[modelData.name]
            property string appliedTheme: ""
            function applyTheme() {
                const theme = slot?.theme;
                const key = JSON.stringify(theme);
                if (!theme || key === appliedTheme) return;
                function visit(item) {
                    if (item.font !== undefined && item.text !== undefined) {
                        item.font.pixelSize = theme.size;
                        if (item.iconSize !== undefined) item.iconSize = theme.size;
                        else {
                            item.font.family = theme.family;
                            // Upstream StyledText carries wght=450/wdth=100 for
                            // ii's fonts. Do not carry those axes into the host font.
                            item.font.variableAxes = ({});
                            item.font.weight = Font.Normal;
                            item.font.styleName = "";
                        }
                        item.color = theme.color;
                        if (item.iconSize === undefined)
                            root.renderedStyle = {family: item.font.family, size: item.font.pixelSize,
                                weight: item.font.weight, axes: item.font.variableAxes,
                                color: String(item.color), clipped: media.clip};
                    }
                    if (item.colPrimary !== undefined) {
                        item.colPrimary = theme.color;
                        item.implicitSize = theme.size + 4;
                    }
                    for (const child of item.children || []) visit(child);
                }
                visit(media);
                appliedTheme = key;
            }
            onSlotChanged: Qt.callLater(applyTheme)
            visible: !!slot && (root.tick - slot.tick < 4)
            anchors { top: true; left: true }
            margins { left: slot?.x ?? 0; top: slot?.y ?? 0 }
            implicitWidth: slot?.w ?? 240
            implicitHeight: slot?.h ?? 32
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:nativeMedia"
            // The host bar can remap after this surface. Keep this small overlay
            // above it regardless of creation order (never a full-screen layer).
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region {} // Input passes to Omarchy's widget/drag handlers.
            OriginalBar.Media {
                id: media
                anchors.fill: parent
                clip: true
                Component.onCompleted: { root.naturalWidth = implicitWidth; Qt.callLater(panel.applyTheme); }
                onImplicitWidthChanged: root.naturalWidth = implicitWidth
            }
        }
    }
    readonly property int visualizerPointCount: controls.visualizerPoints.length
    MediaControls { id: controls }
    IpcHandler {
        id: ipc
        target: "nativeMedia"
        function action(action: string): void { root.dispatchAction(action); }
        function geometry(name: string, x: int, y: int, w: int, h: int): int {
            const next = Object.assign({}, root.slots);
            next[name] = { x: Math.max(0, x), y: Math.max(0, y), w: Math.max(1, Math.min(800, w)), h: Math.max(1, Math.min(100, h)), tick: root.tick };
            root.slots = next;
            return Math.ceil(root.naturalWidth);
        }
        function geometryThemed(name: string, x: int, y: int, w: int, h: int, family: string, size: int, foreground: string): int {
            const result = ipc.geometry(name, x, y, w, h);
            const next = Object.assign({}, root.slots);
            next[name].theme = { family: family, size: Math.max(1, Math.min(64, size)), color: foreground };
            root.slots = next;
            return result;
        }
        function status(): string { return JSON.stringify({slots: root.slots, style: root.renderedStyle, open: GlobalStates.mediaControlsOpen, visualizerPoints: controls.visualizerPoints.length}); }
        function close(): void { GlobalStates.mediaControlsOpen = false; }
    }
}
