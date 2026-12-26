#!/usr/bin/env bash
# Watch XFCE wallpaper and workspace changes and recolor the panel.
# Ported from zFlowy/xfce4-panel-rice (MIT) Wal-Color/wallpaper-watcher.sh.
# Event-driven: no polling loop. Uses xfconf monitor + xprop spy.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COLORS_SCRIPT="$SCRIPT_DIR/wallpaper-colors.py"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/xfce4-panel-rice"
STATE_FILE="$STATE_DIR/watcher.state"
DEBOUNCE_SECONDS="${RICE_DEBOUNCE_SECONDS:-1}"

mkdir -p "$STATE_DIR"
[[ -f "$STATE_FILE" ]] || printf 'enabled\n' > "$STATE_FILE"

DEBOUNCE_PID=""

is_enabled() {
    [[ -f "$STATE_FILE" && "$(<"$STATE_FILE")" == "enabled" ]]
}

cleanup() {
    [[ -n "$DEBOUNCE_PID" ]] && kill "$DEBOUNCE_PID" 2>/dev/null || true
    kill 0 2>/dev/null || true
}
trap cleanup EXIT INT TERM

trigger_debounce() {
    is_enabled || return 0
    if [[ -n "$DEBOUNCE_PID" ]] && kill -0 "$DEBOUNCE_PID" 2>/dev/null; then
        kill "$DEBOUNCE_PID" 2>/dev/null || true
    fi
    (
        sleep "$DEBOUNCE_SECONDS"
        is_enabled && python3 "$COLORS_SCRIPT" >/dev/null 2>&1 || true
    ) &
    DEBOUNCE_PID=$!
}

if ! command -v xfconf-query >/dev/null || ! command -v xprop >/dev/null; then
    echo "xfconf-query and xprop are required." >&2
    exit 1
fi

echo "xfce4-panel-rice wallpaper watcher started (debounce ${DEBOUNCE_SECONDS}s)."

if is_enabled; then
    python3 "$COLORS_SCRIPT" >/dev/null 2>&1 || true
fi

{
    xfconf-query -c xfce4-desktop -m 2>/dev/null | grep --line-buffered -E 'last-image|image-style' &
    xprop -root -spy _NET_CURRENT_DESKTOP 2>/dev/null &
    wait
} | while IFS= read -r _; do
    trigger_debounce
done
