#!/usr/bin/env bash
set -euo pipefail
source_root=$(realpath "${1:-$(dirname "$0")/..}")
control_root=${2:-$HOME/.config/omarchy/plugins/omarchical-impulse.control-center}
probe_root=$(mktemp -d /tmp/ii-native-mpris-probe.XXXXXXXX)
mkdir -p "$probe_root/plugin/vendor"
cp -a "$control_root/vendor/ii" "$probe_root/plugin/vendor/ii"
python3 "$source_root/bin/stage-runtime" "$probe_root/plugin/vendor/ii"
cp "$source_root/tests/native-probe.qml" "$probe_root/plugin/vendor/ii/shell.qml"
export II_NATIVE_HOME="$probe_root/profile"
export WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-1}
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
export HYPRLAND_INSTANCE_SIGNATURE=${HYPRLAND_INSTANCE_SIGNATURE:-$(hyprctl instances -j | jq -r '.[0].instance')}
python3 "$control_root/bin/ii-control-center" prepare
export XDG_CONFIG_HOME="$II_NATIVE_HOME/config" XDG_STATE_HOME="$II_NATIVE_HOME/state" XDG_CACHE_HOME="$II_NATIVE_HOME/cache"
export II_NATIVE_MPRIS_COVER_HELPER="$probe_root/plugin/native/mpris/fetch-cover"
export FIXTURE_LOG="$probe_root/fixture.log" FIXTURE_ART="$probe_root/art.svg" FIXTURE_SCRIPT="$source_root/tests/mpris-fixture.py" PROBE_RUNTIME="$probe_root/plugin/vendor/ii"
printf '%s' '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="blue"/></svg>' > "$FIXTURE_ART"
printf 'Artifacts: %s\n' "$probe_root"
timeout 12s dbus-run-session -- bash -c '
python3 "$FIXTURE_SCRIPT" &
fixture_pid=$!
trap "kill $fixture_pid 2>/dev/null || true" EXIT
sleep 0.5
qs --no-color -p "$PROBE_RUNTIME"
sleep 0.3
'  > "$probe_root/native.log" 2>&1 || { cat "$probe_root/native.log"; exit 1; }
cat "$probe_root/native.log"
rg -q NATIVE_MPRIS_PASS "$probe_root/native.log"
rg -q NATIVE_STYLE_PASS "$probe_root/native.log"
rg -q 'NATIVE_MPRIS_VISUALIZER [1-9][0-9]*' "$probe_root/native.log"
rg -q 'NATIVE_MPRIS_PLAYER Original QML Test' "$probe_root/native.log"
rg -q PlayPause "$FIXTURE_LOG"
rg -q Next "$FIXTURE_LOG"
rg -q Previous "$FIXTURE_LOG"
rg -q Raise "$FIXTURE_LOG"
find "$XDG_CACHE_HOME" -path '*/media/coverart/*' -type f | rg -q .
if rg 'TypeError:|ReferenceError:|is not a type|Type .* unavailable|Cannot assign to non-existent property|module .* is not installed' "$probe_root/native.log"; then exit 1; fi
