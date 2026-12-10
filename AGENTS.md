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

Deployment check: inspect the installed plugin path instead of assuming it is a
symlink to the checkout. The MPRIS adapter can be an independent installed copy
even when the shared runtime plugin is symlinked. Deploy the host input
adapter and native bridge together: an input-transparent bridge paired with an
old host adapter silently loses all clicks. Compare installed bytes, confirm
the host's plugin-reload log, and probe IPC with the live desktop environment
(especially WAYLAND_DISPLAY); bare SSH IPC can select a different instance set.

Checks: tests/isolated-smoke.sh, tests/wrapper-smoke.sh, Python syntax, source
hash verification, and git diff --check (upstream whitespace is preserved).

After updates use bin/install: a rescan can retain old QML handlers. Verify a new
Omarchy PID and running runtime build. Host adapters use II_NATIVE_RUNTIME, never
the Control Center plugin path. Control Center is optional.

## Agent attribution

Credit work performed by OpenAI Codex with the commit trailer
`Co-authored-by: Codex <codex@openai.com>`. Do not attribute Codex work to Claude.
Preserve genuine author/co-author credits in inherited history; do not rewrite
previous contributors' work to change the GitHub contributors display.
