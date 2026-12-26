#!/usr/bin/env bash
# GenMon: CPU and RAM usage for the right-hand panel.
# Ported from zFlowy/xfce4-panel-rice (MIT) genmon-scripts/cpu-ram-mon.sh.
# Nerd Font glyphs: microchip (CPU) and memory (RAM). No network access.

CPU_ICON=$'\uf2db'      # nf-fa-microchip
RAM_ICON=$'\U000f035b'  # nf-md-memory

# CPU load over a 0.5 s window, computed from /proc/stat.
read -r _ u1 n1 s1 i1 w1 irq1 sirq1 st1 _ < /proc/stat
sleep 0.5
read -r _ u2 n2 s2 i2 w2 irq2 sirq2 st2 _ < /proc/stat

cpu=$(awk -v u1="$u1" -v n1="$n1" -v s1="$s1" -v i1="$i1" -v w1="$w1" \
          -v irq1="$irq1" -v sirq1="$sirq1" -v st1="$st1" \
          -v u2="$u2" -v n2="$n2" -v s2="$s2" -v i2="$i2" -v w2="$w2" \
          -v irq2="$irq2" -v sirq2="$sirq2" -v st2="$st2" '
BEGIN {
    idle  = (i2 + w2) - (i1 + w1)
    total = (u2+n2+s2+i2+w2+irq2+sirq2+st2) - (u1+n1+s1+i1+w1+irq1+sirq1+st1)
    if (total <= 0) { printf "%3d", 0; exit }
    printf "%3.0f", (1 - idle / total) * 100
}')

ram=$(awk '/^MemTotal/ {t = $2} /^MemAvailable/ {a = $2}
           END { if (t > 0) printf "%3.0f", (t - a) / t * 100; else printf "  0" }' /proc/meminfo)

echo "<txt><span>${CPU_ICON}</span> ${cpu}%  |  <span>${RAM_ICON}</span> ${ram}%</txt>"
echo "<tool>CPU ${cpu}% · RAM ${ram}%</tool>"
if command -v xfce4-taskmanager >/dev/null 2>&1; then
    echo "<txtclick>xfce4-taskmanager</txtclick>"
fi
