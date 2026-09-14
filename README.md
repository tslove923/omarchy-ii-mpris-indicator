# ii MPRIS Indicator (Omarchy bar-widget)

A now-playing title/artist bar widget for the [Omarchy](https://omarchy.org)
shell, ported from [illogical-impulse](https://github.com/end-4/dots-hyprland)'s
(`ii`) `services/MprisController.qml` + `modules/ii/bar/Media.qml` —
**including** the active-player-selection and browser-media-visibility fix
from `tslove923/dots-hyprland` commit `4090cec2`
(`docs/mpris-active-player-fix.md` in that repo has the full writeup).

This is an independent alternative to Omarchy's own built-in `omarchy.media`
plugin, not a replacement or a fork of it — the two don't share any code or
state, so you can run either (or, in principle, both, though only one bar
slot's worth of "now playing" is generally useful at once).

## What the fix actually changes

Real ii picks the "active" MPRIS player with `trackedPlayer ??
Mpris.players.values[0]`, and `trackedPlayer` gets reassigned on *any*
playback-state change from *any* player. In practice that means: pause
Spotify, then start something in a browser tab — whichever one last touched
`playbackState` "wins", even if it's the one that just paused. The fix
(`MprisController.pickPreferredPlayer()`) instead ranks by playback state —
any currently-*Playing* player outranks a merely-tracked/paused one — and
only lets a transition *to* playing reassign the tracked player, so a
pause/stop doesn't hand control to whatever happens to still exist. It also
tightens `isRealPlayer()` so a browser's native MPRIS bus (Firefox/Chromium)
is only hidden when `plasma-browser-integration` is actually bridging it on
D-Bus right now, instead of unconditionally — the pre-fix version could hide
the only real source of browser-tab media on a system without that bridge
running.

## Scope

Ported:

- `services/MprisController.qml` — the fixed active-player-selection logic,
  almost verbatim (see the file for exactly what changed and why), plus
  `meaningfulPlayers`/`filterDuplicatePlayers`/`likelyDuplicate`, ported from
  `mediaControls/MediaControls.qml`'s half of the same fix commit (the
  trackArtUrl-preferring duplicate-player grouping).
- `BarWidget.qml` — ii's `bar/Media.qml` presentation (play/pause glyph +
  scrolling title/artist label), adapted to Omarchy's `BarWidget` host API,
  plus a hover-preview popup (see below) whose *content* — album art,
  title/artist/album, prev/play-pause/next — mirrors what ii's
  `PlayerControl.qml` shows for a single player.

Hover preview: hovering the widget (briefly, debounced ~400ms open / ~300ms
close so a passing cursor doesn't flash it and there's room to move from the
icon into the popup) opens a small card with album art and transport
controls, built on Omarchy's own `PopupCard` (`triggerMode: "hover"`) rather
than ii's `PanelWindow`-based controls surface. Left/middle-click on the bar
icon itself still toggles play/pause directly, and the back/forward mouse
buttons (or right-click) still skip previous/next, same as ii's `Media.qml`.

Deliberately left out:

- ii's circular playback-position ring (`ClippedFilledCircularProgress`).
- The full expanded transport surface as ii implements it
  (`modules/ii/mediaControls/{MediaControls,PlayerControl}.qml`'s actual
  `PanelWindow` + layer-shell + focus-grab machinery, ~570 lines, plus
  `cava` for a spectrum visualizer and the notifications service) — enough
  additional surface that porting the *mechanism* verbatim didn't fit this
  port's scope as "a clean, self-contained addition." The *content* those
  files show is what the hover preview above reproduces, just on a lighter,
  already-available popup mechanism instead of a from-scratch layer-shell
  window.
- Translation (`Translation.tr(...)` calls are inlined as plain English
  strings) and ii's loop/shuffle/volume properties, which the hover preview
  doesn't expose controls for.

## Config stub

Real ii's `Config.qml` is a ~655-line singleton backed by a live JSON file.
`stubs/Config.qml` here exposes only the handful of option paths the ported
files read (`media.filterDuplicatePlayers`, `bar.verbose`, `bar.borderless`,
`resources.updateInterval`), hardcoded to ii's own defaults. There's no
settings UI and nothing persists — every value is a fixed default baked into
the stub.

## Privacy / network

No external processes are run, and no files are read or written by this
plugin's own code. The only state is what Quickshell's own
`Quickshell.Services.Mpris` module already exposes from D-Bus (MPRIS player
metadata), and the only IPC surface is a handful of parameterless local
transport actions
(`omarchy-shell shell ipc call trevor.ii-mpris-indicator <playPause|previous|next|pauseAll>`),
mirroring the transport buttons on the widget itself.

One exception: the hover-preview popup's album art is loaded from whatever
URL the active MPRIS player announces as `trackArtUrl` — which, for a
browser tab, is typically a remote `https://` image URL the site itself
serves. `BarWidget.isSafeArtUrl()` restricts this to plain `https://` URLs
or a `file://` path under your own `$HOME` (rejecting other schemes and
path traversal). A `file://` path (every player actually seen on this
machine — Plexamp, the Zen/Firefox MPRIS bridge — uses one) is trusted and
used directly, since it's already local. An `https://` URL is fetched
first through `curl --max-filesize`/`--max-time` to a capped-size temp file
under `$XDG_RUNTIME_DIR`, and only that local file is ever handed to Qt's
`Image` element — which has no fetch-size limit of its own, so a
misbehaving player could otherwise make the shell download and decode an
arbitrarily large image just by announcing one. A fetch that's too big,
too slow, or fails outright shows no art, same as the normal "no art"
state.

## Install

```sh
cp -r omarchy-ii-mpris-indicator ~/.config/omarchy/plugins/trevor.ii-mpris-indicator
omarchy-shell shell rescanPlugins
omarchy plugin enable trevor.ii-mpris-indicator
omarchy bar move trevor.ii-mpris-indicator --section right
```

## Removing

```sh
omarchy plugin disable trevor.ii-mpris-indicator
omarchy plugin remove trevor.ii-mpris-indicator
rm -rf ~/.config/omarchy/plugins/trevor.ii-mpris-indicator
```

Nothing else persists: this plugin has no state directory, cache, config
file, credentials, background daemon, or systemd unit of its own to clean up.
