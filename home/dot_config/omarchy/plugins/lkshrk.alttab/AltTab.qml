import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property int selectedIndex: 0
  property var windows: []
  // Window addresses (no 0x), most recently focused first.
  property var mru: []
  // Switch ids from hypr/alttab.lua: each IPC call is its own process, so a commit can overtake its open.
  property string session: ""
  property string pendingCommit: ""
  property string finished: ""

  property string focusTarget: ""
  // Omarchy sets no_screen_share on these, so a capture shows whatever lies below them.
  readonly property var protectedClass: /^(bitwarden|1password|com\.onepassword\.OnePassword|.*nngceckbapebfimnlniiiahkandclblb.*)$/i

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color accent: Commons.Color.accent
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily

  property int previewHeight: Style.space(170)
  property int previewMaxWidth: Style.space(300)
  property int previewMinWidth: Style.space(110)
  property int cardPadding: Style.space(10)

  function normalize(address) {
    return String(address || "").replace(/^0x/, "")
  }

  function touch(address) {
    var key = normalize(address)
    if (!key) return
    var next = [key]
    for (var i = 0; i < mru.length; i++) if (mru[i] !== key) next.push(mru[i])
    mru = next
  }

  // Seeds the order for windows focused before the shell started.
  function historyRank(toplevel) {
    var ipc = toplevel.lastIpcObject
    return ipc && ipc.focusHistoryID !== undefined && ipc.focusHistoryID >= 0 ? ipc.focusHistoryID : 9999
  }

  // lastIpcObject is only as fresh as the last refreshToplevels(); the Wayland app id is always live.
  function appClass(toplevel) {
    var ipc = toplevel.lastIpcObject || {}
    return (toplevel.wayland && toplevel.wayland.appId) || ipc.class || ipc.initialClass || ""
  }

  function buildWindows() {
    var list = []
    var live = {}
    var all = Hyprland.toplevels.values
    for (var i = 0; i < all.length; i++) {
      var t = all[i]
      var ipc = t.lastIpcObject || {}
      // Hyprland.toplevels keeps closed windows; only a live wayland handle proves one exists.
      if (!t.wayland) continue
      live[normalize(t.address)] = true
      if (ipc.mapped === false || ipc.hidden === true) continue
      // Wine/XWayland helpers have neither class nor title and are no_focus anyway.
      if (!appClass(t) && !t.title) continue
      list.push(t)
    }
    mru = mru.filter(function(address) { return live[address] === true })
    var rank = {}
    for (var j = 0; j < mru.length; j++) rank[mru[j]] = j
    list.sort(function(a, b) {
      var ra = rank[normalize(a.address)], rb = rank[normalize(b.address)]
      if (ra !== undefined && rb !== undefined) return ra - rb
      if (ra !== undefined) return -1
      if (rb !== undefined) return 1
      return historyRank(a) - historyRank(b)
    })
    windows = list
  }

  function isProtected(toplevel) {
    return protectedClass.test(appClass(toplevel))
  }

  function open(delta, id) {
    if (id === finished) return
    if (!opened) {
      Hyprland.refreshToplevels()
      buildWindows()
      if (windows.length === 0) return
      // Start on the previous window, like Windows and macOS.
      selectedIndex = windows.length > 1 ? (delta < 0 ? windows.length - 1 : 1) : 0
      opened = true
      session = id
      if (pendingCommit === id) commit(id)
      return
    }
    step(delta)
  }

  function step(delta) {
    if (windows.length === 0) return
    selectedIndex = (selectedIndex + delta + windows.length) % windows.length
  }

  function commit(id) {
    if (id === finished) return
    if (!opened || id !== session) {
      pendingCommit = id
      return
    }
    var target = windows[selectedIndex]
    close(id)
    if (!target) return
    focusTarget = normalize(target.address)
    focusSelected()
  }

  function focusSelected() {
    var window = "address:0x" + focusTarget
    Hyprland.dispatch("switch_window and switch_window(\"" + window + "\") or hl.dsp.focus({ window = \"" + window + "\" })")
    // Focus alone leaves a floating window behind any it overlaps.
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", window = \"" + window + "\" })")
  }

  function cancel(id) {
    if (opened && id === session) close(id)
    else finished = id
  }

  function close(id) {
    opened = false
    windows = []
    finished = id
  }

  function iconFor(toplevel) {
    var cls = appClass(toplevel)
    if (cls.indexOf("nngceckbapebfimnlniiiahkandclblb") >= 0) return Quickshell.iconPath("bitwarden", "application-x-executable")
    var entry = cls ? entryFor(cls, toplevel.title || "") : null
    var icon = entry && entry.icon ? entry.icon : cls.toLowerCase()
    if (icon.charAt(0) === "/") return "file://" + icon
    return Quickshell.iconPath(icon, "application-x-executable")
  }

  // heuristicLookup misses classes that differ from the entry id (helium-browser, web apps, OBS), so StartupWMClass wins.
  // Launchers share their class with the games they start (Battle.net, Proton), so an entry whose id is the
  // window title (world-of-warcraft.desktop) wins; byId also finds NoDisplay entries, which applications omits.
  function entryFor(cls, title) {
    var lower = cls.toLowerCase()
    if (title) {
      var named = DesktopEntries.byId(title.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, ""))
      if (named && String(named.startupClass || "").toLowerCase() === lower) return named
    }
    var apps = DesktopEntries.applications.values || []
    var byId = null
    for (var i = 0; i < apps.length; i++) {
      var e = apps[i]
      if (String(e.startupClass || "").toLowerCase() === lower) return e
      if (!byId && String(e.id || "").toLowerCase() === lower) byId = e
    }
    return byId || DesktopEntries.heuristicLookup(cls)
  }

  Component.onCompleted: {
    Hyprland.refreshToplevels()
    if (Hyprland.activeToplevel) touch(Hyprland.activeToplevel.address)
  }

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() { settleFocus.restart() }
  }

  // Focus flickers through other windows while overlays unmap and new windows open; only a window that keeps focus counts as used.
  Timer {
    id: settleFocus
    interval: 200
    onTriggered: if (Hyprland.activeToplevel) root.touch(Hyprland.activeToplevel.address)
  }

  ShellIpc {
    target: "alttab"
    function next(id: string): void { root.open(1, id) }
    function prev(id: string): void { root.open(-1, id) }
    function commit(id: string): void { root.commit(id) }
    function cancel(id: string): void { root.cancel(id) }
  }

  MainScreen { id: main }
  Binding { target: panel; property: "screen"; value: main.screen; when: main.screen !== null }

  OverlayWindow {
    id: panel
    shown: root.opened
    // OverlayWindow otherwise waits 250 ms for the focused monitor to match its own.
    onShownChanged: if (shown && main.screen) focusConfirmed = true
    // Hyprland's alttab submap handles every key; holding the keyboard would hand focus back to the window below on close.
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "lkshrk-alttab"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel(root.session)
    }

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: flow.width + padding * 2
      height: flow.implicitHeight + padding * 2
      radius: root.cornerRadius
      color: root.background
      borderSpec: root.borderSpec
      padding: Style.spacing.panelPadding

      Flow {
        id: flow
        anchors.centerIn: parent
        width: Math.min(implicitRowWidth, panel.width - Style.gapsOut * 4)
        spacing: Style.spacing.md

        property real implicitRowWidth: {
          var w = 0
          for (var i = 0; i < repeater.count; i++) {
            var item = repeater.itemAt(i)
            if (item) w += item.width + (i > 0 ? spacing : 0)
          }
          return w
        }

        Repeater {
          id: repeater
          model: root.windows

          delegate: Rectangle {
            id: tile
            required property var modelData
            required property int index
            readonly property bool selected: index === root.selectedIndex
            readonly property var ipc: modelData.lastIpcObject || {}
            readonly property bool protectedWindow: root.isProtected(modelData)
            readonly property string icon: root.iconFor(modelData)
            readonly property real aspect: {
              var size = ipc.size
              if (!protectedWindow && preview.hasContent && preview.sourceSize.height > 0)
                return preview.sourceSize.width / preview.sourceSize.height
              return size && size[1] > 0 ? size[0] / size[1] : 16 / 10
            }

            width: Math.max(root.previewMinWidth, Math.min(root.previewMaxWidth, root.previewHeight * aspect)) + root.cardPadding * 2
            height: root.previewHeight + titleRow.height + root.cardPadding * 3
            radius: root.cornerRadius
            color: selected ? root.selectedBackground : "transparent"
            border.width: selected ? Math.max(2, Style.space(2)) : 0
            border.color: root.accent

            Item {
              id: previewBox
              x: root.cardPadding
              y: root.cardPadding
              width: parent.width - root.cardPadding * 2
              height: root.previewHeight

              ScreencopyView {
                id: preview
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height * tile.aspect)
                height: Math.min(parent.height, parent.width / tile.aspect)
                visible: !tile.protectedWindow
                captureSource: root.opened && !tile.protectedWindow ? tile.modelData.wayland : null
                live: false
                constraintSize: Qt.size(root.previewMaxWidth * 2, root.previewHeight * 2)
              }

              Image {
                anchors.centerIn: parent
                visible: !tile.protectedWindow && !preview.hasContent
                width: Style.space(64)
                height: width
                sourceSize: Qt.size(width, height)
                source: tile.icon
              }

              Rectangle {
                id: placeholder
                anchors.centerIn: parent
                visible: tile.protectedWindow
                width: preview.width
                height: preview.height
                radius: root.cornerRadius
                color: Qt.alpha(root.foreground, 0.05)
                border.width: 1
                border.color: Qt.alpha(root.foreground, 0.14)

                Column {
                  anchors.centerIn: parent
                  spacing: Style.space(12)

                  Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Style.space(64)
                    height: width
                    sourceSize: Qt.size(width * 2, height * 2)
                    source: tile.icon
                  }

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: placeholder.width < Style.space(150) ? "\u{F033E}" : "\u{F033E}  Preview hidden"
                    color: Qt.alpha(root.foreground, 0.6)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body * 0.9
                  }
                }
              }
            }

            Row {
              id: titleRow
              x: root.cardPadding
              anchors.top: previewBox.bottom
              anchors.topMargin: root.cardPadding
              width: parent.width - root.cardPadding * 2
              spacing: Style.space(6)

              Image {
                id: smallIcon
                width: Style.font.body * 1.4
                height: width
                sourceSize: Qt.size(width, height)
                source: tile.icon
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                width: parent.width - smallIcon.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: tile.modelData.title || tile.ipc.class || ""
                color: tile.selected ? Commons.Color.menu.selectedText : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }
            }

            MouseArea {
              anchors.fill: parent
              onClicked: {
                root.selectedIndex = tile.index
                root.commit(root.session)
              }
            }
          }
        }
      }
    }
  }
}
