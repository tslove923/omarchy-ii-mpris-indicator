import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Commons
import qs.Ui
import "services"
import "stubs"
import "widgets"

// Ported from illogical-impulse's modules/ii/bar/Media.qml (92 lines) onto
// Omarchy's BarWidget host, backed by this plugin's port of ii's
// services/MprisController.qml (see services/MprisController.qml),
// including tslove923/dots-hyprland commit 4090cec2's active-player-
// selection + browser-media-visibility fix.
//
// The bar glyph + scrolling label below is ii's Media.qml as ported.
// Hovering it also opens a small preview popup -- built on Omarchy's own
// PopupCard (triggerMode: "hover"), not ii's PanelWindow-based
// mediaControls/MediaControls.qml + PlayerControl.qml (~570 more lines
// pulling in cava for a visualizer, GlobalFocusGrab, layer-shell popups,
// Notifications, etc. -- still out of scope, see the top-level README) --
// but its *content* (album art, title/artist/album, prev/play-pause/next)
// mirrors what PlayerControl.qml shows for a single player, since that's
// the actual content this plugin is porting, just re-hosted on a lighter
// popup mechanism.
BarWidget {
  id: root
  moduleName: "trevor.ii-mpris-indicator"

  readonly property MprisPlayer activePlayer: MprisController.activePlayer
  readonly property bool hasMedia: root.activePlayer !== null
  readonly property bool verbose: Config.options.bar.verbose
  property real maxLabelWidth: 180

  // Ported from ii's modules/common/functions/StringUtils.qml
  // (cleanMusicTitle) -- strips a leading "(remix)" / "[HQ]" / etc.
  // bracket annotation some sources prefix onto the title.
  function cleanMusicTitle(title) {
    if (!title) return "";
    title = title.replace(/^ *\([^)]*\) */g, " ");
    title = title.replace(/^ *\[[^\]]*\] */g, " ");
    title = title.replace(/^ *\{[^\}]*\} */g, " ");
    title = title.replace(/^ *【[^】]*】/, "");
    title = title.replace(/^ *《[^》]*》/, "");
    title = title.replace(/^ *「[^」]*」/, "");
    title = title.replace(/^ *『[^』]*』/, "");
    return title.trim();
  }

  // Track metadata comes from other processes' MPRIS announcements
  // (browsers included), so it's treated as untrusted: stripped of
  // markup/control characters and capped in length here, and every Text
  // below is additionally pinned to PlainText rather than left on Qt's
  // default AutoText (which would sniff and render HTML-looking metadata,
  // including remote image tags, as rich text). The stripping matters most
  // for tooltipText, which goes to the host's own showTooltip() -- a sink
  // this plugin can't pin a textFormat on.
  //
  // Filters by code point rather than a regex control-character escape, so
  // this source file has no literal control bytes in it.
  function capped(s, max) {
    if (!s) return "";
    let cleaned = "";
    for (let i = 0; i < s.length && cleaned.length <= max; i++) {
      const ch = s.charAt(i);
      const code = s.charCodeAt(i);
      if (ch === "<" || ch === ">" || ch === "&") continue;
      const isC0 = code <= 31;
      const isDel = code === 127;
      const isC1 = code >= 128 && code <= 159;
      if (isC0 || isDel || isC1) continue;
      cleaned += ch;
    }
    return cleaned.length > max ? cleaned.slice(0, max) : cleaned;
  }

  readonly property string rawTitle: capped(root.activePlayer?.trackTitle ?? "", 300)
  readonly property string cleanedTitle: root.cleanMusicTitle(root.rawTitle) || "No media"
  readonly property string artist: capped(root.activePlayer?.trackArtist ?? "", 300)
  readonly property string album: capped(root.activePlayer?.trackAlbum ?? "", 300)
  readonly property string labelText: `${root.cleanedTitle}${root.artist ? ' • ' + root.artist : ''}`
  readonly property string tooltipText: root.hasMedia ? root.labelText : "No media"

  // MPRIS artUrl is announced by another (possibly untrusted) process, so
  // it isn't handed to Image.source unvalidated -- only a plain https URL
  // or a file:// path under the user's own home is accepted; anything else
  // (other schemes, path traversal outside HOME) is treated as "no art".
  function isSafeArtUrl(url) {
    if (!url) return false;
    if (url.indexOf("https://") === 0) return true;
    if (url.indexOf("file://") === 0) {
      const home = Quickshell.env("HOME") || "";
      return home.length > 0 && url.indexOf("file://" + home + "/") === 0;
    }
    return false;
  }
  readonly property string artUrl: {
    const url = root.activePlayer?.trackArtUrl ?? "";
    return isSafeArtUrl(url) ? url : "";
  }

  // isSafeArtUrl() above bounds *which* resources get fetched, not decode
  // size/bytes for a remote https image -- Image has no such cap of its
  // own, so a misbehaving player could otherwise make the shell fetch and
  // decode an arbitrarily large remote image just by announcing a big
  // trackArtUrl. A file:// path is already local (the player's own art
  // cache under $HOME) and cheap, so it goes to Image.source directly; an
  // https:// URL is fetched here first, through curl's own --max-filesize,
  // to a capped-size local temp file, and only THAT local path is ever
  // handed to Image.source. A fetch that's too large, too slow, or just
  // fails leaves safeArtSource at "" (same as "no art").
  property string safeArtSource: ""
  property string _fetchedArtTempFile: ""

  function _cleanupArtTempFile() {
    if (root._fetchedArtTempFile !== "") {
      cleanupArtProcess.command = ["rm", "-f", root._fetchedArtTempFile];
      cleanupArtProcess.running = true;
      root._fetchedArtTempFile = "";
    }
  }

  onArtUrlChanged: {
    artFetchProcess.running = false;
    root._cleanupArtTempFile();
    if (root.artUrl === "") {
      root.safeArtSource = "";
    } else if (root.artUrl.indexOf("file://") === 0) {
      root.safeArtSource = root.artUrl;
    } else {
      root.safeArtSource = "";
      const runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
      const tempFile = runtimeDir + "/omarchy-ii-mpris-art-" + Date.now() + "-" + Math.floor(Math.random() * 1000000) + ".img";
      artFetchProcess.targetFile = tempFile;
      artFetchProcess.forUrl = root.artUrl;
      // 5MB/8s caps: generous for album art, small enough that a
      // misbehaving/malicious source can't turn this into a slow or
      // space-exhausting fetch.
      artFetchProcess.command = ["curl", "--max-filesize", "5242880", "--max-time", "8", "-sS", "-o", tempFile, root.artUrl];
      artFetchProcess.running = true;
    }
  }

  Process {
    id: artFetchProcess
    property string targetFile: ""
    property string forUrl: ""
    onExited: exitCode => {
      // forUrl guards against a slow fetch for a since-superseded track
      // completing after the fact and showing the wrong art.
      if (exitCode === 0 && forUrl === root.artUrl) {
        root._fetchedArtTempFile = targetFile;
        root.safeArtSource = "file://" + targetFile;
      } else {
        cleanupProc2.command = ["rm", "-f", targetFile];
        cleanupProc2.running = true;
      }
    }
  }
  Process { id: cleanupArtProcess }
  Process { id: cleanupProc2 }
  Component.onDestruction: root._cleanupArtTempFile()

  implicitWidth: row.implicitWidth + Style.space(14)
  implicitHeight: root.barSize

  // Hover-preview open/close, debounced: opening waits a beat so a mouse
  // just passing over the widget doesn't flash the popup, and closing waits
  // a beat so the cursor has time to travel from the widget into the
  // popup (to reach the transport buttons) without it disappearing first.
  property bool widgetHovered: false
  property bool popupOpen: false

  function scheduleOpen() {
    closeTimer.stop();
    if (root.hasMedia) openTimer.restart();
  }
  function scheduleClose() {
    openTimer.stop();
    closeTimer.restart();
  }

  onWidgetHoveredChanged: root.widgetHovered ? root.scheduleOpen() : root.scheduleClose()
  onHasMediaChanged: if (!root.hasMedia) root.popupOpen = false

  Timer {
    id: openTimer
    interval: 400
    onTriggered: root.popupOpen = true
  }
  Timer {
    id: closeTimer
    interval: 300
    onTriggered: {
      if (!root.widgetHovered && !preview.containsMouse) root.popupOpen = false;
    }
  }
  Connections {
    target: preview
    function onContainsMouseChanged() {
      if (preview.containsMouse) closeTimer.stop();
      else root.scheduleClose();
    }
  }

  Timer {
    running: root.activePlayer?.playbackState === MprisPlaybackState.Playing
    interval: Config.options.resources.updateInterval
    repeat: true
    onTriggered: root.activePlayer.positionChanged()
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.hasMedia ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton
    onPressed: (event) => {
      if (!root.activePlayer) return;
      if (event.button === Qt.MiddleButton || event.button === Qt.LeftButton) {
        MprisController.togglePlaying();
      } else if (event.button === Qt.BackButton) {
        MprisController.previous();
      } else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton) {
        MprisController.next();
      }
    }
    onEntered: {
      root.widgetHovered = true;
      if (!root.hasMedia && root.bar) root.bar.showTooltip(root, root.tooltipText);
    }
    onExited: {
      root.widgetHovered = false;
      if (root.bar) root.bar.hideTooltip(root);
    }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)

    MaterialSymbol {
      id: glyph
      anchors.verticalCenter: parent.verticalCenter
      // Same MaterialSymbol names/fill as the hover-popup's play-pause
      // button (already fixed) -- this bar-icon glyph used to be a literal
      // Unicode emoji ("⏸"/"▶"/"♪"), which renders as full-color emoji on
      // most systems (the reported "yellow"), ignores color entirely, and
      // reads ambiguously at bar-icon size (the reported "backwards" look).
      text: root.hasMedia ? (root.activePlayer.isPlaying ? "pause" : "play_arrow") : "music_note"
      fill: root.hasMedia && root.activePlayer.isPlaying ? 1 : 0
      color: root.bar ? root.bar.barForeground : Color.foreground
      iconSize: Style.font.body
    }

    Item {
      id: scrollClip
      visible: root.verbose && root.hasMedia && !root.vertical
      width: Math.min(root.maxLabelWidth, labelItem.implicitWidth)
      height: glyph.height
      clip: true
      anchors.verticalCenter: parent.verticalCenter

      Text {
        id: labelItem
        textFormat: Text.PlainText
        text: root.labelText
        color: root.bar ? root.bar.barForeground : Color.foreground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
        anchors.verticalCenter: parent.verticalCenter

        property bool needsScroll: implicitWidth > scrollClip.width

        // BUG FIX: switching from a long (actively scrolling) title to a
        // shorter one -- e.g. the exact "pause Spotify, play something else"
        // scenario -- flips needsScroll to false and stops this animation,
        // but a stopped NumberAnimation leaves `x` frozen wherever it had
        // scrolled to (often deep negative, mid-loop). scrollClip.width also
        // shrinks immediately to fit the new (short) text, so that frozen
        // negative x now sits entirely outside scrollClip's [0, width] clip
        // region: the new title is set correctly (root.activePlayer?.
        // trackTitle updates within ~150ms, confirmed live) but renders
        // fully clipped-away/invisible -- exactly the "blank label" bug --
        // until some later, unrelated title happens to need scrolling again
        // and restarts the animation from its own valid on-screen `from`.
        // Resetting x to 0 whenever the animation isn't running (not just
        // for this specific transition) keeps a non-scrolling label always
        // on-screen instead of relying on that coincidence.
        NumberAnimation on x {
          running: labelItem.needsScroll && scrollClip.visible
          loops: Animation.Infinite
          duration: Math.max(6000, labelItem.implicitWidth * 25)
          from: scrollClip.width
          to: -labelItem.implicitWidth
          easing.type: Easing.Linear
          onRunningChanged: if (!running) labelItem.x = 0
        }
      }
    }
  }

  PopupCard {
    id: preview
    anchorItem: root
    bar: root.bar
    owner: root
    triggerMode: "hover"
    open: root.popupOpen
    contentWidth: preview.fittedContentWidth(Style.space(240))
    contentHeight: preview.fittedContentHeight(previewColumn.implicitHeight)

    ColumnLayout {
      id: previewColumn
      anchors.fill: parent
      spacing: Style.space(10)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(10)

        Rectangle {
          Layout.preferredWidth: Style.space(56)
          Layout.preferredHeight: Style.space(56)
          radius: Style.spacing.labelGap
          color: Qt.darker(Color.popups.text, 3)
          clip: true

          Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: root.safeArtSource
            visible: root.safeArtSource !== ""
            sourceSize.width: 112
            sourceSize.height: 112
          }

          MaterialSymbol {
            anchors.centerIn: parent
            visible: root.safeArtSource === ""
            text: "music_note"
            iconSize: Style.font.displayLarge
            color: Color.popups.text
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(2)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: root.cleanedTitle
            color: Color.popups.text
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }
          Text {
            Layout.fillWidth: true
            visible: root.artist !== ""
            textFormat: Text.PlainText
            text: root.artist
            color: Color.popups.text
            opacity: 0.8
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }
          Text {
            Layout.fillWidth: true
            visible: root.album !== ""
            textFormat: Text.PlainText
            text: root.album
            color: Color.popups.text
            opacity: 0.6
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
        spacing: Style.space(6)

        // Real icons, ported from ii's PlayerControl.qml TrackChangeButton /
        // play-pause button (Material Symbol names "skip_previous",
        // "play_arrow"/"pause", "skip_next") via the vendored
        // widgets/MaterialSymbol.qml -- not the literal Unicode glyphs
        // ("⏮"/"⏸"/"▶"/"⏭") this used to use, which render as full-color
        // emoji on most systems (hence yellow) and, being color-emoji
        // glyphs, ignore any color/foreground property entirely. Omarchy's
        // own Button still supplies the hit target/hover/press chrome
        // (iconText left unset), sized reactively off the icon's own
        // implicit size the same way it would size around built-in
        // icon/text content.
        Button {
          id: prevButton
          foreground: Color.popups.text
          // Not gated on MprisController.canGoPrevious -- see the comment
          // on that property in services/MprisController.qml (Plexamp
          // reports it false unconditionally while Previous() works fine).
          enabled: root.hasMedia
          opacity: enabled ? 1.0 : 0.4
          implicitWidth: prevIcon.implicitWidth + horizontalPadding * 2
          implicitHeight: prevIcon.implicitHeight + verticalPadding * 2
          onClicked: MprisController.previous()

          MaterialSymbol {
            id: prevIcon
            anchors.centerIn: parent
            text: "skip_previous"
            iconSize: Style.font.icon
            color: Color.popups.text
          }
        }
        Button {
          id: playPauseButton
          foreground: Color.popups.text
          enabled: MprisController.canTogglePlaying
          opacity: enabled ? 1.0 : 0.4
          implicitWidth: playPauseIcon.implicitWidth + horizontalPadding * 2
          implicitHeight: playPauseIcon.implicitHeight + verticalPadding * 2
          onClicked: MprisController.togglePlaying()

          MaterialSymbol {
            id: playPauseIcon
            anchors.centerIn: parent
            text: root.hasMedia && root.activePlayer.isPlaying ? "pause" : "play_arrow"
            iconSize: Style.font.iconLarge
            fill: 1
            color: Color.popups.text
          }
        }
        Button {
          id: nextButton
          foreground: Color.popups.text
          // Not gated on MprisController.canGoNext -- see the comment on
          // that property in services/MprisController.qml (Plexamp reports
          // it false unconditionally while Next() works fine).
          enabled: root.hasMedia
          opacity: enabled ? 1.0 : 0.4
          implicitWidth: nextIcon.implicitWidth + horizontalPadding * 2
          implicitHeight: nextIcon.implicitHeight + verticalPadding * 2
          onClicked: MprisController.next()

          MaterialSymbol {
            id: nextIcon
            anchors.centerIn: parent
            text: "skip_next"
            iconSize: Style.font.icon
            color: Color.popups.text
          }
        }
      }
    }
  }
}
