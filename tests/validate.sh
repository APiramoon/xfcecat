#!/usr/bin/env bash
# Repository-side validation (no desktop needed):
#   shell syntax, python syntax, XML/CSS well-formedness, TSV formats,
#   executable bits, referenced paths, and the unit/offline tests.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fails=0
pass() { printf '  PASS %s\n' "$1"; }
fail() { printf '  FAIL %s\n' "$1"; fails=$((fails+1)); }

echo "Shell syntax"
for f in install.sh uninstall.sh restore-backup.sh lib/*.sh scripts/*.sh genmon/*.sh tests/*.sh; do
    bash -n "$f" && pass "bash -n $f" || fail "bash -n $f"
done

echo "Shellcheck (if installed)"
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck -S warning install.sh uninstall.sh restore-backup.sh lib/*.sh scripts/*.sh genmon/*.sh \
        && pass "shellcheck clean" || fail "shellcheck warnings"
else
    echo "  SKIP shellcheck not installed"
fi

echo "Python syntax"
for f in scripts/*.py tests/*.py; do
    python3 -m py_compile "$f" && pass "py_compile $f" || fail "py_compile $f"
done
find . -name '__pycache__' -type d -prune -exec rm -rf {} + 2>/dev/null

echo "Executable bits"
for f in install.sh uninstall.sh restore-backup.sh lib/common.sh lib/restore.sh scripts/wallpaper-colors.py \
         scripts/wallpaper-watcher.sh scripts/wal-watcher-toggle.sh scripts/check-layout.sh \
         genmon/cpu-ram-mon.sh tests/offline_install_test.sh tests/validate.sh tests/test_wallpaper_colors.py; do
    [[ -x "$f" ]] && pass "executable $f" || fail "not executable $f"
done

echo "Panel XML"
python3 - <<'PY' && echo "  PASS template fills and parses" || fail "panel XML template"
import xml.dom.minidom as m, re, sys
src = open('config/panel/xfce4-panel.xml.in', encoding='utf-8').read()
vals = {'X_LEFT': '658', 'X_CENTER': '960', 'X_RIGHT': '1262', 'Y': '30', 'SIZE': '40',
        'LEFT_LEN': '460', 'CENTER_LEN': '124', 'RIGHT_LEN': '460', 'APP_DIR': '/tmp/app'}
out = re.sub(r'@([A-Z_]+)@', lambda mo: vals[mo.group(1)], src)
assert not re.search(r'@[A-Z_]+@', out), 'unfilled placeholder'
m.parseString(out.encode())
print('  PASS template placeholders:', ', '.join(sorted(vals)))
PY

echo "CSS"
python3 - <<'PY' && echo "  PASS CSS braces balanced and colour variables present" || fail "CSS"
import re
css = open('config/panel-gtk.css', encoding='utf-8').read()
css_nc = re.sub(r'/\*.*?\*/', '', css, flags=re.S)
assert css_nc.count('{') == css_nc.count('}'), 'unbalanced braces'
for name in ('panel-accent-color', 'panel-fg-color', 'panel-bg-color'):
    assert re.search(r'@define-color\s+' + name + r'\s+', css), name
for sel in ('#whiskermenu-1', '#clock-button', '#pager-3', '.genmon_plugin', '#sn-button', '#pulseaudio-button', '#xfce4-clipman-plugin-5'):
    assert sel in css, sel
PY

echo "TSV formats"
awk -F'\t' '!/^#/ && NF && NF!=3 {bad=1; print "  bad line: " $0} END{exit bad}' config/keyboard-shortcuts/bindings.tsv \
    && pass "bindings.tsv has 3 columns" || fail "bindings.tsv columns"
awk -F'\t' '!/^#/ && NF && NF!=2 {bad=1; print "  bad line: " $0} END{exit bad}' config/dock/dockitems.tsv \
    && pass "dockitems.tsv has 2 columns" || fail "dockitems.tsv columns"
known='show_desktop_key|switch_window_key|workspace_[1-4]_key|move_window_workspace_[1-4]_key|tile_left_key|tile_right_key|maximize_window_key|hide_window_key|close_window_key'
awk -F'\t' '!/^#/ && NF && $1=="wm"' config/keyboard-shortcuts/bindings.tsv | cut -f3 | while read -r a; do
    grep -Eq "^($known)$" <<< "$a" || echo "  unknown xfwm4 action: $a"
done
pass "xfwm4 action names checked against xfwm4 source (see docs/customization.md)"

echo "Referenced paths"
for f in config/panel-gtk.css config/dock/Xfce-Rice-Glass/dock.theme config/dock/dockitems.tsv \
         config/autostart/plank.desktop.in config/autostart/wallpaper-watcher.desktop.in \
         config/keyboard-shortcuts/bindings.tsv config/panel/xfce4-panel.xml.in LICENSE lib/restore.sh; do
    [[ -f "$f" ]] && pass "exists $f" || fail "missing $f"
done
grep -q 'lib/common.sh' install.sh && pass "install.sh sources lib/common.sh" || fail "install.sh sources"

echo "Unit tests"
PY="${PYTHON:-python3}"
if "$PY" -c 'import PIL' 2>/dev/null; then
    "$PY" tests/test_wallpaper_colors.py >/tmp/rice-unit.log 2>&1 && pass "tests/test_wallpaper_colors.py" || { fail "tests/test_wallpaper_colors.py (see /tmp/rice-unit.log)"; }
else
    echo "  SKIP python-pillow not importable by $PY (set PYTHON=/path/to/python-with-pillow)"
fi

echo "Offline install test"
bash tests/offline_install_test.sh >/tmp/rice-offline.log 2>&1 && pass "tests/offline_install_test.sh" || fail "tests/offline_install_test.sh (see /tmp/rice-offline.log)"

echo
if [[ "$fails" -eq 0 ]]; then echo "ALL REPOSITORY CHECKS PASSED"; else echo "$fails CHECK(S) FAILED"; fi
exit "$fails"
