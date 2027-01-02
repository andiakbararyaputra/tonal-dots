# tonal-dots

Hyprland 0.57 (Lua config) + [Noctalia](https://github.com/noctalia-dev/noctalia) v5 shell, themed with Material 3 *tonal spot* colors generated from the wallpaper.

![Desktop](assets/screenshots/9-final.png)

## Features

- **Modular Lua Hyprland config**: one file per concern under `config/hypr/config/`, all loaded from `hyprland.lua`.
- **Auto picture-in-picture**: when you leave a workspace with a playing video, it shrinks into a pinned PiP window that follows you, and goes back when you return. Firefox and Zen Browser use their own PiP; everything else is shrunk and pinned (and automatically pauses PiP when entering the `gaming` workspace). The PiP is large on empty workspaces and small on busy ones, adjusting live. Press <kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>P</kbd> to pin/return, <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>P</kbd> to swap between centered and bottom-right corner placement, <kbd>SUPER</kbd> + <kbd>CTRL</kbd> + <kbd>P</kbd> to cycle small/medium/large size, and <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>M</kbd> to mute/unmute PiP audio.
- **Dual-Mode Liquid Glass windows & subtle cinematic depth**: opt-in Hyprland 0.57 2-pass `xray` `acrylic` frosted refraction blur (`render.cm_enabled = false`, `bulb = 74`, `refraction = 32`/`28`, `clarity = 0.06` so background text never ghosts through panels) with 22px squircle corners (`rounding_power = 3.0`), primary+secondary 45° specular bevel borders + `decoration:glow` inner edge glow (`range = 14`), soft `18px` downward elevation shadows, gentle `dim_inactive` (`dim_strength = 0.07`), and a dynamic M3 tonal glass pill **groupbar** (`Adwaita Sans`, blurred frosted pills synced for Dark/Light modes). Automatic Light (**Milky Frosted Glass**) ↔ Dark (**Smoked Crystal Glass**) switching via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>T</kbd> (`theme_mode_changed` + `colors_changed` hooks syncing Hyprland, GTK3/GTK4 `glass-{dark,light}.css` with 20px cards/popovers, elevated specular bevels, translucent pill scrollbars, tonal focus halos and smooth `160ms` transitions, Kvantum `KvMojave#`/`KvMojaveLight#`, and terminals) keeps Liquid Glass and full rim glow on terminals and native-translucent glass apps while global opacity stays `1.0` and fast-repainting opaque daily work apps (browsers, IDEs, editors) stay crisp with `no_blur` and `no_glow` while keeping their 45° specular borders (`no_glow` also applied to media players, PiP, Zoom, and gaming). Includes flicker-free `kawase` + glow bypass in Gaming Mode (even when transitioning out of Eco Mode) and a toggle in Quick Hub (`SUPER + O`).
- **Per-layer Noctalia animations & 4 persisted Look Presets**: VFR-safe, zero-daemon Hyprland motion leaves (`windowsMove`, `layersIn`/`Out`, `fadeLayersIn`/`Out`, `border`, `fadeGlow`, `fadeDim`, `fadeShadow`, `zoomFactor`) with per-namespace Noctalia `layer_rule` styles (panels/launcher `popin 92%`, notifications `slide top`, OSD `popin 88%`, dock `slide bottom`, bar `slide top`) and fast `ecoSnap` equivalents in Eco Mode. Switch between four persisted Look Presets (`~/.local/state/noctalia/look-preset`) via Quick Hub or <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>G</kbd>: **Liquid Crystal**, **Editorial Air**, **Focus Zen** (keeping the top bar visible), and **Minimal Ink**. Eco and Gaming bypasses override blur/glow/shadow/dim without mutating the saved preset.
- **Smart auto-hide floating glass Dock**: Noctalia native `[dock]` positioned at the bottom with `smart_auto_hide = true`, uniform crisp frosted glass elevation (`background_opacity = 0.68`, `radius = 22`, outer shadow + `icon_shadow = true`), `1.28×` icon magnification, pinned essentials plus running apps, and zero extra daemons. Toggle via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>D</kbd> or manage it (toggle, pin any installed app, unpin, reorder, or reset defaults) via Quick Hub (<kbd>SUPER</kbd> + <kbd>O</kbd> → **Dock**), in addition to right-clicking dock icons or Noctalia Settings (<kbd>SUPER</kbd> + <kbd>Z</kbd>).
- **Elevated Pill Islands bar & full floating Noctalia panels**: transparent top bar strip with shadowed detached frosted glass capsule islands (`outline_variant` borders, `capsule_opacity = 0.68`, `radius = 18`), unified right utility cluster (`privacy`, `notifications`, `output_volume`, `network`, `battery`), `20px` rounded screen corners, deeper backdrop blur (`blur_intensity = 0.74`, `tint_intensity = 0.38`), centered floating glass **Control Center** (compact sidebar, weather tab hidden / `show_location = false`), clean `640px` top-search **Launcher** (no striped row backgrounds, `fetch_exchange_rates = false`, pinned apps + app actions), floating Wallpaper/Session pickers, MRU window switcher, bordered glass notifications/OSD (`background_opacity = 0.74`, `max_visible = 4`), `Adwaita Sans` lockscreen widgets, hot corners (bottom-left window switcher, bottom-right control center), dual-monitor focused-output OSD/notifications, auto-DND on lockscreen, trimmed clipboard history (`25`), plugin `auto_update = "none"`, relaxed idle monitor polling (`cpu` 6s, `memory` 8s, `gpu`/`disk`/`network`), and satty for screenshots (`remember_last_region = true`)/window capture/screen annotation.
- **Centered Glass Timepiece Plaque Desk Clock & Vertical Media Rail** (`andiakbar/deskclock`): multi-monitor desktop clock (`eDP-1` and `HDMI-A-2`) framed in a softly bordered translucent Spatial Glass plaque (`radius = 28` rim) with a top tonal accent date pill (`Saturday · 19 December`), bold `Adwaita Sans` numerals, optically centered tonal accent colon dots, clickable per-app unread notification badges (auto-cleared on window focus via Hyprland `window.active`, click-to-jump to the app or notifications panel, and full clear on `SUPER + A`), and a multi-stage Pomodoro countdown (`25m` Focus / `5m` Short Break / `15m` every 4th Long Break with Auto-DND restored on Break/stop and a zero-wakeup confirmation wait before starting the next Focus round). When media plays, a dedicated **Right-Edge Elevated Pill Vertical Media Rail** (`[bar.media_rail]`, shadowed `capsule_opacity = 0.68`, `radius = 20`, `smart_auto_hide = true`, `reserve_space = false`, `slide right` animation, zero-polling when idle) glides in on the right edge with rounded album art, rotated 90° editorial spine track title, previous/play-pause/next transport pills, a zero-fork vertical M3 progress pill interpolated in Luau from MPRIS `Position`/`mpris:length`/`Seeked` events (`mpris-playing.sh`), scroll-to-volume control, click-to-focus player app, and right-click to open Control Center—keeping the top bar's centered workspaces completely uncrowded and vanishing when nothing plays. A zero-polling contextual status pill (`deskclock_status`) synced via Noctalia/Hyprland hooks (`sync-status.sh` + `deskclock.lua`) shows the active submap pill (`Marks`/`Resize`), live clickable `REC MM:SS` recording pill, Pomodoro status, Gaming Mode, DND, Caffeine, 48Hz, Power Profile, plus expanded clickable `term`, `notes`, `pin`, `scratch`, and `pip` badges separated by hairline dividers. The bar's left side achieves a true 0-wakeup covered top bar (no secondary CPU pill while working in apps, swapping per-monitor between an editorial two-part `Adwaita Sans` clock with minute-aligned ticks when covered and dot-separated semantic heat/load-tinted CPU/Temp/RAM stats at `6s` / `10s` Eco when uncovered—right-click uncovered stats to launch floating `btop`—with diff-checked rendering and lockscreen polling pause via `session_locked`/`session_unlocked`), while desktop widgets auto-hide only when opaque tiled/fullscreen windows cover all monitors (keeping the visualizer visible behind translucent glass apps), driven natively by Hyprland Lua events (`config/hypr/config/deskclock.lua`) with bounded stationary float-watcher backoff, logical-size rect scaling, native workspace urgency alerts (`window.urgent`), and zero `socat`.
- **Drop-down Liquid Glass Scratchpads, Pin, Smart-Float & Window Marks** (`config/hypr/config/workflows.lua`): zero-daemon, lazy-spawned drop-down Quake terminal (<kbd>SUPER</kbd> + <kbd>`</kbd>, `special:term`) and Quick Notes overlay (<kbd>SUPER</kbd> + <kbd>N</kbd>, `special:notes`, Neovim backed by `$XDG_DOCUMENTS_DIR/Notes/scratch.md` / `~/Dokumen/Notes/scratch.md`) with full Acrylic Liquid Glass styling; always-on-top Pin toggle (<kbd>SUPER</kbd> + <kbd>Y</kbd>, floating & centering tiled windows automatically); Smart-Float presets (<kbd>SUPER</kbd> + <kbd>CTRL</kbd> + <kbd>Space</kbd>) cycling centered monitor-relative **Compact** (`44%×50%`), **Medium** (`64%×70%`), and **Theater** (`82%×84%`) geometries below the top bar; and a **Window Marks & Run-or-Raise** submap (<kbd>SUPER</kbd> + <kbd>M</kbd>: `1`–`9` mark/jump, `SHIFT + 1`–`9` overwrite/clear, `0`/`BackSpace` clear all, `w`/`e`/`t`/`c`/`n` run-or-raise) with a live clickable top-bar submap pill.
- **Live M3 Neovim `tonal` colorscheme**: transparent by default (`vim.g.tonal_transparent`) so Acrylic glass shows through, with tonal ramps and contrast-checked highlights generated by `sync-glass-colors.sh` into `~/.local/state/noctalia/nvim-palette.lua` (zero daemons). Running Neovim instances live-reload via `SIGUSR1` on wallpaper or dark/light mode changes.
- **Wallpaper-driven colors & organic translucent audio visualizer**: Noctalia generates matching themes for Hyprland, kitty, alacritty, btop and Neovim (`tonal`), and automatically syncs the mirrored `30fps` wave audio visualizer (`spectrum_frame_rate = 30`, `show_wave = true`, `show_when_idle = false`, translucent `54`/`45` tonal fills) via `colors_changed` hook.
- **Workspace / Layout Presets**: zero-daemon per-workspace layout engine (`config/hypr/config/presets.lua`, persisted in `~/.local/state/noctalia/workspace-presets.json`) openable via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>L</kbd> or Quick Hub. Captures mapped windows on the active workspace (relative monitor geometry, tiled/floating/fullscreen state, and sanitized launch commands via `/proc/<pid>/cmdline` + `.desktop` fallback), then restores onto the current or saved workspace by reusing already-open apps and launching missing ones on demand via `uwsm app --` with a short-lived auto-cleaning hook (zero timers or hooks at idle).
- **Adaptive power, Eco Mode & Auto Gaming Mode**: `power-profile.sh` runs on startup and Noctalia battery hooks to keep `balanced`, 60Hz, and Spatial Glass across AC (including USB-C PD) and battery above 35%, automatically switching to `power-saver` via `battery-threshold.sh` when discharging at `<= 35%` (and restoring `balanced` above 35%). Conservative **Eco Mode** activates automatically on `power-saver` (`<= 35%`) or manually via <kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>E</kbd> / Quick Hub — dynamically probing `eDP-1`'s available lower refresh mode (`48Hz`) while saving and restoring exact resolution, position, scale, transform, and refresh rate across reloads/exit, switching blur `Acrylic → Kawase`, turning off glow & shadows, pausing desktop widgets/visualizer, and relaxing uncovered bar stats polling (`6s → 10s`). Entering the `gaming` workspace (or toggling via Quick Hub) enables DND + Caffeine, hides desktop widgets, and raises the power profile (`performance` on AC, `balanced` on battery), restoring everything cleanly on exit without widget flicker or Eco Mode races.
- **Zero-daemon Quick Hub** (`SUPER + O`), **Per-App Audio Mixer** & **Ephemeral OSD**: powered by `noctalia dmenu` with zero-fork local config/`rfkill` reads, mtime-cached `.desktop` app lookups, and parallelized status probing (showing live battery % & wattage, dynamic `eDP-1` refresh-rate toggle preserving resolution/position/scale, Eco Mode, Focus Mode bar toggle, Gaming Mode, Liquid Glass, Look Preset submenu, Dock toggle, Workspace Presets, on-demand `XWayland` RAM toggle, DND, Caffeine, Night Light + Warmth presets, Theme Mode, Color Scheme, Bluetooth), an `nmcli` **Wi-Fi Network Picker** (with masked floating password prompt and active Wi-Fi QR share), **Pinned Snippets** (<kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>V</kbd>, persisted in `~/.local/state/noctalia/pinned-snippets.json`, pin from clipboard or `cliphist`), **Quick Notes** submenu (open overlay, append clipboard, or one-line timestamped jotting), **QR Toolkit**, **Screen Recording** status/controls, Monitor Layout, Wallpaper (next/random/previous/picker), Bluetooth Device connect/disconnect, Color Scheme switcher, audio output/input (mic) switching, a **Per-App Audio Mixer** (per-stream mute/volume via `pactl`), Screen OCR, multi-stage Focus / Pomodoro Timer controls, Clear Clipboard, Reload & Sync, and a cached live keybind cheatsheet read from Hyprland's native bind descriptions (also openable directly via `SUPER + /`). Routine mode/display/palette/preset/PiP-mute toggles report via `noctalia msg osd-show` so notification history stays clean.
- **Instant Screen OCR, QR Toolkit & Zero-Daemon Screen Recorder**: region OCR (<kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>O</kbd>, `slurp` + `grim` + `tesseract` + `wl-copy`); QR Toolkit (<kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>Q</kbd>, `qr-tool.sh`) for screen QR scanning (`zbarimg`) with smart URL opening and `WIFI:` `nmcli` auto-connect, clipboard/custom QR generation (`qrencode` + `satty`), and active Wi-Fi QR sharing; and zero-daemon Screen Recorder (<kbd>SUPER</kbd> + <kbd>SHIFT</kbd> + <kbd>R</kbd>, `record-screen.sh`) auto-detecting `wl-screenrec`, `gpu-screen-recorder`, or `wf-recorder` with region/fullscreen and silent/desktop-audio/mic modes, saving MP4s to `$XDG_VIDEOS_DIR/Recordings` and driving the live clickable `REC MM:SS` bar pill.
- **Zero-Daemon Multi-Stage Pomodoro Timer** (<kbd>SUPER</kbd> + <kbd>ALT</kbd> + <kbd>F</kbd> / Quick Hub): `25m` Focus / `5m` Short Break / `15m` 4th Long Break cycles with automatic DND restoration and confirmation wait before the next Focus round, shown in both the bar status pill and Desk Clock with zero CPU usage when idle.
- **Glass Dolphin & lean background footprint**: translucent Kvantum themes (`KvMojave#` in dark mode, `KvMojaveLight#` in light mode, auto-switched by Noctalia hooks) blurred by Hyprland with a vertical icon-only toolbar on the left, `qtengine` Qt theming plus `NO_AT_BRIDGE=1` / `QT_LINUX_ACCESSIBILITY_ALWAYS_ON=0` via `uwsm/env`, and XDG autostart masks (`print-applet`, `limine-snapper-notify`, `at-spi-dbus-bus`) to avoid idle background RAM.
- **Install Doctor** (`./install.sh --doctor`): verifies symlinks, local dynamic seeds, GTK3/GTK4 `glass.css` imports, script executable permissions (including `kitty/scrollback-pager.sh` and `local/bin/tonal`), Lua syntax across all Hyprland Lua files (`hyprland.lua` + `config/*.lua`), core desktop session idle RAM budget (`< 1.2 GiB` / `1228 MiB`), and required/optional dependencies (including grouped screen-recorder detection) with `[OK]` / `[WARN]` / `[FAIL]` reporting.
- **Standalone `tonal` CLI, fast Fish & cohesive terminals**: zero-daemon `tonal` CLI (`~/.local/bin/tonal` with Fish Tab completions and `tn`/`tns`/`tnn` abbreviations) controlling `status`, `theme`, `look`, modes (`eco`/`game`/`dnd`/`caffeine`/`nightlight`), `pomo`, `preset`, `qr`, `ocr`, `rec`, `notes`, `snippet`, `wifi`, `reload`, and `doctor`; autoloaded zero-startup-cost Fish helpers (`frg`/`Ctrl+G` live ripgrep+fzf, `fgl`/`Alt+G` git log viewer, `fgb`, `fkill`, `extract`, `mkcd`, `tmp`, `cb`) keeping Fish startup `<= 15ms`; refined zero-fork Starship prompt (cached init scripts, `[env_var.DIRENV_DIR]` & `[shlvl]` indicators, subtle `·` separators, `❯` glyph, `<= 15ms` render); cohesive terminals (unified `0.72` smoked crystal glass across kitty, foot, and Noctalia-themed alacritty with aligned `20×16` padding, `JetBrainsMono Nerd Font 11pt`, static beam cursor, aligned `Ctrl+=` / `Ctrl+-` / `Ctrl+0` font zoom across all three, rounded pill powerline kitty tabs, read-only Neovim scrollback pager on `Ctrl+Shift+H` / `Ctrl+Shift+G`, and `Ctrl+Shift+P` hints chords `u`/`f`/`p`/`y`/`l`/`h`); expanded rounded tonal Fastfetch card (with `terminal` & `display` modules, Unicode box frame, and `circle` swatches); battery threshold alerts (`20%` / `10%` / `5%` discharging and `100%` full); and lean btop config.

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
| Utilities | `satty`, `hyprpicker`, `libnotify` (`notify-send`), `jq`, `python3`, `libpulse` (`pactl`), `power-profiles-daemon` (`powerprofilesctl`), `networkmanager` (`nmcli`), `cliphist` |
| Screen OCR & QR | `tesseract`, `grim`, `slurp`, `wl-clipboard` (`wl-copy`, `wl-paste`), `qrencode`, `zbar` (`zbarimg`) |
| Screen recording (optional) | `wl-screenrec` (or `gpu-screen-recorder`, `wf-recorder`) |
| Terminal / CLI | `kitty`, `foot`, `alacritty`, `fish`, `starship`, `fzf`, `fd`, `ripgrep`, `bat`, `zoxide`, `direnv`, `btop`, `neovim`, `fastfetch` |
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

`install.sh` symlinks static configs into `~/.config`, the `tonal` CLI into `~/.local/bin/tonal`, and the plugin into `~/.local/share/noctalia/plugins`, while seeding runtime-generated files (`noctalia.lua`, `glass.css`, `kvantum.kvconfig`, terminal theme snapshots) as local copies so wallpaper and dark/light changes keep your git working tree clean. Anything already there is moved to `~/.config/tonal-dots-backup-<timestamp>/`. It never uses sudo or installs packages.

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
│   │   ├── config/        # animations, autopip, deskclock, ecomode, gamemode, glass, presets, workflows.lua, ...
│   │   └── scripts/       # mpris-playing.sh, ocr-region.sh, qr-tool.sh, quick-hub.sh, record-screen.sh
│   ├── noctalia/          # config.toml + hooks/
│   ├── autostart/         # print-applet, limine-snapper-notify & at-spi-dbus-bus masks
│   ├── kitty/             # kitty.conf, scrollback-pager.sh
│   ├── foot/ alacritty/
│   ├── fish/              # config.fish, conf.d/, functions/, completions/
│   ├── starship.toml
│   ├── btop/ fastfetch/
│   ├── nvim/              # colors/tonal.lua (live M3 colorscheme)
│   ├── uwsm/              # session env (qtengine, Wayland backends)
│   ├── gtk-3.0/ gtk-4.0/  # glass.css selector + glass-{dark,light}.css layered over Noctalia
│   └── Kvantum/           # translucent KvMojave# (dark), KvMojaveLight# (light), and KvArcDark# themes
├── local/
│   ├── bin/tonal          # standalone desktop & workflow CLI
│   └── share/
│       ├── kxmlgui5/dolphin/           # Dolphin toolbar layout
│       └── noctalia/plugins/deskclock/ # Desk Clock, status pill & Media Rail plugin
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
| `SUPER + CTRL + Space` | Cycle smart-float size (Compact / Medium / Theater) |
| `SUPER + Y` | Pin / unpin floating window (always on top) |
| `SUPER + J` | Toggle split |
| `SUPER + G` / `SUPER + SHIFT + G` / `SUPER + ALT + Left/Right` | Window groups (toggle, lock, cycle tabs) |
| `SUPER + M` | Window marks & run-or-raise submap (`1`–`9`, `SHIFT+1`–`9`, `0`/`BackSpace`, `w`/`e`/`t`/`c`/`n`) |
| `SUPER + R` | Keyboard resize submap (Arrows / `hjkl`, `Esc`/`Enter` to exit) |
| `SUPER + Arrows` | Move focus |
| `SUPER + SHIFT + Arrows` | Move window |
| `SUPER + 1..0` | Go to workspace |
| `SUPER + SHIFT + 1..0` | Move window to workspace |
| `SUPER + CTRL + Left/Right` | Previous / next workspace |
| `SUPER + CTRL + Down` | Next empty workspace |
| `SUPER + grave` / `SUPER + N` | Drop-down Quake terminal (`special:term`) / Quick Notes (`special:notes`) |
| `SUPER + S` / `SUPER + SHIFT + S` | Toggle scratchpad / move window there |
| `SUPER + ALT + L` | Workspace layout presets (save / restore / manage) |
| `SUPER + SHIFT + P` / `SUPER + ALT + P` | Toggle auto-PiP (or return) / toggle PiP center ↔ corner |
| `SUPER + CTRL + P` / `SUPER + ALT + M` | Cycle PiP size (small/med/large) / mute PiP audio |
| `SUPER + Tab` / `ALT + Tab` | Window switcher / cycle windows |
| `SUPER + O` | Quick Hub (toggles, Wi-Fi, snippets, notes, QR, recorder, audio mixer, keybinds) |
| `SUPER + /` | Keybind cheatsheet |
| `SUPER + X` | Control center |
| `SUPER + A` | Notifications |
| `SUPER + V` / `SUPER + SHIFT + V` | Clipboard history / Pinned clipboard snippets |
| `SUPER + SHIFT + B` / `C` / `N` | Cycle power profile / toggle caffeine / toggle DND |
| `SUPER + ALT + N` / `T` | Toggle night light / toggle dark & light theme |
| `SUPER + ALT + G` | Cycle Look Preset (Liquid Crystal / Editorial Air / Focus Zen / Minimal Ink) |
| `SUPER + ALT + D` | Toggle floating glass dock |
| `SUPER + ALT + E` | Toggle Eco Mode |
| `SUPER + ALT + F` | Start / pause / confirm Focus Pomodoro cycle |
| `SUPER + SHIFT + O` | Screen OCR region to clipboard |
| `SUPER + SHIFT + Q` | QR code toolkit (scan / clipboard / Wi-Fi) |
| `SUPER + SHIFT + R` | Start / stop screen recording |
| `SUPER + SHIFT + W` | Wallpaper picker |
| `SUPER + Z` | Noctalia settings |
| `SUPER + L` | Lock |
| `SUPER + ALT + C` | Session menu |
| `Print` / `SUPER + Print` | Region / fullscreen screenshot |
| `SUPER + ALT + Print` / `SUPER + SHIFT + Print` | Window screenshot / screen annotate |
| `SUPER + P` | Color picker |
| `SUPER + Plus` / `Minus` | Zoom in / out |
| `CTRL + SHIFT + Escape` | btop |

### Terminal & Shell Shortcuts

| Keys | Scope & Action |
| --- | --- |
| `Ctrl + G` / `Alt + G` | Fish: live `frg` ripgrep search / `fgl` interactive git log |
| `Ctrl + Shift + H` / `G` | Kitty: Neovim read-only scrollback pager / last command output |
| `Ctrl + Shift + P` → `u`/`f`/`p`/`y`/`l`/`h` | Kitty hints: open URL / open `file:line` in Neovim / insert path / copy path / copy line / copy hash |
| `Ctrl + =` / `Ctrl + -` / `Ctrl + 0` | Kitty, Foot & Alacritty: font zoom in / out / reset |

## Customization

- **Default apps**: edit `config/hypr/config/variables.lua` (`TERMINAL`, `BROWSER`, ...).
- **Monitors**: set `MONITOR1..3` in `variables.lua` and the layout in `config/hypr/config/monitors.lua` (`hyprctl monitors` lists names).
- **Without UWSM**: set `launchPrefix = ""` in `binds.lua` and drop the `uwsm app --` prefix in `autostart.lua`.
- **Dolphin**: the toolbar defaults to the left only when Dolphin has no saved layout. If it stays on top, right-click it and pick *Orientation → Left*. Change transparency with `reduce_window_opacity` in `Kvantum/KvMojave#/KvMojave#.kvconfig` (dark) or `Kvantum/KvMojaveLight#/KvMojaveLight#.kvconfig` (light); `sync-glass-colors.sh` swaps `~/.config/Kvantum/kvantum.kvconfig` automatically on dark/light toggle.
- **GTK Liquid Glass**: `install.sh` links `gtk-3.0/glass-{dark,light}.css` and `gtk-4.0/glass-{dark,light}.css` and seeds `glass.css` locally. Ensure `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` include `@import url("glass.css");` after `@import url("noctalia.css");` so GTK3/GTK4 apps pick up translucent surfaces while `sync-glass-colors.sh` swaps `glass-dark.css` / `glass-light.css` automatically.
- **Generated theme files & clean git**: `hypr/noctalia.lua`, `kitty/themes/noctalia.conf`, `alacritty/themes/noctalia.toml`, `btop/themes/noctalia.theme`, `Kvantum/kvantum.kvconfig`, and `gtk-{3,4}.0/glass.css` are seeded locally by `install.sh`, while Foot/Alacritty mode flags, the active Look Preset (`look-preset`), saved Workspace Presets (`workspace-presets.json`), Pinned Snippets (`pinned-snippets.json`), and the live Neovim palette (`nvim-palette.lua` for `config/nvim/colors/tonal.lua`) live in `~/.local/state/noctalia/`. Noctalia and Hyprland update those local files without dirtying git.
- **Suspend on idle**: the idle action in `noctalia/config.toml` checks Mains `online` and Battery `Charging`/`Full` status under `/sys/class/power_supply/*` before suspending.
- **Lock screen / desktop widgets**: `[lockscreen_widgets]` and `[desktop_widgets]` in `noctalia/config.toml` are laid out for `eDP-1` (1280x720) and `HDMI-A-2` (3840x2160). Change `output`, `cx`/`cy` and box sizes to match your monitors. A `[lockscreen_widgets]` block in `~/.local/state/noctalia/settings.toml` (written by the Settings editor) overrides this one.

## Credits

- [Hyprland](https://hyprland.org)
- [Noctalia](https://github.com/noctalia-dev/noctalia)
- [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia), the base for the Hyprland config

## License

Original work in this repo (install script, auto-PiP, Desk Clock plugin, hooks, scripts) is released under the [MIT License](LICENSE). Files based on [cachyos-hypr-noctalia](https://github.com/cachyos/cachyos-hypr-noctalia) keep that project's license (GPL, as packaged by CachyOS).
