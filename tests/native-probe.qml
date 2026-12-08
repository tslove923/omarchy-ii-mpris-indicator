//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.nativeMediaBridge as NativeMpris
ShellRoot {
    NativeMpris.NativeMediaBridge { id: bridge }
    Timer {
        interval: 1500
        running: true
        onTriggered: {
            const s = Quickshell.screens[0];
            bridge.slots = { [s.name]: {x: 40, y: 40, w: 180, h: 32, tick: bridge.tick} };
            GlobalStates.mediaControlsOpen = true;
            console.log("NATIVE_MPRIS_CONSTRUCTED", s.name);
        }
    }
    Timer { interval: 4500; running: true; onTriggered: { console.log("NATIVE_MPRIS_PLAYER", MprisController.activePlayer?.trackTitle);
        MprisController.togglePlaying();
        MprisController.next();
        MprisController.previous();
        console.log("NATIVE_MPRIS_VISUALIZER", bridge.visualizerPointCount);
        console.log("NATIVE_MPRIS_PASS", bridge.naturalWidth); Qt.quit(); } }
}
