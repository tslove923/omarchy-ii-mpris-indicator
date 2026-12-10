# ii Native MPRIS for Omarchy

This is the current implementation on `main` of
[omarchy-ii-mpris-indicator](https://github.com/tslove923/omarchy-ii-mpris-indicator).
The old implementation is retained on
[`deprecated`](https://github.com/tslove923/omarchy-ii-mpris-indicator/tree/deprecated).
Its new plugin ID is `trevor.ii-native-mpris`. This is development source, not a
tagged stable release; physical dragging and multi-monitor coverage remain limited.

Runs **the original Illogical Impulse QML**, not a lookalike. The shared ii Native
Control Center process hosts the exact `Media.qml`, `MediaControls.qml` and
`MprisController.qml` from the user's upstream fork at public commit
`3dbe1333f02f0b78080eaae4ff6026e4579f642f`. Original `PlayerControl.qml` has one
nonvisual shell-free cover-download and thumbnail-activation adaptations; the visual UI is unchanged. File hashes are
recorded in `provenance/upstream.json`.

## Architecture

Omarchy and ii have different virtual `qs` namespaces. The Omarchy adapter only
reserves space in the old MPRIS widget's position and reports its geometry. A
transparent native layer surface places **the original `Media.qml`** in that
space. The compact surface is input-transparent; an Omarchy WidgetButton
registers with the host's normal click/drag arbitration and forwards playback
actions over IPC. Hovering opens **the
original `MediaControls.qml`**, including player cards and their original
transport/seek/volume/loop/shuffle controls. The original implicit width is
reported for diagnostics; the host reserves a stable 180px slot. No separate media shell,
notification daemon, fake service, recreated popup or copied visual markup runs.

The native surface disappears within four seconds of its Omarchy reservation
being removed. Its geometry is tracked per output. Native media popup dismissal
uses upstream's original focus grab.

The small native surface uses the Overlay layer so a host reload cannot cover
it; its empty input region lets Omarchy handle dragging underneath. The popup
remains native and interactive. Clicking a player's artwork calls MPRIS Raise
when supported, activating its existing app/tab instead of opening a duplicate URL.

## Integration

Requires `trevor.ii-native-control-center`, Quickshell and `cava` (for the original
visualizer). These scripts do not install system packages or restart the shell.

Install the current [Control Center `main`](https://github.com/tslove923/omarchy-ii-control-center)
first. Its shared runtime already bundles the matching MPRIS bridge, source
patches and provenance; **do not restage or manually patch that runtime**.

```sh
git clone --branch main https://github.com/tslove923/omarchy-ii-mpris-indicator.git
cd omarchy-ii-mpris-indicator
python3 bin/install --activate
```

The installer copies the matching host adapter and replaces only the old widget
ID in `shell.json`, preserving placement and inline settings. The old plugin
stays installed and a timestamped rollback record is retained. If no old slot
exists, run `python3 bin/install` and add **ii Native MPRIS** through Omarchy's
bar settings. Use the supported plugin rescan/reload after installation.

`bin/stage-runtime` is a developer/isolated-test tool for an explicitly selected
runtime copy, not a normal installation step. The host adapter and native bridge
must be updated together; mixed generations can leave the media visible but
unclickable.

Run `python3 bin/rollback` to swap the IDs back without reverting unrelated newer
settings. Then restart through the normal shell owner. A shared native bridge
with no active reservation automatically hides its surface.

## Verification

`bash tests/isolated-smoke.sh` runs actual upstream components on Wayland with a
private D-Bus session/profile and an isolated MPRIS fixture. It verifies title,
artist, original player-card construction, real cover download, and play/pause,
next and previous dispatch **only against the fixture**. It never changes real
playback. On archultra this passed on 2026-12-08. Initial tests also verified the
original no-player placeholder and natural width of 102 px (fixture 259 px).
The missing `cava` dependency was installed at the exact configured repository
version `1.0.0-1` from the Arch archive after the Omarchy mirror returned 404;
its detached Arch packager signature was verified. A repeated native test
observed 50 actual Cava visualizer points. `bash tests/wrapper-smoke.sh` also
passed against real Omarchy imports on Wayland, verifying layer-local geometry
and dynamic native-width replies. The production host adapter was reloaded on 2026-12-10; geometry heartbeats
and popup open/close IPC were verified. Real pointer dragging remains unverified.

## Host bar integration

The host slot now reserves a stable 180px by default (`width`, falling back to
an existing `maxWidth` override). Track metadata never changes that reservation.
Place it before variable-width active-window/system-monitor widgets to keep its
left edge fixed. Geometry is checked every 50ms, with IPC only on changes or a
one-second keepalive. The native media item clips to its reserved surface.

`geometryThemed` carries Omarchy's actual bar font family, `Style.font.body`,
and `barForeground` across the namespace boundary. The custom adapter applies
these only to the original compact media item, retaining the material-symbol
font and all original playback handlers. The original popup is not restyled;
canonical upstream QML remains byte-identical. These runtime style overrides
are intentional host integration, not a claim that the resulting bar styling
is unmodified upstream.

The host resolves its font with QtQuick `FontInfo` before transmitting the
family. Sending only `monospace` is insufficient: process-scoped fontconfig rules
can map that alias to different fonts in `quickshell` and `qs`. The adapter also
clears ii's variable-font axes and uses normal weight for bar labels rather
than retaining upstream's explicit `wght=450`. The host smoke test reproduces
an executable-scoped font alias; the native test asserts normal weight/empty axes.

## Current archive-test limitation

The 2026-12-10 source archive passes Omarchy validation and its fixture reports
metadata, styling, transport, and artwork activation. Its final visualizer check
reported zero Cava points (an earlier development-checkout run reported 50), so
the full fixture script did not pass on that run. Cava/popup timing and physical
dragging need further verification before a stable release.
