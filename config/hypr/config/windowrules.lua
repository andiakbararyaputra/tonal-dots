-- Window rules wiki https://wiki.hypr.land/Configuring/Basics/Window-Rules/

-- Generic floating position
hl.window_rule({ match = { float = true }, center = true, persistent_size = true })

-- Picture-in-Picture
hl.window_rule({
    match             = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float             = true,
    keep_aspect_ratio = true,
    size              = { "max(monitor_w, monitor_h)*0.25", "min(monitor_w, monitor_h)*0.25" },
    pin               = true,
    opacity           = "1.0 override",
    no_blur           = true,
    no_shadow         = true,
    no_glow           = true,
})
-- Windows shrunk by config/autopip.lua; a translucent floating video re-blurs what's behind it every frame
hl.window_rule({ match = { tag = "autopip" }, opacity = "1.0 override", no_blur = true, no_shadow = true, no_glow = true })

-- Gaming
local gamingApps = "^(steam_app.*|gamescope)$"
local gamingWorkspace = "name:gaming"

hl.window_rule({ match = { content = "game" }, workspace = gamingWorkspace })
hl.window_rule({ match = { xdg_tag = "^(.*game.*)$" }, workspace = gamingWorkspace, fullscreen_state = 2, content = "game", sync_fullscreen = true })
hl.window_rule({ match = { class = gamingApps }, workspace = gamingWorkspace })
hl.window_rule({ match = { class = "^(steam)$", title = "^(Friends List)$" }, float = true })
hl.window_rule({ match = { class = "^(steam)$", title = "^(Launching\\.{3})$" }, float = true, center = true, workspace = gamingWorkspace })
hl.window_rule({
    match = {
        class         = gamingApps,
        title         = "^(.+)$",
        initial_title = "negative:^(.*\\\\home\\\\.*)$",
    },
    content          = "game",
    decorate         = false,
    fullscreen_state = 2,
    size             = { "monitor_w", "monitor_h" },
    sync_fullscreen  = true,
    no_glow          = true,
})
hl.window_rule({
    match = {
        class         = "^(steam_app.*)$",
        initial_title = "^$",
    },
    center           = true,
    float            = true,
    fullscreen       = false,
    fullscreen_state = 0,
    workspace        = gamingWorkspace,
})

-- Apps
hl.window_rule({ match = { class = "^(.*\\.exe)$", float = true }, monitor = PRIMARY_MONITOR, center = true, fullscreen_state = 0 })
hl.window_rule({ match = { class = "^(.*[Ll]auncher.*)$" }, float = true, monitor = PRIMARY_MONITOR })
hl.window_rule({ match = { class = "^(vesktop|discord|equibop)$" }, monitor = PRIMARY_MONITOR })
hl.window_rule({ match = { class = "^(.*[Cc]alc.*)$" }, float = true, size = { "max(monitor_w, monitor_h)*0.17", "min(monitor_w, monitor_h)*0.43" } })
hl.window_rule({ match = { class = "^(org\\.kde\\.keditfiletype)$" }, float = true })
hl.window_rule({ match = { class = "^(org\\.kde\\.ark)$" }, size = { "max(monitor_w, monitor_h)*0.40", "min(monitor_w, monitor_h)*0.40" } })
hl.window_rule({ match = { class = "^(.*satty.*)$", title = "^(Satty)$" }, min_size = { "max(monitor_w, monitor_h)*0.35", "min(monitor_w, monitor_h)*0.35" }, float = true })
hl.window_rule({ match = { class = "^(dev\\.)?(noctalia\\.Noctalia(\\.Settings)?)$" }, float = true, size = { "monitor_w*0.70", "monitor_h*0.70" } })
hl.window_rule({
    match = {
        class = "^(org\\.kde\\.dolphin)$",
        title = "negative:^(Moving.*|Create New.*|Extract.*|Compress.*|Copying.*|Progress.*|Configure.*|Properties.*|Choose\\sApplication.*)$",
    },
    float = true,
    size = { "max(monitor_w, monitor_h)*0.50", "min(monitor_w, monitor_h)*0.55" },
    move = {
        "max(20, min(cursor_x - (window_w*0.50), monitor_w - window_w - 20))", -- X axis clamping
        "max(20, min(cursor_y - 50, monitor_h - window_h - 20))" -- Y axis clamping
    },
})

-- Tonal Scratchpads & Utility Overlays
hl.window_rule({
    match     = { class = "^(tonal-dropterm)$" },
    workspace = "special:term silent",
    float     = true,
    size      = { "monitor_w*0.78", "monitor_h*0.52" },
    move      = { "monitor_w*0.11", "56" },
})
hl.window_rule({
    match     = { class = "^(tonal-notes)$" },
    workspace = "special:notes silent",
    float     = true,
    center    = true,
    size      = { "monitor_w*0.64", "monitor_h*0.68" },
})
hl.window_rule({
    match  = { class = "^(tonal-btop-float)$" },
    float  = true,
    center = true,
    size   = { "monitor_w*0.72", "monitor_h*0.74" },
})
hl.window_rule({
    match  = { class = "^(tonal-preset-prompt)$" },
    float  = true,
    center = true,
    pin    = true,
})

-- Opt-in window blur: keep 2-pass Acrylic blur on terminals and translucent GTK/Qt/Noctalia glass surfaces;
-- skip invisible under-window blur on all other opaque ARGB apps (e.g. antigravity-app, Electron, games, XWayland)
-- without altering their borders, shadows, or outer rim glow.
local blurGlassClasses = table.concat({
    "kitty", "tonal-dropterm", "tonal-notes", "tonal-preset-prompt", "tonal-btop-float",
    "foot", "footclient", "ghostty", "com\\.mitchellh\\.ghostty",
    "[Kk]onsole", "[Aa]lacritty", "gnome-terminal.*", "org\\.gnome\\.Terminal",
    "org\\.gnome\\.Console", "xfce[0-9]?-terminal", "wezterm.*", "org\\.wezfurlong\\.wezterm",
    "org\\.kde\\..*", "org\\.gnome\\..*",
    "kvantummanager", "qt[56]ct", "nwg-look",
    "org\\.pulseaudio\\.pavucontrol", "com\\.saivert\\.pwvucontrol",
    "blueman-.*", "nm-connection-editor", "nm-applet",
    "[Xx]dg-desktop-portal-gtk", "org\\.freedesktop\\.impl\\.portal\\.desktop\\.gtk",
    "(dev\\.)?noctalia\\.Noctalia(\\.Settings)?",
    ".*satty.*", "com\\.gabm\\.satty",
    "hyprland-share-picker", "polkit-gnome-authentication-agent-1",
}, "|")

hl.window_rule({
    name    = "opaque-apps-no-blur",
    match   = { class = "negative:^(" .. blurGlassClasses .. ")$" },
    no_blur = true,
})

-- Opacity Overrides
local terminals = "^(kitty|tonal-dropterm|tonal-notes|tonal-preset-prompt|tonal-btop-float|foot|ghostty|[Kk]onsole|Alacritty|gnome-terminal|xfce[0-9]?-terminal)$"

hl.window_rule({ match = { class = "^(firefox|zen|google-chrome|chromium)$" }, opacity = "1.0 override", no_blur = true, no_glow = true })
hl.window_rule({ match = { class = terminals }, opacity = "1.0 override" }) -- Override opacity in favor of terminal settings for opacity. If your terminal doesn't support transparency, you can remove this rule.
hl.window_rule({ match = { class = "^(mpv|org\\.kde\\.haruna|.*plex.*|org\\.kde\\.gwenview|.*vlc.*|com-nuvio-app-MainKt|[Hh]ayase)$" }, opacity = "1.0 override", no_blur = true, no_glow = true })
hl.window_rule({ match = { class = "^(com-nuvio-app-MainKt|[Hh]ayase)$" }, content = "video" })
-- Fast-repainting opaque apps (browsers above, IDEs, Electron apps, office suites, and chat clients) skip blur and
-- outer glow shader passes on Intel UHD 620 while keeping crisp 45-degree specular borders and 18px elevation shadows
hl.window_rule({
    match   = { class = "^(antigravity|[Cc]ode|code-oss|cursor|zed|vesktop|discord|equibop|spotify|metrolist.*|wps|et|wpp|pdf|libreoffice.*|obsidian)$" },
    opacity = "1.0 override",
    no_blur = true,
    no_glow = true,
})
-- Zoom Workplace: disable Liquid Glass (blur, glow, shadow, opacity) to avoid GPU crashes on Zoom windows/overlays
local zoomApps = "^([Zz]oom.*|us\\.zoom\\.Zoom)$"
for _, m in ipairs({ { class = zoomApps }, { initial_class = zoomApps } }) do
    hl.window_rule({
        match     = m,
        opacity   = "1.0 override",
        no_blur   = true,
        no_glow   = true,
        no_shadow = true,
    })
end
-- Native-translucent apps (Kvantum/Qt, themed GTK3/GTK4, Noctalia Settings) keep crisp text while active
local nativeGlassApps = "^(org\\.kde\\.dolphin|org\\.kde\\.ark|kvantummanager|qt[56]ct|org\\.gnome\\.TextEditor|org\\.gnome\\.Calculator|org\\.gnome\\.Nautilus|nwg-look|org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-connection-editor|[Xx]dg-desktop-portal-gtk|(dev\\.)?noctalia\\.Noctalia(\\.Settings)?)$"
hl.window_rule({ match = { class = nativeGlassApps }, opacity = "1.0 override 0.93 override" })

-- Float Utility Windows
local floatApps = {
    { class = "^(kvantummanager|qt[56]ct|nwg-look)$" },
    { class = "^(org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-applet|nm-connection-editor)$" },
    { title = "^(Winetricks.*|Protontricks.*)$" },
}
for _, m in ipairs(floatApps) do hl.window_rule({ match = m, float = true }) end

-- Float Common Modals
local modalMatches = {
    { title = "^(Open|Authentication Required|Add Folder to Workspace|Choose Files|Save As|Confirm to replace files|File Operation Progress)$" },
    { initial_title = "^(Open File)$" },
    { class = "^([Xx]dg-desktop-portal-gtk)$" },
    { title = "^(File Upload|Choose wallpaper|Library)(.*)$" },
    { class = "^(.*dialog.*)$" },
    { title = "^(.*dialog.*)$" },
    { class = "^(hyprland-share-picker)$"},
}
for _, m in ipairs(modalMatches) do hl.window_rule({ match = m, float = true }) end

-- Ignore maximize requests from all apps. You'll probably like this.
hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- Fix some dragging issues with XWayland
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})
