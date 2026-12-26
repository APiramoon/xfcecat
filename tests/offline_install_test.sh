#!/usr/bin/env bash
# Offline test of install.sh / uninstall.sh in a throw-away $HOME.
# XFCE tools (xfconf-query, gsettings, xprop, xfce4-panel, plank) are replaced by
# stateful stubs, so this checks the logic, file layout and reversibility without
# a desktop. It does NOT prove the desktop renders correctly; see docs/troubleshooting.md.
set -euo pipefail

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

pass=0; fail=0
check() { # check "description" command...
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then
        pass=$((pass+1)); echo "  PASS $desc"
    else
        fail=$((fail+1)); echo "  FAIL $desc"
    fi
}

export HOME="$T/home"
mkdir -p "$HOME/.config/gtk-3.0" "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$HOME/.local/share/applications" "$T/bin" "$T/xf" "$T/gs"

# ---- stubs --------------------------------------------------------------
cat > "$T/bin/xfconf-query" <<'EOF'
#!/usr/bin/env bash
ch=""; prop=""; act=get; val=""; 
while [[ $# -gt 0 ]]; do
  case "$1" in
    -c) ch="$2"; shift ;;
    -p) prop="$2"; shift ;;
    -s) val="$2"; [[ "$act" == new ]] || act=set; shift ;;
    -n) act=new ;;
    -t) shift ;;
    -r) act=reset ;;
    -v|-l) ;;
  esac
  shift
done
f="$XFSTORE/${ch}$(printf '%s' "$prop" | tr '/' '#')"
case "$act" in
  get)   [[ -f "$f" ]] && cat "$f" && exit 0 || exit 1 ;;
  set)   [[ -f "$f" ]] || exit 1; printf '%s' "$val" > "$f" ;;
  new)   printf '%s' "$val" > "$f" ;;
  reset) rm -f "$f" ;;
esac
EOF
cat > "$T/bin/gsettings" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  get) f="$GSSTORE/$(printf '%s' "$2 $3" | tr '/:' '##')"; [[ -f "$f" ]] && cat "$f" || echo "@as []" ;;
  set) printf '%s' "$4" > "$GSSTORE/$(printf '%s' "$2 $3" | tr '/:' '##')" ;;
  *) exit 1 ;;
esac
EOF
cat > "$T/bin/xprop" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *_NET_DESKTOP_GEOMETRY*) echo "_NET_DESKTOP_GEOMETRY(CARDINAL) = 1920, 1080" ;;
  *_NET_CURRENT_DESKTOP*)  echo "_NET_CURRENT_DESKTOP(CARDINAL) = 0" ;;
esac
EOF
cat > "$T/bin/xfce4-panel" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == "--version" ]] && echo "xfce4-panel 4.20.1" && exit 0
exit 0
EOF
cat > "$T/bin/plank" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$T/bin/"*
# Use the venv python (with Pillow) if available, otherwise system python3.
if [[ -x /tmp/venv/bin/python3 ]]; then ln -sf /tmp/venv/bin/python3 "$T/bin/python3"; fi
export PATH="$T/bin:$PATH"
export XFSTORE="$T/xf" GSSTORE="$T/gs"

# Pre-existing user state that must survive.
echo '.user-rule { color: red; }' > "$HOME/.config/gtk-3.0/gtk.css"
echo '<channel name="xfce4-panel" version="1.0"/>' > "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
mkdir -p "$HOME/.config/xfce4/panel"; printf 'button-title=OLD\n' > "$HOME/.config/xfce4/panel/whiskermenu-1.rc"
# Fake installed apps for dock launchers.
for d in xfce4-terminal thunar discord; do
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$d" "$d" > "$HOME/.local/share/applications/$d.desktop"
done
# Pre-existing xfce keyboard binding that the rice should override (conflict report).
mkdir -p "$XFSTORE"; printf 'thunar' > "$XFSTORE/xfce4-keyboard-shortcuts#commands#custom#<Super>e"

# ---- drive install functions (source-only mode) ---------------------------
export RICE_SOURCE_ONLY=1
# shellcheck source=../install.sh
source "$REPO/install.sh"
SCREEN_W=1920; SCREEN_H=1080; HAVE_PLANK=1

echo "Install (run 1)"
ensure_state_dirs
snapshot_originals >/dev/null
install_app_files
write_panel_layout
install_css_block
apply_xfconf_settings
apply_keyboard_shortcuts
configure_dock
install_autostart
touch "$INSTALLED_MARK"

echo "Install (run 2: idempotency)"
snapshot_originals >/dev/null
install_app_files
write_panel_layout
install_css_block
apply_keyboard_shortcuts
configure_dock
install_autostart

PANEL="$PANEL_XML"; CSS="$GTK_CSS"
echo "Checks after install"
check "panel XML well formed" python3 -c 'import sys,xml.dom.minidom as m; m.parse(sys.argv[1])' "$PANEL"
check "left panel centre x=658" grep -q 'x=658;y=30' "$PANEL"
check "centre panel centre x=960" grep -q 'x=960;y=30' "$PANEL"
check "right panel centre x=1262" grep -q 'x=1262;y=30' "$PANEL"
check "no template placeholders left" bash -c "! grep -q '@[A-Z_]*@' '$PANEL'"
check "genmon command uses absolute installed path" grep -q "$APP_DIR/genmon/cpu-ram-mon.sh" "$PANEL"
check "CSS block present exactly once" bash -c "[[ \$(grep -c 'xfce4-panel-rice BEGIN' '$CSS') -eq 1 ]]"
check "user CSS preserved" grep -q 'user-rule' "$CSS"
check "CSS colour variables present" grep -q '@define-color panel-accent-color' "$CSS"
check "whisker moon glyph written once" bash -c "[[ \$(grep -c '^button-title=' '$PANEL_RC_DIR/whiskermenu-1.rc') -eq 1 ]]"
check "workspace count 4" bash -c "[[ \$(cat '$XFSTORE/xfwm4#general#workspace_count') == 4 ]]"
check "all bindings written" bash -c "n=0; while IFS=\$'\t' read -r k key a; do [[ -z \$k || \$k == \#* ]] && continue; n=\$((n+1)); done < '$REPO/config/keyboard-shortcuts/bindings.tsv'; c=\$(ls '$XFSTORE' | wc -l); [[ \$c -ge \$n ]]"
check "Super_L whisker binding" test -f "$XFSTORE/xfce4-keyboard-shortcuts#commands#custom#Super_L"
check "Super+E overridden (conflict recorded)" grep -q 'exo-open --launch FileManager' "$XFSTORE/xfce4-keyboard-shortcuts#commands#custom#<Super>e"
check "conflict original recorded" grep -q 'xfce4-keyboard-shortcuts.*<Super>e' "$XFCONF_LOG"
check "dock items include terminal" grep -rq "terminal.dockitem" "$GSSTORE"
check "dock launcher file created" test -f "$PLANK_LAUNCHERS/terminal.dockitem"
check "dock item not added when app missing (spotify)" test ! -f "$PLANK_LAUNCHERS/spotify.dockitem"
check "dock theme installed" test -f "$PLANK_THEME_DIR/dock.theme"
check "autostart entries installed" test -f "$AUTOSTART_DIR/xfce4-panel-rice-wallpaper-watcher.desktop"
check "scripts executable" bash -c "[[ -x '$APP_DIR/scripts/wallpaper-colors.py' && -x '$APP_DIR/scripts/wallpaper-watcher.sh' && -x '$APP_DIR/genmon/cpu-ram-mon.sh' ]]"
check "genmon output valid" bash -c "'$APP_DIR/genmon/cpu-ram-mon.sh' | grep -q '<txt>'"
check "timestamped backup created" bash -c "[[ -n \$(ls '$BACKUP_ROOT') ]]"

echo "Uninstall"
export -f 2>/dev/null || true
bash "$REPO/uninstall.sh" --yes >/dev/null
check "panel XML restored to original" grep -q '<channel name="xfce4-panel" version="1.0"/>' "$PANEL"
check "user CSS still present after uninstall" grep -q 'user-rule' "$CSS"
check "CSS block removed" bash -c "! grep -q 'xfce4-panel-rice' '$CSS'"
check "workspace count reset" test ! -f "$XFSTORE/xfwm4#general#workspace_count"
check "Super_L binding removed" test ! -f "$XFSTORE/xfce4-keyboard-shortcuts#commands#custom#Super_L"
check "original Super+E value restored" bash -c "[[ \$(cat '$XFSTORE/xfce4-keyboard-shortcuts#commands#custom#<Super>e') == thunar ]]"
check "app dir removed" test ! -d "$APP_DIR"
check "dock launcher removed" test ! -f "$PLANK_LAUNCHERS/terminal.dockitem"
check "autostart entry removed" test ! -f "$AUTOSTART_DIR/xfce4-panel-rice-wallpaper-watcher.desktop"
check "whisker rc restored to original" grep -q 'button-title=OLD' "$HOME/.config/xfce4/panel/whiskermenu-1.rc"
check "backups kept" bash -c "[[ -n \$(ls '$BACKUP_ROOT') ]]"

echo
echo "Result: $pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
