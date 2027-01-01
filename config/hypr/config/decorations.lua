-- Static baseline decoration & groupbar geometry.
-- Dynamic preset/palette keys (gaps, border_size, col, groupbar blur/colors, rounding,
-- dim_inactive/strength, blur, glow, shadow) are applied once by config/glass.lua.

hl.config({
    general = {
        extend_border_grab_area = 10,
        resize_on_border = true,
    },
    group = {
        groupbar = {
            enabled = true,
            font_family = "Adwaita Sans",
            font_size = 11,
            font_weight_active = 600,
            font_weight_inactive = 400,
            gradients = true,
            height = 26,
            indicator_height = 0,
            indicator_gap = 0,
            gaps_in = 4,
            gaps_out = 4,
            keep_upper_gap = true,
            render_titles = true,
            rounding = 12,
            rounding_power = 3.0,
            gradient_rounding = 12,
            gradient_rounding_power = 3.0,
            round_only_edges = false,
            gradient_round_only_edges = false,
            text_offset = 0,
            text_padding = 12,
        },
    },
    decoration = {
        dim_special = 0.3,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1,
    },
})
