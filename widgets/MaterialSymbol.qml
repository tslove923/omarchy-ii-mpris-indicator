import QtQuick

// Vendored (logic-wise) from illogical-impulse's
// modules/common/widgets/MaterialSymbol.qml. Renders one glyph from the
// Material Symbols Rounded variable font by name (e.g. "play_arrow",
// "skip_next") -- see PlayerControl.qml's TrackChangeButton/play-pause
// button for the real usage this is porting.
//
// Real ii layers this on its own StyledText -> Appearance singleton chain
// (m3 color tokens, shared animation curves, etc.). This plugin has no
// Appearance singleton of its own -- like the rest of BarWidget.qml, it
// colors and sizes things directly off Omarchy's own qs.Commons
// Color/Style tokens at each call site -- so this is a self-contained
// plain-Text port: same font-loading/variable-axis mechanics as ii's
// original, just without that dependency chain, and self-contained to this
// plugin (no cross-plugin import from trevor.ii-control-center's own copy).
Text {
  id: root

  property real iconSize: 16
  // 0 = outlined, 1 = filled -- matches ii's MaterialSymbol "fill" axis.
  property real fill: 0
  readonly property real truncatedFill: fill.toFixed(1) // avoid constant font remapping

  textFormat: Text.PlainText
  renderType: Text.NativeRendering
  horizontalAlignment: Text.AlignHCenter
  verticalAlignment: Text.AlignVCenter

  font {
    family: "Material Symbols Rounded"
    hintingPreference: Font.PreferNoHinting
    pixelSize: root.iconSize
    weight: Font.Normal + (Font.DemiBold - Font.Normal) * root.truncatedFill
    variableAxes: {
      "FILL": root.truncatedFill,
      "opsz": root.iconSize
    }
  }

  Behavior on fill {
    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
  }
}
