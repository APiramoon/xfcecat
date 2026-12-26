# Customization

## Panel layout and sizes

The layout template is `config/panel/xfce4-panel.xml.in`. Edit it and re-run `./install.sh`.

| Value | Where | Default |
|---|---|---|
| Panel height | `SIZE` in `install.sh` (`write_panel_layout`) | 40 px |
| Left / centre / right lengths | `LEFT_LEN`, `CENTER_LEN`, `RIGHT_LEN` | 460 / 124 / 460 px |
| Top margin, gap | `TOP`, `GAP` | 10 px |
| Icon size | `icon-size` in the template | 22 px |

Panel x/y values are **centre** coordinates in free-positioning mode (`p=0`), matching the
upstream README formulas. The installer computes them from the screen width:

- centre: `x = W/2`
- left: `x = (W - Cw)/2 - P - Lw/2`
- right: `x = (W + Cw)/2 + P + Rw/2`
- all: `y = h/2 + top`

If `scripts/check-layout.sh` shows that the centres do not match the configured `x=`, this
build treats `x` as the left edge. Then subtract half the panel width from each `x=`.

Widgets: left = Whisker (moon glyph U+F0904) + clock; centre = 4-workspace pager;
right = genmon CPU/RAM, clipman, status notifier, pulseaudio. This follows the reference
screenshot. The reference's weather widget is intentionally left out.

## Colors

- CSS variables live in `config/panel-gtk.css` (installed into the managed block of `gtk.css`):
  `panel-accent-color`, `panel-fg-color`, `panel-bg-color`. The script rewrites only these
  three lines. Keep their names and the `alpha()` form for `panel-fg-color`.
- Color rules (accent, background, foreground saturation/lightness) are at the top of
  `scripts/wallpaper-colors.py`. Each setting accepts `auto` or a number from 0.0 to 1.0.
- Toggle automatic updates with `scripts/wal-watcher-toggle.sh` (installed under
  `~/.local/share/xfce4-panel-rice/app/scripts/`). Bind it to a key in Settings > Keyboard if you want.
- Test without writing: `python3 .../wallpaper-colors.py --dry-run`.
  Use a specific image with `--image PATH`.

## Keyboard shortcuts

Edit `config/keyboard-shortcuts/bindings.tsv`, then re-run `./install.sh`:

- `cmd` rows write `/commands/custom/<key>` (runs a command).
- `wm` rows write `/xfwm4/custom/<key>` (an Xfwm4 action name; the names come from the xfwm4 source:
  `workspace_N_key`, `move_window_workspace_N_key`, `tile_left_key`, `tile_right_key`,
  `maximize_window_key`, `hide_window_key`, `close_window_key`, `show_desktop_key`, `switch_window_key`).

`Super_L` alone opens Whisker. Xfce treats a bare modifier as a shortcut, so check that
Super+E and other Super combinations still work after install (see troubleshooting).

## Dock

- Theme: `config/dock/Xfce-Rice-Glass/dock.theme` (installed to `~/.local/share/plank/themes/`).
- Launchers: `config/dock/dockitems.tsv`. Lines appear only if a matching `.desktop` file exists.
- Settings are applied with `gsettings` for `net.launchpad.plank.dock.settings` (dock1).
  Keys: `icon-size`, `zoom-enabled`, `zoom-percent`, `hide-mode`, `theme`, `dock-items`.

## Genmon

`genmon/cpu-ram-mon.sh` prints Pango markup with Nerd Font glyphs. The panel refresh period is
`update-period` (milliseconds, 2000 by default) in the template. Weather is not included.
