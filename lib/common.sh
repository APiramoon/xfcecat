#!/usr/bin/env bash
# Shared helpers for xfce4-panel-rice. This file is sourced, never executed.
# Every change the installer makes goes through the helpers below so that
# uninstall.sh and restore-backup.sh can reverse exactly what was changed.

RICE_NAME="xfce4-panel-rice"
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

XDG_DATA_HOME_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_STATE_HOME_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
XDG_CONFIG_HOME_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

STATE_DIR="$XDG_DATA_HOME_DIR/$RICE_NAME"
APP_DIR="$STATE_DIR/app"                     # installed scripts + genmon scripts
ORIG_DIR="$STATE_DIR/originals"              # pristine copies, taken once (first install)
BACKUP_ROOT="$STATE_DIR/backups"             # timestamped snapshot for every run
XFCONF_LOG="$STATE_DIR/xfconf-originals.tsv" # channel<TAB>prop<TAB>type<TAB>previous-value|__UNSET__
GSET_LOG="$STATE_DIR/gsettings-originals.tsv" # schema<TAB>key<TAB>previous-gvariant
MANIFEST="$STATE_DIR/manifest.txt"           # files this project created (removed on uninstall)
INSTALLED_MARK="$STATE_DIR/installed"        # present while the rice is installed

XFCE_CHANNELS="$XDG_CONFIG_HOME_DIR/xfce4/xfconf/xfce-perchannel-xml"
PANEL_XML="$XFCE_CHANNELS/xfce4-panel.xml"
KBD_XML="$XFCE_CHANNELS/xfce4-keyboard-shortcuts.xml"
XFWM_XML="$XFCE_CHANNELS/xfwm4.xml"
PANEL_RC_DIR="$XDG_CONFIG_HOME_DIR/xfce4/panel"
GTK_CSS="$XDG_CONFIG_HOME_DIR/gtk-3.0/gtk.css"
AUTOSTART_DIR="$XDG_CONFIG_HOME_DIR/autostart"
PLANK_LAUNCHERS="$XDG_CONFIG_HOME_DIR/plank/dock1/launchers"
PLANK_THEME_DIR="$XDG_DATA_HOME_DIR/plank/themes/Xfce-Rice-Glass"
WATCHER_STATE_DIR="$XDG_STATE_HOME_DIR/$RICE_NAME"

CSS_BEGIN="/* >>> xfce4-panel-rice BEGIN (managed by install.sh; edits here are overwritten) >>> */"
CSS_END="/* <<< xfce4-panel-rice END <<< */"

# Official Arch/CachyOS repository packages used by this rice.
PACMAN_PACKAGES=(
    python-pillow
    xorg-xprop
    xorg-xwininfo
    libnotify
    xfce4-genmon-plugin
    xfce4-whiskermenu-plugin
    xfce4-clipman-plugin
    xfce4-pulseaudio-plugin
    xfce4-statusnotifier-plugin
    xfce4-pager-plugin
    ttf-firacode-nerd
)
# Packages that live in the AUR. They are never installed automatically;
# the installer only reports whether they are present.
AUR_PACKAGES=(
    plank-reloaded
    catppuccin-gtk-theme-mocha
    yamis-icons
)

log()  { printf '\033[1;35m[rice]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ ok ]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[fail]\033[0m %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

ensure_state_dirs() {
    mkdir -p "$STATE_DIR" "$ORIG_DIR" "$BACKUP_ROOT" "$APP_DIR"
    touch "$XFCONF_LOG" "$GSET_LOG" "$MANIFEST"
}

manifest_add() {
    # Record a path this project created so uninstall can remove it.
    grep -qxF -- "$1" "$MANIFEST" 2>/dev/null || printf '%s\n' "$1" >> "$MANIFEST"
}

# ---------------------------------------------------------------- file backups

# Keep one pristine copy of a file (taken the first time we touch it).
# Files that did not exist are recorded as ".absent" so uninstall removes them.
original_snapshot() {
    local path="$1" key dest
    key="${path#"$HOME"/}"
    dest="$ORIG_DIR/$key"
    if [[ -e "$dest.existed" || -e "$dest.absent" ]]; then
        return 0
    fi
    mkdir -p "$(dirname "$dest")"
    if [[ -e "$path" ]]; then
        cp -p "$path" "$dest"
        : > "$dest.existed"
    else
        : > "$dest.absent"
    fi
}

# Timestamped snapshot of every file the installer may touch.
timestamped_backup() {
    local ts dir f key
    ts="$(date +%Y%m%d-%H%M%S)"
    dir="$BACKUP_ROOT/$ts"
    mkdir -p "$dir"
    local files=(
        "$PANEL_XML" "$KBD_XML" "$XFWM_XML" "$GTK_CSS"
        "$PANEL_RC_DIR/whiskermenu-1.rc"
    )
    for f in "${files[@]}"; do
        if [[ -e "$f" ]]; then
            key="${f#"$HOME"/}"
            mkdir -p "$dir/$(dirname "$key")"
            cp -p "$f" "$dir/$key"
        fi
    done
    if [[ -d "$PLANK_LAUNCHERS" ]]; then
        mkdir -p "$dir/plank"
        cp -a "$PLANK_LAUNCHERS" "$dir/plank/launchers"
    fi
    {
        echo "created=$(date -u +%FT%TZ)"
        echo "rice=$RICE_NAME"
    } > "$dir/BACKUP-INFO.txt"
    cp "$XFCONF_LOG" "$dir/xfconf-originals.tsv" 2>/dev/null || true
    cp "$GSET_LOG" "$dir/gsettings-originals.tsv" 2>/dev/null || true
    echo "$dir"
}

# ---------------------------------------------------------------- xfconf helpers

# xf_set CHANNEL PROPERTY TYPE VALUE
# Records the previous value (once) so it can be restored, then sets the value.
xf_set() {
    local ch="$1" prop="$2" type="$3" val="$4" prev
    if ! grep -qF -- "$ch"$'\t'"$prop"$'\t' "$XFCONF_LOG" 2>/dev/null; then
        if prev="$(xfconf-query -c "$ch" -p "$prop" -v 2>/dev/null)"; then
            printf '%s\t%s\t%s\t%s\n' "$ch" "$prop" "$type" "$prev" >> "$XFCONF_LOG"
        else
            printf '%s\t%s\t%s\t%s\n' "$ch" "$prop" "$type" "__UNSET__" >> "$XFCONF_LOG"
        fi
    fi
    if xfconf-query -c "$ch" -p "$prop" -v >/dev/null 2>&1; then
        xfconf-query -c "$ch" -p "$prop" -s "$val"
    else
        xfconf-query -c "$ch" -p "$prop" -n -t "$type" -s "$val"
    fi
}

# ---------------------------------------------------------------- gsettings helpers

# gs_set SCHEMA[:PATH] KEY GVARIANT_VALUE   (no-op with a warning if key missing)
gs_set() {
    local spec="$1" key="$2" val="$3" prev
    if ! prev="$(gsettings get "$spec" "$key" 2>/dev/null)"; then
        warn "gsettings key not available: $spec $key (skipped)"
        return 0
    fi
    if ! grep -qF -- "$spec"$'\t'"$key"$'\t' "$GSET_LOG" 2>/dev/null; then
        printf '%s\t%s\t%s\n' "$spec" "$key" "$prev" >> "$GSET_LOG"
    fi
    gsettings set "$spec" "$key" "$val"
}

# ---------------------------------------------------------------- CSS block helpers

# Print the file with any existing managed block removed.
strip_css_block() {
    awk -v b="$CSS_BEGIN" -v e="$CSS_END" '
        index($0, b) == 1 { skip = 1; next }
        index($0, e) == 1 { skip = 0; next }
        !skip { print }
    ' "$1"
}

# ---------------------------------------------------------------- display helpers

# Print "WIDTH HEIGHT" of the X root window; falls back to 1920x1080.
screen_geometry() {
    local g w h
    g="$(xprop -root _NET_DESKTOP_GEOMETRY 2>/dev/null | grep -oE '[0-9]+, *[0-9]+' | tr -d ' ' || true)"
    w="${g%,*}"; h="${g#*,}"
    if [[ -z "$w" || -z "$h" ]]; then
        w=1920; h=1080
    fi
    echo "$w $h"
}

# Print the detected XFCE version (e.g. 4.20.1) or nothing.
xfce_version() {
    if have xfce4-panel; then
        xfce4-panel --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1
    fi
}

# Locate a desktop entry by id across the standard application directories.
find_desktop_file() {
    local id="$1" d
    for d in "$XDG_DATA_HOME_DIR/applications" /usr/local/share/applications \
             /usr/share/applications /var/lib/flatpak/exports/share/applications \
             "$XDG_DATA_HOME_DIR/flatpak/exports/share/applications"; do
        if [[ -f "$d/$id" ]]; then
            echo "$d/$id"
            return 0
        fi
    done
    return 1
}
