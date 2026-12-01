-- Look and feel configuration

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 8,
        border_size = 2,
        extend_border_grab_area = 10,
        resize_on_border = true,
        col = {
            active_border = {
                colors = { CACHYLGREEN, CACHYDGREEN },
                angle = 45,
            },
            inactive_border = CACHYGRAY,
        },
    },
    group = {
        col = {
            border_active = CACHYLBLUE,
            border_inactive = CACHYGRAY,
            border_locked_active = CACHYDBLUE,
            border_locked_inactive = CACHYGRAY,
        },
        groupbar = {
            col = {
                active = CACHYLGREEN,
                inactive = CACHYGRAY,
                locked_active = CACHYDBLUE,
                locked_inactive = CACHYGRAY,
            },
        },
    },
    decoration = {
        dim_special = 0.3,
        rounding = 24,
        rounding_power = 3.0,
        active_opacity = 0.78,
        inactive_opacity = 0.70,
        fullscreen_opacity = 1,
        shadow = {
            enabled = true,
            range = 32,
            render_power = 3,
            color = "rgba(00000033)",
        },
        blur = {
            size = 10,
            passes = 4,
            special = true,
            popups = true,
            popups_ignorealpha = 0.15,
        },
    },
})
