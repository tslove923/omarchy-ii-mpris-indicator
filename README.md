# ii Native MPRIS for Omarchy

Runs **the original Illogical Impulse QML**, not a lookalike. The shared ii Native
Control Center process hosts the exact `Media.qml`, `MediaControls.qml` and
`MprisController.qml` from the user's upstream fork at public commit
`3dbe1333f02f0b78080eaae4ff6026e4579f642f`. Original `PlayerControl.qml` has one
nonvisual shell-free cover-download patch; the UI is unchanged. File hashes are
recorded in `provenance/upstream.json`.

## Architecture

Omarchy and ii have different virtual `qs` namespaces. The Omarchy adapter only
reserves space in the old MPRIS widget's position and reports its geometry. A
transparent native layer surface places **the original `Media.qml`** in that
space, and its original pointer actions remain intact. Hovering opens **the
original `MediaControls.qml`**, including player cards and their original
transport/seek/volume/loop/shuffle controls. Actual original implicit width is
returned to Omarchy; `maxWidth` defaults to 240 pixels. No separate media shell,
notification daemon, fake service, recreated popup or copied visual markup runs.

The native surface disappears within four seconds of its Omarchy reservation
being removed. Its geometry is tracked per output. Native media popup dismissal
uses upstream's original focus grab.

## Integration

Requires `trevor.ii-native-control-center`, Quickshell and `cava` (for the original
visualizer). These scripts do not install system packages or restart the shell.

1. Back up the shared runtime and its provenance before staging.
2. Run `python3 bin/stage-runtime /path/to/control-center/vendor/ii`. This copies
   the four original fork files, installs `native/mpris` beside `vendor`, and
   mounts its adapter module with a symlink. It does **not** change startup.
3. In the shared native shell startup adapter, add
   `import qs.modules.nativeMediaBridge` and instantiate `NativeMediaBridge {}`
   within the existing `Config.ready` scope.
4. Set `II_NATIVE_MPRIS_COVER_HELPER` in the native launcher's child environment to
   the absolute `native/mpris/fetch-cover` path. Register the four fork source
   overrides, the one command patch, and adapter mount in its provenance verifier.
5. Run `python3 bin/install --activate`. Only the old widget ID is replaced in
   `shell.json`, retaining its placement and inline settings. The old plugin stays
   installed, and a timestamped config/slot backup is retained in `rollback/`.
6. Restart the shared ii and Omarchy processes once through their normal owners.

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
and dynamic native-width replies. Combined production hover/placement still
requires the coordinated shell restart.
