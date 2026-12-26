#!/usr/bin/env bash
# On-desktop check: print the geometry of the rice's panel windows and their
# centre x, to compare with the x= values in the panel configuration.
# Run inside your XFCE X11 session:  scripts/check-layout.sh
set -euo pipefail

if ! command -v xwininfo >/dev/null 2>&1; then
    echo "xwininfo is missing: sudo pacman -S xorg-xwininfo" >&2
    exit 1
fi

echo "xfce4-panel windows (from xwininfo -root -tree):"
# Lines look like: 0x... "xfce4-panel": (...) 460x40+658+30 ...
xwininfo -root -tree 2>/dev/null | grep -i '"xfce4-panel"' | while IFS= read -r line; do
    geom="$(grep -oE '[0-9]+x[0-9]+\+-?[0-9]+\+-?[0-9]+' <<< "$line" | head -1 || true)"
    [[ -z "$geom" ]] && continue
    w="${geom%%x*}"; rest="${geom#*x}"; h="${rest%%+*}"; rest="${rest#*+}"
    x="${rest%%+*}"; y="${rest#*+}"
    echo "  ${w}x${h} at x=${x} y=${y}  centre_x=$(( x + w / 2 ))"
done

echo
echo "Configured positions (panel-1 left, panel-2 centre, panel-3 right):"
for n in 1 2 3; do
    printf '  panel-%s: ' "$n"
    xfconf-query -c xfce4-panel -p "/panels/panel-$n/position" 2>/dev/null || echo "(not set)"
done
echo
echo "If each centre_x matches the configured x= value, the layout is correct."
echo "If each centre_x is about half a panel width to the right of x=, this build treats"
echo "x as the left edge; subtract half the panel width from x= for each panel."
