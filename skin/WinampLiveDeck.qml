import QtQuick
import "."

// The main window, playing what the model plays.
WinampDeck {
  id: root
  property var model: null
  readonly property var service: model ? model.player : null
  readonly property var panel: model ? model.panel : null
  playing: !!model && model.playing
  dancing: !!model && model.sounding
  busy: WinampEngine.busy
  hasTrack: !!model && model.hasTrack
  elapsedMs: Math.round((service ? service.positionSeconds : 0) * 1000)
  progress: service && service.lengthSeconds > 0 ? Math.max(0, Math.min(1, service.positionSeconds / service.lengthSeconds)) : 0
  volume: service ? service.volume : 0.5
  shuffleOn: !!model && model.shownShuffle
  repeatMode: model ? model.shownRepeatMode : "off"
  marqueeText: model ? model.marquee : ""
  note: model ? model.note : ""
  noteTick: model ? model.noteTick : 0
  hint: model ? model.hint : ""
  kbps: service ? String(service.bitrateKbps) : "320"
  khz: WinampEngine.khz
  eqActive: Skin.winampShowEq
  plActive: Skin.winampShowPl
  onPrevClicked: model.deck("prev")
  onPlayClicked: model.deck("play")
  onPauseClicked: model.deck("pause")
  onStopClicked: model.deck("stop")
  onNextClicked: model.deck("next")
  onEjectClicked: model.deck("eject")
  onShuffleClicked: if (model) model.toggleShuffle()
  onRepeatClicked: if (model) model.cycleRepeat()
  onEqClicked: Skin.setWinamp({ winampShowEq: !Skin.winampShowEq })
  onPlClicked: Skin.setWinamp({ winampShowPl: !Skin.winampShowPl })
  onSeekMoved: function(fraction) { if (service && service.lengthSeconds > 0) service.seekSeconds(Math.round(fraction * service.lengthSeconds)) }
  onVolumeMoved: function(fraction) { if (panel) panel.setPanelVolume(fraction, true) }
  onWheelTurned: function(way) { if (panel) panel.adjustVolume(way * 0.05) }
  onCloseClicked: if (panel) panel.requestClose()
}
