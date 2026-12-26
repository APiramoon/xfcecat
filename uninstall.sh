#!/usr/bin/env bash
# Remove everything xfce4-panel-rice added and restore the pre-install state.
#
# Reverses: panel layout (restored from the pristine copy), the managed gtk.css
# block, xfconf values (workspace count, shortcuts, theme names), gsettings
# (Plank), dock launchers, autostart entries, and installed scripts.
# Timestamped backups are KEPT in ~/.local/share/xfce4-panel-rice/backups.
# Packages installed by pacman are NOT removed.
set -euo pipefail

SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_PATH/lib/common.sh"
# shellcheck source=lib/restore.sh
source "$SCRIPT_PATH/lib/restore.sh"

OPT_YES=0
for arg in "$@"; do
    case "$arg" in
        -y|--yes) OPT_YES=1 ;;
        -h|--help)
            echo "Usage: ./uninstall.sh [--yes]"
            echo "Restores the state from before install.sh. Backups are kept."
            exit 0 ;;
        *) die "unknown option: $arg" ;;
    esac
done

if [[ ! -f "$INSTALLED_MARK" && ! -s "$MANIFEST" ]]; then
    log "xfce4-panel-rice does not appear to be installed; nothing to remove."
    exit 0
fi

if [[ "$OPT_YES" -ne 1 ]]; then
    read -r -p "Remove xfce4-panel-rice and restore the previous configuration? [y/N] " reply
    [[ "$reply" =~ ^[Yy]$ ]] || { log "Cancelled."; exit 0; }
fi

log "Taking a final backup of the current state"
ensure_state_dirs
snap="$(timestamped_backup)"
ok "backup: $snap"

log "Stopping rice processes (watcher, dock)"
stop_rice_processes

log "Restoring configuration"
restore_originals
remove_css_block
restore_xfconf_log
restore_gsettings_log

log "Removing autostart entries, scripts, and created files"
remove_manifest_entries
rm -rf -- "$APP_DIR"
rm -f -- "$INSTALLED_MARK"
: > "$MANIFEST"
# Forget the first-install originals and change logs so a later install starts fresh.
# Timestamped backups are untouched.
rm -rf -- "$ORIG_DIR"
mkdir -p "$ORIG_DIR"
: > "$XFCONF_LOG"
: > "$GSET_LOG"

log "Restarting the panel to apply the restored layout"
restart_panel

ok "xfce4-panel-rice removed. Backups are kept in $BACKUP_ROOT"
echo "Note: Plank may still be running; it stops on its own at logout, or run: pkill -x plank"
