#!/usr/bin/env bash
# Restore helpers shared by uninstall.sh and restore-backup.sh. Sourced only.
# Requires lib/common.sh to be sourced first.

# Put back xfconf values recorded by xf_set. Properties that did not exist
# before the install are reset (removed) again.
restore_xfconf_log() {
    local log="${1:-$XFCONF_LOG}" ch prop type prev
    [[ -s "$log" ]] || return 0
    while IFS=$'\t' read -r ch prop type prev; do
        [[ -z "$ch" ]] && continue
        if [[ "$prev" == "__UNSET__" ]]; then
            xfconf-query -c "$ch" -p "$prop" -r >/dev/null 2>&1 || true
        elif xfconf-query -c "$ch" -p "$prop" -v >/dev/null 2>&1; then
            xfconf-query -c "$ch" -p "$prop" -s "$prev" || warn "could not restore $ch$prop"
        else
            xfconf-query -c "$ch" -p "$prop" -n -t "$type" -s "$prev" || warn "could not restore $ch$prop"
        fi
    done < "$log"
    ok "xfconf values restored ($(wc -l < "$log") entries)"
}

restore_gsettings_log() {
    local log="${1:-$GSET_LOG}" spec key prev
    [[ -s "$log" ]] || return 0
    while IFS=$'\t' read -r spec key prev; do
        [[ -z "$spec" ]] && continue
        gsettings set "$spec" "$key" "$prev" 2>/dev/null || warn "could not restore $spec $key"
    done < "$log"
    ok "gsettings values restored"
}

# Remove the managed CSS block; delete gtk.css if it becomes empty and did not exist before.
remove_css_block() {
    [[ -f "$GTK_CSS" ]] || return 0
    local tmp
    tmp="$(mktemp "$(dirname "$GTK_CSS")/.gtk.css.XXXXXX")"
    strip_css_block "$GTK_CSS" > "$tmp"
    if [[ ! -s "$tmp" || -z "$(tr -d '[:space:]' < "$tmp")" ]] && [[ -e "$ORIG_DIR/.config/gtk-3.0/gtk.css.absent" ]]; then
        rm -f "$tmp" "$GTK_CSS"
        ok "removed gtk.css (did not exist before the rice)"
    else
        mv "$tmp" "$GTK_CSS"
        ok "removed managed CSS block from gtk.css"
    fi
}

# Restore the pristine copies taken on the first install.
restore_originals() {
    local rel src dst
    for dst in "$PANEL_XML" "$PANEL_RC_DIR/whiskermenu-1.rc"; do
        rel="${dst#"$HOME"/}"
        if [[ -e "$ORIG_DIR/$rel.existed" ]]; then
            cp -p "$ORIG_DIR/$rel" "$dst"
            ok "restored original: $dst"
        elif [[ -e "$ORIG_DIR/$rel.absent" ]]; then
            rm -f "$dst"
            ok "removed (did not exist before): $dst"
        fi
    done

    if [[ -e "$ORIG_DIR/plank-launchers.existed" ]]; then
        rm -rf "$PLANK_LAUNCHERS"
        mkdir -p "$(dirname "$PLANK_LAUNCHERS")"
        cp -a "$ORIG_DIR/plank-launchers" "$PLANK_LAUNCHERS"
        ok "restored Plank launchers"
    elif [[ -e "$ORIG_DIR/plank-launchers.absent" ]]; then
        rm -rf "$PLANK_LAUNCHERS"
    fi
}

# Delete everything listed in the manifest (files and directories this project created).
remove_manifest_entries() {
    [[ -s "$MANIFEST" ]] || return 0
    local p
    while IFS= read -r p; do
        [[ -z "$p" ]] && continue
        case "$p" in
            "$HOME"/*|"$APP_DIR"*) ;;
            *) warn "skipping unexpected manifest entry: $p"; continue ;;
        esac
        if [[ -d "$p" ]]; then
            rm -rf -- "$p"
        else
            rm -f -- "$p"
        fi
    done < "$MANIFEST"
    ok "removed files created by the rice"
}

stop_rice_processes() {
    pkill -f "$APP_DIR/scripts/wallpaper-watcher.sh" 2>/dev/null || true
    pkill -x plank 2>/dev/null || true
}

restart_panel() {
    pkill -x xfconfd 2>/dev/null || true
    sleep 1
    if pgrep -x xfce4-panel >/dev/null 2>&1; then
        xfce4-panel -r >/dev/null 2>&1 || warn "xfce4-panel restart returned an error"
    else
        setsid xfce4-panel >/dev/null 2>&1 < /dev/null &
    fi
}
