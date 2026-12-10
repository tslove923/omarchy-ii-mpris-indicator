//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.nativeMediaBridge as NativeMpris
import qs.modules.ii.mediaControls as OriginalPlayer
ShellRoot {
    NativeMpris.NativeMediaBridge { id: bridge }
    Loader {
        id: artworkProbe
        active: MprisController.activePlayer !== null
        sourceComponent: OriginalPlayer.PlayerControl {
            player: MprisController.activePlayer
            width: 400; height: 150; radius: 10
        }
    }
    Timer {
        interval: 1500
        running: true
        onTriggered: {
            const s = Quickshell.screens[0];
            bridge.slots = { [s.name]: {x: 40, y: 40, w: 180, h: 32, tick: bridge.tick,
                theme: {family: "monospace", size: 12, color: "#cdd6f4"}} };
            GlobalStates.mediaControlsOpen = true;
            console.log("NATIVE_MPRIS_CONSTRUCTED", s.name);
        }
    }
    Timer { interval: 4500; running: true; onTriggered: { console.log("NATIVE_MPRIS_PLAYER", MprisController.activePlayer?.trackTitle);
        if (bridge.renderedStyle?.size !== 12 || bridge.renderedStyle?.color !== "#cdd6f4" || !bridge.renderedStyle?.clipped
            || bridge.renderedStyle?.weight !== Font.Normal || Object.keys(bridge.renderedStyle?.axes || {}).length !== 0) {
            console.error("NATIVE_STYLE_FAIL", JSON.stringify(bridge.renderedStyle)); Qt.quit(); return;
        }
        console.log("NATIVE_STYLE_PASS", JSON.stringify(bridge.renderedStyle));
        if (!artworkProbe.item?.activatePlayer()) { console.error("ARTWORK_RAISE_FAIL"); Qt.quit(); return; }
        bridge.dispatchAction("middle");
        bridge.dispatchAction("forward");
        bridge.dispatchAction("back");
        console.log("NATIVE_MPRIS_VISUALIZER", bridge.visualizerPointCount);
        console.log("NATIVE_MPRIS_PASS", bridge.naturalWidth); Qt.quit(); } }
}
