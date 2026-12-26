#!/usr/bin/env bash
# Toggle automatic wallpaper-based panel colors on/off.
# Ported from zFlowy/xfce4-panel-rice (MIT) Wal-Color/wal-watcher-toggle.sh.
# Bind this to a shortcut if you want (Settings > Keyboard > Application Shortcuts).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COLORS_SCRIPT="$SCRIPT_DIR/wallpaper-colors.py"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/xfce4-panel-rice"
STATE_FILE="$STATE_DIR/watcher.state"

mkdir -p "$STATE_DIR"
[[ -f "$STATE_FILE" ]] || printf 'enabled\n' > "$STATE_FILE"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "Panel colors" "$1" -i "$2" 2>/dev/null || true
    fi
}

if [[ "$(<"$STATE_FILE")" == "enabled" ]]; then
    printf 'disabled\n' > "$STATE_FILE"
    notify "Wallpaper-based panel colors DISABLED" dialog-password
else
    printf 'enabled\n' > "$STATE_FILE"
    notify "Wallpaper-based panel colors ENABLED" dialog-information
    [[ -f "$COLORS_SCRIPT" ]] && python3 "$COLORS_SCRIPT" >/dev/null 2>&1 &
fi
