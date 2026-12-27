import QtQuick
import Quickshell
import Quickshell.Io
import "file:///usr/share/omarchy/shell/plugins/emojis" as Upstream
import "Place.js" as Place

Item {
  id: root

  property var shell: null
  property var manifest: null
  readonly property alias opened: picker.opened
  property var target: null
  property bool wanted: false

  property var panelWindow: null
  property var card: null

  Component.onCompleted: {
    for (var i = 0; i < picker.data.length; i++)
      if (picker.data[i] && "exclusionMode" in picker.data[i]) panelWindow = picker.data[i]
    var items = panelWindow ? panelWindow.contentItem.children : []
    for (var k = 0; k < items.length; k++)
      if (items[k] && "borderSpec" in items[k]) card = items[k]
  }

  function open(payloadJson) { wanted = true; activeWindow.running = true }
  function close() { wanted = false; picker.close() }

  function show(json) {
    root.target = Place.parse(json)
    var screen = Place.screenOf(root.target, Quickshell.screens)
    if (panelWindow && screen) {
      panelWindow.screen = screen
      // Upstream otherwise waits 250 ms for the focused monitor to match.
      panelWindow.focusConfirmed = true
    }
    if (card && screen) {
      card.anchors.centerIn = undefined
      card.x = Qt.binding(function() { return Place.offset(root.target.x - screen.x, root.target.w, card.width, screen.width) })
      card.y = Qt.binding(function() { return Place.offset(root.target.y - screen.y, root.target.h, card.height, screen.height) })
    }
    picker.open("{}")
  }

  Process {
    id: activeWindow
    command: ["hyprctl", "activewindow", "-j"]
    stdout: StdioCollector { onStreamFinished: if (root.wanted) root.show(text) }
  }

  Upstream.Emojis {
    id: picker
    shell: root.shell
    manifest: root.manifest

    function applySelected(emoji) {
      if (!emoji) return
      var address = root.target ? root.target.address : ""
      picker.dismiss()
      Quickshell.execDetached([Qt.resolvedUrl("insert-emoji").toString().replace("file://", ""), emoji, address])
    }
  }
}
