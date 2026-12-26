# Installation

Target: **CachyOS (Arch-based), XFCE 4.20, Xfwm4, X11**, 1920x1080. The installer
refuses Wayland sessions and non-Arch distributions.

## 1. Prerequisites

- A working XFCE 4.20 session on X11 (`echo $XDG_SESSION_TYPE` prints `x11`).
- Run as your normal user, never as root. `sudo` is used only to install missing packages.
- Internet is not needed after installation. Only `pacman` may download packages.

## 2. Packages

Official Arch/CachyOS repositories (installed by `install.sh` after confirmation, `pacman -S --needed`):

| Package | Why |
|---|---|
| `python-pillow` | wallpaper color extraction |
| `xorg-xprop` | active workspace and screen size |
| `xorg-xwininfo` | `scripts/check-layout.sh` (panel geometry check) |
| `libnotify` | optional toggle notifications (`notify-send`) |
| `xfce4-genmon-plugin` | CPU/RAM genmon widget |
| `xfce4-whiskermenu-plugin` | application menu (Super key, moon button) |
| `xfce4-clipman-plugin` | clipboard icon |
| `xfce4-pulseaudio-plugin` | volume icon |
| `xfce4-statusnotifier-plugin` | status notifier tray |
| `xfce4-pager-plugin` | workspace dots |
| `ttf-firacode-nerd` | FiraCode Nerd Font Mono (panel font and glyphs) |

Packages that are **not** in the official repositories and are never installed automatically:

| Package | Source | Why |
|---|---|---|
| `plank-reloaded` | AUR | dock (the reference uses Plank Reloaded) |
| `catppuccin-gtk-theme-mocha` | AUR | Catppuccin Mocha GTK/Xfwm4 theme (optional; the installer detects it) |
| `yamis-icons` | AUR | YAMIS icon pack (optional; the installer detects it) |

The package names above are the expected names. Confirm them on your machine with
`pacman -Ss <name>` or `paru -Ss <name>`. If a name differs, install the equivalent
package and re-run the installer; it detects installed items by name.

Install the AUR items with your own helper if you use one, for example
`paru -S plank-reloaded catppuccin-gtk-theme-mocha yamis-icons`. This project does not
require an AUR helper.

## 3. Install

```bash
git clone https://github.com/APiramoon/xfcecat.git
cd xfcecat
./install.sh --dry-run   # checks only, changes nothing
./install.sh             # asks before installing packages and before applying
```

Useful options: `--yes` (no prompts), `--no-packages`, `--no-restart` (write config only; log out and in to apply).

What happens, in order:

1. Preflight: Arch/CachyOS, X11, XFCE 4.20 (4.18+ accepted with a warning), xfwm4, screen width >= 1100 px.
2. Dependency report (installed / missing / AUR).
3. Backups: a timestamped copy of every file that will change goes to
   `~/.local/share/xfce4-panel-rice/backups/<timestamp>/`. The first install also keeps a
   pristine copy in `.../originals/`, which uninstall uses.
4. Scripts are copied to `~/.local/share/xfce4-panel-rice/app/`.
5. Panel layout written to `~/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`
   (three panels; positions computed from the screen width).
6. A marked block is added to `~/.config/gtk-3.0/gtk.css`. Everything outside the markers is kept.
7. Workspace count set to 4. Catppuccin/YAMIS theme names set only if those themes are found.
8. Super key bindings written to `xfce4-keyboard-shortcuts.xml` (conflicts are printed).
9. Plank dock configured, its launchers written (only for apps you have installed), and autostart entries added.
10. Only `xfce4-panel`, `plank`, and the wallpaper watcher are restarted.

The installer is idempotent. Running it again refreshes the same files and does not
overwrite the first pristine copy.

## 4. Verify

```bash
tests/validate.sh          # repository checks (no desktop needed)
scripts/check-layout.sh    # on the desktop: panel geometry vs configured x=
```

See `docs/troubleshooting.md` for the full on-desktop checklist.

## 5. Undo

```bash
./uninstall.sh             # restores the pre-install state, keeps backups
./restore-backup.sh        # list backups
./restore-backup.sh <name> # restore a specific backup
```

No package is removed by either script.
