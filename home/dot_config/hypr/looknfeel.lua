hl.config({
  general = {
    gaps_in = 0,
    gaps_out = 0,
    -- Opaque, so unfocused windows keep a visible edge against each other.
    col = { inactive_border = "rgb(45475a)" },
    extend_border_grab_area = 15,
  },
  decoration = { dim_special = 0.2 },
  -- Hyprland warps before a new window has a position, so a window opening onto another workspace threw the cursor to the side screen's corner.
  -- Only real mouse movement brings a hidden cursor back, so a focus shortcut would leave it invisible on the new screen.
  cursor = { no_warps = true, warp_on_change_workspace = 0, hide_on_key_press = false },
  render = { cm_auto_hdr = 1 },
})

-- Omarchy's games.lua hides the cursor after 2 s while a game has focus; these handlers run after its own and undo that.
local function keep_cursor()
  if hl.get_config("cursor.inactive_timeout") ~= 0 then hl.config({ cursor = { inactive_timeout = 0 } }) end
end
hl.on("window.active", keep_cursor)
hl.on("config.reloaded", keep_cursor)

for _, leaf in ipairs({ "specialWorkspace", "specialWorkspaceIn", "specialWorkspaceOut" }) do
  hl.animation({ leaf = leaf, enabled = true, speed = 3, bezier = "easeOutQuint", style = "slidevert" })
end
