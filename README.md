# tonal-dots

Hyprland 0.57 (Lua config) + [Noctalia](https://github.com/noctalia-dev/noctalia) v5 shell, themed with Material 3 *tonal spot* colors generated from the wallpaper.

![Desktop](assets/screenshots/9-final.png)

## Features

- **Modular Lua Hyprland config**: one file per concern under `config/hypr/config/`, all loaded from `hyprland.lua`.
- **Auto picture-in-picture**: when you leave a workspace with a playing video, it shrinks into a pinned PiP window that follows you, and goes back when you return. Firefox and Zen Browser use their own PiP; everything else is shrunk and pinned (and automatically pauses PiP when entering the `gaming` workspace). The PiP is large on empty workspaces and small on busy ones, adjusting live. Press <kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>P</kbd> to pin/return, <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>P</kbd> to swap between centered and bottom-right corner placement, <kbd>SUPER</kbd> + <kbd>CTRL</kbd> + <kbd>P</kbd> to cycle small/medium/large size, and <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>M</kbd> to mute/unmute PiP audio.
- **Dual-Mode Liquid Glass windows & subtle cinematic depth**: opt-in Hyprland 0.57 `acrylic` frosted refraction blur (`bulb = 74`, `refraction = 30`/`28`, 3-pass `size = 8`, `clarity = 0.08` so background text never ghosts through panels) with 24px squircle corners (`rounding_power = 3.0`), specular bevel borders + `decoration:glow` inner edge glow (`range = 11`), soft downward elevation shadows (`range = 22`, `offset = {0, 6}`), gentle `dim_inactive` (`dim_strength = 0.06`), and a dynamic M3 tonal glass pill **groupbar** (`Adwaita Sans`, blurred frosted pills synced for Dark/Light modes). Automatic Light (**Milky Frosted Glass**) ↔ Dark (**Smoked Crystal Glass**) switching via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>T</kbd> (`theme_mode_changed` + `colors_changed` hooks syncing Hyprland, GTK3/GTK4 `glass-{dark,light}.css` with specular sheens, translucent pill scrollbars, tonal focus rings and smooth transitions, Kvantum `KvMojave#`/`KvMojaveLight#`, and terminals) keeps Liquid Glass on native-translucent surfaces while global opacity stays `1.0` and heavy apps stay opaque with `no_blur` and `no_glow`. Includes flicker-free `kawase` + glow bypass in Gaming Mode (even when transitioning out of Eco Mode) and a toggle in Quick Hub (`SUPER + O`).
- **Per-layer Noctalia animations & 4 persisted Look Presets**: VFR-safe, zero-daemon Hyprland motion leaves (`windowsMove`, `layersIn`/`Out`, `fadeLayersIn`/`Out`, `border`, `fadeGlow`, `fadeDim`, `fadeShadow`, `zoomFactor`) with per-namespace Noctalia `layer_rule` styles (panels/launcher `popin 92%`, notifications `slide top`, OSD `popin 88%`, dock `slide bottom`, bar `slide top`) and fast `ecoSnap` equivalents in Eco Mode. Switch between four persisted Look Presets (`~/.local/state/noctalia/look-preset`) via Quick Hub or <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>G</kbd>: **Liquid Crystal**, **Editorial Air**, **Focus Zen** (keeping the top bar visible), and **Minimal Ink**. Eco and Gaming bypasses override blur/glow/shadow/dim without mutating the saved preset.
- **Smart auto-hide floating glass Dock**: Noctalia native `[dock]` positioned at the bottom with `smart_auto_hide = true`, frosted glass translucency (`background_opacity = 0.62`, `radius = 18`), icon magnification, pinned essentials plus running apps, and zero extra daemons. Toggle via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>D</kbd> or manage it (toggle, pin any installed app, unpin, reorder, or reset defaults) via Quick Hub (<kbd>SUPER</kbd> + <kbd>O</kbd> → **Dock**), in addition to right-clicking dock icons or Noctalia Settings (<kbd>SUPER</kbd> + <kbd>Z</kbd>).
- **Floating Glass Islands bar & full floating Noctalia panels**: transparent top bar strip with detached frosted glass capsule islands (`outline_variant` borders, `capsule_opacity = 0.62`, zero outer border/shadow), auto-hiding `privacy` indicator and `output_volume` scroll pill, rounded screen corners, centered floating glass **Control Center** (compact sidebar, weather tab hidden / `show_location = false`), clean **Launcher** (no striped row backgrounds, `fetch_exchange_rates = false`, pinned apps + app actions), floating Wallpaper/Session pickers, MRU window switcher, bordered glass notifications/OSD (`max_visible = 4`), `Adwaita Sans` lockscreen widgets, hot corners (bottom-left window switcher, bottom-right control center), dual-monitor focused-output OSD/notifications, auto-DND on lockscreen, relaxed idle monitor polling (`gpu`/`disk`/`network`), and satty for screenshots (`remember_last_region = true`)/window capture/screen annotation.
- **Editorial Display Desk Clock & Vertical Media Rail** (`andiakbar/deskclock`): multi-monitor desktop clock (`eDP-1` and `HDMI-A-2`) with open `Adwaita Sans` numerals, optically centered tonal accent colon dots, frosted glass pill chips for the date (`Saturday · 19 December`), clickable per-app unread notification badges (auto-cleared on window focus via Hyprland `window.active`, click-to-jump to the app or notifications panel, and full clear on `SUPER + A`), and Pomodoro countdown. When media plays, a dedicated **Right-Edge Floating Glass Vertical Media Rail** (`[bar.media_rail]`, `smart_auto_hide = true`, `reserve_space = false`, `slide right` animation, zero-polling) glides in on the right edge with rounded album art, rotated 90° editorial spine track title, and previous/play-pause/next transport pills fed by `mpris-playing.sh`—keeping the top bar's centered workspaces completely uncrowded and vanishing when nothing plays. A zero-polling contextual status pill (`deskclock_status`) synced via Noctalia/Hyprland hooks (`sync-status.sh` + `deskclock.lua`) shows Gaming Mode, DND, Caffeine, 48Hz, Power Profile, plus clickable Scratchpad and Auto-PiP badges. The bar's left side swaps per-monitor between an `Adwaita Sans` clock and semantic heat/load-tinted CPU/Temp/RAM stats (with diff-checked rendering and lockscreen polling pause via `session_locked`/`session_unlocked`), while desktop widgets auto-hide only when opaque tiled/fullscreen windows cover all monitors (keeping the visualizer visible behind translucent glass apps), driven natively by Hyprland Lua events (`config/hypr/config/deskclock.lua`) with bounded stationary float-watcher backoff, logical-size rect scaling, native workspace urgency alerts (`window.urgent`), zero `socat`, and minute-aligned clock ticks.
- **Live M3 Neovim `tonal` colorscheme**: transparent by default (`vim.g.tonal_transparent`) so Acrylic glass shows through, with tonal ramps and contrast-checked highlights generated by `sync-glass-colors.sh` into `~/.local/state/noctalia/nvim-palette.lua` (zero daemons). Running Neovim instances live-reload via `SIGUSR1` on wallpaper or dark/light mode changes.
- **Wallpaper-driven colors & organic translucent audio visualizer**: Noctalia generates matching themes for Hyprland, kitty, alacritty, btop and Neovim (`tonal`), and automatically syncs the mirrored wave audio visualizer (`show_wave = true`, `show_when_idle = false`, translucent `4d`/`40` tonal fills) via `colors_changed` hook.
- **Workspace / Layout Presets**: zero-daemon per-workspace layout engine (`config/hypr/config/presets.lua`, persisted in `~/.local/state/noctalia/workspace-presets.json`) openable via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>L</kbd> or Quick Hub. Captures mapped windows on the active workspace (relative monitor geometry, tiled/floating/fullscreen state, and sanitized launch commands via `/proc/<pid>/cmdline` + `.desktop` fallback), then restores onto the current or saved workspace by reusing already-open apps and launching missing ones on demand via `uwsm app --` with a short-lived auto-cleaning hook (zero timers or hooks at idle).
- **Adaptive power, Eco Mode & Auto Gaming Mode**: `power-profile.sh` runs on startup and Noctalia battery hooks to keep `balanced` across AC (including USB-C PD) and battery above 20%, automatically switching to `power-saver` via `battery-threshold.sh` when discharging at `<= 20%` (and restoring `balanced` above 20%). Conservative **Eco Mode** activates automatically on `power-saver` (`<= 20%`) or manually via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>E</kbd> / Quick Hub — dynamically probing `eDP-1`'s available lower refresh mode while saving and restoring exact resolution, position, scale, transform, and refresh rate across reloads/exit, switching blur `Acrylic → Kawase`, turning off glow & shadows, pausing desktop widgets/visualizer, and relaxing bar stats polling (`4s → 6s`). Entering the `gaming` workspace (or toggling via Quick Hub) enables DND + Caffeine, hides desktop widgets, and raises the power profile (`performance` on AC, `balanced` on battery), restoring everything cleanly on exit without widget flicker or Eco Mode races.
- **Zero-daemon Quick Hub** (`SUPER + O`), **Per-App Audio Mixer** & **Ephemeral OSD**: powered by `noctalia dmenu` with zero-fork local config/`rfkill` reads, mtime-cached `.desktop` app lookups, and parallelized status probing (showing live battery % & wattage, dynamic `eDP-1` refresh-rate toggle preserving resolution/position/scale, Eco Mode, Focus Mode bar toggle, Gaming Mode, Liquid Glass, Look Preset submenu, Dock toggle, Workspace Presets, DND, Caffeine, Night Light + Warmth presets, Theme Mode, Color Scheme, Wi-Fi, Bluetooth), Monitor Layout, Wallpaper (next/random/previous/picker), Bluetooth Device connect/disconnect, Color Scheme switcher, audio output/input (mic) switching, a **Per-App Audio Mixer** (per-stream mute/volume via `pactl`), Screen OCR, Focus / Pomodoro Timer controls, Clear Clipboard, Reload & Sync, and a cached live keybind cheatsheet read from Hyprland's native bind descriptions (also openable directly via `SUPER + /`). Routine mode/display/palette/preset/PiP-mute toggles report via `noctalia msg osd-show` so notification history stays clean.
- **Instant Screen OCR** (<kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>O</kbd> / Quick Hub): zero-daemon `slurp` + `grim` + `tesseract` + `wl-copy` region capture straight to the clipboard with OSD feedback.
- **Zero-Daemon Focus / Pomodoro Timer** (<kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>F</kbd> / Quick Hub): countdown shown in the bar status pill and Desk Clock with zero CPU usage when idle.
- **Glass Dolphin & lean background footprint**: translucent Kvantum themes (`KvMojave#` in dark mode, `KvMojaveLight#` in light mode, auto-switched by Noctalia hooks) blurred by Hyprland with a vertical icon-only toolbar on the left, `qtengine` Qt theming via `uwsm/env`, and an XDG autostart mask (`config/autostart/print-applet.desktop`) to avoid idle background RAM.
- **Install Doctor** (`./install.sh --doctor`): verifies symlinks, local dynamic seeds, GTK3/GTK4 `glass.css` imports, script executable permissions, `presets.lua` syntax, core desktop session idle RAM budget (`< 1.2 GiB` / `1228 MiB`), and required/optional dependencies with `[OK]` / `[WARN]` / `[FAIL]` reporting.
- Battery threshold alerts (`20%` / `10%` / `5%` discharging and `100%` full), fast fish + minimal editorial starship prompt (cached init scripts, subtle `·` separators, `❯` glyph, ≤15ms latency), cohesive terminals (kitty rounded pill powerline tabs, aligned foot/alacritty/kitty padding & glass alpha), minimalist tonal fastfetch card (hairline rules + `circle` swatches), lean btop config.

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
| Shell | `noctalia` (>= 5.4), `dbus` (`dbus-monitor`, for the Desk Clock plugin) |
| Auto-PiP | `systemd` (`busctl`) |
| Utilities | `satty`, `hyprpicker`, `libnotify` (`notify-send`), `jq`, `python3`, `libpulse` (`pactl`), `power-profiles-daemon` (`powerprofilesctl`) |
| Screen OCR | `tesseract`, `grim`, `slurp`, `wl-clipboard` (`wl-copy`) |
| Terminal / CLI | `kitty`, `foot`, `alacritty`, `fish`, `starship`, `fzf`, `fd`, `zoxide`, `direnv`, `btop`, `neovim`, `fastfetch` |
| Fonts | `ttf-jetbrains-mono-nerd`, Adwaita Sans (`adwaita-fonts`) |
| Qt style | `kvantum`, `qtengine` (`QT_QPA_PLATFORMTHEME=qtengine` in `uwsm/env`) |
| Default apps (editable) | `dolphin`, `firefox`, `gnome-text-editor`, `gnome-calculator` |

## Install

```sh
git clone https://github.com/andiakbararyaputra/tonal-dots.git ~/tonal-dots
cd ~/tonal-dots
./install.sh --dry-run   # preview
./install.sh             # install everything
./install.sh --doctor    # verify symlinks, seeds, GTK imports, scripts, and deps
```

`install.sh` symlinks static configs into `~/.config` (and the plugin into `~/.local/share/noctalia/plugins`), while seeding runtime-generated files (`noctalia.lua`, `glass.css`, `kvantum.kvconfig`, terminal theme snapshots) as local copies so wallpaper and dark/light changes keep your git working tree clean. Anything already there is moved to `~/.config/tonal-dots-backup-<timestamp>/`. It never uses sudo or installs packages.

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
│   │   ├── config/        # animations, autopip, deskclock, ecomode, gamemode, glass, presets, ...
│   │   └── scripts/       # mpris-playing.sh, quick-hub.sh
│   ├── noctalia/          # config.toml + hooks/
│   ├── autostart/         # print-applet.desktop mask
│   ├── kitty/ foot/ alacritty/
│   ├── fish/ starship.toml
│   ├── btop/ fastfetch/
│   ├── nvim/              # colors/tonal.lua (live M3 colorscheme)
│   ├── uwsm/              # session env (qtengine, Wayland backends)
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
| `SUPER + G` / `SUPER + SHIFT + G` / `SUPER + ALT + Left/Right` | Window groups (toggle, lock, cycle tabs) |
| `SUPER + R` | Keyboard resize submap (Arrows / `hjkl`, `Esc`/`Enter` to exit) |
| `SUPER + Arrows` | Move focus |
| `SUPER + SHIFT + Arrows` | Move window |
| `SUPER + 1..0` | Go to workspace |
| `SUPER + SHIFT + 1..0` | Move window to workspace |
| `SUPER + CTRL + Left/Right` | Previous / next workspace |
| `SUPER + CTRL + Down` | Next empty workspace |
| `SUPER + S` / `SUPER + SHIFT + S` | Toggle scratchpad / move window there |
| `SUPER + ALT + L` | Workspace layout presets (save / restore / manage) |
| `SUPER + SHIFT + P` / `SUPER + ALT + P` | Toggle auto-PiP (or return) / toggle PiP center ↔ corner |
| `SUPER + CTRL + P` / `SUPER + ALT + M` | Cycle PiP size (small/med/large) / mute PiP audio |
| `SUPER + Tab` / `ALT + Tab` | Window switcher / cycle windows |
| `SUPER + O` | Quick Hub (toggles, audio sink, keybind cheatsheet) |
| `SUPER + /` | Keybind cheatsheet |
| `SUPER + X` | Control center |
| `SUPER + A` | Notifications |
| `SUPER + V` | Clipboard history |
| `SUPER + SHIFT + B` / `C` / `N` | Cycle power profile / toggle caffeine / toggle DND |
| `SUPER + ALT + N` / `T` | Toggle night light / toggle dark & light theme |
| `SUPER + ALT + G` | Cycle Look Preset (Liquid Crystal / Editorial Air / Focus Zen / Minimal Ink) |
| `SUPER + ALT + D` | Toggle floating glass dock |
| `SUPER + ALT + E` | Toggle Eco Mode |
| `SUPER + ALT + F` | Start / pause Focus Timer |
| `SUPER + SHIFT + O` | Screen OCR region to clipboard |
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
- **Dolphin**: the toolbar defaults to the left only when Dolphin has no saved layout. If it stays on top, right-click it and pick *Orientation → Left*. Change transparency with `reduce_window_opacity` in `Kvantum/KvMojave#/KvMojave#.kvconfig` (dark) or `Kvantum/KvMojaveLight#/KvMojaveLight#.kvconfig` (light); `sync-glass-colors.sh` swaps `~/.config/Kvantum/kvantum.kvconfig` automatically on dark/light toggle.
- **GTK Liquid Glass**: `install.sh` links `gtk-3.0/glass-{dark,light}.css` and `gtk-4.0/glass-{dark,light}.css` and seeds `glass.css` locally. Ensure `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` include `@import url("glass.css");` after `@import url("noctalia.css");` so GTK3/GTK4 apps pick up translucent surfaces while `sync-glass-colors.sh` swaps `glass-dark.css` / `glass-light.css` automatically.
- **Generated theme files & clean git**: `hypr/noctalia.lua`, `kitty/themes/noctalia.conf`, `alacritty/themes/noctalia.toml`, `btop/themes/noctalia.theme`, `Kvantum/kvantum.kvconfig`, and `gtk-{3,4}.0/glass.css` are seeded locally by `install.sh`, while Foot/Alacritty mode flags, the active Look Preset (`look-preset`), saved Workspace Presets (`workspace-presets.json`), and the live Neovim palette (`nvim-palette.lua` for `config/nvim/colors/tonal.lua`) live in `~/.local/state/noctalia/`. Noctalia and Hyprland update those local files without dirtying git.
- **Suspend on idle**: the idle action in `noctalia/config.toml` checks Mains `online` and Battery `Charging`/`Full` status under `/sys/class/power_supply/*` before suspending.
- **Lock screen / desktop widgets**: `[lockscreen_widgets]` and `[desktop_widgets]` in `noctalia/config.toml` are laid out for `eDP-1` (1280x720) and `HDMI-A-2` (3840x2160). Change `output`, `cx`/`cy` and box sizes to match your monitors. A `[lockscreen_widgets]` block in `~/.local/state/noctalia/settings.toml` (written by the Settings editor) overrides this one.

## Credits

- [Hyprland](https://hyprland.org)
- [Noctalia](https://github.com/noctalia-dev/noctalia)
- [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia), the base for the Hyprland config

## License

Original work in this repo (install script, auto-PiP, Desk Clock plugin, hooks, scripts) is released under the [MIT License](LICENSE). Files based on [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia) keep that project's license (GPL, as packaged by CachyOS).
