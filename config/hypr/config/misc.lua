local RUNTIME_DIR = os.getenv("XDG_RUNTIME_DIR") or "/tmp"

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local xwayland_enabled = not (
    file_exists(RUNTIME_DIR .. "/tonal-xwayland-disabled")
    and not file_exists(RUNTIME_DIR .. "/tonal-gamemode-active")
)

hl.config({
    debug = {
        vfr = true, -- Hyprland 0.57 places VFR under debug.vfr
    },
    dwindle = {
        preserve_split = true,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    misc = {
        col = {
            splash = CACHYLGREEN,
        },
        middle_click_paste = false,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        animate_manual_resizes = false,
        animate_mouse_windowdragging = false,
        enable_swallow = true,
        swallow_regex = "(kitty|ghostty|[Kk]onsole|Alacritty|gnome-terminal|xfce[0-9]?-terminal)",
        vrr = 0,
    },
    render = {
        direct_scanout = 2,
        cm_enabled = false,
    },
    xwayland = {
        enabled = xwayland_enabled,
        force_zero_scaling = true,
    },
})
