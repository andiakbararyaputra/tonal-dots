# tonal-dots

Hyprland 0.57 (Lua config) + [Noctalia](https://github.com/noctalia-dev/noctalia) v5 shell, themed with Material 3 *tonal spot* colors generated from the wallpaper.

![Desktop](assets/screenshots/9-final.png)

## Features

- **Modular Lua Hyprland config**: one file per concern under `config/hypr/config/`, all loaded from `hyprland.lua`.
- **Auto picture-in-picture**: when you leave a workspace with a playing video, it shrinks into a pinned PiP window that follows you, and goes back when you return. Firefox and Zen Browser use their own PiP; everything else is shrunk and pinned (and automatically pauses PiP when entering the `gaming` workspace). The PiP is large on empty workspaces and small on busy ones, adjusting live. Press <kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>P</kbd> to toggle/return, and <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>P</kbd> to swap between centered and bottom-right corner placement.
- **Dual-Mode Liquid Glass windows & Noctalia surfaces**: Hyprland 0.57 `acrylic` creamy refraction blur (`bulb = 72`, `refraction = 28`) with 24px squircle corners (`rounding_power = 3.0`), specular bevel borders + `decoration:glow` inner edge glow, automatic Light (**Milky Frosted Glass**) ↔ Dark (**Smoked Crystal Glass**) switching via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>T` (`theme_mode_changed` + `colors_changed` hooks syncing Hyprland, GTK3/GTK4 `glass-{dark,light}.css`, Kvantum `KvMojave#`/`KvMojaveLight#`, and terminals), frosted glass cards/pills/sidebars for GTK3 & GTK4, translucent terminals (while keeping browsers, media players, PiP, and games opaque without glow), translucent Noctalia bar/panels/notifications/OSD, automatic `kawase` + glow bypass in Gaming Mode, and a toggle in Quick Hub (`SUPER + O`).
- **Glass Noctalia bar and panels**: capsule bar, rounded screen corners, launcher with pinned apps, hot corners (bottom-left window switcher, bottom-right control center), auto-DND on lockscreen, and satty for screenshots/window capture/screen annotation.
- **Desk Clock plugin** (`andiakbar/deskclock`): multi-monitor desktop clock (`eDP-1` and `HDMI-A-2`) that shows icons of apps with unread notifications (with unread count badges and hover app labels). The bar's left side swaps per-monitor between clock and stats depending on whether a window covers that monitor's desktop clock, using filtered Hyprland socket events and minute-aligned clock ticks to stay light on CPU/battery.
- **Wallpaper-driven colors & visualizer sync**: Noctalia generates matching themes for Hyprland, kitty, alacritty and btop, and automatically syncs the desktop audio visualizer colors via `colors_changed` hook (`show_when_idle = false`).
- **Adaptive power & Auto Gaming Mode**: `power-profile.sh` switches between `power-saver` (battery) and `balanced` (AC) automatically via Noctalia battery hooks. Entering the `gaming` workspace (or toggling via Quick Hub) enables DND + Caffeine, hides desktop widgets, and raises the power profile (`performance` on AC, `balanced` on battery), restoring everything on exit.
- **Zero-daemon Quick Hub** (`SUPER + O`): powered by `noctalia dmenu` for quick toggles (power profile, gaming mode, DND, caffeine, night light, dark/light theme), audio output sink switching, and a live keybind cheatsheet read from Hyprland's native bind descriptions (also openable directly via `SUPER + /`).
- **Glass Dolphin**: translucent Kvantum themes (`KvMojave#` in dark mode, `KvMojaveLight#` in light mode, auto-switched by Noctalia hooks) blurred by Hyprland, with a vertical icon-only toolbar on the left.
- Battery warning hook (20% / 10%), fish + starship prompt, foot/alacritty/kitty terminals.

## Screenshots

| Launcher | Control center |
| --- | --- |
| ![Launcher](assets/screenshots/15-launcher.png) | ![Control center](assets/screenshots/7-glass-control-center.png) |
| **Desktop** | **Desk clock** |
| ![Desktop](assets/screenshots/15-desktop.png) | ![Desk clock](assets/screenshots/18-desk-tile.png) |

## Requirements

Built on CachyOS (Arch). Package names are for Arch; adjust for your distro.

| Purpose | Packages |
| --- | --- |
| Compositor and session | `hyprland` (>= 0.57, Lua config), `uwsm`, `xdg-desktop-portal-hyprland` |
| Shell | `noctalia` (>= 5.4), `socat`, `dbus` (`dbus-monitor`, for the Desk Clock plugin) |
| Auto-PiP | `systemd` (`busctl`) |
| Utilities | `satty`, `hyprpicker`, `libnotify` (`notify-send`) |
| Terminal / CLI | `kitty`, `foot`, `alacritty`, `fish`, `starship`, `fzf`, `fd`, `zoxide`, `direnv`, `btop`, `neovim`, `fastfetch` |
| Fonts | `ttf-jetbrains-mono-nerd`, Adwaita Sans (`adwaita-fonts`) |
| Qt style | `kvantum` (set for all Qt apps via `QT_STYLE_OVERRIDE` in `uwsm/env`) |
| Default apps (editable) | `dolphin`, `firefox`, `gnome-text-editor`, `gnome-calculator` |

## Install

```sh
git clone https://github.com/andiakbararyaputra/tonal-dots.git ~/tonal-dots
cd ~/tonal-dots
./install.sh --dry-run   # preview
./install.sh             # install everything
```

`install.sh` symlinks each folder into `~/.config` (and the plugin into `~/.local/share/noctalia/plugins`). Anything already there is moved to `~/.config/tonal-dots-backup-<timestamp>/`. It never uses sudo or installs packages.

Install only some parts:

```sh
./install.sh --list
./install.sh --only hypr noctalia deskclock
```

Then reload Hyprland (`hyprctl reload`) and restart Noctalia, or log out and back in.

### Uninstall

Remove the symlinks and move your backup back, for example:

```sh
rm ~/.config/hypr
mv ~/.config/tonal-dots-backup-<timestamp>/hypr ~/.config/hypr
```

## Structure

```
tonal-dots/
├── install.sh
├── config/
│   ├── hypr/              # Hyprland Lua config
│   │   ├── hyprland.lua   # entry point
│   │   ├── hyprland-gui.lua  # managed by HyprMod
│   │   ├── noctalia.lua   # generated colors
│   │   ├── config/        # animations, autopip, autostart, binds, monitors, ...
│   │   └── scripts/mpris-playing.sh
│   ├── noctalia/          # config.toml + hooks/
│   ├── kitty/ foot/ alacritty/
│   ├── fish/ starship.toml
│   ├── btop/ nvim/ fastfetch/
│   ├── uwsm/              # session env (Qt style, Wayland backends)
│   ├── gtk-3.0/ gtk-4.0/  # glass.css selector + glass-{dark,light}.css layered over Noctalia
│   └── Kvantum/           # translucent KvMojave# (dark), KvMojaveLight# (light), and KvArcDark# themes
├── local/share/kxmlgui5/dolphin/  # Dolphin toolbar layout
├── local/share/noctalia/plugins/deskclock/
└── assets/screenshots/
```

## Keybinds

<kbd>SUPER</kbd> is the main modifier.

| Keys | Action |
| --- | --- |
| `SUPER + Return` | Terminal (kitty) |
| `SUPER + Space` | Launcher |
| `SUPER + period` | Emoji picker |
| `SUPER + W` / `E` / `T` / `C` | Browser / file manager / editor / calculator |
| `SUPER + Q` | Close window |
| `SUPER + Escape` | Kill window (click to select) |
| `SUPER + F` / `D` | Fullscreen / maximize |
| `SUPER + ALT + Space` | Toggle floating |
| `SUPER + J` | Toggle split |
| `SUPER + Arrows` | Move focus |
| `SUPER + SHIFT + Arrows` | Move window |
| `SUPER + 1..0` | Go to workspace |
| `SUPER + SHIFT + 1..0` | Move window to workspace |
| `SUPER + CTRL + Left/Right` | Previous / next workspace |
| `SUPER + CTRL + Down` | Next empty workspace |
| `SUPER + S` / `SUPER + SHIFT + S` | Toggle scratchpad / move window there |
| `SUPER + SHIFT + P` / `SUPER + ALT + P` | Toggle auto-PiP (or return) / toggle PiP center ↔ corner |
| `SUPER + Tab` / `ALT + Tab` | Window switcher / cycle windows |
| `SUPER + O` | Quick Hub (toggles, audio sink, keybind cheatsheet) |
| `SUPER + /` | Keybind cheatsheet |
| `SUPER + X` | Control center |
| `SUPER + A` | Notifications |
| `SUPER + V` | Clipboard history |
| `SUPER + SHIFT + B` / `C` / `N` | Cycle power profile / toggle caffeine / toggle DND |
| `SUPER + ALT + N` / `T` | Toggle night light / toggle dark & light theme |
| `SUPER + SHIFT + W` | Wallpaper picker |
| `SUPER + Z` | Noctalia settings |
| `SUPER + L` | Lock |
| `SUPER + ALT + C` | Session menu |
| `Print` / `SUPER + Print` | Region / fullscreen screenshot |
| `SUPER + ALT + Print` / `SUPER + SHIFT + Print` | Window screenshot / screen annotate |
| `SUPER + P` | Color picker |
| `SUPER + Plus` / `Minus` | Zoom in / out |
| `CTRL + SHIFT + Escape` | btop |

## Customization

- **Default apps**: edit `config/hypr/config/variables.lua` (`TERMINAL`, `BROWSER`, ...).
- **Monitors**: set `MONITOR1..3` in `variables.lua` and the layout in `config/hypr/config/monitors.lua` (`hyprctl monitors` lists names).
- **Without UWSM**: set `launchPrefix = ""` in `binds.lua` and drop the `uwsm app --` prefix in `autostart.lua`.
- **Dolphin**: the toolbar defaults to the left only when Dolphin has no saved layout. If it stays on top, right-click it and pick *Orientation → Left*. Change transparency with `reduce_window_opacity` in `Kvantum/KvMojave#/KvMojave#.kvconfig` (dark) or `Kvantum/KvMojaveLight#/KvMojaveLight#.kvconfig` (light); `sync-glass-colors.sh` swaps `kvantum.kvconfig` automatically on dark/light toggle.
- **GTK Liquid Glass**: `install.sh` links `gtk-3.0/glass*.css` and `gtk-4.0/glass*.css`. Ensure `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` include `@import url("glass.css");` after `@import url("noctalia.css");` so GTK3/GTK4 apps pick up translucent surfaces while `sync-glass-colors.sh` swaps `glass-dark.css` / `glass-light.css` automatically.
- **Generated theme files**: `hypr/noctalia.lua`, `kitty/themes/noctalia.conf`, `alacritty/themes/noctalia.toml` and `btop/themes/noctalia.theme` are snapshots. Noctalia rewrites them when the wallpaper changes, so they show up as changes in git.
- **Suspend on idle**: the idle action in `noctalia/config.toml` reads `/sys/class/power_supply/ADP1/online`. Change `ADP1` to match your laptop, or remove the action.
- **Lock screen / desktop widgets**: `[lockscreen_widgets]` and `[desktop_widgets]` in `noctalia/config.toml` are laid out for `eDP-1` (1280x720) and `HDMI-A-2` (3840x2160). Change `output`, `cx`/`cy` and box sizes to match your monitors. A `[lockscreen_widgets]` block in `~/.local/state/noctalia/settings.toml` (written by the Settings editor) overrides this one.

## Credits

- [Hyprland](https://hyprland.org)
- [Noctalia](https://github.com/noctalia-dev/noctalia)
- [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia), the base for the Hyprland config

## License

Original work in this repo (install script, auto-PiP, Desk Clock plugin, hooks, scripts) is released under the [MIT License](LICENSE). Files based on [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia) keep that project's license (GPL, as packaged by CachyOS).
