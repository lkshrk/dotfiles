# Bitwarden lookups shared by vault-env and vault-get; callers export BW_SESSION and source this file.

# bw starts the desktop app's proxy for every command and never exits while it runs; only unlock needs it.
vault_bw() {
  vault_bw_serial env BITWARDEN_DESKTOP_PROXY_PATH=/nonexistent/bitwarden-desktop-proxy bw --nointeraction "$@"
}

# Sets items and folders.
vault_bw_load() {
  items=$(vault_bw list items ${1:+--search "$1"} 2>/dev/null) || return 1
  folders=$(vault_bw list folders 2>/dev/null)
}

# Prints FIELD (password, username, notes or a custom field) of the one item named ITEM or FOLDER/NAME; password falls back to notes, like rbw get.
vault_bw_value() {
  printf '%s' "$1" | jq -er --argjson folders "$2" --arg field "$3" --arg item "$4" '
    ($item | if contains("/") then [split("/")[0], (split("/")[1:] | join("/"))] else [null, .] end) as [$folder, $name]
    | ($folders | map(select(.name == $folder) | .id)) as $ids
    | [.[] | select(.name == $name and ($folder == null or (.folderId as $id | $ids | index($id) != null)))]
    | if length == 1 then .[0] else error("\(length) items match") end
    | if $field == "username" then .login.username
      elif $field == "notes" then .notes
      elif $field == "password" then (.login.password // .notes)
      else [.fields[]? | select(.name == $field) | .value]
        | if length == 1 then .[0] else error("\(length) fields match") end end
    | select(. != null and . != "")' 2>/dev/null
}
