-- Terminal-specific Cmd mappings from ~/.config/keyd/app.conf; needs the keyd group.
o.exec_on_start("keyd-application-mapper -d")

local session = os.getenv("HOME") .. "/.config/omarchy/plugins/lkshrk.apps/session"
o.exec_on_start(session .. " restore")
-- Debounced so login restores and Omarchy's close-all before shutdown save once, after things settle.
hl.on("window.open", function() hl.exec_cmd(session .. " save-later") end)
hl.on("window.close", function() hl.exec_cmd(session .. " save-later") end)
