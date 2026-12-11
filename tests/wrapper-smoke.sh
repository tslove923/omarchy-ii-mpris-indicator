#!/usr/bin/env bash
# Real Omarchy imports; only the IPC child is replaced, never a UI/service.
set -euo pipefail
checkout=$(realpath "${1:-$(dirname "$0")/..}")
hostroot=${2:-/usr/share/omarchy/shell}
probe=$(mktemp -d /tmp/ii-mpris-host-probe.XXXXXXXX)
for folder in Ui Commons services; do cp -a "$hostroot/$folder" "$probe/$folder"; done
mkdir -p "$probe/fake-bin" "$probe/config" "$probe/state" "$probe/cache"
mkdir -p "$probe/config/fontconfig"
# Reproduce the real failure: only the host executable gets the UI font alias.
cat > "$probe/config/fontconfig/fonts.conf" <<'FONTCONFIG'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig><match target="pattern">
  <test name="prgname"><string>quickshell</string></test>
  <test name="family" qual="any"><string>monospace</string></test>
  <edit name="family" mode="prepend_first" binding="strong"><string>Google Sans Flex</string></edit>
</match></fontconfig>
FONTCONFIG
expected_family=$(XDG_CONFIG_HOME="$probe/config" fc-match -f '%{family[0]}' 'monospace:prgname=quickshell')
cat > "$probe/fake-bin/python3" <<'CHILD'
#!/usr/bin/env bash
if [[ "$2" == action ]]; then
  printf '%s\n' "$3" >> "$MPRIS_HOST_PROBE/actions"
else
  printf '%s\n' "$@" > "$MPRIS_HOST_PROBE/geometry-argv"
printf '%s\n' "$2" >> "$MPRIS_HOST_PROBE/geometry-actions"
fi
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
    QtObject {
        id: barApi
        property bool vertical: false
        property int barSize: 32
        property string fontFamily: "monospace"
        property color barForeground: "#cdd6f4"
        property color urgent: "#ff0000"
        property bool foregroundAnimationEnabled: true
        property var targets: []
        function registerClickTarget(target) { targets = targets.concat([target]); }
        function unregisterClickTarget(target) { targets = targets.filter(t => t !== target); }
        function showTooltip(target, text) {}
        function hideTooltip(target) {}
    }
    PanelWindow {
        id: window
        property bool underFullscreen: false
        visible: true
        anchors { top: true; left: true }
        margins { left: 20; top: 100 }
        implicitWidth: 400; implicitHeight: 32
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
    }
    Timer { interval: 400; running: true; onTriggered: window.underFullscreen = true }
    Timer { interval: 900; running: true; onTriggered: window.underFullscreen = false }
    Component.onCompleted: {
        const component = Qt.createComponent(@@WRAPPER@@);
        if (component.status !== Component.Ready) { console.error("HOST_FAIL",component.errorString());Qt.quit();return; }
        widget = component.createObject(window.contentItem,{bar:barApi,x:17,y:0,width:220,height:32});
        if (!widget) {console.error("HOST_FAIL",component.errorString());Qt.quit();return;}
        console.log("HOST_CREATED");
    }
    Timer { interval: 1600; running: true; onTriggered: {
        if (barApi.targets.length !== 1) { console.error("HOST_FAIL click target registration"); Qt.quit(); return; }
        barApi.targets[0].triggerPress(Qt.LeftButton);
        barApi.targets[0].triggerPress(Qt.MiddleButton);
        console.log("HOST_INPUT_PASS");
    } }
    Timer { interval: 3000; running: true; onTriggered: {
        console.log("HOST_NATIVE_WIDTH",widget?.nativeWidth);
        console.log("HOST_RESERVED_WIDTH",widget?.implicitWidth);Qt.quit();
    } }
}
'''.replace('@@WRAPPER@@',json.dumps((checkout/'ui/Bar.qml').as_uri())))
PY
MPRIS_HOST_PROBE="$probe" PATH="$probe/fake-bin:$PATH" WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" LANG=C.UTF-8 XDG_CONFIG_HOME="$probe/config" XDG_STATE_HOME="$probe/state" XDG_CACHE_HOME="$probe/cache" timeout 8s dbus-run-session -- quickshell --no-color -p "$probe" > "$probe/host.log" 2>&1 || { cat "$probe/host.log";exit 1; }
cat "$probe/host.log"
rg -q 'HOST_NATIVE_WIDTH 128' "$probe/host.log"
rg -q 'HOST_RESERVED_WIDTH 180' "$probe/host.log"
rg -q 'HOST_INPUT_PASS' "$probe/host.log"
[[ $(sed -n 1p "$probe/actions") == left ]]
[[ $(sed -n 2p "$probe/actions") == middle ]]
[[ $(sed -n 2p "$probe/geometry-argv") == geometryThemed ]]
[[ $(sed -n 4p "$probe/geometry-argv") == 37 ]]
[[ $(sed -n 5p "$probe/geometry-argv") == 100 ]]
[[ $(sed -n 6p "$probe/geometry-argv") == 220 ]]
[[ $(sed -n 7p "$probe/geometry-argv") == 32 ]]
[[ $(sed -n 8p "$probe/geometry-argv") == "$expected_family" ]]
[[ $(sed -n 8p "$probe/geometry-argv") != monospace ]]
[[ $(sed -n 9p "$probe/geometry-argv") -gt 0 ]]
[[ $(sed -n 10p "$probe/geometry-argv") == \#* ]]
python3 - "$probe/geometry-actions" <<'CHECK'
from pathlib import Path
import sys
rows=Path(sys.argv[1]).read_text().splitlines()
hidden=rows.index('hide')
assert any(row.startswith('geometry') for row in rows[:hidden]), rows
assert any(row.startswith('geometry') for row in rows[hidden+1:]), rows
print('HOST_FULLSCREEN_HIDE_AND_RESTORE_PASS')
CHECK
cat "$probe/geometry-argv"
if rg 'HOST_FAIL|ReferenceError:|TypeError:|is not a type|Cannot assign to non-existent property' "$probe/host.log";then exit 1;fi
printf 'HOST_WRAPPER_PASS %s\n' "$probe"
