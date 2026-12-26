#!/usr/bin/env bash
# Restore configuration from a timestamped backup made by install.sh or uninstall.sh.
#
# Usage:
#   ./restore-backup.sh              list available backups
#   ./restore-backup.sh <name|path>  restore that backup
#
# Restores the files saved in the backup (panel XML, keyboard/xfwm4 XML, gtk.css,
# whisker rc, Plank launchers) and the xfconf/gsettings values recorded at that time.
# The current state is backed up first, so a restore can itself be undone.
set -euo pipefail

SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_PATH/lib/common.sh"
# shellcheck source=lib/restore.sh
source "$SCRIPT_PATH/lib/restore.sh"

if [[ $# -eq 0 ]]; then
    log "Available backups in $BACKUP_ROOT:"
    if [[ -d "$BACKUP_ROOT" ]]; then
        ls -1 "$BACKUP_ROOT" 2>/dev/null || true
    fi
    echo "Usage: $0 <backup-name-or-path>"
    exit 0
fi

target="$1"
if [[ -d "$target" ]]; then
    dir="$(cd -- "$target" && pwd)"
elif [[ -d "$BACKUP_ROOT/$target" ]]; then
    dir="$BACKUP_ROOT/$target"
else
    die "backup not found: $target"
fi

log "Restoring from $dir"
ensure_state_dirs
pre="$(timestamped_backup)"
ok "current state saved first: $pre"

restore_file() {
    local rel="$1" dst="$HOME/$1"
    if [[ -e "$dir/$rel" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -p "$dir/$rel" "$dst"
        ok "restored $dst"
    fi
}

restore_file ".config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
restore_file ".config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"
restore_file ".config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
restore_file ".config/gtk-3.0/gtk.css"
restore_file ".config/xfce4/panel/whiskermenu-1.rc"

if [[ -d "$dir/plank/launchers" ]]; then
    rm -rf "$PLANK_LAUNCHERS"
    mkdir -p "$(dirname "$PLANK_LAUNCHERS")"
    cp -a "$dir/plank/launchers" "$PLANK_LAUNCHERS"
    ok "restored Plank launchers"
fi

# Re-apply recorded xfconf / gsettings values from that backup, if it has them.
if [[ -s "$dir/xfconf-originals.tsv" ]]; then restore_xfconf_log "$dir/xfconf-originals.tsv"; fi
if [[ -s "$dir/gsettings-originals.tsv" ]]; then restore_gsettings_log "$dir/gsettings-originals.tsv"; fi

log "Restarting the panel and forcing xfconf to reload"
restart_panel
ok "Restore complete. Log out and back in if anything looks stale."
