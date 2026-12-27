.pragma library

function parse(json) {
  try {
    var w = JSON.parse(json)
    if (!w.address || !w.at || !w.size) return null
    return { address: w.address, x: w.at[0], y: w.at[1], w: w.size[0], h: w.size[1] }
  } catch (e) {
    return null
  }
}

function screenOf(target, screens) {
  if (!target) return null
  var x = target.x + target.w / 2, y = target.y + target.h / 2
  for (var i = 0; i < screens.length; i++) {
    var s = screens[i]
    if (x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) return s
  }
  return null
}

function offset(start, length, card, screen) {
  var gap = 40
  return Math.round(Math.max(gap, Math.min(start + (length - card) / 2, screen - card - gap)))
}
