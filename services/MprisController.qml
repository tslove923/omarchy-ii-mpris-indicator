pragma Singleton
pragma ComponentBehavior: Bound

// Ported from illogical-impulse's services/MprisController.qml (208 lines),
// INCLUDING the active-player-selection + browser-media-visibility fix from
// tslove923/dots-hyprland commit 4090cec2 ("fix(media): MPRIS active-player
// selection and browser media visibility") -- see that repo's
// docs/mpris-active-player-fix.md for the full rationale. Original ii file
// credits https://git.outfoxxed.me/outfoxxed/nixnew (no license, but the
// author is okay with redistribution).
//
// The only changes beyond the fix commit itself: Config.options.media.* now
// comes from this plugin's own tiny stub (../stubs/Config.qml) instead of
// ii's real Config.qml singleton, and Translation.tr(...) calls are inlined
// as plain English strings (translation is out of scope for this port).
// loopState/shuffle/volume plumbing was dropped too -- its only consumer in
// real ii is mediaControls/MediaControls.qml + PlayerControl.qml (the full
// expanded transport), which isn't in scope for this plugin (see the
// top-level README for why).
//
// meaningfulPlayers below IS ported from that file, though: commit
// 4090cec2 touched MediaControls.qml's own duplicate-player grouping too
// (the same browser/plasma-bridge dedup problem, one level up from
// isRealPlayer()'s bus-name filter), and it's small and self-contained
// enough to bring over as this controller's own de-duplicated player list.

import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../stubs"

/**
 * A service that provides easy access to the active Mpris player.
 */
Singleton {
	id: root
	property list<MprisPlayer> players: Mpris.players.values.filter(player => isRealPlayer(player));
	property MprisPlayer trackedPlayer: null;
	// FIX (4090cec2): prioritizes the actually-playing MPRIS source over
	// whichever player last touched trackedPlayer -- see
	// pickPreferredPlayer() below. Previously this was just
	// `trackedPlayer ?? Mpris.players.values[0] ?? null`, which could
	// leave a paused player "active" while something else was audibly
	// playing.
	property MprisPlayer activePlayer: pickPreferredPlayer();
	signal trackChanged(reverse: bool);

	property bool __reverse: false;

	property var activeTrack;

	readonly property bool hasActivePlasmaIntegration: Mpris.players.values.some(
		p => p.dbusName?.startsWith('org.mpris.MediaPlayer2.plasma-browser-integration')
	)

	// FIX (4090cec2): only hide the native browser MPRIS buses
	// (firefox/chromium) when plasma-browser-integration is actually
	// bridging them onto its own bus name right now. Filtering them
	// unconditionally -- the pre-fix behavior -- could hide the only real
	// source of browser-tab media on a system without the bridge running,
	// which is the "browser media visibility" bug this addressed.
	function isRealPlayer(player) {
        if (!Config.options.media.filterDuplicatePlayers) {
            return true;
        }
        return (
            // Remove native browser buses only if plasma-browser-integration is actually active on D-Bus
            !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.firefox')) && !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.chromium')) &&
            // playerctld just copies other buses and we don't need duplicates
            !player.dbusName?.startsWith('org.mpris.MediaPlayer2.playerctld') &&
            // Non-instance mpd bus
            !(player.dbusName?.endsWith('.mpd') && !player.dbusName.endsWith('MediaPlayer2.mpd')));
    }

	// Ported from ii's modules/ii/mediaControls/MediaControls.qml
	// (filterDuplicatePlayers/likelyDuplicate, part of commit 4090cec2) --
	// a second, finer-grained dedup pass on top of isRealPlayer()'s bus-name
	// filter above. isRealPlayer() only knows to drop a browser's *native*
	// MPRIS bus once plasma-browser-integration bridges it; this groups any
	// remaining players that look like the same underlying track (same bus,
	// matching title/artist, or matching position+length) and keeps one
	// representative per group -- preferring whichever has real album art,
	// since a bridged duplicate sometimes lacks trackArtUrl where the
	// original source has it.
	readonly property var meaningfulPlayers: filterDuplicatePlayers(players)

	function normalizedTrackText(text) {
		return (text || "").toString().trim().toLowerCase();
	}

	function likelyDuplicate(p1, p2) {
		if (!p1 || !p2)
			return false;

		const sameBus = p1.dbusName && p2.dbusName && p1.dbusName === p2.dbusName;
		const title1 = normalizedTrackText(p1.trackTitle);
		const title2 = normalizedTrackText(p2.trackTitle);
		const artist1 = normalizedTrackText(p1.trackArtist);
		const artist2 = normalizedTrackText(p2.trackArtist);

		const titleSimilar = title1.length > 0 && title2.length > 0 && (title1 === title2 || (title1.length >= 12 && title2.length >= 12 && (title1.includes(title2) || title2.includes(title1))));
		const artistSimilar = artist1.length > 0 && artist2.length > 0 && artist1 === artist2;
		const length1 = Number(p1.length || 0);
		const length2 = Number(p2.length || 0);
		const position1 = Number(p1.position || 0);
		const position2 = Number(p2.position || 0);
		const timingSimilar = length1 > 0 && length2 > 0 && Math.abs(length1 - length2) <= 2 && Math.abs(position1 - position2) <= 2;

		return sameBus || (titleSimilar && (artistSimilar || timingSimilar));
	}

	function filterDuplicatePlayers(candidatePlayers) {
		let filtered = [];
		let used = new Set();

		for (let i = 0; i < candidatePlayers.length; ++i) {
			if (used.has(i))
				continue;
			let p1 = candidatePlayers[i];
			let group = [i];

			for (let j = i + 1; j < candidatePlayers.length; ++j) {
				let p2 = candidatePlayers[j];
				if (likelyDuplicate(p1, p2)) {
					group.push(j);
				}
			}

			let chosenIdx = group.find(idx => candidatePlayers[idx].trackArtUrl && candidatePlayers[idx].trackArtUrl.length > 0);
			if (chosenIdx === undefined)
				chosenIdx = group[0];

			filtered.push(candidatePlayers[chosenIdx]);
			group.forEach(idx => used.add(idx));
		}
		return filtered;
	}

	// FIX (4090cec2): ranks candidates by playback state -- any currently
	// Playing player wins over a merely tracked/paused one, and among
	// several Playing players the previously-tracked one is preferred (so
	// a live selection doesn't jitter between two simultaneously-playing
	// sources). Falls back to the tracked player, then the first real
	// player, exactly like the pre-fix behavior did when nothing is
	// playing at all.
	function pickPreferredPlayer() {
		const realPlayers = players;
		if (!realPlayers || realPlayers.length === 0) {
			return null;
		}

		const playingPlayers = realPlayers.filter(player => player?.playbackState?.isPlaying || player?.isPlaying);
		if (playingPlayers.length > 0) {
			if (trackedPlayer && playingPlayers.indexOf(trackedPlayer) !== -1) {
				return trackedPlayer;
			}
			return playingPlayers[0];
		}

		if (trackedPlayer && realPlayers.indexOf(trackedPlayer) !== -1) {
			return trackedPlayer;
		}

		return realPlayers[0];
	}

	// Original stuff from fox below
	Instantiator {
		model: Mpris.players;

		Connections {
			required property MprisPlayer modelData;
			target: modelData;

			Component.onCompleted: {
				if (root.trackedPlayer == null || modelData.isPlaying) {
					root.trackedPlayer = modelData;
				}
			}

			Component.onDestruction: {
				if (root.trackedPlayer == null || !root.trackedPlayer.isPlaying) {
					for (const player of Mpris.players.values) {
						if (player.playbackState.isPlaying) {
							root.trackedPlayer = player;
							break;
						}
					}

					if (trackedPlayer == null && Mpris.players.values.length != 0) {
						trackedPlayer = Mpris.players.values[0];
					}
				}
			}

			// FIX (4090cec2): a transition to *not playing* no longer
			// forces trackedPlayer to follow that player -- only a
			// transition *to* playing switches the active player, or
			// backfilling when there's no tracked player yet or the
			// tracked one has itself stopped/paused. Previously any
			// playback-state change on any player reassigned
			// trackedPlayer unconditionally, which is what let "whichever
			// player registered/changed state last" win over whatever was
			// actually playing.
			function onPlaybackStateChanged() {
				if (modelData.playbackState.isPlaying || modelData.isPlaying) {
					if (root.trackedPlayer !== modelData) root.trackedPlayer = modelData;
				} else if (root.trackedPlayer == null || !root.trackedPlayer.playbackState.isPlaying) {
					root.trackedPlayer = modelData;
				}
			}
		}
	}

	Connections {
		target: activePlayer

		function onPostTrackChanged() {
			root.updateTrack();
		}

		function onTrackArtUrlChanged() {
			if (root.activePlayer.uniqueId == root.activeTrack.uniqueId && root.activePlayer.trackArtUrl != root.activeTrack.artUrl) {
				// cantata likes to send cover updates *BEFORE* updating the track info.
				// as such, art url changes shouldn't be able to break the reverse animation
				const r = root.__reverse;
				root.updateTrack();
				root.__reverse = r;
			}
		}
	}

	onActivePlayerChanged: this.updateTrack();

	function updateTrack() {
		this.activeTrack = {
			uniqueId: this.activePlayer?.uniqueId ?? 0,
			artUrl: this.activePlayer?.trackArtUrl ?? "",
			title: this.activePlayer?.trackTitle || "Unknown Title",
			artist: this.activePlayer?.trackArtist || "Unknown Artist",
			album: this.activePlayer?.trackAlbum || "Unknown Album",
		};

		this.trackChanged(__reverse);
		this.__reverse = false;
	}

	property bool isPlaying: this.activePlayer && this.activePlayer.isPlaying;
	property bool canTogglePlaying: this.activePlayer?.canTogglePlaying ?? false;
	function togglePlaying() {
		if (this.canTogglePlaying) this.activePlayer.togglePlaying();
	}

	// canGoPrevious/canGoNext mirror the player's own MPRIS CanGoPrevious/
	// CanGoNext, but previous()/next() below deliberately do NOT gate on
	// them: Plexamp (org.mpris.MediaPlayer2.Plexamp) reports both false
	// unconditionally while its Previous()/Next() methods work fine --
	// confirmed directly over D-Bus (busctl call ... Next with
	// CanGoNext=false still advanced the track). MPRIS's spec intent for
	// these flags is "hide a control the player genuinely can't do" (e.g.
	// a live stream with no track boundary), but plenty of real players
	// misreport them, and calling Previous/Next on a player that truly
	// doesn't support it is a harmless no-op, not an error -- so it's
	// better to always attempt the call than to trust the flag and leave
	// working controls looking (and acting) permanently disabled.
	property bool canGoPrevious: this.activePlayer?.canGoPrevious ?? false;
	function previous() {
		if (this.activePlayer) {
			this.__reverse = true;
			this.activePlayer.previous();
		}
	}

	property bool canGoNext: this.activePlayer?.canGoNext ?? false;
	function next() {
		if (this.activePlayer) {
			this.__reverse = false;
			this.activePlayer.next();
		}
	}

	function setActivePlayer(player: MprisPlayer) {
		const targetPlayer = player ?? Mpris.players[0];

		if (targetPlayer && this.activePlayer) {
			this.__reverse = Mpris.players.indexOf(targetPlayer) < Mpris.players.indexOf(this.activePlayer);
		} else {
			// always animate forward if going to null
			this.__reverse = false;
		}

		this.trackedPlayer = targetPlayer;
	}

	// Parameterless, non-destructive local transport controls only --
	// mirrors trevor.ii-clock's own IpcHandler pattern. Target name matches
	// this plugin's id rather than ii's original bare "mpris" to avoid
	// colliding with any other quickshell instance's IPC target of the
	// same name.
	IpcHandler {
		target: "trevor.ii-mpris-indicator"

		function pauseAll(): void {
			for (const player of Mpris.players.values) {
				if (player.canPause) player.pause();
			}
		}

		function playPause(): void { root.togglePlaying(); }
		function previous(): void { root.previous(); }
		function next(): void { root.next(); }
	}
}
