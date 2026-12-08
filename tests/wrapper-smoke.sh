#!/usr/bin/env bash
# Real Omarchy imports; only the IPC child is replaced, never a UI/service.
set -euo pipefail
checkout=$(realpath "${1:-$(dirname "$0")/..}")
hostroot=${2:-/usr/share/omarchy/shell}
probe=$(mktemp -d /tmp/ii-mpris-host-probe.XXXXXXXX)
for folder in Ui Commons services; do cp -a "$hostroot/$folder" "$probe/$folder"; done
mkdir -p "$probe/fake-bin" "$probe/config" "$probe/state" "$probe/cache"
cat > "$probe/fake-bin/python3" <<'CHILD'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$MPRIS_HOST_PROBE/geometry-argv"
printf '128\n'
CHILD
chmod +x "$probe/fake-bin/python3"
python3 - "$probe" "$checkout" <<'PY'
from pathlib import Path
import json,sys
probe,checkout=map(Path,sys.argv[1:])
(probe/'shell.qml').write_text('''import QtQuick
import QtQuick.Window
import Quickshell
import qs.Ui
ShellRoot {
    property var widget: null
    PanelWindow {
        id: window
        visible: true
        anchors { top: true; left: true }
        margins { left: 20; top: 100 }
        implicitWidth: 400; implicitHeight: 32
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
    }
    Component.onCompleted: {
        const component = Qt.createComponent(@@WRAPPER@@);
        if (component.status !== Component.Ready) { console.error("HOST_FAIL",component.errorString());Qt.quit();return; }
        widget = component.createObject(window.contentItem,{x:17,y:0,width:220,height:32});
        if (!widget) {console.error("HOST_FAIL",component.errorString());Qt.quit();return;}
        console.log("HOST_CREATED");
    }
    Timer { interval: 2400; running: true; onTriggered: {
        console.log("HOST_NATIVE_WIDTH",widget?.nativeWidth);Qt.quit();
    } }
}
'''.replace('@@WRAPPER@@',json.dumps((checkout/'ui/Bar.qml').as_uri())))
PY
MPRIS_HOST_PROBE="$probe" PATH="$probe/fake-bin:$PATH" WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" LANG=C.UTF-8 XDG_CONFIG_HOME="$probe/config" XDG_STATE_HOME="$probe/state" XDG_CACHE_HOME="$probe/cache" timeout 8s dbus-run-session -- qs --no-color -p "$probe" > "$probe/host.log" 2>&1 || { cat "$probe/host.log";exit 1; }
cat "$probe/host.log"
rg -q 'HOST_NATIVE_WIDTH 128' "$probe/host.log"
[[ $(sed -n 2p "$probe/geometry-argv") == geometry ]]
[[ $(sed -n 4p "$probe/geometry-argv") == 37 ]]
[[ $(sed -n 5p "$probe/geometry-argv") == 100 ]]
[[ $(sed -n 6p "$probe/geometry-argv") == 220 ]]
[[ $(sed -n 7p "$probe/geometry-argv") == 32 ]]
cat "$probe/geometry-argv"
if rg 'HOST_FAIL|ReferenceError:|TypeError:|is not a type|Cannot assign to non-existent property' "$probe/host.log";then exit 1;fi
printf 'HOST_WRAPPER_PASS %s\n' "$probe"
