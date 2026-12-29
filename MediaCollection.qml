import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui
import "skin"
import "skin" as Theme

import "Api.js" as Api

Item {
  id: root
  objectName: "media-collection"

  required property var service
  property var sourceItems: []
  property string filterText: ""
  property string sortKey: "default"
  property string contextUri: ""
  property bool showFilter: true
  property bool showSort: showFilter
  property bool showQueue: true
  property bool showPlaylist: true
  property bool showSave: true
  property bool browseContexts: true
  property bool loading: false
  property bool hasMore: false
  property string emptyMessage: "Nothing here yet."
  property real restoredContentY: 0
  property string stateKey: ""
  property bool restoreReady: true
  property bool restoreApplied: false
  property bool keyboardSortSelected: false
  property bool keyboardMoreSelected: false
  property bool keyboardFilterScanSelected: false
  property string keyboardFilterScanHint: ""
  property string keyboardSortHint: ""
  property string keyboardMoreHint: ""
  property string keyboardListHint: ""
  property bool keyboardAtList: false
  property bool keyboardAtListPrev: false
  property bool keyboardAtListNext: false
  property bool keyboardListIsTab: false
  property bool keyboardListIsBacktab: false
  property bool keyboardNavModifiers: false
  property bool keyboardCtrlHeld: false
  property bool keyboardShiftHeld: false
  property bool keyboardAltHeld: false
  property bool keyboardHintsActive: false
  property string keyboardListId: "list"
  readonly property int listCurrentIndex: mediaList.currentIndex
  readonly property int listCount: mediaList.count
  property bool allowReorder: false
  property bool reorderBusy: false
  property int dragSourceIndex: -1
  property int dragDestinationIndex: -1
  property real dragSceneY: 0
  property int dragAutoScrollDirection: 0

  // Used only by a skin: its moves, songs already taken out, and the X button.
  property var moveLayer: null
  property Item alignTarget: null
  property var excluded: null
  property bool allowRemove: false
  readonly property alias listView: mediaList
  readonly property alias sortControl: sortButton
  property string gapMode: ""
  property var gapRows: []
  property real gapOpen: 1

  readonly property var visibleItems: Api.filteredSorted(excluded
    ? sourceItems.filter(function(item) { return !root.excluded(item) }) : sourceItems,
    filterText, sortKey)
  readonly property bool playbackUsesVisibleOrder: Api.playbackUsesVisibleOrder(
    contextUri, filterText, sortKey)
  readonly property string playbackContextUri: Api.playbackContextForView(
    contextUri, filterText, sortKey)
  readonly property var sortKeys: ["default", "name", "artist", "album", "duration",
    "date", "date-asc"]
  readonly property bool canReorder: allowReorder && !reorderBusy
    && String(filterText || "").trim() === "" && sortKey === "default"
    && visibleItems.length > 1
  readonly property var dragItem: dragSourceIndex >= 0
    && dragSourceIndex < visibleItems.length ? visibleItems[dragSourceIndex] : null

  signal activated(var item, var sourceItems, string contextUri)
  signal opened(var item)
  signal queued(var item)
  signal playlistRequested(var item)
  signal saveToggled(var item)
  signal contextRequested(var item, real sceneX, real sceneY, int index,
    var sourceItems, string contextUri, string playbackContextUri)
  signal removeRequested(var item)
  signal reorderRequested(int sourceIndex, int destinationIndex)
  signal loadMoreRequested()
  signal viewStateChanged(string filterText, string sortKey, real contentY)

  readonly property bool filterScanAvailable: scanner.available
  readonly property bool filterScanPaused: scanner.paused
  function continueFilterScan() { scanner.resume() }
  function cancelFilterScan() { scanner.cancel() }
  FilterScanController {
    id: scanner
    query: root.filterText
    active: root.visible && root.service && root.service.uiVisible
    loading: root.loading
    hasMore: root.hasMore
    itemCount: root.sourceItems.length
    cooldownUntil: root.service ? root.service.searchCooldownUntil : 0
    blocked: !root.service || !root.service.accountConnected
      || root.service.lastError !== ""
    onRequestNext: root.loadMoreRequested()
  }

  function sortLabel() {
    if (sortKey === "name") return "Title"
    if (sortKey === "artist") return "Artist"
    if (sortKey === "album") return "Album"
    if (sortKey === "duration") return "Duration"
    if (sortKey === "date") return "Date: newest"
    if (sortKey === "date-asc") return "Date: oldest"
    return "Original"
  }

  function cycleSort() {
    var index = sortKeys.indexOf(sortKey)
    var before = moveLayer && moveLayer.ready && !moveLayer.skips("lift") ? { items: visibleItems, first: firstVisibleListIndex() } : null
    if (moveLayer) moveLayer.stop("lift")
    sortKey = sortKeys[(index + 1) % sortKeys.length]
    viewStateChanged(filterText, sortKey, mediaList.contentY)
    if (before) liftFrom(before)
  }

  // --- skin moves: the list has already changed when these run --------------
  // A skin can keep a groove at the right for its own scroll handle.
  readonly property real groove: Skin.smooth && Skin.frame("list").groove ? Skin.px(Skin.frame("list").groove) : 0
  readonly property real rowStep: Skin.px(52)
  // A list without a frame to be seen needs no room inside it (`frames.list.room`).
  function room(usual) { return Skin.px(Skin.smooth && Skin.frame("list").room !== undefined ? Skin.frame("list").room : usual) }
  // Delegates get copies of the items, so compare what they are.
  function indexIn(items, item) {
    for (var i = 0; i < items.length; i++)
      if (items[i].uri === item.uri && items[i].name === item.name
          && items[i].playlistPosition === item.playlistPosition) return i
    return -1
  }
  function playingRow() {
    var uri = service ? service.currentUri : ""
    if (!uri) return null
    for (var i = 0; i < visibleItems.length; i++)
      if (visibleItems[i].uri === uri) {
        var row = mediaList.itemAtIndex(i)
        if (row) return row
      }
    return null
  }
  function rowsOnScreen() {
    mediaList.forceLayout()
    var rows = []
    for (var i = 0; i < mediaList.count; i++) {
      var row = mediaList.itemAtIndex(i)
      if (!row) { if (rows.length) break; continue }
      var y = row.y - mediaList.contentY
      if (y > -row.height && y < mediaList.height) rows.push(row)
    }
    return rows
  }
  function liftFrom(before) {
    var rows = rowsOnScreen()
    if (!rows.length) return
    var first = rows[0].index, room = rows.length
    moveLayer.lift(rows.map(function(row) {
      var was = indexIn(before.items, row.itemData) - before.first
      return {
        from: Math.max(-2, Math.min(room + 1, was)),
        to: row.index - first,
        set: function(dx, dy, up) {
          if (!row) return
          row.moveX = dx * root.moveLayer.cell
          row.moveY = dy * root.moveLayer.cell
          row.lifted = up
        },
        // Optional: the row's own size and strength.
        pop: function(size, strength) {
          if (!row || !row.skinRow) return
          row.skinRow.zoom = size
          row.skinRow.opacity = strength
        },
        rect: function() { return row ? root.moveLayer.cells(row) : null }
      }
    }), rowStep)
  }
  // Take a song out: true when the list let go of it.
  function takeOut(item) {
    if (!allowRemove) return false
    var index = indexIn(visibleItems, item)
    var row = index >= 0 ? mediaList.itemAtIndex(index) : null
    var playing = item.uri === (service ? service.currentUri : "")
    var top = row ? row.y - mediaList.contentY : 0
    var left = row ? row.mapToItem(null, 0, 0).x : 0
    var button = row && row.skinRow ? row.skinRow.remove : null
    var x = button && button.visible
      ? button.mapToItem(null, button.width / 2, 0).x : left + mediaList.width * 0.85
    var y = mediaList.contentY
    if (moveLayer) { moveLayer.stop("beam"); moveLayer.stop("back") }
    removeRequested(item)
    if (indexIn(visibleItems, item) >= 0) return false
    keepPlace(y)
    if (!row || !moveLayer || !moveLayer.ready || moveLayer.skips("beam") || top < -rowStep || top > mediaList.height) return true
    beamCopy.playing = playing
    beamCopy.song = item
    beamCopy.rowTop = top
    gapRows = [index]
    gapMode = "close"
    var at = moveLayer.cells(mediaList)
    moveLayer.beam(x, {
      x: at.x, y: at.y + Math.round(top / moveLayer.cell), w: at.w, h: Math.round(Skin.px(50) / moveLayer.cell),
      set: function(dx, dy, flash) {
        if (flash < 0) { beamCopy.song = null; return }
        beamCopy.dx = dx * root.moveLayer.cell
        beamCopy.dy = dy * root.moveLayer.cell
        // 3 is a loose slip of paper: opaque, with its own shadow.
        beamCopy.loose = flash === 3
        beamCopy.burn = flash === 3 ? 0 : flash
      },
      zoom: function(size, strength) { beamCopy.scale = size; beamCopy.opacity = strength }
    }, function(k) { root.gapOpen = 1 - k; if (k >= 1) root.gapMode = "" }, index * 31 + 7)
    return true
  }
  function bringBack(items) {
    keepPlace(mediaList.contentY)
    if (!moveLayer || !moveLayer.ready || moveLayer.skips("comeBack")) return
    moveLayer.stop("beam")
    var rows = rowsOnScreen().filter(function(row) { return indexIn(items, row.itemData) >= 0 })
    if (!rows.length) return
    gapRows = rows.map(function(row) { return row.index })
    gapMode = "open"
    moveLayer.comeBack(function() {
      return rows.map(function(row) { return row ? root.moveLayer.cells(row) : null })
        .filter(function(rect) { return !!rect })
    }, function(k) { root.gapOpen = 1 - k; if (k >= 1) root.gapMode = "" })
  }
  function keepPlace(y) {
    mediaList.forceLayout()
    mediaList.contentY = Math.max(mediaList.originY, Math.min(y,
      mediaList.contentHeight - mediaList.height + mediaList.originY))
  }
  function gapShift(index) {
    if (gapMode === "close") return index >= gapRows[0] ? gapOpen * rowStep : 0
    if (gapMode !== "open") return 0
    var above = 0
    for (var i = 0; i < gapRows.length; i++) if (gapRows[i] < index) above++
    return -Math.round(above * gapOpen * rowStep / Skin.u) * Skin.u
  }

  function focusList() {
    mediaList.forceActiveFocus()
    if (mediaList.currentIndex < 0 && mediaList.count > 0) mediaList.currentIndex = 0
  }

  function moveCurrent(delta) {
    var next = Api.listIndexAfterMove(mediaList.count, mediaList.currentIndex, delta)
    if (next < 0) return false
    mediaList.currentIndex = next
    return true
  }

  function currentContextAnchor() {
    var index = mediaList.currentIndex
    if (index < 0 || index >= visibleItems.length) return null
    var row = mediaList.currentItem
    var point = row ? row.mapToItem(null, row.width / 2, row.height / 2)
      : ({ x: 0, y: 0 })
    return {
      item: visibleItems[index],
      index: index,
      x: point.x,
      y: point.y,
      items: visibleItems,
      uri: contextUri,
      playbackUri: playbackContextUri
    }
  }

  function activateCurrent() {
    if (mediaList.currentItem) mediaList.currentItem.triggerPrimary()
  }

  function jumpToEdge(toEnd) {
    if (mediaList.count <= 0) return
    mediaList.currentIndex = toEnd ? mediaList.count - 1 : 0
  }

  function firstVisibleListIndex() {
    if (mediaList.count <= 0) return 0
    var y = mediaList.contentY + 1
    if (y < mediaList.originY) y = mediaList.originY + 1
    var index = mediaList.indexAt(Math.max(1, mediaList.width / 2), y)
    return Api.listHintRowIndex(mediaList.count, index)
  }

  function jumpToFirstVisible() {
    if (mediaList.count <= 0) return
    mediaList.currentIndex = firstVisibleListIndex()
  }

  function blurList() {
    mediaList.focus = false
  }

  function rowNavHint(index) {
    if (!keyboardHintsActive) return ""
    return Api.cursorListRowHint({
      rowIndex: index,
      currentIndex: mediaList.currentIndex,
      count: mediaList.count,
      tabRowIndex: firstVisibleListIndex(),
      atList: keyboardAtList,
      previousIsCurrent: keyboardAtListPrev,
      nextIsCurrent: keyboardAtListNext,
      tabIsList: keyboardListIsTab,
      backtabIsList: keyboardListIsBacktab,
      modifiersHeld: keyboardNavModifiers
    })
  }

  function requestMore() {
    if (hasMore && !loading) loadMoreRequested()
  }

  function reorderIndexAtSceneY(sceneY) {
    if (mediaList.count <= 0) return -1
    var top = mediaList.mapToItem(null, 0, 0)
    var bottom = mediaList.mapToItem(null, 0, mediaList.height)
    var center = mediaList.mapToItem(null, mediaList.width / 2, 0)
    var clampedY = Math.max(top.y + 1, Math.min(bottom.y - 1, sceneY))
    var contentPoint = mediaList.contentItem.mapFromItem(null, center.x, clampedY)
    var candidate = mediaList.indexAt(contentPoint.x, contentPoint.y)
    if (candidate >= 0) return candidate

    // The pointer can land in ListView.spacing, where indexAt() intentionally
    // returns -1. Pick the nearest instantiated row in that case.
    var closest = -1
    var closestDistance = Number.MAX_VALUE
    for (var i = 0; i < mediaList.count; i++) {
      var row = mediaList.itemAtIndex(i)
      if (!row) continue
      var rowCenter = row.mapToItem(null, row.width / 2, row.height / 2)
      var distance = Math.abs(rowCenter.y - clampedY)
      if (distance < closestDistance) {
        closest = i
        closestDistance = distance
      }
    }
    if (closest >= 0) return closest
    return contentPoint.y <= mediaList.originY ? 0 : mediaList.count - 1
  }

  function updateReorder(sceneY) {
    if (dragSourceIndex < 0) return
    dragSceneY = sceneY
    dragDestinationIndex = reorderIndexAtSceneY(sceneY)
    var center = mediaList.mapToItem(null, mediaList.width / 2, 0)
    var point = mediaList.mapFromItem(null, center.x, sceneY)
    var edge = Math.min(Style.space(48), mediaList.height / 3)
    dragAutoScrollDirection = point.y < edge ? -1
      : (point.y > mediaList.height - edge ? 1 : 0)
  }

  function beginReorder(index, sceneY) {
    if (!canReorder || index < 0 || index >= visibleItems.length) return
    mediaList.cancelFlick()
    dragSourceIndex = index
    dragDestinationIndex = index
    dragSceneY = sceneY
    dragAutoScrollDirection = 0
  }

  function finishReorder(sceneY, canceled) {
    if (dragSourceIndex < 0) return
    if (!canceled) updateReorder(sceneY)
    var source = dragSourceIndex
    var destination = dragDestinationIndex
    dragSourceIndex = -1
    dragDestinationIndex = -1
    dragAutoScrollDirection = 0
    rememberView()
    if (!canceled && destination >= 0 && destination !== source)
      reorderRequested(source, destination)
  }

  function cancelReorder() {
    finishReorder(dragSceneY, true)
  }

  function rememberView() {
    viewStateChanged(filterText, sortKey, mediaList.contentY)
  }

  function restoreView() {
    if (!restoreReady || restoreApplied || restoredContentY <= 0
        || mediaList.count <= 0) return
    restoreTimer.restart()
  }

  function resetRestore() {
    restoreApplied = false
    if (restoreReady) restoreTimer.restart()
  }

  Timer {
    id: restoreTimer
    interval: 0
    onTriggered: {
      if (!root.restoreReady || root.restoreApplied) return
      if (root.restoredContentY <= 0) {
        mediaList.contentY = mediaList.originY
        root.restoreApplied = true
        return
      }
      if (mediaList.count <= 0) return
      var maximum = Math.max(mediaList.originY,
        mediaList.contentHeight - mediaList.height + mediaList.originY)
      mediaList.contentY = Math.max(mediaList.originY,
        Math.min(maximum, root.restoredContentY))
      root.restoreApplied = true
    }
  }

  Component.onCompleted: restoreView()
  onRestoredContentYChanged: resetRestore()
  onStateKeyChanged: resetRestore()
  onRestoreReadyChanged: if (restoreReady) resetRestore()
  onCanReorderChanged: if (!canReorder) cancelReorder()
  Component.onDestruction: rememberView()

  Timer {
    interval: 30
    repeat: true
    running: root.dragSourceIndex >= 0 && root.dragAutoScrollDirection !== 0
    onTriggered: {
      var minimum = mediaList.originY
      var maximum = Math.max(minimum,
        mediaList.contentHeight - mediaList.height + mediaList.originY)
      var next = Math.max(minimum, Math.min(maximum,
        mediaList.contentY + root.dragAutoScrollDirection * Style.space(9)))
      if (next === mediaList.contentY) return
      mediaList.contentY = next
      root.updateReorder(root.dragSceneY)
    }
  }

  Column {
    anchors.fill: parent
    spacing: Style.space(Skin.on ? 5 : 7)

    Row {
      id: tools
      width: parent.width
      // A skin stands this row in the head bar of the list's own frame.
      readonly property bool inBar: Skin.on && !root.showFilter
      height: visible ? Style.space(inBar ? 25 : 38) : 0
      visible: root.showFilter || root.showSort || Skin.on
      z: inBar ? 1 : 0
      topPadding: inBar ? Skin.px(6) : 0
      leftPadding: inBar ? Skin.px(22) : 0
      spacing: Style.space(Skin.on ? 3 : 7)

      TextField {
        id: filterField
        visible: root.showFilter
        width: visible ? Math.max(80, parent.width
          - (sortButton.visible ? sortButton.width + parent.spacing : 0)
          - countLabel.width - parent.spacing) : 0
        foreground: Theme.Color.foreground
        placeholderText: "Filter this list"
        text: root.filterText
        onTextEdited: {
          root.filterText = text
          root.viewStateChanged(root.filterText, root.sortKey, mediaList.contentY)
        }
        Keys.onDownPressed: root.focusList()
      }

      Button {
        id: sortButton
        skinKind: "icon"
        skinOnBar: tools.inBar
        height: tools.inBar ? Skin.px(19) : implicitHeight
        visible: root.showSort
        text: root.sortLabel()
        iconText: "󰒺"
        foreground: Theme.Color.foreground
        tooltipText: "Change sort order"
        focusable: false
        hasCursor: root.keyboardSortSelected
        onClicked: root.cycleSort()
        ShortcutHint {
          active: root.keyboardHintsActive && root.keyboardSortHint !== ""
          navHint: root.keyboardSortHint
        }
      }

      Text {
        id: countLabel
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: tools.inBar ? Skin.px(3) : 0
        text: (Skin.on && root.showSort ? "· " : "") + root.visibleItems.length
          + (root.filterText ? (root.visibleItems.length === 1 ? " match" : " matches")
            : (root.visibleItems.length === 1 ? " item" : " items"))
        color: tools.inBar ? Skin.p.barInk : Theme.Color.muted
        skinShadow: tools.inBar ? Skin.p.barShadow : ""
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    BorderSurface {
      id: listFrame
      skin: "list"
      skinBar: tools.inBar ? Skin.px(19) : 0
      skinRise: tools.inBar ? tools.height + parent.spacing : 0
      color: "transparent"
      borderSpec: Border.none()
      width: parent.width
      onWidthChanged: alignSettle.restart()
      onXChanged: alignSettle.restart()
      height: Math.max(30, parent.height - tools.height
        - emptyLabel.height - filterProgress.height - parent.spacing
          * (Skin.on ? (tools.visible ? 1 : 0)
            + (emptyLabel.visible ? 1 : 0) + (filterProgress.visible ? 1 : 0) : 3))

    ListView {
      id: mediaList
      anchors.fill: parent
      anchors.leftMargin: Skin.on ? root.room(8) : 0
      anchors.topMargin: Skin.on ? (tools.inBar ? 0 : root.room(8)) : 0
      anchors.rightMargin: Skin.on ? root.room(9) + root.groove : 0
      anchors.bottomMargin: Skin.on ? root.room(8) : 0
      model: root.visibleItems
      clip: true
      spacing: Style.space(Skin.on ? 2 : 3)
      reuseItems: true
      cacheBuffer: Style.space(160)
      interactive: root.dragSourceIndex < 0
      activeFocusOnTab: false
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: true
      ScrollBar.vertical: ScrollBar { policy: root.groove > 0 ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded }
      footer: Item {
        width: 1
        height: moreButton.visible
          ? moreButton.implicitHeight + (Skin.on ? Skin.px(12) : Style.space(12)) : 0
      }
      onMovementEnded: root.rememberView()
      onCountChanged: {
        root.restoreView()
        if (root.dragSourceIndex >= count) root.cancelReorder()
      }

      FastScrollHandler {
        parent: mediaList
        flickable: mediaList
        onScrolled: root.rememberView()
      }

      Keys.onReturnPressed: function(event) {
        if (!root.keyboardAtList) {
          event.accepted = false
          return
        }
        if (currentItem) currentItem.triggerPrimary()
        event.accepted = true
      }
      Keys.onEnterPressed: function(event) {
        if (!root.keyboardAtList) {
          event.accepted = false
          return
        }
        if (currentItem) currentItem.triggerPrimary()
        event.accepted = true
      }

      delegate: MediaRow {
        required property var modelData
        required property int index
        property real moveX: 0
        property real moveY: 0
        ListView.onReused: { moveX = 0; moveY = 0; lifted = false; if (skinRow) { skinRow.zoom = 1; skinRow.opacity = 1 } }
        transform: Translate { x: moveX; y: moveY + root.gapShift(index) }
        z: lifted ? 2 : 0
        playingUri: root.service ? root.service.currentUri : ""
        showRemove: root.allowRemove && !!modelData.uri
        onRemoveRequested: function(item) { root.takeOut(item) }
        itemData: modelData
        foreground: Theme.Color.foreground
        accent: Theme.Color.accent
        fontFamily: Style.font.family
        selected: ListView.isCurrentItem && root.keyboardAtList
        browseOnActivate: root.browseContexts && modelData.kind === "context"
        showQueue: root.showQueue
        showPlaylist: root.showPlaylist
        showSave: root.showSave
        reorderEnabled: root.canReorder
        reorderDragging: root.dragSourceIndex === index
        reorderDropIndicator: root.dragDestinationIndex === index
          && root.dragSourceIndex !== index
          ? (index < root.dragSourceIndex ? -1 : 1) : 0
        saved: root.service ? root.service.isSaved(modelData) : false
        artworkEnabled: !root.service || root.service.artworkEnabled
        ShortcutHint {
          ctrlHeld: root.keyboardCtrlHeld
          shiftHeld: root.keyboardShiftHeld
          altHeld: root.keyboardAltHeld
          sequences: selected ? ["C"] : []
          active: root.keyboardHintsActive && (hint !== "" || selected)
          navHint: hint
          readonly property string hint: {
            mediaList.currentIndex
            mediaList.count
            mediaList.contentY
            root.keyboardAtList
            root.keyboardAtListPrev
            root.keyboardAtListNext
            root.keyboardListIsTab
            root.keyboardListIsBacktab
            root.keyboardNavModifiers
            root.keyboardHintsActive
            return root.rowNavHint(index)
          }
        }
        onActivated: function(item) {
          root.activated(item, root.visibleItems, root.playbackContextUri)
        }
        onOpenRequested: function(item) { root.opened(item) }
        onArtistRequested: function(item) { root.opened(item) }
        onAlbumRequested: function(item) { root.opened(item) }
        onQueueRequested: function(item) { root.queued(item) }
        onPlaylistRequested: function(item) { root.playlistRequested(item) }
        onSaveRequested: function(item) {
          var on = !saved
          root.saveToggled(item)
          if (root.moveLayer && skinRow)
            root.moveLayer.charm(skinRow.heart, this, skinRow.titleEnd, on)
        }
        onContextRequested: function(item, sceneX, sceneY) {
          root.contextRequested(item, sceneX, sceneY, index,
            root.visibleItems, root.contextUri, root.playbackContextUri)
        }
        onReorderDragStarted: function(sceneY) {
          root.beginReorder(index, sceneY)
        }
        onReorderDragMoved: function(sceneY) { root.updateReorder(sceneY) }
        onReorderDragFinished: function(sceneY) {
          root.finishReorder(sceneY, false)
        }
        onReorderDragCanceled: root.cancelReorder()
      }
    }

    Loader {
      active: root.groove > 0
      anchors.top: mediaList.top
      anchors.bottom: mediaList.bottom
      anchors.left: mediaList.right
      width: root.groove
      sourceComponent: ScrollThumb { list: mediaList }
    }

    // The row being beamed away: a still copy, since the real one has left.
    Item {
      anchors.fill: mediaList
      clip: true
      visible: beamCopy.song !== null
      Loader {
        id: beamCopy
        property var song: null
        property bool playing: false
        property int burn: 0
        property bool loose: false
        property real rowTop: 0
        property real dx: 0
        property real dy: 0
        active: song !== null
        enabled: false
        x: dx
        y: rowTop + dy
        width: parent.width
        height: Skin.px(50)
        onLoaded: { burn = 0; loose = false; scale = 1; opacity = 1 }
        sourceComponent: MediaRow {
          width: beamCopy.width
          lifted: beamCopy.loose
          itemData: beamCopy.song
          playingUri: beamCopy.playing ? itemData.uri : ""
          showQueue: root.showQueue
          showPlaylist: root.showPlaylist
          showSave: root.showSave
          showRemove: true
          saved: root.service ? root.service.isSaved(itemData) : false
          artworkEnabled: !root.service || root.service.artworkEnabled
          opacity: 1
          Binding { target: skinRow; property: "burn"; value: beamCopy.burn; when: skinRow !== null }
        }
      }
    }

    Rectangle {
      visible: Skin.on && moreButton.visible
      x: moreButton.x + Skin.px(2)
      y: moreButton.y + Skin.px(2)
      width: moreButton.width
      height: moreButton.height
      opacity: moreButton.opacity
      radius: Skin.corner(height / 2)
      color: Skin.p.floatShadow || (Skin.mode === "b" ? "#99060a08" : "#55273f37")
      z: 4
    }

    Button {
      id: moreButton
      function alignedX() {
        var fallback = (listFrame.width - width) / 2
        if (!root.alignTarget || !root.alignTarget.visible || root.alignTarget.width <= 0)
          return Skin.on ? Math.round(fallback / Skin.u) * Skin.u : Math.round(fallback)
        var cx = root.alignTarget.mapToItem(listFrame, root.alignTarget.width / 2, 0).x
        var margin = Skin.on ? Skin.px(12) : Style.space(8)
        var clamped = Math.max(margin, Math.min(listFrame.width - width - margin, cx - width / 2))
        return Skin.on ? Math.round(clamped / Skin.u) * Skin.u : Math.round(clamped)
      }
      property int _alignTick: 0
      x: { _alignTick; listFrame.width; width; Skin.u; return alignedX() }
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Skin.on ? Skin.px(12) : Style.space(8)
      z: 5
      bordered: !Skin.on
      background: Skin.on ? "transparent" : Theme.Color.background
      visible: root.loading || root.hasMore
      onVisibleChanged: if (visible) { alignRest.restart(); Qt.callLater(function() { _alignTick++ }) }
      Component.onCompleted: { alignRest.restart(); Qt.callLater(function() { _alignTick++ }) }
      text: root.loading ? "Loading…" : "Load more"
      skinQuiet: true
      foreground: Theme.Color.foreground
      enabled: root.hasMore && !root.loading
      hasCursor: root.keyboardMoreSelected
      onClicked: root.loadMoreRequested()
      ShortcutHint {
        active: root.keyboardHintsActive && root.keyboardMoreHint !== ""
        navHint: root.keyboardMoreHint
      }
    }

    Timer {
      id: alignSettle
      interval: 16
      repeat: false
      onTriggered: moreButton._alignTick++
      onRunningChanged: if (running) alignRest.restart()
    }
    // A page that zooms in measures wrong while it grows, so look once more at rest.
    Timer {
      id: alignRest
      interval: 600
      onTriggered: moreButton._alignTick++
    }

    Connections {
      target: root.alignTarget
      ignoreUnknownSignals: true
      function onXChanged() { alignSettle.restart() }
      function onWidthChanged() { alignSettle.restart() }
      function onVisibleChanged() { alignSettle.restart() }
    }
    // The row and the column the target stands in can still move after it has settled.
    Connections {
      target: root.alignTarget ? root.alignTarget.parent : null
      ignoreUnknownSignals: true
      function onXChanged() { alignSettle.restart() }
      function onWidthChanged() { alignSettle.restart() }
    }
    Connections {
      target: root.alignTarget && root.alignTarget.parent ? root.alignTarget.parent.parent : null
      ignoreUnknownSignals: true
      function onXChanged() { alignSettle.restart() }
      function onWidthChanged() { alignSettle.restart() }
    }
    Connections {
      target: root.moveLayer
      ignoreUnknownSignals: true
      function onWidthChanged() { alignSettle.restart() }
    }
    Connections {
      target: root
      function onXChanged() { alignSettle.restart() }
      function onWidthChanged() { alignSettle.restart() }
    }
    }

    Text {
      id: emptyLabel
      width: parent.width
      height: visible ? contentHeight : 0
      visible: !root.loading && root.visibleItems.length === 0
      text: root.emptyMessage
      color: Skin.tone("titleDim", Theme.Color.muted)
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
    }

    Flow {
      id: filterProgress
      width: parent.width
      height: visible ? implicitHeight : 0
      visible: root.filterText.trim() !== "" && root.hasMore
      spacing: Style.space(6)
      Text {
        text: "Filtering " + root.sourceItems.length + " loaded items. More remain."
        color: Theme.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        width: Math.min(implicitWidth, parent.width)
        wrapMode: Text.WordWrap
      }
      Button {
        text: scanner.paused ? "Continue scan" : "Cancel scan"
        enabled: !scanner.blocked && !scanner.waitingForCooldown
        hasCursor: root.keyboardFilterScanSelected
        ShortcutHint { active: root.keyboardHintsActive; navHint: root.keyboardFilterScanHint }
        foreground: Theme.Color.foreground
        onClicked: scanner.paused ? scanner.resume() : scanner.cancel()
      }
    }
  }

  BorderSurface {
    id: dragPreview
    skin: "now"
    x: Style.space(4)
    width: Math.max(40, parent.width - Style.space(8))
    height: Style.space(48)
    y: Math.max(0, Math.min(parent.height - height,
      root.mapFromItem(null, 0, root.dragSceneY).y - height / 2))
    visible: root.dragSourceIndex >= 0 && !!root.dragItem
    enabled: false
    z: 20
    radius: Style.cornerRadius
    color: Style.selectedFillFor(Theme.Color.foreground, Theme.Color.accent)
    borderSpec: Border.controlSpec("selected", Theme.Color.foreground, Theme.Color.accent)
    opacity: 0.94

    Row {
      anchors.fill: parent
      anchors.margins: Style.space(8)
      spacing: Style.space(8)

      Column {
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter

        Text {
          width: parent.width
          text: root.dragItem ? String(root.dragItem.name || "Untitled") : ""
          color: Theme.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          text: root.dragItem ? String(root.dragItem.subtitle || "") : ""
          color: Theme.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }
  }
}
