#!/usr/bin/env bash
# xfce4-panel-rice installer for CachyOS / Arch Linux with XFCE 4.20 on X11.
#
# What it does (user-level; sudo is used only for missing official packages):
#   1. Checks distro, session type (X11), XFCE version and required commands.
#   2. Lists missing dependencies and installs official pacman packages (asks first).
#   3. Takes a timestamped backup and a one-time pristine copy of every file it touches.
#   4. Installs scripts to ~/.local/share/xfce4-panel-rice/app.
#   5. Writes the three-panel layout (positions computed from screen width).
#   6. Adds a marked, reversible CSS block to ~/.config/gtk-3.0/gtk.css.
#   7. Sets the workspace count, keyboard shortcuts (Super), and optional theme/icons.
#   8. Configures the Plank Reloaded dock, starts it, and enables autostart.
#   9. Restarts only the panel (and Plank) and validates the result.
#
# Usage: ./install.sh [--yes] [--no-packages] [--dry-run] [--no-restart]
set -euo pipefail

SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_PATH/lib/common.sh"

OPT_YES=0
OPT_NO_PACKAGES=0
OPT_DRY_RUN=0
OPT_NO_RESTART=0

usage() {
    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
    cat <<'EOF'

Options:
  -y, --yes          answer yes to prompts
  --no-packages      never call pacman (only check dependencies)
  --no-restart       write configuration but do not restart panel/dock
  --dry-run          run all checks and print the plan, change nothing
  -h, --help         show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes) OPT_YES=1 ;;
        --no-packages) OPT_NO_PACKAGES=1 ;;
        --no-restart) OPT_NO_RESTART=1 ;;
        --dry-run) OPT_DRY_RUN=1 ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done

confirm() {
    [[ "$OPT_YES" -eq 1 ]] && return 0
    local reply
    read -r -p "$1 [y/N] " reply || return 1
    [[ "$reply" =~ ^[Yy]$ ]]
}

# ------------------------------------------------------------------ 1. preflight

preflight() {
    log "Preflight checks"
    [[ "$(uname -s)" == "Linux" ]] || die "Linux is required."
    [[ "$EUID" -ne 0 ]] || die "Run as your normal user, not root. sudo is only used for packages."

    local os_id="" os_like=""
    if [[ -r /etc/os-release ]]; then
        os_id="$(. /etc/os-release && echo "${ID:-}")"
        os_like="$(. /etc/os-release && echo "${ID_LIKE:-}")"
    fi
    if [[ "$os_id" == "cachyos" || "$os_id" == "arch" || "$os_like" == *arch* ]]; then
        ok "Distribution: ${os_id} (Arch-based)"
    else
        die "Unsupported distribution '${os_id}'. This rice targets CachyOS/Arch."
    fi
    have pacman || die "pacman not found."

    local session="${XDG_SESSION_TYPE:-unknown}"
    if [[ "$session" == "x11" ]]; then
        ok "Session type: X11"
    else
        die "Session type is '${session}'. This rice needs an X11 XFCE session (Wayland is not supported)."
    fi

    local missing_cmd=()
    for c in xfce4-panel xfconf-query xprop gsettings python3 awk; do
        have "$c" || missing_cmd+=("$c")
    done
    if (( ${#missing_cmd[@]} )); then
        die "Required commands missing: ${missing_cmd[*]} (install xfce4-panel xfconf xorg-xprop glib2 python)."
    fi

    local ver major minor
    ver="$(xfce_version || true)"
    if [[ -z "$ver" ]]; then
        die "Could not detect the XFCE panel version."
    fi
    major="${ver%%.*}"; minor="${ver#*.}"; minor="${minor%%.*}"
    if (( major == 4 && minor == 20 )); then
        ok "XFCE version: $ver"
    elif (( major == 4 && minor >= 18 )); then
        warn "XFCE $ver detected; the rice was written for 4.20. Continuing."
    else
        die "XFCE $ver is too old. XFCE 4.18 or newer is required (4.20 recommended)."
    fi

    if pgrep -x xfwm4 >/dev/null 2>&1 || have xfwm4; then
        ok "Window manager: xfwm4 available"
    else
        die "xfwm4 not found."
    fi

    read -r SCREEN_W SCREEN_H < <(screen_geometry)
    ok "Screen geometry: ${SCREEN_W}x${SCREEN_H}"
    if (( SCREEN_W < 1100 )); then
        die "Screen width ${SCREEN_W}px is too small for the three-panel layout (needs >= 1100px)."
    fi
}

# ------------------------------------------------------------------ 2. dependencies

check_dependencies() {
    log "Checking dependencies"
    local missing_official=() missing_in_repo=() missing_aur=() p
    for p in "${PACMAN_PACKAGES[@]}"; do
        if pacman -Qq "$p" >/dev/null 2>&1; then
            ok "installed: $p"
        elif pacman -Si "$p" >/dev/null 2>&1; then
            missing_official+=("$p")
            warn "missing (official repo): $p"
        else
            missing_in_repo+=("$p")
            warn "not found in configured pacman repos: $p"
        fi
    done
    for p in "${AUR_PACKAGES[@]}"; do
        if pacman -Qq "$p" >/dev/null 2>&1; then
            ok "installed (AUR/local): $p"
        else
            missing_aur+=("$p")
            warn "not installed (AUR, not installed automatically): $p"
        fi
    done

    if (( ${#missing_official[@]} )); then
        if [[ "$OPT_NO_PACKAGES" -eq 1 ]]; then
            warn "Skipping package installation (--no-packages)."
        elif [[ "$OPT_DRY_RUN" -eq 1 ]]; then
            log "Dry run: would run: sudo pacman -S --needed ${missing_official[*]}"
        elif confirm "Install missing official packages with pacman (${missing_official[*]})?"; then
            sudo pacman -S --needed "${missing_official[@]}"
        else
            warn "Packages not installed; some plugins will be missing."
        fi
    fi
    if (( ${#missing_in_repo[@]} )); then
        warn "These packages were not found in your repos and must be provided by hand: ${missing_in_repo[*]}"
    fi
    if (( ${#missing_aur[@]} )); then
        warn "AUR packages not installed (install manually, e.g. with paru or yay if you use them):"
        warn "  ${missing_aur[*]}"
        warn "  Plank Reloaded (dock) and the Catppuccin GTK theme / YAMIS icons need these."
    fi
    HAVE_PLANK=0; have plank && HAVE_PLANK=1 || true
}

# ------------------------------------------------------------------ 3. backups

snapshot_originals() {
    log "Backing up configuration"
    original_snapshot "$PANEL_XML"
    original_snapshot "$KBD_XML"
    original_snapshot "$XFWM_XML"
    original_snapshot "$GTK_CSS"
    original_snapshot "$PANEL_RC_DIR/whiskermenu-1.rc"
    if [[ -d "$PLANK_LAUNCHERS" && ! -e "$ORIG_DIR/plank-launchers.existed" && ! -e "$ORIG_DIR/plank-launchers.absent" ]]; then
        cp -a "$PLANK_LAUNCHERS" "$ORIG_DIR/plank-launchers"
        : > "$ORIG_DIR/plank-launchers.existed"
    elif [[ ! -d "$PLANK_LAUNCHERS" && ! -e "$ORIG_DIR/plank-launchers.existed" ]]; then
        : > "$ORIG_DIR/plank-launchers.absent"
    fi
    local snap
    snap="$(timestamped_backup)"
    ok "Timestamped backup: $snap"
    echo "$snap" > "$STATE_DIR/last-backup.txt"
}

# ------------------------------------------------------------------ 4. app files

install_app_files() {
    log "Installing scripts and assets to $APP_DIR"
    mkdir -p "$APP_DIR/scripts" "$APP_DIR/genmon" "$APP_DIR/share"
    local f
    for f in wallpaper-colors.py wallpaper-watcher.sh wal-watcher-toggle.sh; do
        install -m 0755 "$REPO_DIR/scripts/$f" "$APP_DIR/scripts/$f"
        manifest_add "$APP_DIR/scripts/$f"
    done
    install -m 0755 "$REPO_DIR/genmon/cpu-ram-mon.sh" "$APP_DIR/genmon/cpu-ram-mon.sh"
    manifest_add "$APP_DIR/genmon/cpu-ram-mon.sh"
    install -m 0644 "$REPO_DIR/config/panel-gtk.css" "$APP_DIR/share/panel-gtk.css"
    manifest_add "$APP_DIR/share/panel-gtk.css"
}

# ------------------------------------------------------------------ 5. panels

write_panel_layout() {
    log "Writing three-panel layout"
    # Geometry (pixels). Panel lengths match the reference (left/right 460, center 124).
    local SIZE=40 TOP=10 GAP=10 LEFT_LEN=460 CENTER_LEN=124 RIGHT_LEN=460
    local Y X_LEFT X_CENTER X_RIGHT
    Y=$(( TOP + SIZE / 2 ))
    X_CENTER=$(( SCREEN_W / 2 ))
    X_LEFT=$(( (SCREEN_W - CENTER_LEN) / 2 - GAP - LEFT_LEN / 2 ))
    X_RIGHT=$(( (SCREEN_W + CENTER_LEN) / 2 + GAP + RIGHT_LEN / 2 ))
    log "Panel centres: left=$X_LEFT center=$X_CENTER right=$X_RIGHT y=$Y (screen ${SCREEN_W}x${SCREEN_H})"

    mkdir -p "$(dirname "$PANEL_XML")"
    sed -e "s|@X_LEFT@|$X_LEFT|g" \
        -e "s|@X_CENTER@|$X_CENTER|g" \
        -e "s|@X_RIGHT@|$X_RIGHT|g" \
        -e "s|@Y@|$Y|g" \
        -e "s|@SIZE@|$SIZE|g" \
        -e "s|@LEFT_LEN@|$LEFT_LEN|g" \
        -e "s|@CENTER_LEN@|$CENTER_LEN|g" \
        -e "s|@RIGHT_LEN@|$RIGHT_LEN|g" \
        -e "s|@APP_DIR@|$APP_DIR|g" \
        "$REPO_DIR/config/panel/xfce4-panel.xml.in" > "$STATE_DIR/xfce4-panel.xml.new"

    python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$STATE_DIR/xfce4-panel.xml.new" \
        || die "Generated panel XML is not well formed."
    install -m 0644 "$STATE_DIR/xfce4-panel.xml.new" "$PANEL_XML"
    rm -f "$STATE_DIR/xfce4-panel.xml.new"

    # Whisker menu button: moon glyph (U+F0904), same as the reference.
    mkdir -p "$PANEL_RC_DIR"
    local rc="$PANEL_RC_DIR/whiskermenu-1.rc" moon=$'\U000f0904'
    if [[ -f "$rc" ]] && grep -q '^button-title=' "$rc"; then
        sed -i "s|^button-title=.*|button-title=${moon}|" "$rc"
    else
        printf 'button-title=%s\n' "$moon" >> "$rc"
    fi
    # If the whisker rc did not exist before, uninstall should remove it.
    if [[ -e "$ORIG_DIR/${rc#"$HOME"/}.absent" ]]; then
        manifest_add "$rc"
    fi
}

# ------------------------------------------------------------------ 6. CSS

install_css_block() {
    log "Installing panel CSS block into gtk.css"
    mkdir -p "$(dirname "$GTK_CSS")"
    [[ -f "$GTK_CSS" ]] || : > "$GTK_CSS"
    local tmp base
    base="$(strip_css_block "$GTK_CSS")"
    tmp="$(mktemp "$(dirname "$GTK_CSS")/.gtk.css.XXXXXX")"
    {
        printf '%s\n' "$base"
        printf '\n%s\n' "$CSS_BEGIN"
        cat "$APP_DIR/share/panel-gtk.css"
        printf '%s\n' "$CSS_END"
    } > "$tmp"
    chmod --reference="$GTK_CSS" "$tmp" 2>/dev/null || chmod 0644 "$tmp"
    mv "$tmp" "$GTK_CSS"
    ok "gtk.css managed block written ($GTK_CSS)"

    # Initial wallpaper colors (no panel restart here; restarted once below).
    python3 "$APP_DIR/scripts/wallpaper-colors.py" --no-restart --css "$GTK_CSS" || warn "Initial color scan failed (see above)."
}

# ------------------------------------------------------------------ 7. xfconf / theme / workspaces

apply_xfconf_settings() {
    log "Applying workspace count and optional Catppuccin/YAMIS theme"
    xf_set xfwm4 /general/workspace_count int 4

    local gtk_theme="" icon_theme="" wm_theme="" d
    for d in /usr/share/themes "$HOME/.themes" "$XDG_DATA_HOME_DIR/themes"; do
        if [[ -d "$d/Catppuccin-Mocha-Standard-Mauve-Dark/gtk-3.0" ]]; then
            gtk_theme="Catppuccin-Mocha-Standard-Mauve-Dark"; break
        fi
    done
    if [[ -z "$gtk_theme" ]]; then
        for d in /usr/share/themes "$HOME/.themes" "$XDG_DATA_HOME_DIR/themes"; do
            gtk_theme="$(find "$d" -maxdepth 1 -mindepth 1 -type d -iname 'Catppuccin-Mocha*' -printf '%f\n' 2>/dev/null | head -1 || true)"
            [[ -n "$gtk_theme" ]] && break
        done
    fi
    if [[ -n "$gtk_theme" ]]; then
        xf_set xsettings /Net/ThemeName string "$gtk_theme"
        ok "GTK theme: $gtk_theme"
    else
        warn "No Catppuccin Mocha GTK theme found; GTK theme left unchanged (see docs/installation.md)."
    fi

    for d in /usr/share/themes "$HOME/.themes" "$XDG_DATA_HOME_DIR/themes"; do
        if [[ -d "$d/Catppuccin-Mocha-Standard-Mauve-Dark/xfwm4" ]]; then
            wm_theme="Catppuccin-Mocha-Standard-Mauve-Dark"; break
        fi
    done
    if [[ -n "$wm_theme" ]]; then
        xf_set xfwm4 /general/theme string "$wm_theme"
        ok "Window border theme: $wm_theme"
    fi

    for d in /usr/share/icons "$HOME/.icons" "$XDG_DATA_HOME_DIR/icons"; do
        icon_theme="$(find "$d" -maxdepth 1 -mindepth 1 -type d -iname '*yamis*' -printf '%f\n' 2>/dev/null | head -1 || true)"
        [[ -n "$icon_theme" ]] && break
    done
    if [[ -n "$icon_theme" ]]; then
        xf_set xsettings /Net/IconThemeName string "$icon_theme"
        ok "Icon theme: $icon_theme"
    else
        warn "YAMIS icon theme not found; icon theme left unchanged (install the AUR icon pack, see docs)."
    fi
}

# ------------------------------------------------------------------ 8. keyboard

apply_keyboard_shortcuts() {
    log "Configuring Super key shortcuts (conflicts are reported and backed up)"
    local kind key action prop prev
    while IFS=$'\t' read -r kind key action; do
        [[ -z "$kind" || "$kind" == \#* ]] && continue
        case "$kind" in
            cmd) prop="/commands/custom/$key" ;;
            wm)  prop="/xfwm4/custom/$key" ;;
            *) warn "bad binding kind: $kind"; continue ;;
        esac
        if prev="$(xfconf-query -c xfce4-keyboard-shortcuts -p "$prop" -v 2>/dev/null)"; then
            if [[ "$prev" != "$action" ]]; then
                warn "shortcut conflict on $key: was '$prev', now '$action' (original kept in backup)"
            fi
        fi
        xf_set xfce4-keyboard-shortcuts "$prop" string "$action"
    done < "$REPO_DIR/config/keyboard-shortcuts/bindings.tsv"
    ok "Keyboard shortcuts written to xfce4-keyboard-shortcuts.xml"
}

# ------------------------------------------------------------------ 9. dock + autostart

configure_dock() {
    if [[ "$HAVE_PLANK" -ne 1 ]]; then
        warn "Plank not installed; dock configuration skipped (AUR: plank-reloaded)."
        return 0
    fi
    log "Configuring Plank Reloaded dock"

    mkdir -p "$PLANK_THEME_DIR"
    install -m 0644 "$REPO_DIR/config/dock/Xfce-Rice-Glass/dock.theme" "$PLANK_THEME_DIR/dock.theme"
    manifest_add "$PLANK_THEME_DIR"

    # Dock launchers: remove the ones this project created earlier, then re-create.
    mkdir -p "$PLANK_LAUNCHERS"
    if [[ -f "$MANIFEST" ]]; then
        while IFS= read -r p; do
            [[ "$p" == "$PLANK_LAUNCHERS/"*.dockitem ]] && rm -f "$p"
        done < "$MANIFEST"
    fi
    local stem ids id desktop items=()
    while IFS=$'\t' read -r stem ids; do
        [[ -z "$stem" || "$stem" == \#* ]] && continue
        desktop=""
        IFS=',' read -ra cand <<< "$ids"
        for id in "${cand[@]}"; do
            if desktop="$(find_desktop_file "$id")"; then break; fi
            desktop=""
        done
        [[ -z "$desktop" ]] && continue
        printf '[PlankDockItemPreferences]\nLauncher=file://%s\n' "$desktop" > "$PLANK_LAUNCHERS/$stem.dockitem"
        manifest_add "$PLANK_LAUNCHERS/$stem.dockitem"
        items+=("'$stem.dockitem'")
    done < "$REPO_DIR/config/dock/dockitems.tsv"

    local list
    list="[$(IFS=', '; echo "${items[*]}")]"
    local dock="net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/"
    gs_set net.launchpad.plank enabled-docks "['dock1']"
    gs_set "$dock" theme "'Xfce-Rice-Glass'"
    gs_set "$dock" icon-size "36"
    gs_set "$dock" zoom-enabled "true"
    gs_set "$dock" zoom-percent "130"
    gs_set "$dock" hide-mode "'none'"
    gs_set "$dock" offset "0"
    gs_set "$dock" dock-items "$list"
    ok "Dock launchers: ${#items[@]} added"

    mkdir -p "$AUTOSTART_DIR"
    install -m 0644 "$REPO_DIR/config/autostart/plank.desktop.in" "$AUTOSTART_DIR/xfce4-panel-rice-plank.desktop"
    manifest_add "$AUTOSTART_DIR/xfce4-panel-rice-plank.desktop"
}

install_autostart() {
    log "Enabling wallpaper-color autostart"
    mkdir -p "$AUTOSTART_DIR"
    sed "s|@APP_DIR@|$APP_DIR|g" "$REPO_DIR/config/autostart/wallpaper-watcher.desktop.in" \
        > "$AUTOSTART_DIR/xfce4-panel-rice-wallpaper-watcher.desktop"
    chmod 0644 "$AUTOSTART_DIR/xfce4-panel-rice-wallpaper-watcher.desktop"
    manifest_add "$AUTOSTART_DIR/xfce4-panel-rice-wallpaper-watcher.desktop"
}

# ------------------------------------------------------------------ 10. apply

apply_changes() {
    [[ "$OPT_NO_RESTART" -eq 1 ]] && { warn "Skipping restarts (--no-restart); log out/in to apply."; return 0; }
    log "Restarting only the components that changed"
    # xfconfd caches channel data; restart it so the new panel XML is read.
    pkill -x xfconfd 2>/dev/null || true
    sleep 1
    if pgrep -x xfce4-panel >/dev/null 2>&1; then
        xfce4-panel -r >/dev/null 2>&1 || warn "xfce4-panel restart returned an error"
    else
        setsid xfce4-panel >/dev/null 2>&1 < /dev/null &
    fi
    if [[ "$HAVE_PLANK" -eq 1 ]]; then
        pkill -x plank 2>/dev/null || true
        sleep 1
        setsid plank >/dev/null 2>&1 < /dev/null &
    fi
    if ! pgrep -f "$APP_DIR/scripts/wallpaper-watcher.sh" >/dev/null 2>&1; then
        setsid "$APP_DIR/scripts/wallpaper-watcher.sh" >"$STATE_DIR/watcher.log" 2>&1 < /dev/null &
    fi
    sleep 2
}

# ------------------------------------------------------------------ 11. validate

validate() {
    log "Validating"
    local fails=0
    python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$PANEL_XML" \
        && ok "panel XML is well formed" || { err "panel XML invalid"; fails=$((fails+1)); }
    local n
    n="$(xfconf-query -c xfce4-panel -p /panels -l 2>/dev/null | wc -l || true)"
    xfconf-query -c xfce4-panel -p /panels/panel-1/position -v >/dev/null 2>&1 \
        && ok "xfce4-panel channel reports panel-1 (${n} entries)" \
        || warn "xfce4-panel channel did not report panel-1 yet; log out and back in if panels look wrong"
    grep -q '^@define-color panel-accent-color' "$GTK_CSS" && grep -q 'xfce4-panel-rice BEGIN' "$GTK_CSS" \
        && ok "gtk.css managed block present" || { err "gtk.css block missing"; fails=$((fails+1)); }
    local p
    for p in wallpaper-colors.py wallpaper-watcher.sh wal-watcher-toggle.sh; do
        [[ -x "$APP_DIR/scripts/$p" ]] || { err "not executable: $p"; fails=$((fails+1)); }
    done
    [[ -x "$APP_DIR/genmon/cpu-ram-mon.sh" ]] && ok "genmon script executable" || { err "genmon script not executable"; fails=$((fails+1)); }
    if "$APP_DIR/genmon/cpu-ram-mon.sh" | grep -q '<txt>'; then ok "genmon script output valid"; else err "genmon script output invalid"; fails=$((fails+1)); fi
    python3 "$APP_DIR/scripts/wallpaper-colors.py" --dry-run --css "$GTK_CSS" >/dev/null 2>&1 \
        && ok "color script runs" || warn "color script reported a problem (run it manually to see details)"
    if xfconf-query -c xfce4-keyboard-shortcuts -p /commands/custom/Super_L -v >/dev/null 2>&1; then
        ok "Super_L whisker binding present"
    else
        warn "Super_L binding not visible yet (restart the session if the menu key does not work)"
    fi
    if [[ "$fails" -eq 0 ]]; then
        ok "Repository-side validation passed. Run docs/troubleshooting.md checks on the desktop."
    else
        err "$fails check(s) failed. See messages above and docs/troubleshooting.md."
        return 1
    fi
}

# ------------------------------------------------------------------ main

main() {
    log "xfce4-panel-rice installer"
    preflight
    check_dependencies

    if [[ "$OPT_DRY_RUN" -eq 1 ]]; then
        log "Dry run complete. Nothing was changed."
        exit 0
    fi

    confirm "Apply the rice now? A timestamped backup will be taken first." || { warn "Aborted; nothing changed."; exit 1; }

    ensure_state_dirs
    snapshot_originals
    install_app_files
    write_panel_layout
    install_css_block
    apply_xfconf_settings
    apply_keyboard_shortcuts
    configure_dock
    install_autostart
    touch "$INSTALLED_MARK"
    apply_changes
    validate
    ok "Install finished. Backup: $(cat "$STATE_DIR/last-backup.txt")"
}

if [[ "${RICE_SOURCE_ONLY:-0}" != "1" ]]; then
    main "$@"
fi
