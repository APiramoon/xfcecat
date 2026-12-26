# xfce4-panel-rice

An XFCE 4.20 rice for **CachyOS (Arch Linux), Xfwm4, X11**, recreating the look of the
[zFlowy/xfce4-panel-rice](https://github.com/zFlowy/xfce4-panel-rice) project (MIT) as used in the
r/unixporn reference post, ported from Linux Mint/APT to CachyOS/pacman.

- Three top panels (left: Whisker moon + clock, centre: 4-workspace pager, right: CPU/RAM, clipboard, tray, volume).
- Bottom dock (Plank Reloaded), centred, with a translucent Catppuccin-style theme.
- Panel colors derived from the current wallpaper (no network, runs offline).
- Super-key shortcuts for the Whisker menu, Thunar, terminal, Show Desktop, workspaces, tiling and window actions.
- Reversible: a timestamped backup, a one-time pristine copy, and an uninstaller.

Scope: XFCE panels, panel-specific GTK CSS, the dock, and Super shortcuts only.
The installer does not touch network, proxies, DNS, firewall, shell, terminal, browser,
display manager, bootloader, kernel, or GPU settings.

## Quick start

```bash
./install.sh --dry-run   # checks only
./install.sh             # install (asks before packages and before applying)
tests/validate.sh        # repository checks
```

Undo with `./uninstall.sh`, or restore any backup with `./restore-backup.sh <name>`.

## Status

The repository checks pass (see `docs/troubleshooting.md`). The rice has **not** been run on the
target CachyOS machine by this project. Run the on-desktop checklist in `docs/troubleshooting.md`
before relying on it.

## Layout

```
install.sh  uninstall.sh  restore-backup.sh   entry points (user-level, sudo only for pacman)
lib/        common.sh (paths, backups, xfconf/gsettings helpers), restore.sh
scripts/    wallpaper-colors.py, wallpaper-watcher.sh, wal-watcher-toggle.sh, check-layout.sh
genmon/     cpu-ram-mon.sh (no weather)
config/     panel/xfce4-panel.xml.in, panel-gtk.css, keyboard-shortcuts/bindings.tsv,
            dock/ (theme + launcher list), autostart/ (templates)
tests/      validate.sh, offline_install_test.sh, test_wallpaper_colors.py
docs/       installation.md, customization.md, troubleshooting.md
```

Installed copies go to `~/.local/share/xfce4-panel-rice/app/`. Config is written to the standard
XFCE locations. Every file the installer touches is listed in `docs/installation.md`.

## Dependencies

See `docs/installation.md`. Official packages are installed with `pacman` after confirmation.
AUR packages (Plank Reloaded, Catppuccin GTK theme, YAMIS icons) are reported but not installed
automatically.

## Credits and license

MIT. The panel CSS, Wal-Color scripts, and genmon CPU/RAM script are ported from
[zFlowy/xfce4-panel-rice](https://github.com/zFlowy/xfce4-panel-rice) (Copyright (c) 2026 zFlowy).
See `LICENSE`.
