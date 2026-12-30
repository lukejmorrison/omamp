import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Shell
import qs.Ui
import "skin"
import "skin" as Theme

import "Api.js" as Api

BarWidget {
  id: root

  moduleName: "itskaitou.omamp"

  readonly property var spotifyService: bar && bar.shell
    ? bar.shell.serviceFor("itskaitou.omamp") : null
  // What plays: Spotify, or this computer with a file or a YouTube song, which answers the same way.
  readonly property var spotify: WinampEngine.session ? WinampEngine.face : spotifyService
  readonly property color foreground: bar && !Skin.on ? bar.foreground : Theme.Color.foreground
  // The bar keeps the shell's own look; a skin only dresses the popup.
  readonly property string popupFont: Skin.on ? Skin.family
    : bar ? bar.fontFamily : Style.font.family
  readonly property color muted: Theme.Color.muted
  readonly property string surfaceKey: "spotify-popup-" + String(root)
  readonly property string lyricsRequestKey: surfaceKey + "-lyrics"
  readonly property string barText: spotify
    ? Api.barTrackText(spotify.title, spotify.artist,
      spotify.showTrackTitle, spotify.showArtistName, spotify.playing,
      spotify.showPausedTrack) : ""
  readonly property bool miniPlayerEnabled:
    String(root.setting("showMiniPlayer", "On")) !== "Off"
  readonly property bool vinylRecordEnabled:
    String(root.setting("showVinylRecord", "Off")) === "On"
  readonly property bool iconOnly: !spotify || vertical || !spotify.hasMedia
    || barText === ""
  property bool popupOpen: false
  property bool contextMenuVisible: false
  property bool lyricsInstallPromptVisible: false
  property bool miniShortcutHelpVisible: false
  property bool popoutSwitchClosing: false
  property bool miniCursorActive: false
  property string miniCursor: "play"
  property bool shortcutModeLatched: false
  property int heldModifierFlags: 0
  property bool pendingShortcutLatch: false
  readonly property bool shortcutHintsEnabled: spotify
    ? spotify.shortcutHintsEnabled
    : String(root.setting("shortcutHints", "On")) !== "Off"
  readonly property bool shortcutHintsActive: shortcutHintsEnabled
    && shortcutModeLatched && !miniShortcutHelpVisible
    && !lyricsInstallPromptVisible
  readonly property bool shortcutHintsInPopup: shortcutHintsEnabled
    && shortcutModeLatched
  readonly property bool hintCtrlHeld: (heldModifierFlags & Qt.ControlModifier) !== 0
  readonly property bool hintShiftHeld: (heldModifierFlags & Qt.ShiftModifier) !== 0
  readonly property bool hintAltHeld: (heldModifierFlags & Qt.AltModifier) !== 0

  component KeyHint: ShortcutHint {
    ctrlHeld: root.hintCtrlHeld
    shiftHeld: root.hintShiftHeld
    altHeld: root.hintAltHeld
    active: root.shortcutHintsActive
    foreground: root.foreground
    accent: Theme.Color.accent
  }
  readonly property bool opened: popupOpen
  readonly property var miniShortcutRows: spotify && spotify.showLyrics
    ? allMiniShortcutRows
    : allMiniShortcutRows.filter(function(row) { return row.keys !== "Ctrl+Shift+L" })
  readonly property var allMiniShortcutRows: [
    { keys: "Tab / arrows / HJKL", action: "Select a control" },
    { keys: "Enter", action: "Activate selected button" },
    { keys: "Left / Right", action: "Adjust selected slider" },
    { keys: "Space", action: "Play or pause" },
    { keys: "Ctrl+Left / Right", action: "Previous or next track" },
    { keys: "Shift+Left / Right", action: "Seek 10 seconds" },
    { keys: "Ctrl+Up / Down", action: "Change volume" },
    { keys: "M", action: "Mute or restore volume" },
    { keys: "Ctrl+S / Ctrl+R", action: "Shuffle / repeat" },
    { keys: "Ctrl+Shift+L", action: "Open lyrics" },
    { keys: "Ctrl+Shift+A", action: "Open the current artist" },
    { keys: "Ctrl+Shift+B", action: "Open the current album" },
    { keys: "O", action: "Open full player" },
    { keys: "Ctrl+H", action: "Hide visible shortcut hints" },
    { keys: "Ctrl+/", action: "Toggle this reference" },
    { keys: "Scroll the bar icon", action: "Previous or next track" },
    { keys: "Middle-click the bar icon", action: "Play or pause" },
    { keys: "Esc", action: "Close" }
  ]
  readonly property var miniKeyboardActions: {
    if (contextMenuVisible) return spotify && spotify.daemon.running ? ["stop", "open"] : ["open"]
    if (lyricsInstallPromptVisible) return ["prompt-cancel", "prompt-confirm"]
    if (miniShortcutHelpVisible) return ["help-close"]
    if (spotify && !spotify.accountConnected && !Skin.wszDeck) {
      var setupActions = ["setup"]
      if (spotify.loginBusy) setupActions.push("setup-cancel")
      setupActions.push("open")
      return setupActions
    }
    var actions = []
    if (spotify && spotify.currentArtistContextAvailable) actions.push("artist")
    if (spotify && spotify.currentAlbumContextAvailable) actions.push("album")
    if (spotify && spotify.currentTrackSaveAvailable) actions.push("like")
    if (spotify && spotify.lengthSeconds > 0
        && spotify.playbackControllable) actions.push("seek")
    if (spotify && spotify.playbackControllable) {
      actions.push("shuffle", "previous", "play", "next", "repeat")
    } else if (spotify && spotify.playbackStartable) {
      actions.push("play")
    }
    if (spotify && spotify.lyricsAvailable) actions.push("lyrics")
    if (spotify && spotify.hasPlayer && spotify.volumeSupported)
      actions.push("volume")
    actions.push("open")
    return actions
  }

  function open() {
    popupOpen = true
  }
  function close() {
    miniShortcutHelpVisible = false
    contextMenuVisible = false
    clearShortcutMode()
    popupOpen = false
  }

  function applySequenceModifiers(sequence) {
    var parsed = Api.parseShortcutSequence(sequence)
    var flags = 0
    if (parsed.ctrl) flags |= Qt.ControlModifier
    if (parsed.shift) flags |= Qt.ShiftModifier
    if (parsed.alt) flags |= Qt.AltModifier
    heldModifierFlags = flags
  }

  function latchShortcutMode(sequence) {
    if (!shortcutHintsEnabled) return
    shortcutModeLatched = true
    if (sequence) applySequenceModifiers(sequence)
  }

  function clearShortcutMode() {
    shortcutModeLatched = false
    heldModifierFlags = 0
  }

  function disableShortcutHints() {
    clearShortcutMode()
    if (spotify) spotify.persistSettings({ shortcutHints: "Off" })
  }

  function noteHeldModifiers(event, pressed) {
    if (!event) return
    heldModifierFlags = Api.shortcutModifierFlagsAfterEvent(event.modifiers,
      pressed, heldModifierFlags, hintModifierFlag(event.key))
  }

  function isModifierKey(key) {
    return key === Qt.Key_Control || key === Qt.Key_Shift
      || key === Qt.Key_Alt || key === Qt.Key_AltGr || key === Qt.Key_Meta
  }

  function isHintModifierKey(key) {
    return key === Qt.Key_Control || key === Qt.Key_Shift
      || key === Qt.Key_Alt || key === Qt.Key_AltGr
  }

  function hintModifierFlag(key) {
    if (key === Qt.Key_Control) return Qt.ControlModifier
    if (key === Qt.Key_Shift) return Qt.ShiftModifier
    if (key === Qt.Key_Alt || key === Qt.Key_AltGr) return Qt.AltModifier
    return 0
  }

  function acceptMiniKey(event) {
    latchShortcutMode()
    if (event) heldModifierFlags = event.modifiers
    event.accepted = true
  }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }
  function toggle() {
    if (miniPlayerEnabled) popupOpen ? close() : open()
    else openFullPanel()
  }

  function shortcutPlayer() {
    return Api.normalizedShortcutPlayer(root.setting("shortcutPlayer",
      "Omarchy Music app"))
  }

  // Omarchy 4.0.0.alpha hands third-party widgets a PluginBarApi facade that
  // omits summonBarWidget/hideBarWidget/isBarWidgetOpen. This instance is
  // already the focused-monitor widget (Service.shortcutSurface picks it), so
  // fall back to driving its own popup when those host helpers are missing.
  readonly property bool barPanelApiAvailable: !!bar
    && typeof bar.isBarWidgetOpen === "function"
    && typeof bar.hideBarWidget === "function"
    && typeof bar.summonBarWidget === "function"

  function miniPlayerShortcutOpen() {
    return barPanelApiAvailable ? bar.isBarWidgetOpen(moduleName) : popupOpen
  }
  function openMiniPlayerShortcut() {
    if (barPanelApiAvailable) return bar.summonBarWidget(moduleName)
    open()
    return popupOpen
  }
  function closeMiniPlayerShortcut() {
    if (barPanelApiAvailable) return bar.hideBarWidget(moduleName)
    close()
    return true
  }

  function toggleMiniPlayerShortcut() {
    if (miniPlayerShortcutOpen())
      return closeMiniPlayerShortcut() ? "closed" : "unavailable"
    pendingShortcutLatch = true
    var host = bar ? bar.shell : null
    if (host && typeof host.isPluginOpen === "function"
        && host.isPluginOpen(moduleName) && typeof host.hide === "function") {
      host.hide(moduleName)
      Qt.callLater(function() { root.openMiniPlayerShortcut() })
      return "opened"
    }
    var opened = openMiniPlayerShortcut()
    if (!opened) pendingShortcutLatch = false
    return opened ? "opened" : "unavailable"
  }

  function toggleFullPlayerShortcut() {
    var host = bar ? bar.shell : null
    if (!host || typeof host.isPluginOpen !== "function"
        || typeof host.hide !== "function"
        || typeof host.summon !== "function") return "unavailable"
    if (host.isPluginOpen(moduleName)) {
      host.hide(moduleName)
      return "closed"
    }
    if (miniPlayerShortcutOpen()) {
      closeMiniPlayerShortcut()
      Qt.callLater(function() {
        if (root.bar && root.bar.shell)
          root.bar.shell.summon(root.moduleName,
            JSON.stringify({ shortcutLatch: true }))
      })
      return "opened"
    }
    return host.summon(moduleName, JSON.stringify({ shortcutLatch: true }))
      ? "opened" : "unavailable"
  }

  function toggleConfiguredPlayerShortcut() {
    var target = shortcutPlayer()
    if (target === "Full player") return toggleFullPlayerShortcut()
    if (target === "Mini player") return toggleMiniPlayerShortcut()
    if (!bar || typeof bar.run !== "function") return "unavailable"
    bar.run("omarchy launch spotify")
    return "launched"
  }

  function openFullPanel(payload) {
    var next = payload && typeof payload === "object" ? Api.shallowCopy(payload) : ({})
    if (shortcutModeLatched) next.shortcutLatch = true
    close()
    if (!bar || !bar.shell) return
    var encoded = JSON.stringify(next)
    if (typeof bar.shell.hide === "function"
        && typeof bar.shell.summon === "function") {
      // Remap an existing full player onto the workspace containing this bar.
      // Splitting hide and summon across event-loop turns lets Wayland finish
      // unmapping the old surface before the shell opens it here.
      bar.shell.hide("itskaitou.omamp")
      Qt.callLater(function() {
        if (root.bar && root.bar.shell)
          root.bar.shell.summon("itskaitou.omamp", encoded)
      })
    } else if (payload && typeof bar.shell.summon === "function")
      bar.shell.summon("itskaitou.omamp", encoded)
    else bar.shell.toggle("itskaitou.omamp", encoded)
  }

  function openCurrentArtist() {
    if (!spotify || !bar || !bar.shell
        || !spotify.currentArtistContextAvailable) return
    spotify.currentContext("artist", function(item) {
      root.openArtist(item)
    })
  }

  function openCurrentAlbum() {
    if (!spotify || !bar || !bar.shell
        || !spotify.currentAlbumContextAvailable) return
    spotify.currentContext("album", function(item) {
      if (item) root.openFullPanel({ tab: "detail", detailItem: item })
    })
  }

  function openArtist(item) {
    if (!item || !spotify) return
    if (item.id) {
      openFullPanel({ tab: "detail", detailItem: item })
      return
    }
    spotify.resolveArtist(item.name, function(resolved) {
      if (resolved) root.openFullPanel({ tab: "detail", detailItem: resolved })
    })
  }

  function openLyrics() {
    // Winamp skins show lyrics in a window of their own.
    if (Skin.wszDeck) { openFullPanel({ winamp: "stage" }); return }
    if (!spotify || !spotify.lyricsAvailable) return
    var result = spotify.requestLyrics(lyricsRequestKey)
    if (result !== "opening") {
      lyricsInstallPromptVisible = true
      popupOpen = true
    }
  }

  function dismissLyricsInstallPrompt() {
    if (spotify) spotify.cancelLyricsPlugin(lyricsRequestKey)
    lyricsInstallPromptVisible = false
  }

  function toggleMiniShortcutHelp() {
    if (lyricsInstallPromptVisible) return
    miniShortcutHelpVisible = !miniShortcutHelpVisible
    if (miniShortcutHelpVisible) setMiniCursor("help-close")
    else ensureMiniCursor()
  }

  function ensureMiniCursor() {
    var actions = miniKeyboardActions
    if (!actions.length) {
      miniCursorActive = false
      return
    }
    if (actions.indexOf(miniCursor) >= 0) return
    miniCursor = actions.indexOf("play") >= 0 ? "play" : actions[0]
  }

  function setMiniCursor(action) {
    if (miniKeyboardActions.indexOf(action) < 0) return
    miniCursor = action
    miniCursorActive = true
  }

  function moveMiniCursor(delta) {
    var actions = miniKeyboardActions
    if (!actions.length) return
    var index = actions.indexOf(miniCursor)
    if (index < 0) index = actions.indexOf("play")
    if (index < 0) index = 0
    index = (index + (delta < 0 ? -1 : 1) + actions.length) % actions.length
    miniCursor = actions[index]
    miniCursorActive = true
  }

  function seekBy(seconds) {
    if (!spotify || !spotify.playbackControllable) return
    spotify.seekSeconds(Api.seekPosition(spotify.positionSeconds, seconds,
      spotify.lengthSeconds))
  }

  function setVolumeValue(value, live) {
    if (!spotify || !spotify.volumeSupported) return false
    var before = miniVolumeSlider.shownProgress
    spotify.setVolume(Api.nextVolume(value, 0), live === true)
    if (live !== true) miniMoves.tide(before)
    return true
  }

  function adjustVolume(delta) {
    if (!spotify || !spotify.volumeSupported) return false
    return setVolumeValue(Api.nextVolume(spotify.volume, delta), false)
  }

  function toggleMute() {
    var before = miniVolumeSlider.shownProgress
    if (spotify) spotify.toggleMute()
    miniMoves.tide(before)
  }

  // Shuffle and repeat for the small .wsz deck.
  WinampToggles { id: miniToggles; service: popup.wszMini ? root.spotifyService : null }

  function activateMiniAction(action) {
    if (action === "help-close") toggleMiniShortcutHelp()
    else if (action === "prompt-cancel") dismissLyricsInstallPrompt()
    else if (action === "prompt-confirm") {
      if (spotify && !spotify.lyricsPluginBusy)
        spotify.confirmLyricsPlugin(lyricsRequestKey)
    } else if (action === "artist") openCurrentArtist()
    else if (action === "album") openCurrentAlbum()
    else if (action === "like") {
      likeCurrentTrack()
    } else if (action === "shuffle") {
      if (spotify) spotify.setShuffle(!spotify.shuffle)
    } else if (action === "previous") {
      if (spotify) spotify.previous()
    } else if (action === "play") {
      togglePlayback()
    } else if (action === "next") {
      if (spotify) spotify.next()
    } else if (action === "repeat") {
      if (spotify) spotify.cycleRepeat()
    } else if (action === "lyrics") openLyrics()
    else if (action === "stop") {
      if (spotify) spotify.stopEngine()
      close()
    }
    else if (action === "volume") toggleMute()
    else if (action === "setup") {
      if (spotify && !spotify.loginBusy) spotify.login()
    } else if (action === "setup-cancel") {
      if (spotify) spotify.cancelLogin()
    } else if (action === "open") openFullPanel()
  }

  function handleMiniKey(event) {
    root.noteHeldModifiers(event, true)
    if (root.isModifierKey(event.key)) {
      if (root.isHintModifierKey(event.key)) root.latchShortcutMode()
      event.accepted = true
      return
    }
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
    var shift = (event.modifiers & Qt.ShiftModifier) !== 0
    var alt = (event.modifiers & Qt.AltModifier) !== 0
    var plain = !ctrl && !shift && !alt
    var text = String(event.text || "").toLowerCase()

    if (lyricsInstallPromptVisible) {
      if (event.key === Qt.Key_Escape) {
        dismissLyricsInstallPrompt()
      } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
        moveMiniCursor(shift || event.key === Qt.Key_Backtab ? -1 : 1)
      } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up
          || text === "h" || text === "k") {
        moveMiniCursor(-1)
      } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down
          || text === "l" || text === "j") {
        moveMiniCursor(1)
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
          || event.key === Qt.Key_Space) {
        if (!event.isAutoRepeat) activateMiniAction(miniCursor)
      } else return
      root.acceptMiniKey(event)
      return
    }

    if (miniShortcutHelpVisible) {
      if (event.key === Qt.Key_Escape
          || event.key === Qt.Key_Return || event.key === Qt.Key_Enter
          || event.key === Qt.Key_Space) {
        if (!event.isAutoRepeat) toggleMiniShortcutHelp()
        root.acceptMiniKey(event)
      }
      return
    }

    if (event.key === Qt.Key_Escape) {
      close()
    } else if (ctrl && event.key === Qt.Key_Left) {
      if (spotify) spotify.previous()
    } else if (ctrl && event.key === Qt.Key_Right) {
      if (spotify) spotify.next()
    } else if (shift && !ctrl && event.key === Qt.Key_Left) {
      seekBy(-10)
    } else if (shift && !ctrl && event.key === Qt.Key_Right) {
      seekBy(10)
    } else if (ctrl && event.key === Qt.Key_Up) {
      adjustVolume(0.05)
    } else if (ctrl && event.key === Qt.Key_Down) {
      adjustVolume(-0.05)
    } else if (ctrl && !shift && event.key === Qt.Key_S) {
      if (event.isAutoRepeat) { }
      else if (popup.wszMini) miniToggles.toggleShuffle()
      else if (spotify) spotify.setShuffle(!spotify.shuffle)
    } else if (ctrl && !shift && event.key === Qt.Key_R) {
      if (event.isAutoRepeat) { }
      else if (popup.wszMini) miniToggles.cycleRepeat()
      else if (spotify) spotify.cycleRepeat()
    } else if (ctrl && shift && event.key === Qt.Key_L) {
      if (!event.isAutoRepeat) openLyrics()
    } else if (ctrl && shift && !alt && event.key === Qt.Key_A) {
      if (!event.isAutoRepeat) openCurrentArtist()
    } else if (ctrl && shift && !alt && event.key === Qt.Key_B) {
      if (!event.isAutoRepeat) openCurrentAlbum()
    } else if (plain && event.key === Qt.Key_Space) {
      if (spotify && !event.isAutoRepeat) togglePlayback()
    } else if (plain && event.key === Qt.Key_M) {
      if (!event.isAutoRepeat) toggleMute()
    } else if (plain && event.key === Qt.Key_O) {
      if (!event.isAutoRepeat) openFullPanel()
    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      moveMiniCursor(shift || event.key === Qt.Key_Backtab ? -1 : 1)
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (!event.isAutoRepeat) activateMiniAction(miniCursor)
    } else if (plain && (event.key === Qt.Key_Left || text === "h")) {
      if (miniCursor === "seek") seekBy(-5)
      else if (miniCursor === "volume") adjustVolume(-0.05)
      else moveMiniCursor(-1)
    } else if (plain && (event.key === Qt.Key_Right || text === "l")) {
      if (miniCursor === "seek") seekBy(5)
      else if (miniCursor === "volume") adjustVolume(0.05)
      else moveMiniCursor(1)
    } else if (plain && (event.key === Qt.Key_Up || text === "k")) {
      moveMiniCursor(-1)
    } else if (plain && (event.key === Qt.Key_Down || text === "j")) {
      moveMiniCursor(1)
    } else if (plain && event.key === Qt.Key_Home) {
      setMiniCursor(miniKeyboardActions[0])
    } else if (plain && event.key === Qt.Key_End) {
      setMiniCursor(miniKeyboardActions[miniKeyboardActions.length - 1])
    } else return
    root.acceptMiniKey(event)
  }

  function syncSettings() {
    if (spotifyService) spotifyService.applySettings(settings)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // The bar has long been drawn at its screen's true scale when the player opens.
  readonly property var barWindow: QsWindow.window
  readonly property real barScale: barWindow && barWindow.backingWindowVisible ? barWindow.devicePixelRatio : 0
  onBarScaleChanged: scaleSettle.restart()
  Timer { id: scaleSettle; interval: 200; onTriggered: if (root.barScale > 0 && root.barWindow.screen) Skin.learnScale(root.barWindow.screen.name, root.barScale) }

  // Both live as long as the bar does: the player itself comes and goes with its window.
  Binding { target: WinampEngine; property: "service"; value: root.spotifyService; when: !!root.spotifyService; restoreMode: Binding.RestoreNone }
  Binding { target: WinampHistory; property: "service"; value: root.spotify; when: !!root.spotify; restoreMode: Binding.RestoreNone }
  Binding { target: WinampMusicBridge; property: "service"; value: root.spotifyService; when: !!root.spotifyService; restoreMode: Binding.RestoreNone }
  Binding { target: WinampRepeat; property: "service"; value: root.spotifyService; when: !!root.spotifyService; restoreMode: Binding.RestoreNone }
  // A YouTube playlist dropped on the mini player asks its question in the big one.
  Connections { target: WinampEngine; function onOfferChanged() { if (WinampEngine.offer && root.popupOpen) root.openFullPanel({ winamp: "pl" }) } }

  onSettingsChanged: syncSettings()
  onSpotifyServiceChanged: {
    syncSettings()
    if (spotifyService) spotifyService.registerPlayerSurface(root)
  }
  onMiniPlayerEnabledChanged: if (!miniPlayerEnabled) close()
  onShortcutHintsEnabledChanged: if (!shortcutHintsEnabled) clearShortcutMode()
  onMiniKeyboardActionsChanged: ensureMiniCursor()
  onLyricsInstallPromptVisibleChanged: {
    if (lyricsInstallPromptVisible) {
      miniCursor = "prompt-cancel"
      miniCursorActive = true
    } else ensureMiniCursor()
  }
  onPopupOpenChanged: {
    if (popupOpen) {
      miniCursor = miniKeyboardActions.indexOf("play") >= 0
        ? "play" : miniKeyboardActions[0]
      miniCursorActive = miniKeyboardActions.length > 0
      if (pendingShortcutLatch) latchShortcutMode()
      pendingShortcutLatch = false
    } else {
      miniCursorActive = false
      clearShortcutMode()
      pendingShortcutLatch = false
    }
    if (spotify) spotify.setUiVisible(surfaceKey, popupOpen)
    if (!popupOpen && lyricsInstallPromptVisible
        && (!spotify || !spotify.lyricsPluginBusy)) {
      if (spotify) spotify.cancelLyricsPlugin(lyricsRequestKey)
      lyricsInstallPromptVisible = false
    }
  }
  Component.onCompleted: {
    syncSettings()
    if (spotifyService) spotifyService.registerPlayerSurface(root)
  }
  Component.onDestruction: if (spotifyService) {
    spotifyService.setUiVisible(surfaceKey, false)
    spotifyService.unregisterPlayerSurface(root)
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.iconOnly ? "" : ""
    hasVisualContent: true
    slotSize: Shell.Style.bar.iconSlot
    opticalSize: Shell.Style.bar.iconCanvas
    fontSize: root.iconOnly ? Math.round(Shell.Style.bar.iconFont * 0.9) : Shell.Style.font.body
    active: root.spotify && root.spotify.playing
    // Follow the bar's contrast-aware color when transparency changes.
    // Keep root.foreground theme-based for the popup/player surfaces.
    foreground: root.bar ? root.bar.barForeground : root.foreground
    activeColor: foreground
    tooltipText: root.spotify && root.spotify.hasMedia
      ? root.spotify.title + (root.spotify.artist ? " — " + root.spotify.artist : "")
      : (root.spotify && !root.spotify.accountConnected
        ? "Set up omAmp" : "omAmp")
    // Size from the painted glyph and label plus the real inner chrome.
    readonly property real fittedWidth: Math.ceil(barGlyph.width
      + barContent.spacing + barLabelMetrics.advanceWidth + scaledHorizontalMargin * 2)
    readonly property real barTextCap: root.spotify ? root.spotify.maxBarTextWidth : 240

    // Left-edge anchor snapped to the Spotify icon so the mini-player stays
    // rock-solid in place while button width naturally tracks the title up to
    // maxBarTextWidth (keeping the bar icon position and active underline exact).
    Item {
      id: popupAnchor
      x: 0
      y: 0
      width: popup.contentWidth
      height: button.height
      opacity: 0
      enabled: false
    }

    fixedWidth: root.vertical ? root.barSize
      : (root.iconOnly ? Shell.Style.bar.iconSlot
        : Api.barSlotWidth(root.spotify && root.spotify.fixedBarWidth,
          barTextCap > 0 ? Shell.Style.space(barTextCap) : 0, fittedWidth,
          root.barSize))
    fixedHeight: root.vertical && root.iconOnly ? Shell.Style.bar.iconSlot : -1
    clip: true

    Row {
      id: barContent
      anchors.centerIn: parent
      spacing: Shell.Style.space(6)
      visible: !root.iconOnly
      enabled: false

      OpticalGlyph {
        id: barGlyph
        anchors.verticalCenter: parent.verticalCenter
        width: Shell.Style.space(16)
        height: Shell.Style.space(16)
        text: ""
        color: button.foreground
        fontFamily: root.bar ? root.bar.fontFamily : Shell.Style.font.family
        fontSize: Shell.Style.font.body
      }

      Item {
        id: scrollClip
        readonly property real maxWidth: Math.max(0, button.width - barGlyph.width
          - barContent.spacing - button.scaledHorizontalMargin * 2)
        width: Math.min(maxWidth, Math.ceil(barLabelMetrics.advanceWidth))
        height: barGlyph.height
        anchors.verticalCenter: parent.verticalCenter
        clip: barLabel.needsScroll

        readonly property bool scrolling: root.spotify && root.spotify.scrollBarText
          && barLabel.needsScroll && !root.popupOpen && !root.vertical
          && !Shell.Style.reduceMotion
        readonly property real loopGap: Shell.Style.space(48)
        readonly property real travel: Math.ceil(barLabelMetrics.advanceWidth) + loopGap
        property bool marqueeMoving: false
        // Soft right fade whenever text overflows; left edge only fades while moving
        // so the resting first word stays crisp right beside the Spotify icon.
        readonly property real fadeStop: width > 0
          ? Math.min(0.18, Shell.Style.space(20) / width) : 0
        property real leftFadeAlpha: marqueeMoving ? 0.0 : 1.0
        Behavior on leftFadeAlpha { NumberAnimation { duration: 180 } }

        onScrollingChanged: {
          if (!scrolling) {
            marqueeMoving = false
            barMarquee.x = 0
          }
        }

        Connections {
          target: root
          function onBarTextChanged() {
            scrollClip.marqueeMoving = false
            barMarquee.x = 0
            if (scrollClip.scrolling) barScrollAnimation.restart()
          }
        }

        Item {
          id: labelLayer
          anchors.fill: parent
          layer.enabled: scrollClip.scrolling
          layer.smooth: true
          layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: scrollFadeMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
          }

          TextMetrics {
            id: barLabelMetrics
            font: barLabel.font
            text: barLabel.text
          }

          Item {
            id: barMarquee
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: scrollClip.scrolling
              ? Math.ceil(barLabelMetrics.advanceWidth) * 2 + scrollClip.loopGap
              : scrollClip.width

            Text {
              id: barLabel
              x: 0
              anchors.verticalCenter: parent.verticalCenter
              width: scrollClip.scrolling
                ? Math.ceil(barLabelMetrics.advanceWidth) : scrollClip.width
              elide: scrollClip.scrolling ? Text.ElideNone : Text.ElideRight
              text: root.barText
              color: button.foreground
              font.family: root.bar ? root.bar.fontFamily : Shell.Style.font.family
              font.pixelSize: Shell.Style.font.body
              renderType: Text.NativeRendering

              readonly property bool needsScroll: Math.ceil(barLabelMetrics.advanceWidth) > scrollClip.maxWidth
            }

            Text {
              visible: scrollClip.scrolling
              x: scrollClip.travel
              anchors.verticalCenter: parent.verticalCenter
              width: Math.ceil(barLabelMetrics.advanceWidth)
              text: barLabel.text
              color: barLabel.color
              font: barLabel.font
              renderType: barLabel.renderType
            }

            SequentialAnimation {
              id: barScrollAnimation
              running: scrollClip.scrolling
              loops: Animation.Infinite
              onStopped: {
                scrollClip.marqueeMoving = false
                barMarquee.x = 0
              }

              PropertyAction { target: barMarquee; property: "x"; value: 0 }
              PropertyAction { target: scrollClip; property: "marqueeMoving"; value: false }
              PauseAnimation { duration: 1800 }
              PropertyAction { target: scrollClip; property: "marqueeMoving"; value: true }
              NumberAnimation {
                target: barMarquee
                property: "x"
                from: 0
                to: -scrollClip.travel
                duration: Math.round(Math.max(4000, scrollClip.travel * 38)
                  / Math.max(0.25, root.spotify ? root.spotify.scrollSpeed : 1))
                easing.type: Easing.Linear
              }
              PropertyAction { target: scrollClip; property: "marqueeMoving"; value: false }
              PropertyAction { target: barMarquee; property: "x"; value: 0 }
            }
          }
        }

        Rectangle {
          id: scrollFadeMask
          anchors.fill: parent
          visible: false
          layer.enabled: scrollClip.scrolling
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
              position: 0
              color: Qt.rgba(1, 1, 1, scrollClip.leftFadeAlpha)
            }
            GradientStop {
              position: scrollClip.fadeStop
              color: "white"
            }
            GradientStop {
              position: 1 - scrollClip.fadeStop
              color: "white"
            }
            GradientStop {
              position: 1
              color: "transparent"
            }
          }
        }
      }
    }

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.contextMenuVisible = true
        root.popupOpen = true
      } else if (mouseButton === Qt.MiddleButton) {
        if (root.spotify) root.spotify.togglePlayback()
      } else {
        root.contextMenuVisible = false
        root.toggle()
      }
    }
    onWheelMoved: function(delta) {
      if (!root.spotify) return
      if (delta > 0) root.spotify.previous()
      else if (delta < 0) root.spotify.next()
    }
  }

  property int optimisticPlayState: -1
  readonly property bool shownPlaying: optimisticPlayState >= 0
    ? optimisticPlayState === 1 : !!(spotify && spotify.playing)

  Timer {
    id: miniOptimisticPlayTimer
    interval: 2500
    repeat: false
    onTriggered: root.optimisticPlayState = -1
  }

  Connections {
    target: root.spotify
    ignoreUnknownSignals: true
    function onPlayingChanged() {
      if (!root.spotify || root.optimisticPlayState < 0) return
      if ((root.optimisticPlayState === 1) === !!root.spotify.playing) {
        root.optimisticPlayState = -1
        miniOptimisticPlayTimer.stop()
      }
    }
  }

  function togglePlayback() {
    if (Skin.wszDeck && spotify && !spotify.accountConnected) { WinampEngine.playAny(); return }
    if (!spotify || !spotify.playbackStartable) return
    var on = !shownPlaying
    optimisticPlayState = on ? 1 : 0
    miniOptimisticPlayTimer.restart()
    spotify.togglePlayback()
    miniMoves.pulse(miniPlayButton, on)
  }
  function likeCurrentTrack() {
    if (!spotify) return
    var on = !spotify.currentTrackSaved
    spotify.toggleCurrentTrackSaved()
    miniMoves.charm(barCurrentTrackLikeButton, null, 0, on)
  }
  Binding { target: Skin; property: "keys"; value: root.shortcutModeLatched; when: root.popupOpen }
  Binding {
    readonly property var window: root.QsWindow.window
    target: Skin
    property: "dpr"
    value: window ? window.devicePixelRatio : 1
    when: !!window && window.devicePixelRatio > 0
    restoreMode: Binding.RestoreNone
  }

  KeyboardPanel {
    id: popup
    // The skinned player is one fixed card; help and setup need the room.
    readonly property bool framed: Skin.on && !root.contextMenuVisible
      && !root.miniShortcutHelpVisible && !root.lyricsInstallPromptVisible
      && !!root.spotify && (root.spotify.accountConnected || Skin.wszDeck)
    readonly property bool wszMini: framed && Skin.wszDeck
    readonly property bool wszMenu: Skin.wszDeck && root.contextMenuVisible
    // The same size as the loose windows get on this screen.
    readonly property var screenOf: root.QsWindow.window ? root.QsWindow.window.screen : null
    readonly property real wszUnit: !Skin.wszDeck ? 1 : Skin.winampUnit(screenOf ? screenOf.width : 1000, screenOf ? screenOf.height : 625, false)
    readonly property int dockBottom: framed && Skin.frame("player").bottom !== undefined
      ? Skin.frame("player").bottom : 6
    // Room for a title bar in the card's own art.
    readonly property int cardHead: framed ? Skin.frame("player").head || 0 : 0
    anchorItem: root.vertical ? button : popupAnchor
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: miniKeyCatcher
    contentWidth: wszMini ? Math.round(275 * wszUnit * Skin.dpr) / Skin.dpr
      : root.contextMenuVisible ? fittedContentWidth(Style.space(224))
      : fittedContentWidth(Style.space(framed ? 300 : 340))
    padding: Skin.on ? 0 : Shell.Style.spacing.popupPadding
    contentHeight: wszMini ? Math.round((Skin.winampShadeMini ? 14 : 116) * wszUnit * Skin.dpr) / Skin.dpr
      : wszMenu ? Math.round(wszContextMenu.implicitHeight + Skin.wpx(12))
      : fittedContentHeight((Skin.on ? Skin.px(framed ? 15 + cardHead + dockBottom : 32) : 0) + (root.contextMenuVisible ? barContextMenu.implicitHeight : root.miniShortcutHelpVisible
      ? miniShortcutHelp.implicitHeight : contentColumn.implicitHeight))

    Item {
      id: miniKeyCatcher
      anchors.fill: parent
      readonly property real inset: Skin.on ? Skin.px(popup.framed ? 15 : 16) : 0

      Binding {
        target: miniKeyCatcher.parent ? miniKeyCatcher.parent.parent : null
        property: "color"
        value: "transparent"
        when: Skin.on
      }
      Binding { target: popup; property: "borderSpec"; value: null; when: Skin.on }

      // The skin's own card: frame, body and the dark strip along the bottom.
      Loader {
        anchors.fill: parent
        active: Skin.on && !popup.wszMini && !popup.wszMenu
        sourceComponent: Item {
          Frame { anchors.fill: parent; name: popup.framed ? "player" : "menu" }
          NineSlice {
            visible: popup.framed
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6 * Skin.u
            height: 40 * Skin.u
            art: Skin.mode + (Skin.has("strip") ? "-strip" : "-bar")
            slice: Skin.slice("strip", 1)
            sliceBottom: Skin.slice("strip", 2)
          }
        }
      }
      focus: true
      Keys.priority: Keys.BeforeItem
      onActiveFocusChanged: if (!activeFocus) {
        root.heldModifierFlags = 0
        root.shortcutModeLatched = false
      }
      Keys.onShortcutOverride: function(event) {
        if (root.isHintModifierKey(event.key)) {
          root.noteHeldModifiers(event, true)
          root.latchShortcutMode()
          event.accepted = true
        }
      }
      Keys.onPressed: function(event) { root.handleMiniKey(event) }
      Keys.onReleased: function(event) {
        root.noteHeldModifiers(event, false)
        if (root.isHintModifierKey(event.key)) event.accepted = true
      }

      Shortcut {
        sequence: "Ctrl+/"
        enabled: root.popupOpen && !root.lyricsInstallPromptVisible
        onActivated: {
          root.latchShortcutMode("Ctrl+/")
          root.toggleMiniShortcutHelp()
        }
      }
      Shortcut {
        sequence: "Ctrl+H"
        enabled: root.shortcutHintsActive
        onActivated: root.disableShortcutHints()
      }

      // Crisp Winamp-framed right-click context menu for .wsz skins.
      Item {
        id: wszContextMenuFrame
        anchors.fill: parent
        visible: popup.wszMenu

        Rectangle {
          anchors.fill: parent
          color: Skin.worn.listBg || Skin.worn.panel || "#0a0a10"
        }
        NineSlice {
          anchors.fill: parent
          settled: false
          unit: popup.wszUnit
          art: Skin.wornArt("box")
          slice: 2
        }

        component WszMenuItem: Item {
          id: mi
          property string glyph: ""
          property string label: ""
          property bool danger: false
          property bool activeItem: true
          signal triggered()
          width: parent.width
          height: visible ? Skin.wpx(28) : 0
          Rectangle {
            anchors.fill: parent
            anchors.leftMargin: Skin.wpx(2)
            anchors.rightMargin: Skin.wpx(2)
            color: mi.activeItem && miArea.containsMouse ? (Skin.worn.sel || Skin.worn.hover || "#1d2b64") : "transparent"
          }
          Row {
            anchors.fill: parent
            anchors.leftMargin: Skin.wpx(10)
            anchors.rightMargin: Skin.wpx(10)
            spacing: Skin.wpx(8)
            Text {
              width: Skin.wpx(16)
              anchors.verticalCenter: parent.verticalCenter
              horizontalAlignment: Text.AlignHCenter
              text: mi.glyph
              color: !mi.activeItem ? (Skin.worn.dim || "#666666")
                : miArea.containsMouse ? (Skin.worn.nowInk || "#ffffff")
                : mi.danger ? (Skin.worn.bad || Skin.worn.accent || "#ff5555")
                : (Skin.worn.accent || Skin.worn.ink || "#e0e0e0")
              font.family: root.popupFont
              font.pixelSize: Skin.wfont(13)
              renderType: Text.NativeRendering
            }
            Text {
              width: parent.width - Skin.wpx(24)
              anchors.verticalCenter: parent.verticalCenter
              text: mi.label
              color: !mi.activeItem ? (Skin.worn.dim || "#666666")
                : miArea.containsMouse ? (Skin.worn.nowInk || "#ffffff")
                : mi.danger ? (Skin.worn.bad || Skin.worn.ink || "#ff5555")
                : (Skin.worn.listInk || Skin.worn.ink || "#e0e0e0")
              font.family: Skin.family || root.popupFont
              font.pixelSize: Skin.wfont(12)
              elide: Text.ElideRight
              renderType: Text.NativeRendering
            }
          }
          MouseArea {
            id: miArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: mi.activeItem
            cursorShape: Qt.PointingHandCursor
            onClicked: mi.triggered()
          }
        }
        component WszMenuSep: Rectangle {
          width: parent.width - Skin.wpx(14)
          x: Skin.wpx(7)
          height: 1
          color: Skin.worn.dim || "#444"
          opacity: 0.45
        }

        Column {
          id: wszContextMenu
          x: Skin.wpx(4)
          y: Skin.wpx(6)
          width: parent.width - Skin.wpx(8)
          spacing: Skin.wpx(2)

          WszMenuItem {
            glyph: root.shownPlaying ? "󰏤" : "󰐊"
            label: root.shownPlaying ? "Pause" : "Play"
            activeItem: !!(root.spotify && root.spotify.playbackStartable)
            onTriggered: { root.togglePlayback(); root.close() }
          }
          WszMenuItem {
            glyph: "󰒭"
            label: "Next track"
            activeItem: !!(root.spotify && root.spotify.playbackControllable)
            onTriggered: { if (root.spotify) root.spotify.next(); root.close() }
          }
          WszMenuSep {}
          WszMenuItem {
            glyph: "󰎈"
            label: "Open mini player"
            onTriggered: { root.contextMenuVisible = false; root.popupOpen = true }
          }
          WszMenuItem {
            glyph: "󰏋"
            label: "Open full player"
            onTriggered: root.openFullPanel()
          }
          WszMenuItem {
            glyph: Skin.winampMode === "tiled" ? "󰖲" : "󰕮"
            label: Skin.winampMode === "tiled" ? "Switch to Floating Winamp" : "Switch to Tiled Rack"
            onTriggered: {
              Skin.setWinamp({ winampMode: Skin.winampMode === "tiled" ? "floating" : "tiled" })
              root.openFullPanel()
            }
          }
          WszMenuItem {
            glyph: "󰺢"
            label: Skin.winampShowEq ? "Hide Equalizer" : "Show Equalizer"
            onTriggered: {
              if (Skin.winampShowEq) { Skin.setWinamp({ winampShowEq: false }); root.close() }
              else root.openFullPanel({ winamp: "eq" })
            }
          }
          WszMenuItem {
            glyph: "󰠃"
            label: Skin.winampShowStage ? "Hide Lyrics & Visualizer" : "Show Lyrics & Visualizer"
            onTriggered: {
              if (Skin.winampShowStage) { Skin.setWinamp({ winampShowStage: false }); root.close() }
              else root.openFullPanel({ winamp: "stage" })
            }
          }
          WszMenuItem {
            glyph: "󰀥"
            label: Skin.winampShowArt ? "Hide Now Playing" : "Show Now Playing"
            onTriggered: {
              if (Skin.winampShowArt) { Skin.setWinamp({ winampShowArt: false }); root.close() }
              else root.openFullPanel({ winamp: "art" })
            }
          }
          WszMenuSep {}
          WszMenuItem {
            glyph: "󰋺"
            label: "Import .wsz skin…"
            activeItem: !Skin.wszImporting && !Skin.wszPicking
            onTriggered: { root.close(); Skin.pickWsz() }
          }
          WszMenuItem {
            glyph: "󰓛"
            label: "Stop local playback"
            danger: true
            visible: !!(root.spotify && root.spotify.daemon.running)
            activeItem: !!(root.spotify && !root.spotify.daemon.busy)
            onTriggered: root.activateMiniAction("stop")
          }
        }
      }

      Column {
        id: barContextMenu
        x: miniKeyCatcher.inset
        y: miniKeyCatcher.inset
        width: parent.width - miniKeyCatcher.inset * 2
        visible: root.contextMenuVisible && !popup.wszMenu
        spacing: Style.space(4)
        Button {
          width: parent.width
          leftAlign: true
          text: "Open mini player"
          iconText: "󰎈"
          foreground: root.foreground
          onClicked: { root.contextMenuVisible = false; root.popupOpen = true }
        }
        Button {
          width: parent.width
          leftAlign: true
          text: "Open full player"
          iconText: "󰏋"
          foreground: root.foreground
          hasCursor: root.miniCursorActive && root.miniCursor === "open"
          onClicked: root.openFullPanel()
        }
        Button {
          width: parent.width
          leftAlign: true
          text: "Stop playback on this computer"
          iconText: "󰓛"
          foreground: root.foreground
          visible: root.spotify && root.spotify.daemon.running
          enabled: root.spotify && !root.spotify.daemon.busy
          hasCursor: root.miniCursorActive && root.miniCursor === "stop"
          onClicked: root.activateMiniAction("stop")
        }
      }

      // Pixel-exact 275x116 Winamp 2.x Main Window for .wsz skins.
      Loader {
        id: miniWinampDeckLoader
        anchors.fill: parent
        active: popup.wszMini
        sourceComponent: WinampDeck {
          mini: true
          unit: popup.wszUnit
          shaded: Skin.winampShadeMini
          note: Skin.wszNote || WinampEngine.note || (root.spotify ? root.spotify.lastError || root.spotify.statusMessage : "")
          kbps: root.spotify ? String(root.spotify.bitrateKbps) : "320"
          khz: WinampEngine.khz
          playing: root.shownPlaying
          dancing: playing && !(root.spotify && root.spotify.loading === true)
          busy: WinampEngine.busy
          hasTrack: !!(root.spotify && (root.spotify.title || root.spotify.lastPlayedItem))
          elapsedMs: Math.round((root.spotify ? root.spotify.positionSeconds : 0) * 1000)
          progress: root.spotify && root.spotify.lengthSeconds > 0
            ? Math.max(0, Math.min(1, root.spotify.positionSeconds / root.spotify.lengthSeconds)) : 0
          volume: root.spotify ? root.spotify.volume : 0.5
          shuffleOn: miniToggles.shownShuffle
          repeatMode: miniToggles.shownRepeatMode
          marqueeText: {
            var t = Api.idleMediaText(root.spotify ? root.spotify.title : "",
              root.spotify ? root.spotify.lastPlayedItem : null, "name", "")
            var a = Api.idleMediaText(root.spotify ? root.spotify.artist : "",
              root.spotify ? root.spotify.lastPlayedItem : null, "subtitle", "")
            var dur = root.spotify && root.spotify.lengthSeconds > 0
              ? " (" + Api.millisecondsToClock(root.spotify.lengthSeconds * 1000) + ")" : ""
            if (a && t) return a + " - " + t + dur
            if (t) return t + dur
            return "OMARCHY SPOTIFY"
          }
          onPrevClicked: if (root.spotify) root.spotify.previous()
          onPlayClicked: if (!root.shownPlaying) root.togglePlayback()
          onPauseClicked: root.togglePlayback()
          onStopClicked: {
            if (root.shownPlaying) root.togglePlayback()
            if (root.spotify) root.spotify.seekSeconds(0)
          }
          onNextClicked: if (root.spotify) root.spotify.next()
          onEjectClicked: root.openFullPanel({ winamp: "find" })
          onPlClicked: root.openFullPanel({ winamp: "pl" })
          onEqClicked: root.openFullPanel({ winamp: "eq" })
          onWheelTurned: function(way) { if (root.spotify) root.setVolumeValue(root.spotify.volume + way * 0.05, true) }
          onShuffleClicked: miniToggles.toggleShuffle()
          onRepeatClicked: miniToggles.cycleRepeat()
          onSeekMoved: function(frac) {
            if (root.spotify && root.spotify.lengthSeconds > 0)
              root.spotify.seekSeconds(Math.round(frac * root.spotify.lengthSeconds))
          }
          onVolumeMoved: function(frac) { root.setVolumeValue(frac, true) }
          onCloseClicked: root.close()
          onShadeClicked: Skin.setWinamp({ winampShadeMini: !Skin.winampShadeMini })
        }
      }
      Loader {
        anchors.fill: parent
        z: 10
        active: popup.wszMini
        sourceComponent: WinampDrop { unit: popup.wszUnit }
      }
      Loader {
        anchors.fill: parent
        z: 20
        active: popup.wszMini
        sourceComponent: WinampCursor { scene: miniWinampDeckLoader; watched: miniKeyCatcher }
      }

      Loader {
        active: !popup.wszMini && popup.framed && contentColumn.visible && miniKeys.visible && Skin.drawn("bay") && !!Skin.bank
        readonly property real edge: active ? Skin.px(Skin.bank.pad) : 0
        x: contentColumn.x + miniKeys.x - edge
        y: contentColumn.y + miniKeys.y + miniKeys.topPadding - edge
        width: miniKeys.width + 2 * edge
        height: miniKeys.height - miniKeys.topPadding - miniKeys.bottomPadding + 2 * edge
        sourceComponent: Frame { name: "bay" }
      }
      // A skin's emblem at the right end of the keys (`frames.player.badge`).
      Image {
        visible: !popup.wszMini && popup.framed && contentColumn.visible && miniKeys.visible && Skin.smooth && !!Skin.frame("player").badge
        source: visible ? Skin.modeArt(Skin.frame("player").badge) : ""
        smooth: Skin.soft
        width: implicitWidth * Skin.artUnit
        height: implicitHeight * Skin.artUnit
        x: contentColumn.x + contentColumn.width - width
        y: Math.round((contentColumn.y + miniKeys.y + miniKeys.height / 2 - height / 2) / Skin.u) * Skin.u
      }

      Loader {
        anchors.fill: parent
        active: !popup.wszMini && popup.framed && Skin.crisp && !!Skin.frame("player").titleKeys
        sourceComponent: TitleKeys {
          spec: Skin.frame("player").titleKeys
          onAway: root.close()
          onSwap: root.openFullPanel()
        }
      }
      // A black screen of its own behind the cover and the names (`frames.player.screen`: its margin).
      Loader {
        active: !popup.wszMini && popup.framed && contentColumn.visible && miniNowPlaying.visible && Skin.crisp && !!Skin.frame("player").screen
        readonly property real edge: active ? Skin.px(Skin.frame("player").screen) : 0
        x: contentColumn.x + miniNowPlaying.x - edge
        y: contentColumn.y + miniNowPlaying.y
        width: miniNowPlaying.width + 2 * edge
        height: miniNowPlaying.height
        sourceComponent: Frame { name: "lcd" }
      }

      Column {
        id: contentColumn
        anchors.fill: parent
        anchors.leftMargin: miniKeyCatcher.inset
        anchors.rightMargin: miniKeyCatcher.inset
        anchors.topMargin: miniKeyCatcher.inset + Skin.px(popup.cardHead)
        anchors.bottomMargin: popup.framed ? Skin.px(popup.dockBottom) : miniKeyCatcher.inset
        visible: !popup.wszMini && !root.miniShortcutHelpVisible && !root.contextMenuVisible
        spacing: popup.framed ? 0 : Style.space(10)

      Row {
        width: parent.width
        visible: root.shortcutHintsActive && !popup.framed

        Item {
          width: Math.max(0, parent.width - miniHideHintsButton.width)
          height: 1
        }

        Button {
          id: miniHideHintsButton
          text: "Ctrl+H · Hide hints"
          foreground: root.foreground
          fontSize: Style.font.caption
          focusable: false
          tooltipText: "Hide shortcut hints until re-enabled in Settings · Ctrl+H"
          onClicked: root.disableShortcutHints()
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(8)
        visible: !root.lyricsInstallPromptVisible
          && root.spotify && !root.spotify.accountConnected

        Text {
          width: parent.width
          text: root.spotify ? root.spotify.loginProgress : "Spotify is unavailable"
          color: root.foreground
          font.family: root.popupFont
          font.pixelSize: Style.font.body
          font.bold: true
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          text: "Connect your Spotify account from here. Playback on this computer can finish in the background."
          color: root.muted
          font.family: root.popupFont
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          visible: root.spotify && (root.spotify.lastError !== ""
            || root.spotify.auth.lastError !== ""
            || root.spotify.daemon.lastError !== "")
          text: root.spotify ? (root.spotify.lastError
            || root.spotify.auth.lastError
            || root.spotify.daemon.lastError) : ""
          color: Skin.tone("titleBad", Theme.Color.urgent)
          font.family: root.popupFont
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Row {
          width: parent.width
          spacing: Style.space(6)

          Button {
            text: root.spotify && root.spotify.loginBusy
              ? "Working…" : "Set up and continue"
            iconText: "󰍂"
            foreground: root.foreground
            hasCursor: root.miniCursorActive && root.miniCursor === "setup"
            enabled: root.spotify && !root.spotify.loginBusy
            onClicked: root.activateMiniAction("setup")
            onHovered: function(on) { if (on) root.setMiniCursor("setup") }
          }

          Button {
            text: "Cancel"
            foreground: root.foreground
            visible: root.spotify && root.spotify.loginBusy
            hasCursor: root.miniCursorActive && root.miniCursor === "setup-cancel"
            onClicked: if (root.spotify) root.spotify.cancelLogin()
            onHovered: function(on) { if (on) root.setMiniCursor("setup-cancel") }
          }
        }
      }

      Item {
        id: miniNowPlaying
        width: parent.width
        // Keep the mini-player header height fixed across 1-line and multi-line
        // titles/artists so transport controls never jump vertically on skip.
        implicitHeight: Math.max(miniArtworkSurface.height,
          Style.space(Skin.on ? miniNowPlaying.deckHeight || 60 : 78))
        height: implicitHeight
        // A taller screen with a strip of painted readings under the names (`frames.player`: room, cover, readout).
        readonly property int deckHeight: popup.framed && Skin.smooth ? Skin.frame("player").room || 0 : 0
        readonly property bool readings: popup.framed && Skin.smooth && !!Skin.frame("player").readout
        clip: true
        readonly property real metadataSpacing: Style.space(12)
        readonly property bool artworkVisible: !root.spotify
          || root.spotify.artworkEnabled
        visible: !root.lyricsInstallPromptVisible
          && (!root.spotify || root.spotify.accountConnected)

        Item {
          id: miniArtworkSurface
          width: miniNowPlaying.artworkVisible ? Style.space(Skin.discs ? 74 : Skin.on ? popup.framed && Skin.smooth && Skin.frame("player").cover || 60 : 78) : 0
          height: width
          visible: miniNowPlaying.artworkVisible
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter

          BorderSurface {
            id: rectangleArtworkSurface
            skin: "art"
            skinCard: false
            anchors.fill: parent
            visible: !root.vinylRecordEnabled && !Skin.discs
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, Theme.Color.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, Theme.Color.accent)

            RetryImage {
              id: popupArtwork
              anchors.fill: parent
              anchors.margins: Skin.on ? 0 : Style.space(3)
              requestedSource: !root.vinylRecordEnabled && root.popupOpen && root.spotify && root.spotify.artworkEnabled
                ? Api.idleMediaText(root.spotify.artUrl, root.spotify.lastPlayedItem, "imageUrl", "") : ""
              sourceSize.width: 156
              sourceSize.height: 156
              fillMode: Image.PreserveAspectFit
              asynchronous: true
              cache: true
              visible: status === Image.Ready
            }

            Text {
              anchors.centerIn: parent
              visible: popupArtwork.status !== Image.Ready
              text: ""
              color: root.foreground
              font.family: root.popupFont
              font.pixelSize: Style.font.displayLarge
            }
          }

          // A skin with discs shows its own, whether the vinyl setting is on or off.
          Loader {
            objectName: "mini-disc"
            anchors.fill: parent
            active: Skin.discs
            sourceComponent: Item {
              RetryImage {
                id: discPicture
                requestedSource: root.popupOpen && root.spotify && root.spotify.artworkEnabled
                  ? Api.idleMediaText(root.spotify.artUrl, root.spotify.lastPlayedItem, "imageUrl", "") : ""
                sourceSize.width: 192
                sourceSize.height: 192
                asynchronous: true
                cache: true
                visible: false
              }
              DiscArt {
                anchors.fill: parent
                picture: discPicture
                spins: root.popupOpen
                playing: !!root.spotify && root.spotify.playing
                keepPrevious: true
              }
            }
          }

          Rectangle {
            id: recordArtworkSurface
            anchors.fill: parent
            visible: root.vinylRecordEnabled && !Skin.discs
            radius: width / 2
            color: Style.normalFillFor(root.foreground, Theme.Color.accent)
            border.width: 1
            border.color: root.foreground
            clip: true

            Rectangle {
              id: popupRecordMask
              anchors.fill: parent
              anchors.margins: Style.space(3)
              radius: width / 2
              color: "white"
              visible: false
              layer.enabled: true
            }

            Rectangle {
              id: popupRecord
              anchors.fill: parent
              anchors.margins: Style.space(3)
              radius: width / 2
              color: Style.normalFillFor(root.foreground, Theme.Color.accent)
              clip: true

              RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 7000
                loops: Animation.Infinite
                running: root.vinylRecordEnabled && !Skin.discs && root.popupOpen
                  && root.spotify && root.spotify.artworkEnabled && root.spotify.playing
              }

              RetryImage {
                id: popupRecordArtwork
                anchors.fill: parent
                requestedSource: root.vinylRecordEnabled && root.popupOpen && root.spotify && root.spotify.artworkEnabled
                  ? Api.idleMediaText(root.spotify.artUrl, root.spotify.lastPlayedItem, "imageUrl", "") : ""
                sourceSize.width: 156
                sourceSize.height: 156
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
              }

              MultiEffect {
                anchors.fill: parent
                source: popupRecordArtwork
                maskEnabled: true
                maskSource: popupRecordMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                visible: popupRecordArtwork.status === Image.Ready
              }

              Rectangle {
                anchors.centerIn: parent
                width: Math.max(Style.space(8), parent.width * 0.16)
                height: width
                radius: width / 2
                color: Theme.Color.background
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.35)
                visible: popupRecordArtwork.status === Image.Ready
              }
            }

            Text {
              anchors.centerIn: parent
              visible: popupRecordArtwork.status !== Image.Ready
              text: ""
              color: root.foreground
              font.family: root.popupFont
              font.pixelSize: Style.font.displayLarge
            }
          }
        }

        Image {
          visible: miniNowPlaying.readings
          source: visible ? Skin.modeArt(Skin.frame("player").readout) : ""
          smooth: Skin.soft
          width: implicitWidth * Skin.artUnit
          height: implicitHeight * Skin.artUnit
          anchors.right: parent.right
          anchors.bottom: parent.bottom
        }

        Column {
          id: miniNowPlayingMetadata
          anchors.left: miniArtworkSurface.right
          anchors.leftMargin: miniArtworkSurface.visible
            ? miniNowPlaying.metadataSpacing : 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: miniNowPlaying.readings ? -Skin.px(8) : 0
          spacing: Style.space(miniNowPlaying.readings ? 2 : 4)

          Row {
            width: parent.width
            height: Skin.on ? Skin.px(16) : implicitHeight
            spacing: Style.space(3)

            Text {
              id: miniTitle
              width: Math.max(20, parent.width
                - (barCurrentTrackLikeButton.visible
                  ? barCurrentTrackLikeButton.width + parent.spacing : 0))
              anchors.verticalCenter: parent.verticalCenter
              text: Api.idleMediaText(root.spotify ? root.spotify.title : "",
                root.spotify ? root.spotify.lastPlayedItem : null, "name",
                "Nothing playing")
              color: root.spotify && root.spotify.title
                ? root.foreground : root.muted
              font.family: root.popupFont
              font.pixelSize: Style.font.subtitle
              font.bold: true
              elide: Text.ElideRight
            }

            Button {
              id: barCurrentTrackLikeButton
              skinKind: "heart"
              skinLit: root.spotify && root.spotify.currentTrackSaved
              objectName: "bar-current-track-like"
              visible: root.spotify && !!root.spotify.currentTrackItem
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.spotify && root.spotify.currentTrackSaved
                ? "󰋑" : "󰋕"
              iconSize: Style.font.body
              foreground: Theme.Color.urgent
              accent: Theme.Color.urgent
              hasCursor: root.miniCursorActive && root.miniCursor === "like"
              enabled: root.spotify && root.spotify.currentTrackSaveAvailable
              horizontalPadding: Style.space(4)
              verticalPadding: Style.space(2)
              tooltipText: root.spotify && root.spotify.currentTrackSaveChecking
                ? "Checking liked status…"
                : (root.spotify && root.spotify.currentTrackSaveBusy
                  ? "Updating liked status…"
                  : (root.spotify && root.spotify.currentTrackSaved
                    ? "Remove like" : "Like this song"))
              onClicked: root.likeCurrentTrack()
              onHovered: function(on) {
                if (on) root.setMiniCursor("like")
              }
            }
          }

          CursorSurface {
            id: miniArtistCursor
            z: 2
            clip: false
            width: parent.width
            height: miniArtistLinks.implicitHeight + (Skin.on ? 0 : Style.space(4))
            visible: miniArtistLinks.fallbackText !== ""
              || miniArtistLinks.artists.length > 0
            enabled: root.spotify && root.spotify.currentArtistContextAvailable
            hasCursor: root.miniCursorActive && root.miniCursor === "artist"
            foreground: root.foreground

            ArtistLinks {
              id: miniArtistLinks
              anchors.fill: parent
              anchors.leftMargin: Skin.on ? 0 : Style.space(3)
              anchors.rightMargin: Style.space(3) + miniArtistHint.reservedRight
              artists: root.spotify ? root.spotify.currentArtists : []
              fallbackText: Api.idleMediaText(
                root.spotify ? root.spotify.artist : "",
                root.spotify ? root.spotify.lastPlayedItem : null, "subtitle", "")
              fallbackClickable: fallbackText !== "" && artists.length === 0
                && root.spotify && root.spotify.currentArtistContextAvailable
              color: root.spotify && root.spotify.artist !== ""
                && root.spotify.currentArtistContextAvailable
                ? (Skin.on ? root.foreground : Theme.Color.accent) : root.muted
              accent: Theme.Color.accent
              font.family: root.popupFont
              font.pixelSize: Style.font.bodySmall
              renderType: miniTitle.renderType
              onArtistRequested: function(item) { root.openArtist(item) }
              onFallbackRequested: root.openCurrentArtist()
            }

            HoverHandler {
              id: miniArtistHover
              onHoveredChanged: if (hovered) root.setMiniCursor("artist")
            }
            PanelToolTip {
              visible: false
              text: "Open artist · Ctrl+Shift+A"
            }
            KeyHint {
              id: miniArtistHint
              sequences: ["Ctrl+Shift+A"]
            }
          }

          CursorSurface {
            id: miniAlbumCursor
            z: 1
            clip: false
            width: parent.width
            height: miniAlbumLinks.implicitHeight
            visible: miniAlbumLinks.fallbackText !== ""
            enabled: root.spotify && root.spotify.currentAlbumContextAvailable
            hasCursor: root.miniCursorActive && root.miniCursor === "album"
            foreground: root.foreground

            ArtistLinks {
              id: miniAlbumLinks
              anchors.fill: parent
              anchors.leftMargin: Skin.on ? 0 : Style.space(3)
              anchors.rightMargin: Style.space(3) + miniAlbumHint.reservedRight
              artists: []
              fallbackText: Api.idleMediaText(
                root.spotify ? root.spotify.album : "",
                root.spotify ? root.spotify.lastPlayedItem : null, "album", "")
              fallbackClickable: root.spotify
                && root.spotify.currentAlbumContextAvailable
              color: root.spotify && root.spotify.currentAlbumContextAvailable
                ? (Skin.on ? root.foreground : Theme.Color.accent) : root.muted
              accent: Theme.Color.accent
              font.family: root.popupFont
              font.pixelSize: Style.font.caption
              renderType: miniTitle.renderType
              onFallbackRequested: root.openCurrentAlbum()
            }

            HoverHandler {
              id: miniAlbumHover
              onHoveredChanged: if (hovered) root.setMiniCursor("album")
            }
            PanelToolTip {
              visible: false
              text: "Open album · Ctrl+Shift+B"
            }
            KeyHint {
              id: miniAlbumHint
              sequences: ["Ctrl+Shift+B"]
            }
          }
        }
      }

      // A pixel skin's readings stand on the metal under the screen (`frames.player.strip`:
      // { art, more, badge, high, lead }, in picture pixels; lead in units).
      Item {
        id: miniStrip
        readonly property var spec: popup.framed && Skin.crisp ? Skin.frame("player").strip || null : null
        visible: !!spec && miniNowPlaying.visible
        width: parent.width
        height: visible ? spec.high * Skin.artUnit + Skin.px(spec.lead) : 0
        Repeater {
          model: miniStrip.visible ? [miniStrip.spec.art, miniStrip.spec.more, miniStrip.spec.badge] : []
          PixelArt {
            required property string modelData
            required property int index
            source: Skin.modeArt(modelData)
            x: index === 0 ? 0 : index === 2 ? miniStrip.width - width : miniStrip.spec.at * Skin.artUnit
            y: Skin.px(miniStrip.spec.lead) + Math.round((miniStrip.height - Skin.px(miniStrip.spec.lead) - height) / 2 / Skin.artUnit) * Skin.artUnit
          }
        }
      }

      Column {
        width: parent.width
        topPadding: Skin.on ? Skin.px(8) : 0
        spacing: Skin.on ? 0 : Style.space(3)
        visible: !root.lyricsInstallPromptVisible
          && (!root.spotify || root.spotify.accountConnected)
          && root.spotify && root.spotify.lengthSeconds > 0

        CursorSurface {
          id: miniSeekCursor
          width: parent.width
          height: Skin.on ? Skin.px(16) : miniSeekSlider.implicitHeight + Style.space(2)
          hasCursor: root.miniCursorActive && root.miniCursor === "seek"
          foreground: root.foreground

          PlaybackSlider {
            id: miniSeekSlider
            anchors.fill: parent
            anchors.leftMargin: Skin.on ? 0 : Style.space(3)
            anchors.rightMargin: Skin.on ? 0 : Style.space(3)
            bar: root.bar
            minimum: 0
            maximum: Math.max(1, root.spotify ? root.spotify.lengthSeconds : 1)
            sourceValue: root.spotify ? root.spotify.positionSeconds : 0
            sourcePending: root.spotify && root.spotify.pendingRemoteSeek !== null
            acknowledgeTolerance: 2
            contextKey: root.spotify
              ? root.spotify.currentUri + "|" + root.spotify.playbackDeviceName : ""
            step: 5
            onCommitted: function(value) {
              if (root.spotify) root.spotify.seekSeconds(value)
            }
          }

          HoverHandler {
            onHoveredChanged: if (hovered) root.setMiniCursor("seek")
          }
          KeyHint {
            sequences: ["Shift+Left", "Shift+Right"]
            active: root.shortcutHintsActive && root.spotify
              && root.spotify.playbackControllable
          }
        }

        Row {
          width: parent.width
          height: Skin.on ? Skin.px(11) : implicitHeight

          Text {
            id: positionTime
            text: Api.millisecondsToClock((root.spotify ? root.spotify.positionSeconds : 0) * 1000)
            color: Skin.tone("titleDim", root.muted)
            font.family: root.popupFont
            font.pixelSize: Style.font.caption
          }

          Item { width: Math.max(0, parent.width - positionTime.implicitWidth - endTime.implicitWidth); height: 1 }

          Text {
            id: endTime
            text: Api.millisecondsToClock((root.spotify ? root.spotify.lengthSeconds : 0) * 1000)
            color: Skin.tone("titleDim", root.muted)
            font.family: root.popupFont
            font.pixelSize: Style.font.caption
          }
        }
      }

      Row {
        id: miniKeys
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: Skin.bank ? Skin.px(Skin.bank.pad + 3) : Skin.on ? Skin.px(6) : 0
        bottomPadding: Skin.bank ? Skin.px(Skin.bank.pad + 3) : Skin.on ? Skin.px(4) : 0
        spacing: Skin.bank ? Skin.px(Skin.bank.gap) : Style.space(Skin.on ? 9 : 5)
        visible: !root.lyricsInstallPromptVisible
          && (!root.spotify || root.spotify.accountConnected)

        // Mirror the Lyrics button on the right so Play sits dead-center.
        Item {
          visible: !Skin.bank
          width: miniLyricsButton.width
          height: 1
        }

        TransportButton {
          glyphText: "󰒟"
          anchors.verticalCenter: parent.verticalCenter
          foreground: root.foreground
          selected: root.spotify && root.spotify.shuffle
          hasCursor: root.miniCursorActive && root.miniCursor === "shuffle"
          tooltipText: "Shuffle · Ctrl+S"
          enabled: root.spotify && root.spotify.playbackControllable
          onClicked: if (root.spotify) root.spotify.setShuffle(!root.spotify.shuffle)
          onHovered: function(on) { if (on) root.setMiniCursor("shuffle") }
          KeyHint { sequences: ["Ctrl+S"] }
        }

        Item { visible: !!Skin.bank; width: Skin.bank ? Skin.px(Skin.bank.part) : 0; height: 1 }
        TransportButton {
          glyphText: "󰒮"
          skinKind: "cap"
          anchors.verticalCenter: parent.verticalCenter
          foreground: root.foreground
          hasCursor: root.miniCursorActive && root.miniCursor === "previous"
          tooltipText: "Previous · Ctrl+Left"
          enabled: root.spotify && root.spotify.playbackControllable
          onClicked: if (root.spotify) root.spotify.previous()
          onHovered: function(on) { if (on) root.setMiniCursor("previous") }
          KeyHint { sequences: ["Ctrl+Left"] }
        }

        TransportButton {
          id: miniPlayButton
          skinKind: "go"
          glyphText: root.shownPlaying ? "󰏤" : "󰐊"
          glyphSize: Style.font.iconLarge
          foreground: root.foreground
          selected: root.shownPlaying
          hasCursor: root.miniCursorActive && root.miniCursor === "play"
          tooltipText: (root.spotify && root.spotify.playing ? "Pause"
            : (root.spotify && root.spotify.canResumeLastPlayed
              ? "Resume last played" : "Play")) + " · Space"
          enabled: root.spotify && root.spotify.playbackStartable
          onClicked: root.togglePlayback()
          onHovered: function(on) { if (on) root.setMiniCursor("play") }
          KeyHint { sequences: ["Space"] }
        }

        TransportButton {
          glyphText: "󰒭"
          skinKind: "cap"
          anchors.verticalCenter: parent.verticalCenter
          foreground: root.foreground
          hasCursor: root.miniCursorActive && root.miniCursor === "next"
          tooltipText: "Next · Ctrl+Right"
          enabled: root.spotify && root.spotify.playbackControllable
          onClicked: if (root.spotify) root.spotify.next()
          onHovered: function(on) { if (on) root.setMiniCursor("next") }
          KeyHint { sequences: ["Ctrl+Right"] }
        }

        Item { visible: !!Skin.bank; width: Skin.bank ? Skin.px(Skin.bank.part) : 0; height: 1 }
        TransportButton {
          anchors.verticalCenter: parent.verticalCenter
          glyphText: root.spotify && root.spotify.repeatMode === "track" ? "󰑘" : "󰑖"
          foreground: root.foreground
          selected: root.spotify && root.spotify.repeatMode !== "off"
          hasCursor: root.miniCursorActive && root.miniCursor === "repeat"
          tooltipText: "Repeat: " + Api.repeatModeLabel(root.spotify
            ? root.spotify.repeatMode : "off") + " · Ctrl+R"
          enabled: root.spotify && root.spotify.playbackControllable
          onClicked: if (root.spotify) root.spotify.cycleRepeat()
          onHovered: function(on) { if (on) root.setMiniCursor("repeat") }
          KeyHint { sequences: ["Ctrl+R"] }
        }

        TransportButton {
          id: miniLyricsButton
          glyphText: "󰎈"
          anchors.verticalCenter: parent.verticalCenter
          foreground: root.foreground
          hasCursor: root.miniCursorActive && root.miniCursor === "lyrics"
          tooltipText: "Open lyrics in Omasing · Ctrl+Shift+L"
          enabled: root.spotify && root.spotify.lyricsAvailable
          onClicked: root.openLyrics()
          onHovered: function(on) { if (on) root.setMiniCursor("lyrics") }
          KeyHint { sequences: ["Ctrl+Shift+L"] }
        }
      }

      CursorSurface {
        id: miniVolumeCursor
        width: parent.width
        height: Skin.on ? Skin.px(32) : miniVolumeRow.implicitHeight + Style.space(2)
        visible: !root.lyricsInstallPromptVisible
          && (!root.spotify || root.spotify.accountConnected)
          && root.spotify && root.spotify.hasPlayer
        hasCursor: root.miniCursorActive && root.miniCursor === "volume"
        foreground: root.foreground

        Row {
          id: miniVolumeRow
          anchors.fill: parent
          anchors.leftMargin: Skin.on ? 0 : Style.space(3)
          anchors.rightMargin: Skin.on ? 0 : Style.space(3)
          spacing: Style.space(Skin.on ? 34 : 8)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.spotify && root.spotify.volume <= 0.001 ? "󰝟" : "󰕾"
            color: root.spotify && root.spotify.volume <= 0.001
              ? Skin.tone("titleDim", root.muted) : Skin.tone("titleInk", root.foreground)
            font.family: root.popupFont
            font.pixelSize: Style.font.icon
          }

          PlaybackSlider {
            id: miniVolumeSlider
            level: true
            property real seen: 0
            onShownProgressChanged: {
              if (dragging || awaitingFeedback) miniMoves.tide(seen)
              seen = shownProgress
            }
            width: parent.width - Style.space(Skin.on ? 51 : 34)
            anchors.verticalCenter: parent.verticalCenter
            bar: root.bar
            minimum: 0
            maximum: 1
            step: 0.05
            sourceValue: root.spotify ? root.spotify.volume : 0
            sourcePending: root.spotify && root.spotify.volumePending
            contextKey: root.spotify ? root.spotify.volumeDeviceKey : ""
            enabled: root.spotify && root.spotify.volumeSupported
            liveCommit: true
            onCommitted: function(value, live) {
              root.setVolumeValue(value, live)
            }
          }
        }

        HoverHandler {
          onHoveredChanged: if (hovered) root.setMiniCursor("volume")
        }
        KeyHint {
          sequences: ["M", "Ctrl+Up", "Ctrl+Down"]
          active: root.shortcutHintsActive && root.spotify
            && root.spotify.volumeSupported
        }
      }

      Item {
        width: 1
        height: Skin.px(Math.max(0, 14 - popup.dockBottom))
        visible: popup.framed && !root.lyricsInstallPromptVisible
      }

      PanelSeparator {
        foreground: root.foreground
        visible: !popup.framed && !root.lyricsInstallPromptVisible
      }

      Item {
        width: parent.width
        height: popup.framed ? Skin.px(40) : Math.max(openButton.implicitHeight, miniStatusText.implicitHeight)
        visible: !root.lyricsInstallPromptVisible

        Text {
          id: miniStatusText
          anchors.left: parent.left
          anchors.right: openButton.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: !root.spotify ? "Spotify is unavailable"
            : (root.spotify.lastError !== "" ? root.spotify.lastError
            : (root.spotify.statusMessage !== "" ? root.spotify.statusMessage
            : (!root.spotify.accountConnected ? "Connect Spotify to start"
            : (!root.spotify.fullyConnected
              ? (root.spotify.loginBusy ? root.spotify.loginProgress
                : "Account connected · finish playback in Settings")
            : (root.spotify.useRemotePlayback
              ? (root.spotify.playing ? "Playing on " : "Connected to ")
                + root.spotify.playbackDeviceName
              : (root.spotify.daemon.running ? "Playing on this computer"
                : "Ready when you press play"))))))
          color: popup.framed ? Skin.p.barInk : root.muted
          skinShadow: popup.framed ? Skin.p.barShadow : ""
          font.family: root.popupFont
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Button {
          id: openButton
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: "Open"
          skinKind: "key"
          iconText: "󰏋"
          foreground: root.foreground
          hasCursor: root.miniCursorActive && root.miniCursor === "open"
          tooltipText: "Open full player · O"
          onClicked: root.openFullPanel()
          onHovered: function(on) { if (on) root.setMiniCursor("open") }
          KeyHint { sequences: ["O"] }
        }
      }

        LyricsInstallPrompt {
          width: parent.width
          visible: root.lyricsInstallPromptVisible
          service: root.spotify
          foreground: root.foreground
          muted: root.muted
          surfaceKey: root.lyricsRequestKey
          cancelHasCursor: root.miniCursorActive
            && root.miniCursor === "prompt-cancel"
          confirmHasCursor: root.miniCursorActive
            && root.miniCursor === "prompt-confirm"
          onCanceled: root.dismissLyricsInstallPrompt()
        }
      }

      Column {
        id: miniShortcutHelp
        anchors.fill: parent
        anchors.margins: miniKeyCatcher.inset
        visible: root.miniShortcutHelpVisible
        spacing: Style.space(7)

        Row {
          width: parent.width
          spacing: Style.space(6)

          Text {
            width: parent.width - miniShortcutHelpClose.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: "Keyboard shortcuts"
            color: root.foreground
            font.family: root.popupFont
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Button {
            id: miniShortcutHelpClose
            iconText: "󰅖"
            foreground: root.foreground
            focusable: true
            hasCursor: root.miniCursorActive && root.miniCursor === "help-close"
            tooltipText: "Close shortcut reference · Ctrl+/ or Esc"
            onClicked: root.toggleMiniShortcutHelp()
            onHovered: function(on) { if (on) root.setMiniCursor("help-close") }
            KeyHint {
              sequences: ["Esc", "Ctrl+/"]
              active: root.shortcutHintsInPopup
            }
          }
        }

        PanelSeparator { foreground: root.foreground }

        Repeater {
          model: root.miniShortcutRows

          delegate: Row {
            required property var modelData
            width: miniShortcutHelp.width
            spacing: Style.space(8)

            Text {
              width: Style.space(128)
              text: modelData.keys
              color: root.foreground
              font.family: root.popupFont
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              width: parent.width - Style.space(128) - parent.spacing
              text: modelData.action
              color: root.muted
              font.family: root.popupFont
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }
        }
      }

      MoveLayer {
        id: miniMoves
        anchors.fill: parent
        mini: true
        shown: root.popupOpen && popup.framed
        place: function(name) { return name === "volume" ? miniVolumeSlider : null }
      }
    }
  }

  Connections {
    target: root.spotify
    ignoreUnknownSignals: true
    function onLyricsPluginPromptRequested(surface, availability) {
      if (String(surface) !== root.lyricsRequestKey) return
      root.lyricsInstallPromptVisible = true
      root.popupOpen = true
    }
    function onLyricsPluginOpened(surface) {
      if (String(surface) !== root.lyricsRequestKey) return
      root.lyricsInstallPromptVisible = false
      root.close()
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.popupOpen && root.spotify && root.spotify.playing
    onTriggered: root.spotify.refreshPosition()
  }
}
