# Troubleshooting and validation

## Validation status

This repository was built and checked **without access to the target CachyOS desktop**.
What has and has not been verified is listed below. Do not treat the rice as working on
your machine until the on-desktop checklist passes.

### Verified in the repository (no desktop)

- Shell syntax (`bash -n`) of all scripts. Shellcheck runs if installed.
- Python syntax and unit tests for the color logic (`tests/test_wallpaper_colors.py`).
  Output on the upstream wallpapers reproduces the upstream palette (for example
  `imgi_5_wallhaven-d8d67m.png` gives `#a7bbd8 / #090e15 / #e3e9f3`, the same as the reference).
  Missing and corrupt images are handled without changing colors.
- Panel XML template fills and parses. Panel centre coordinates for a 1920 px screen
  are `x=658`, `x=960`, `x=1262`, `y=30`.
- The CSS block is added once and is idempotent. User CSS outside the block is kept.
- Install, re-install, and uninstall in a throw-away `$HOME` with stubbed XFCE tools
  (`tests/offline_install_test.sh`, 34 checks). Uninstall restores the panel XML,
  the whisker rc, the keyboard shortcut values, and the gtk.css user content.
- Genmon output format (`<txt>...</txt>`) and executable bits.

### NOT verified (needs the CachyOS desktop)

- Package names on CachyOS (confirm with `pacman -Ss`).
- Panel plugin property names (`/plugins/plugin-N/...` for clock, pager, genmon, and
  the Whisker `button-title` rc key) against the installed plugin versions.
- Panel x/y interpretation (see `scripts/check-layout.sh`).
- CSS selector names for plugin widgets (confirm with the Panel Preferences tooltip
  "internal name"; IDs are fixed by the template: `whiskermenu-1`, `clock-button`,
  `pager-3`, `xfce4-clipman-plugin-5`, `sn-button`, `pulseaudio-button`, `.genmon_plugin`).
- Whether a bare `Super_L` binding opens Whisker without interfering with Super+letter shortcuts.
- Plank Reloaded schema keys and theme loading.
- Whether the panel picks up a changed `gtk.css` live or needs the restart the color script performs.
- Reboot and log-out/in persistence.

## On-desktop checklist

```bash
scripts/check-layout.sh                 # three panels, centres vs x=
xfconf-query -c xfce4-panel -l          # panels and plugins exist
xfce4-panel -r                          # restart panel (non-destructive)
pgrep -af wallpaper-watcher             # watcher running (one instance)
gsettings get net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/ dock-items
xfconf-query -c xfce4-keyboard-shortcuts -l | grep -E 'Super|<Super>'
```

Then check by hand:

- The three panels are visible, do not overlap, and the centre panel is centred.
- Icons and glyphs render (moon, clock, CPU/RAM glyphs, clipboard, volume). If you see boxes, the Nerd Font is not used: check `fc-list | grep -i firacode`.
- Change wallpaper: panel colors change within about 2 seconds, with one brief panel restart.
- Super key alone opens Whisker. Super+E, Super+Return, Super+1..4 and Super+Left/Right work.
- Log out and back in, then reboot. The panels, dock, and shortcuts should be the same.

## Common problems

**Panels missing or in the wrong place**
- Run `scripts/check-layout.sh`. If centres are off by half a panel width, `x` is the left edge on this build (see `docs/customization.md`).
- Check `xfconf-query -c xfce4-panel -p /panels` for `panel-1..3`. If they are missing, `xfconfd` cached the old file: `pkill -x xfconfd; xfce4-panel -r`, or log out and back in.

**A plugin is missing ("Plugin could not be loaded")**
- Install the package for that plugin (see the table in `docs/installation.md`).
  Whisker = `xfce4-whiskermenu-plugin`, pager = `xfce4-pager-plugin`, etc.

**Colors do not change**
- `python3 ~/.local/share/xfce4-panel-rice/app/scripts/wallpaper-colors.py --dry-run` should print the detected wallpaper.
  If it says "No usable wallpaper", the wallpaper is set per monitor or on a different workspace;
  set the same wallpaper on all workspaces, or check `xfconf-query -c xfce4-desktop -l | grep last-image`.
- Make sure the toggle is enabled: `cat ~/.local/state/xfce4-panel-rice/watcher.state`.
- Start the watcher by hand to see its output: `~/.local/share/xfce4-panel-rice/app/scripts/wallpaper-watcher.sh`.

**Icons show as squares**
- The font is not used by the panel. Check `fc-match "FiraCode Nerd Font Mono"`.

**Super key opens nothing**
- Check `xfconf-query -c xfce4-keyboard-shortcuts -p /commands/custom/Super_L`. If it is empty, re-run `./install.sh`.
- If a bare Super binding conflicts with another tool, remove only the `Super_L` line in
  `bindings.tsv` and bind the Whisker command to another key (for example `<Super>space`).

**Something else changed after install**
- Run `./restore-backup.sh` to list backups, then `./restore-backup.sh <name>`. The current state is backed up first.

## Logs

- Watcher output: `~/.local/share/xfce4-panel-rice/watcher.log`
- Panel: `journalctl --user -b | grep -i xfce4-panel` or run `xfce4-panel` from a terminal.
- Plank: run `plank` from a terminal to see errors.
