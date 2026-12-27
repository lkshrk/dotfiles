-- Hyprland raises a floating window only when it is clicked, so one focused by a key, a notification or a closing neighbour would stay covered.
hl.on("window.active", function(w)
  if not w or not w.mapped or not w.floating or (w.fullscreen or 0) ~= 0 then return end
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
end)
