export WOW_ROOT="/mnt/stuff/Games/World of Warcraft"
export WOW_DIR="$WOW_ROOT/_forever_"
export WOW_SEER_CLI="$HOME/Dev/wow-seer/.claude/worktrees/linux-support/dist/src/cli.js"

# x86Sim's own xcodebuild/xcrun wrappers run its launcher outside the AppImage and see no devices.
if [ -d "$HOME/.local/opt/x86sim/bin" ]; then
  env_path_prepend "$HOME/.local/opt/x86sim/bin"
fi
