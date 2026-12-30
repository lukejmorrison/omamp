import QtQuick

// What the windows read of the player, at rest. A test adds what it needs of it.
QtObject {
  property var remotePlayback: null
  property var currentTrackItem: null
  property string artUrl: ""
  property bool hasMedia: false
  property string statusMessage: ""
  property bool queueLoaded: true
  property var queue: []
  property var auth: null
  property var daemon: null
  property var pendingRemoteSeek: null
  property var currentLyricsSong: null
  property var currentArtists: []
  property bool hasLocalPlayer: false
  property bool currentArtistContextAvailable: false
  property bool currentAlbumContextAvailable: false
  property bool currentTrackSaved: false
  property bool currentTrackSaveAvailable: false
  property bool currentTrackSaveChecking: false
  property bool currentTrackSaveBusy: false
  property bool volumeSupported: true
  property bool volumePending: false
  property bool lyricsPluginBusy: false
  property bool artworkEnabled: true
  property bool showLyrics: true
  property bool showTrackTitle: true
  property bool showArtistName: true
  property bool showPausedTrack: true
  property bool scrollBarText: true
  property bool fixedBarWidth: false
  property bool shortcutHintsEnabled: true
  property bool sleepActive: false
  property string sleepMode: ""
  property double sleepEndsAt: 0
  property real scrollSpeed: 1
  property real maxBarTextWidth: 200
  property int bitrateKbps: 320
  property string volumeDeviceKey: ""
  property string playbackDeviceName: ""
}
