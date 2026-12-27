-- A Lua module from omarchy-plugins; an empty table when it is missing, so only its own keys go dead.
return function(name)
  local found, module = pcall(require, os.getenv("HOME") .. "/.config/omarchy/plugins/lkshrk." .. name .. "/" .. name)
  return found and type(module) == "table" and module.setup and module or {}
end
