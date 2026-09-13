pragma Singleton
import QtQuick
import Quickshell

// Minimal stand-in for illogical-impulse's ~655-line Config.qml singleton.
// Only exposes the exact option paths the ported MprisController.qml and
// BarWidget.qml read, hardcoded to ii's real Config.qml defaults (see
// modules/common/Config.qml in end-4/dots-hyprland / tslove923/dots-hyprland
// for what these mirror). This plugin has no settings UI of its own, so
// unlike trevor.ii-control-center's Config.qml stub there is no persisted
// subtree here -- every value below is a fixed default.
Singleton {
    id: root

    readonly property bool ready: true

    property QtObject options: QtObject {
        property QtObject media: QtObject {
            // ii's default: once plasma-browser-integration bridges a
            // browser tab's media onto its own D-Bus name, hide the
            // browser's *native* MPRIS bus for the same tab so the same
            // track doesn't show twice. See
            // MprisController.isRealPlayer() -- this is also the "browser
            // media visibility" half of commit 4090cec2's fix: the filter
            // only fires when the bridge is actually active, not
            // unconditionally.
            property bool filterDuplicatePlayers: true
        }
        property QtObject bar: QtObject {
            // Unused by this port (no adjoining widget group to merge
            // borders with) -- kept only because Media.qml declares it.
            property bool borderless: false
            // Show the title/artist label next to the play/pause glyph,
            // not just a bare icon.
            property bool verbose: true
        }
        property QtObject resources: QtObject {
            // How often the position-tracking timer nudges the active
            // player's `position` while playing, in milliseconds.
            property int updateInterval: 3000
        }
    }
}
