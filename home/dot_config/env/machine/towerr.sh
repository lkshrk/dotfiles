export WOW_ROOT="/mnt/stuff/Games/World of Warcraft"
export WOW_DIR="$WOW_ROOT/_forever_"

# x86Sim's own xcodebuild/xcrun wrappers run its launcher outside the AppImage and see no devices.
if [ -d "$HOME/.local/opt/x86sim/bin" ]; then
  env_path_prepend "$HOME/.local/opt/x86sim/bin"
fi
