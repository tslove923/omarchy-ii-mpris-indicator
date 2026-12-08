# ii Native MPRIS

Never replace upstream Media.qml or MediaControls.qml with recreated visual QML.
The host Bar.qml is only a transparent geometry/lifecycle adapter. The original
QML executes in the shared native ii runtime's independent qs namespace.

Canonical upstream files live in upstream/ and must remain byte-identical to
provenance/upstream.json. bin/stage-runtime applies only the documented nonvisual
cover downloader command replacement, mounts native adapters and never changes
startup by itself. Native bridge code is explicitly custom, not claimed upstream.

On Wayland, QWindow global coordinates are not authoritative. Use the actual
QsWindow.window, window-local mapToItem, and layer anchors/margins for placement.
Cover URLs must never be interpolated into shell command text.

Keep native tests on a private D-Bus bus/profile with a fake MPRIS player; never
change real playback for smoke tests. Run actual Omarchy host imports in a tiny
isolated surface to test geometry. Existing old plugin/config stays recoverable;
layout migration replaces only the widget ID and rollback is incremental.

Checks: tests/isolated-smoke.sh, tests/wrapper-smoke.sh, Python syntax, source
hash verification, and git diff --check (upstream whitespace is preserved).
