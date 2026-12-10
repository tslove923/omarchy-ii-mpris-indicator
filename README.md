# Omarchical Impulse — MPRIS

An Illogical Impulse media indicator and player popup for the Omarchy bar.

Plugin ID: `omarchical-impulse.mpris`.

## What it does

- Shows the selected media player's title, artist, and playback indicator.
- Opens the original media popup on hover or left-click.
- Provides player selection, transport, seeking, volume, loop, and shuffle
  controls in the popup, plus a Cava visualizer when its backend is available.
- Middle-clicks toggle playback; right-clicks skip to the next track.
- Clicking artwork asks the player to bring its existing app or media tab forward
  through MPRIS Raise, when supported. It does not open a duplicate URL.

Compatible players expose the standard MPRIS D-Bus interface. Available controls
and artwork depend on what each player advertises.

## How it works

Omarchy reserves a fixed-width bar slot and handles its normal pointer/drag
arbitration. The shared
[Control Center runtime](https://github.com/tslove923/omarchy-ii-control-center)
renders the original Illogical Impulse media QML in a small transparent surface
positioned over that slot. The host sends geometry, font, color, and input actions
over IPC. The popup is its own native surface.

There is no additional media shell or notification daemon. A missing host slot
expires after four seconds, so its native indicator does not remain on screen.

## Install

Install and enable **Omarchical Impulse Control Center** first. Its runtime already
contains the matching media bridge and source patches. Install `cava` separately
if you want the visualizer.

```sh
git clone https://github.com/tslove923/omarchy-ii-mpris-indicator.git
cd omarchy-ii-mpris-indicator
python3 bin/install
```

Add **Omarchical Impulse MPRIS** in Omarchy's bar settings. The plugin's **Width**
setting defaults to 180 px; long titles are clipped instead of resizing adjacent
widgets. The compact indicator follows the bar's font and foreground color;
the popup retains its upstream appearance.

The optional `--activate` installer flag can replace a recognized existing media
widget in place, retaining its section and inline settings. No system packages
are installed and no shell restart is performed by this installer.

## Source and development

Original media components and their source hashes are stored in `upstream/` and
`provenance/`. The shared runtime applies documented artwork-download and
activation patches. `bin/stage-runtime` is a development/test tool for an
explicit runtime copy, not a normal installation step. Keep the host adapter and
shared runtime bridge at matching versions.

```sh
bash tests/wrapper-smoke.sh "$PWD"
bash tests/isolated-smoke.sh "$PWD" /path/to/omarchy-ii-control-center
```

Tests use a private D-Bus player fixture and do not control real playback.
Physical dragging and multi-monitor behavior need more coverage. A final archive
run reported zero Cava points despite passing metadata, style, transport, and
artwork activation checks; visualizer/popup timing remains unresolved. This is
development software, with no tagged stable release.
