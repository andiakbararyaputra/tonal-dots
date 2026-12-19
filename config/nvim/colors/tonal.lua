-- Tonal: live Material 3 colorscheme driven by Noctalia's palette.
-- Reloads automatically on SIGUSR1 (sent by sync-glass-colors.sh).
--
-- vim.g.tonal_transparent = false  -- opaque background, default true

vim.cmd("hi clear")
if vim.fn.exists("syntax_on") == 1 then
    vim.cmd("syntax reset")
end

vim.o.termguicolors = true
vim.g.colors_name = "tonal"

local floor, max, min = math.floor, math.max, math.min
local byte, format = string.byte, string.format
local nvim_set_hl = vim.api.nvim_set_hl

local function is_hex(s)
    return type(s) == "string" and s:match("^#%x%x%x%x%x%x$") ~= nil
end

local function clamp(x, lo, hi)
    if x < lo then
        return lo
    elseif x > hi then
        return hi
    end
    return x
end

local function round(x)
    return floor(x + 0.5)
end

local function hex_nibble(b)
    if b <= 57 then
        return b - 48
    elseif b <= 70 then
        return b - 55
    end
    return b - 87
end

local function hex_to_rgb(hex)
    local r1, r2, g1, g2, b1, b2 = byte(hex, 2, 7)
    return hex_nibble(r1) * 16 + hex_nibble(r2),
        hex_nibble(g1) * 16 + hex_nibble(g2),
        hex_nibble(b1) * 16 + hex_nibble(b2)
end

local function quantize_rgb(r, g, b)
    return clamp(round(r), 0, 255), clamp(round(g), 0, 255), clamp(round(b), 0, 255)
end

local function rgb_to_hex(r, g, b)
    local qr, qg, qb = quantize_rgb(r, g, b)
    return format("#%02x%02x%02x", qr, qg, qb)
end

local function blend(a, b, t)
    local ar, ag, ab = hex_to_rgb(a)
    local br, bg, bb = hex_to_rgb(b)
    return rgb_to_hex(ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)
end

local function rgb_to_hsl(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local hi = max(r, g, b)
    local lo = min(r, g, b)
    local h, s = 0, 0
    local l = (hi + lo) / 2
    local d = hi - lo

    if d ~= 0 then
        s = l > 0.5 and d / (2 - hi - lo) or d / (hi + lo)
        if hi == r then
            h = ((g - b) / d) + (g < b and 6 or 0)
        elseif hi == g then
            h = ((b - r) / d) + 2
        else
            h = ((r - g) / d) + 4
        end
        h = h * 60
    end

    return h, s, l
end

local function hue_to_rgb(p, q, t)
    if t < 0 then
        t = t + 1
    end
    if t > 1 then
        t = t - 1
    end
    if t < 1 / 6 then
        return p + (q - p) * 6 * t
    end
    if t < 1 / 2 then
        return q
    end
    if t < 2 / 3 then
        return p + (q - p) * (2 / 3 - t) * 6
    end
    return p
end

local function hsl_to_rgb(h, s, l)
    h = (h % 360) / 360
    if s == 0 then
        local v = l * 255
        return v, v, v
    end
    local q = l < 0.5 and l * (1 + s) or l + s - l * s
    local p = 2 * l - q
    return hue_to_rgb(p, q, h + 1 / 3) * 255, hue_to_rgb(p, q, h) * 255, hue_to_rgb(p, q, h - 1 / 3) * 255
end

local function shift_color(hex, deg, sat_mult, target_l)
    local r, g, b = hex_to_rgb(hex)
    local h, s, l = rgb_to_hsl(r, g, b)
    h = (h + deg) % 360
    s = clamp(s * (sat_mult or 1), 0, 1)
    l = clamp(target_l or l, 0, 1)
    return rgb_to_hex(hsl_to_rgb(h, s, l))
end

local function channel_linear(c)
    c = c / 255
    if c <= 0.03928 then
        return c / 12.92
    end
    return ((c + 0.055) / 1.055) ^ 2.4
end

local function luminance_rgb(r, g, b)
    return 0.2126 * channel_linear(r) + 0.7152 * channel_linear(g) + 0.0722 * channel_linear(b)
end

local function contrast_from_lums(la, lb)
    if la < lb then
        la, lb = lb, la
    end
    return (la + 0.05) / (lb + 0.05)
end

local function ensure_contrast(fg, bg_lum, min_ratio, is_light)
    local r, g, b = hex_to_rgb(fg)
    if contrast_from_lums(luminance_rgb(r, g, b), bg_lum) >= min_ratio then
        return fg
    end
    local h, s, l = rgb_to_hsl(r, g, b)
    local step = is_light and -0.02 or 0.02
    for _ = 1, 45 do
        l = clamp(l + step, 0.02, 0.98)
        local qr, qg, qb = quantize_rgb(hsl_to_rgb(h, s, l))
        if contrast_from_lums(luminance_rgb(qr, qg, qb), bg_lum) >= min_ratio then
            return format("#%02x%02x%02x", qr, qg, qb)
        end
    end
    return is_light and "#1a110e" or "#f5ece8"
end

local fallbacks = {
    dark = {
        mode = "dark",
        primary = "#ffb596",
        on_primary = "#552106",
        secondary = "#e6beae",
        on_secondary = "#442a1f",
        surface = "#1a110e",
        surface_container = "#271e1a",
        on_surface = "#f1dfd9",
        error = "#ffb4ab",
        on_error = "#690005",
    },
    light = {
        mode = "light",
        primary = "#8f4c30",
        on_primary = "#ffffff",
        secondary = "#77574b",
        on_secondary = "#ffffff",
        surface = "#fff8f6",
        surface_container = "#f7ebe6",
        on_surface = "#231916",
        error = "#ba1a1a",
        on_error = "#ffffff",
    },
}

local state_home = os.getenv("XDG_STATE_HOME")
if not state_home or state_home == "" then
    state_home = (os.getenv("HOME") or "") .. "/.local/state"
end

local loaded = nil
local ok, res = pcall(dofile, state_home .. "/noctalia/nvim-palette.lua")
if ok and type(res) == "table" then
    loaded = res
end

local mode
if loaded and (loaded.mode == "light" or loaded.mode == "dark") then
    mode = loaded.mode
elseif vim.o.background == "light" then
    mode = "light"
else
    mode = "dark"
end

local fb = fallbacks[mode]
local function pick(key)
    if loaded and is_hex(loaded[key]) then
        return loaded[key]:lower()
    end
    return fb[key]
end

local is_light = mode == "light"
vim.o.background = mode

local p = {
    primary = pick("primary"),
    on_primary = pick("on_primary"),
    secondary = pick("secondary"),
    on_secondary = pick("on_secondary"),
    surface = pick("surface"),
    surface_container = pick("surface_container"),
    on_surface = pick("on_surface"),
    error = pick("error"),
    on_error = pick("on_error"),
}

local surface_lum = luminance_rgb(hex_to_rgb(p.surface))

-- Derived tonal surfaces & neutral ramps
p.surface_low = is_light and blend(p.surface, "#ffffff", 0.45) or blend(p.surface, "#000000", 0.25)
p.surface_high = blend(p.surface_container, p.on_surface, is_light and 0.06 or 0.07)
p.surface_highest = blend(p.surface_container, p.on_surface, is_light and 0.11 or 0.13)
p.on_surface_variant = ensure_contrast(
    blend(p.on_surface, p.surface, is_light and 0.28 or 0.25),
    surface_lum,
    5.2,
    is_light
)
p.comment = ensure_contrast(
    blend(p.on_surface, p.surface, is_light and 0.43 or 0.41),
    surface_lum,
    4.5,
    is_light
)
p.outline = ensure_contrast(
    blend(p.on_surface, p.surface, is_light and 0.56 or 0.54),
    surface_lum,
    2.8,
    is_light
)
p.outline_variant = blend(p.on_surface, p.surface, is_light and 0.82 or 0.80)

-- Ensure core accents maintain strong readability on surface
p.primary_fg = ensure_contrast(p.primary, surface_lum, 4.5, is_light)
p.secondary_fg = ensure_contrast(p.secondary, surface_lum, 4.5, is_light)
p.error_fg = ensure_contrast(p.error, surface_lum, 4.5, is_light)

-- Harmonious hue-shifted tertiary and semantic tones
p.tertiary = ensure_contrast(
    shift_color(p.primary, 60, is_light and 0.85 or 0.80, is_light and 0.34 or 0.78),
    surface_lum,
    4.5,
    is_light
)
p.ok = ensure_contrast(
    blend(is_light and "#246b35" or "#9cd69c", p.primary, 0.10),
    surface_lum,
    4.5,
    is_light
)
p.warn = ensure_contrast(
    blend(is_light and "#8a5300" or "#f2ca7e", p.primary, 0.12),
    surface_lum,
    4.5,
    is_light
)
p.info = ensure_contrast(
    blend(is_light and "#1b5e8a" or "#8ecae6", p.primary, 0.08),
    surface_lum,
    4.5,
    is_light
)
p.hint = ensure_contrast(
    shift_color(p.primary, -145, is_light and 0.55 or 0.50, is_light and 0.38 or 0.78),
    surface_lum,
    4.5,
    is_light
)

-- Soft tinted backgrounds for glass readability
p.cursorline_bg = p.surface_container
p.visual_bg = blend(p.surface_container, p.primary, is_light and 0.20 or 0.24)
p.search_bg = blend(p.surface_container, p.warn, is_light and 0.26 or 0.28)
p.ref_bg = blend(p.surface_container, p.secondary, is_light and 0.18 or 0.20)
p.match_bg = blend(p.surface_container, p.primary, is_light and 0.26 or 0.30)

p.diff_add_bg = blend(p.surface, p.ok, is_light and 0.14 or 0.17)
p.diff_change_bg = blend(p.surface, p.info, is_light and 0.13 or 0.16)
p.diff_delete_bg = blend(p.surface, p.error, is_light and 0.14 or 0.17)
p.diff_text_bg = blend(p.surface, p.info, is_light and 0.24 or 0.29)

p.diag_error_bg = blend(p.surface, p.error, is_light and 0.10 or 0.12)
p.diag_warn_bg = blend(p.surface, p.warn, is_light and 0.10 or 0.12)
p.diag_info_bg = blend(p.surface, p.info, is_light and 0.10 or 0.12)
p.diag_hint_bg = blend(p.surface, p.hint, is_light and 0.10 or 0.12)
p.diag_ok_bg = blend(p.surface, p.ok, is_light and 0.10 or 0.12)

local transparent = vim.g.tonal_transparent ~= false
local normal_bg = transparent and "NONE" or p.surface

local groups = {
    -- Core UI
    Normal = { fg = p.on_surface, bg = normal_bg },
    NormalNC = { fg = p.on_surface_variant, bg = normal_bg },
    NormalFloat = { fg = p.on_surface, bg = p.surface_container },
    FloatBorder = { fg = p.outline, bg = p.surface_container },
    FloatTitle = { fg = p.primary_fg, bg = p.surface_container, bold = true },
    FloatFooter = { fg = p.on_surface_variant, bg = p.surface_container },

    Cursor = { fg = p.on_primary, bg = p.primary },
    lCursor = { link = "Cursor" },
    CursorIM = { link = "Cursor" },
    TermCursor = { link = "Cursor" },
    CursorLine = { bg = p.cursorline_bg },
    CursorColumn = { bg = p.cursorline_bg },
    CursorLineNr = { fg = p.primary_fg, bg = p.cursorline_bg, bold = true },
    LineNr = { fg = p.outline, bg = normal_bg },
    LineNrAbove = { link = "LineNr" },
    LineNrBelow = { link = "LineNr" },
    SignColumn = { fg = p.outline, bg = normal_bg },
    FoldColumn = { fg = p.outline, bg = normal_bg },
    EndOfBuffer = { fg = p.outline_variant, bg = normal_bg },
    ColorColumn = { bg = p.surface_container },

    Visual = { bg = p.visual_bg },
    VisualNOS = { bg = p.visual_bg },
    Search = { fg = p.on_surface, bg = p.search_bg },
    IncSearch = { fg = p.on_primary, bg = p.primary, bold = true },
    CurSearch = { fg = p.on_primary, bg = p.primary, bold = true },
    Substitute = { fg = p.on_error, bg = p.error },

    Pmenu = { fg = p.on_surface, bg = p.surface_container },
    PmenuSel = { fg = p.on_surface, bg = p.visual_bg, bold = true },
    PmenuSbar = { bg = p.surface_high },
    PmenuThumb = { bg = p.outline },
    PmenuKind = { fg = p.secondary_fg, bg = p.surface_container },
    PmenuKindSel = { fg = p.primary_fg, bg = p.visual_bg, bold = true },
    PmenuExtra = { fg = p.on_surface_variant, bg = p.surface_container },
    PmenuExtraSel = { fg = p.on_surface, bg = p.visual_bg },
    WildMenu = { link = "PmenuSel" },

    StatusLine = { fg = p.on_surface, bg = p.surface_container },
    StatusLineNC = { fg = p.on_surface_variant, bg = p.surface_low },
    TabLine = { fg = p.on_surface_variant, bg = p.surface_container },
    TabLineFill = { bg = p.surface_low },
    TabLineSel = { fg = p.on_primary, bg = p.primary, bold = true },
    WinBar = { fg = p.on_surface, bg = normal_bg, bold = true },
    WinBarNC = { fg = p.on_surface_variant, bg = normal_bg },
    WinSeparator = { fg = p.outline_variant, bg = normal_bg },
    VertSplit = { link = "WinSeparator" },

    Folded = { fg = p.on_surface_variant, bg = p.surface_container, italic = true },
    MatchParen = { fg = p.primary_fg, bg = p.match_bg, bold = true },
    Title = { fg = p.primary_fg, bold = true },
    NonText = { fg = p.outline_variant },
    Whitespace = { fg = p.outline_variant },
    SpecialKey = { fg = p.outline },
    Conceal = { fg = p.outline },
    QuickFixLine = { bg = p.surface_high, bold = true },
    Directory = { fg = p.primary_fg, bold = true },
    Question = { fg = p.info },
    MoreMsg = { fg = p.ok, bold = true },
    ModeMsg = { fg = p.primary_fg, bold = true },
    MsgArea = { fg = p.on_surface, bg = normal_bg },
    ErrorMsg = { fg = p.error_fg, bold = true },
    WarningMsg = { fg = p.warn, bold = true },

    -- Diff & Spell
    DiffAdd = { bg = p.diff_add_bg },
    DiffChange = { bg = p.diff_change_bg },
    DiffDelete = { fg = p.error_fg, bg = p.diff_delete_bg },
    DiffText = { bg = p.diff_text_bg, bold = true },
    Added = { fg = p.ok },
    Changed = { fg = p.info },
    Removed = { fg = p.error_fg },
    SpellBad = { sp = p.error_fg, undercurl = true },
    SpellCap = { sp = p.warn, undercurl = true },
    SpellLocal = { sp = p.info, undercurl = true },
    SpellRare = { sp = p.hint, undercurl = true },

    -- Standard Syntax
    Comment = { fg = p.comment, italic = true },
    Constant = { fg = p.tertiary },
    String = { fg = p.ok },
    Character = { fg = p.ok },
    Number = { fg = p.warn },
    Boolean = { fg = p.tertiary, bold = true },
    Float = { fg = p.warn },
    Identifier = { fg = p.on_surface },
    Function = { fg = p.info },
    Statement = { fg = p.primary_fg },
    Conditional = { fg = p.primary_fg, italic = true },
    Repeat = { fg = p.primary_fg, italic = true },
    Label = { fg = p.secondary_fg },
    Operator = { fg = p.secondary_fg },
    Keyword = { fg = p.primary_fg, bold = true },
    Exception = { fg = p.error_fg },
    PreProc = { fg = p.tertiary },
    Include = { fg = p.primary_fg },
    Define = { fg = p.tertiary },
    Macro = { fg = p.tertiary },
    PreCondit = { fg = p.tertiary },
    Type = { fg = p.warn },
    StorageClass = { fg = p.primary_fg },
    Structure = { fg = p.warn },
    Typedef = { fg = p.warn },
    Special = { fg = p.secondary_fg },
    SpecialChar = { fg = p.tertiary },
    Tag = { fg = p.primary_fg },
    Delimiter = { fg = p.on_surface_variant },
    SpecialComment = { fg = p.on_surface_variant, italic = true },
    Debug = { fg = p.error_fg },
    Underlined = { underline = true },
    Ignore = { fg = p.outline },
    Error = { fg = p.error_fg, bold = true },
    Todo = { fg = p.on_primary, bg = p.primary, bold = true },

    -- Treesitter
    ["@comment"] = { link = "Comment" },
    ["@comment.documentation"] = { fg = p.comment, italic = true },
    ["@comment.error"] = { fg = p.on_error, bg = p.error, bold = true },
    ["@comment.warning"] = { fg = p.surface, bg = p.warn, bold = true },
    ["@comment.todo"] = { fg = p.on_primary, bg = p.primary, bold = true },
    ["@comment.note"] = { fg = p.surface, bg = p.info, bold = true },

    ["@keyword"] = { link = "Keyword" },
    ["@keyword.conditional"] = { link = "Conditional" },
    ["@keyword.repeat"] = { link = "Repeat" },
    ["@keyword.return"] = { fg = p.primary_fg, bold = true },
    ["@keyword.operator"] = { fg = p.primary_fg },
    ["@keyword.import"] = { link = "Include" },
    ["@keyword.function"] = { fg = p.primary_fg, italic = true },
    ["@keyword.type"] = { fg = p.primary_fg },
    ["@keyword.exception"] = { link = "Exception" },
    ["@keyword.modifier"] = { fg = p.primary_fg, italic = true },
    ["@keyword.directive"] = { link = "PreProc" },

    ["@function"] = { link = "Function" },
    ["@function.builtin"] = { fg = p.info, italic = true },
    ["@function.call"] = { fg = p.info },
    ["@function.macro"] = { fg = p.tertiary },
    ["@function.method"] = { fg = p.info },
    ["@function.method.call"] = { fg = p.info },
    ["@constructor"] = { fg = p.warn },

    ["@string"] = { link = "String" },
    ["@string.documentation"] = { fg = p.ok, italic = true },
    ["@string.regexp"] = { fg = p.tertiary },
    ["@string.escape"] = { fg = p.secondary_fg, bold = true },
    ["@string.special"] = { fg = p.tertiary },
    ["@string.special.url"] = { fg = p.info, underline = true },
    ["@string.special.path"] = { fg = p.ok, underline = true },
    ["@character"] = { link = "Character" },
    ["@character.special"] = { link = "SpecialChar" },

    ["@type"] = { link = "Type" },
    ["@type.builtin"] = { fg = p.warn, italic = true },
    ["@type.definition"] = { fg = p.warn, bold = true },
    ["@type.qualifier"] = { fg = p.primary_fg },
    ["@attribute"] = { fg = p.tertiary },

    ["@variable"] = { fg = p.on_surface },
    ["@variable.builtin"] = { fg = p.secondary_fg, italic = true },
    ["@variable.parameter"] = { fg = p.on_surface_variant, italic = true },
    ["@variable.member"] = { fg = p.secondary_fg },
    ["@property"] = { fg = p.secondary_fg },

    ["@constant"] = { link = "Constant" },
    ["@constant.builtin"] = { fg = p.tertiary, bold = true },
    ["@constant.macro"] = { fg = p.tertiary },
    ["@module"] = { fg = p.secondary_fg },
    ["@label"] = { link = "Label" },

    ["@number"] = { link = "Number" },
    ["@number.float"] = { link = "Float" },
    ["@boolean"] = { link = "Boolean" },
    ["@operator"] = { link = "Operator" },

    ["@punctuation"] = { link = "Delimiter" },
    ["@punctuation.bracket"] = { fg = p.on_surface_variant },
    ["@punctuation.delimiter"] = { fg = p.on_surface_variant },
    ["@punctuation.special"] = { fg = p.primary_fg },

    ["@tag"] = { fg = p.primary_fg },
    ["@tag.builtin"] = { fg = p.primary_fg, italic = true },
    ["@tag.attribute"] = { fg = p.warn },
    ["@tag.delimiter"] = { fg = p.outline },

    ["@markup.strong"] = { fg = p.on_surface, bold = true },
    ["@markup.italic"] = { fg = p.on_surface, italic = true },
    ["@markup.strikethrough"] = { fg = p.on_surface_variant, strikethrough = true },
    ["@markup.underline"] = { underline = true },
    ["@markup.heading"] = { fg = p.primary_fg, bold = true },
    ["@markup.heading.1"] = { fg = p.primary_fg, bold = true },
    ["@markup.heading.2"] = { fg = p.info, bold = true },
    ["@markup.heading.3"] = { fg = p.warn, bold = true },
    ["@markup.heading.4"] = { fg = p.ok, bold = true },
    ["@markup.heading.5"] = { fg = p.tertiary, bold = true },
    ["@markup.heading.6"] = { fg = p.secondary_fg, bold = true },
    ["@markup.quote"] = { fg = p.on_surface_variant, italic = true },
    ["@markup.math"] = { fg = p.tertiary },
    ["@markup.link"] = { fg = p.info },
    ["@markup.link.label"] = { fg = p.primary_fg, underline = true },
    ["@markup.link.url"] = { fg = p.info, underline = true },
    ["@markup.raw"] = { fg = p.ok, bg = p.surface_container },
    ["@markup.raw.block"] = { fg = p.on_surface, bg = p.surface_container },
    ["@markup.list"] = { fg = p.primary_fg },
    ["@markup.list.checked"] = { fg = p.ok },
    ["@markup.list.unchecked"] = { fg = p.outline },

    ["@diff.plus"] = { link = "Added" },
    ["@diff.minus"] = { link = "Removed" },
    ["@diff.delta"] = { link = "Changed" },

    -- LSP & Diagnostics
    DiagnosticError = { fg = p.error_fg },
    DiagnosticWarn = { fg = p.warn },
    DiagnosticInfo = { fg = p.info },
    DiagnosticHint = { fg = p.hint },
    DiagnosticOk = { fg = p.ok },

    DiagnosticVirtualTextError = { fg = p.error_fg, bg = p.diag_error_bg, italic = true },
    DiagnosticVirtualTextWarn = { fg = p.warn, bg = p.diag_warn_bg, italic = true },
    DiagnosticVirtualTextInfo = { fg = p.info, bg = p.diag_info_bg, italic = true },
    DiagnosticVirtualTextHint = { fg = p.hint, bg = p.diag_hint_bg, italic = true },
    DiagnosticVirtualTextOk = { fg = p.ok, bg = p.diag_ok_bg, italic = true },

    DiagnosticUnderlineError = { sp = p.error_fg, undercurl = true },
    DiagnosticUnderlineWarn = { sp = p.warn, undercurl = true },
    DiagnosticUnderlineInfo = { sp = p.info, undercurl = true },
    DiagnosticUnderlineHint = { sp = p.hint, undercurl = true },
    DiagnosticUnderlineOk = { sp = p.ok, undercurl = true },

    DiagnosticFloatingError = { fg = p.error_fg, bg = p.surface_container },
    DiagnosticFloatingWarn = { fg = p.warn, bg = p.surface_container },
    DiagnosticFloatingInfo = { fg = p.info, bg = p.surface_container },
    DiagnosticFloatingHint = { fg = p.hint, bg = p.surface_container },
    DiagnosticFloatingOk = { fg = p.ok, bg = p.surface_container },

    DiagnosticSignError = { fg = p.error_fg, bg = normal_bg },
    DiagnosticSignWarn = { fg = p.warn, bg = normal_bg },
    DiagnosticSignInfo = { fg = p.info, bg = normal_bg },
    DiagnosticSignHint = { fg = p.hint, bg = normal_bg },
    DiagnosticSignOk = { fg = p.ok, bg = normal_bg },

    DiagnosticDeprecated = { fg = p.outline, strikethrough = true },
    DiagnosticUnnecessary = { fg = p.comment },

    LspReferenceText = { bg = p.ref_bg },
    LspReferenceRead = { bg = p.ref_bg },
    LspReferenceWrite = { bg = p.visual_bg, bold = true },
    LspSignatureActiveParameter = { fg = p.on_primary, bg = p.primary, bold = true },
    LspInlayHint = { fg = p.comment, bg = p.surface_container, italic = true },
    LspCodeLens = { fg = p.comment, italic = true },
    LspCodeLensSeparator = { fg = p.outline_variant },

    -- GitSigns
    GitSignsAdd = { fg = p.ok, bg = normal_bg },
    GitSignsChange = { fg = p.info, bg = normal_bg },
    GitSignsDelete = { fg = p.error_fg, bg = normal_bg },
    GitSignsAddInline = { bg = p.diff_add_bg },
    GitSignsChangeInline = { bg = p.diff_change_bg },
    GitSignsDeleteInline = { bg = p.diff_delete_bg },

    -- Telescope
    TelescopeNormal = { fg = p.on_surface, bg = p.surface_container },
    TelescopeBorder = { fg = p.outline, bg = p.surface_container },
    TelescopeTitle = { fg = p.primary_fg, bg = p.surface_container, bold = true },
    TelescopePromptNormal = { fg = p.on_surface, bg = p.surface_high },
    TelescopePromptBorder = { fg = p.primary, bg = p.surface_high },
    TelescopePromptTitle = { fg = p.on_primary, bg = p.primary, bold = true },
    TelescopePromptPrefix = { fg = p.primary_fg, bg = p.surface_high },
    TelescopePromptCounter = { fg = p.on_surface_variant, bg = p.surface_high },
    TelescopeResultsNormal = { fg = p.on_surface, bg = p.surface_container },
    TelescopeResultsBorder = { fg = p.outline, bg = p.surface_container },
    TelescopeResultsTitle = { fg = p.secondary_fg, bg = p.surface_container, bold = true },
    TelescopePreviewNormal = { fg = p.on_surface, bg = p.surface_container },
    TelescopePreviewBorder = { fg = p.outline, bg = p.surface_container },
    TelescopePreviewTitle = { fg = p.info, bg = p.surface_container, bold = true },
    TelescopeSelection = { fg = p.on_surface, bg = p.visual_bg, bold = true },
    TelescopeSelectionCaret = { fg = p.primary_fg, bg = p.visual_bg },
    TelescopeMatching = { fg = p.primary_fg, bold = true },

    -- Lazy.nvim
    LazyNormal = { fg = p.on_surface, bg = p.surface_container },
    LazyH1 = { fg = p.on_primary, bg = p.primary, bold = true },
    LazyH2 = { fg = p.primary_fg, bold = true },
    LazyButton = { fg = p.on_surface, bg = p.surface_high },
    LazyButtonActive = { fg = p.on_primary, bg = p.primary, bold = true },
    LazyComment = { link = "Comment" },
    LazyCommit = { fg = p.info },
    LazyCommitIssue = { fg = p.warn },
    LazyCommitScope = { fg = p.secondary_fg, italic = true },
    LazyCommitType = { fg = p.primary_fg, bold = true },
    LazyDimmed = { fg = p.outline },
    LazyDir = { fg = p.info },
    LazyLocal = { fg = p.tertiary },
    LazyNoCond = { fg = p.error_fg },
    LazyOperator = { fg = p.secondary_fg },
    LazyProgressDone = { fg = p.primary_fg },
    LazyProgressTodo = { fg = p.outline_variant },
    LazyProp = { fg = p.on_surface_variant },
    LazyReasonCmd = { fg = p.warn },
    LazyReasonEvent = { fg = p.tertiary },
    LazyReasonFt = { fg = p.info },
    LazyReasonImport = { fg = p.on_surface },
    LazyReasonKeys = { fg = p.secondary_fg },
    LazyReasonPlugin = { fg = p.primary_fg },
    LazyReasonRuntime = { fg = p.ok },
    LazyReasonSource = { fg = p.info },
    LazyReasonStart = { fg = p.ok },
    LazySpecial = { fg = p.primary_fg },
    LazyTaskOutput = { fg = p.on_surface },
    LazyUrl = { fg = p.info, underline = true },
    LazyValue = { fg = p.ok },

    -- Blink.cmp
    BlinkCmpMenu = { fg = p.on_surface, bg = p.surface_container },
    BlinkCmpMenuBorder = { fg = p.outline, bg = p.surface_container },
    BlinkCmpMenuSelection = { fg = p.on_surface, bg = p.visual_bg, bold = true },
    BlinkCmpScrollBarThumb = { bg = p.outline },
    BlinkCmpScrollBarGutter = { bg = p.surface_high },
    BlinkCmpLabel = { fg = p.on_surface },
    BlinkCmpLabelDeprecated = { fg = p.outline, strikethrough = true },
    BlinkCmpLabelMatch = { fg = p.primary_fg, bold = true },
    BlinkCmpLabelDetail = { fg = p.on_surface_variant },
    BlinkCmpLabelDescription = { fg = p.comment },
    BlinkCmpKind = { fg = p.secondary_fg },
    BlinkCmpKindText = { fg = p.on_surface_variant },
    BlinkCmpKindMethod = { fg = p.info },
    BlinkCmpKindFunction = { fg = p.info },
    BlinkCmpKindConstructor = { fg = p.warn },
    BlinkCmpKindField = { fg = p.secondary_fg },
    BlinkCmpKindVariable = { fg = p.on_surface },
    BlinkCmpKindClass = { fg = p.warn },
    BlinkCmpKindInterface = { fg = p.warn },
    BlinkCmpKindModule = { fg = p.secondary_fg },
    BlinkCmpKindProperty = { fg = p.secondary_fg },
    BlinkCmpKindUnit = { fg = p.tertiary },
    BlinkCmpKindValue = { fg = p.tertiary },
    BlinkCmpKindEnum = { fg = p.warn },
    BlinkCmpKindKeyword = { fg = p.primary_fg },
    BlinkCmpKindSnippet = { fg = p.ok },
    BlinkCmpKindColor = { fg = p.tertiary },
    BlinkCmpKindFile = { fg = p.info },
    BlinkCmpKindReference = { fg = p.secondary_fg },
    BlinkCmpKindFolder = { fg = p.info },
    BlinkCmpKindEnumMember = { fg = p.tertiary },
    BlinkCmpKindConstant = { fg = p.tertiary },
    BlinkCmpKindStruct = { fg = p.warn },
    BlinkCmpKindEvent = { fg = p.primary_fg },
    BlinkCmpKindOperator = { fg = p.secondary_fg },
    BlinkCmpKindTypeParameter = { fg = p.warn },
    BlinkCmpDoc = { fg = p.on_surface, bg = p.surface_container },
    BlinkCmpDocBorder = { fg = p.outline, bg = p.surface_container },
    BlinkCmpDocSeparator = { fg = p.outline_variant, bg = p.surface_container },
    BlinkCmpSignatureHelp = { fg = p.on_surface, bg = p.surface_container },
    BlinkCmpSignatureHelpBorder = { fg = p.outline, bg = p.surface_container },
    BlinkCmpGhostText = { fg = p.comment, italic = true },

    -- nvim-cmp
    CmpItemAbbr = { fg = p.on_surface },
    CmpItemAbbrDeprecated = { fg = p.outline, strikethrough = true },
    CmpItemAbbrMatch = { fg = p.primary_fg, bold = true },
    CmpItemAbbrMatchFuzzy = { fg = p.primary_fg, bold = true },
    CmpItemMenu = { fg = p.comment },
    CmpItemKind = { fg = p.secondary_fg },
    CmpItemKindText = { link = "BlinkCmpKindText" },
    CmpItemKindMethod = { link = "BlinkCmpKindMethod" },
    CmpItemKindFunction = { link = "BlinkCmpKindFunction" },
    CmpItemKindConstructor = { link = "BlinkCmpKindConstructor" },
    CmpItemKindField = { link = "BlinkCmpKindField" },
    CmpItemKindVariable = { link = "BlinkCmpKindVariable" },
    CmpItemKindClass = { link = "BlinkCmpKindClass" },
    CmpItemKindInterface = { link = "BlinkCmpKindInterface" },
    CmpItemKindModule = { link = "BlinkCmpKindModule" },
    CmpItemKindProperty = { link = "BlinkCmpKindProperty" },
    CmpItemKindUnit = { link = "BlinkCmpKindUnit" },
    CmpItemKindValue = { link = "BlinkCmpKindValue" },
    CmpItemKindEnum = { link = "BlinkCmpKindEnum" },
    CmpItemKindKeyword = { link = "BlinkCmpKindKeyword" },
    CmpItemKindSnippet = { link = "BlinkCmpKindSnippet" },
    CmpItemKindColor = { link = "BlinkCmpKindColor" },
    CmpItemKindFile = { link = "BlinkCmpKindFile" },
    CmpItemKindReference = { link = "BlinkCmpKindReference" },
    CmpItemKindFolder = { link = "BlinkCmpKindFolder" },
    CmpItemKindEnumMember = { link = "BlinkCmpKindEnumMember" },
    CmpItemKindConstant = { link = "BlinkCmpKindConstant" },
    CmpItemKindStruct = { link = "BlinkCmpKindStruct" },
    CmpItemKindEvent = { link = "BlinkCmpKindEvent" },
    CmpItemKindOperator = { link = "BlinkCmpKindOperator" },
    CmpItemKindTypeParameter = { link = "BlinkCmpKindTypeParameter" },

    -- IndentBlankline
    IblIndent = { fg = p.outline_variant },
    IblScope = { fg = p.outline },

    -- Neo-tree
    NeoTreeNormal = { fg = p.on_surface, bg = p.surface_container },
    NeoTreeNormalNC = { fg = p.on_surface_variant, bg = p.surface_container },
    NeoTreeFloatBorder = { fg = p.outline, bg = p.surface_container },
    NeoTreeFloatTitle = { fg = p.primary_fg, bg = p.surface_container, bold = true },
    NeoTreeDirectoryName = { fg = p.info },
    NeoTreeDirectoryIcon = { fg = p.info },
    NeoTreeRootName = { fg = p.primary_fg, bold = true },
    NeoTreeFileName = { fg = p.on_surface },
    NeoTreeFileIcon = { fg = p.on_surface_variant },
    NeoTreeSymbolicLinkTarget = { fg = p.tertiary },
    NeoTreeIndentMarker = { fg = p.outline_variant },
    NeoTreeExpander = { fg = p.outline },
    NeoTreeGitAdded = { fg = p.ok },
    NeoTreeGitModified = { fg = p.info },
    NeoTreeGitDeleted = { fg = p.error_fg },
    NeoTreeGitUntracked = { fg = p.tertiary },
    NeoTreeGitIgnored = { fg = p.comment },
    NeoTreeGitConflict = { fg = p.error_fg, bold = true },
    NeoTreeGitRenamed = { fg = p.warn },
    NeoTreeGitStaged = { fg = p.ok },
    NeoTreeCursorLine = { bg = p.visual_bg },
    NeoTreeDimText = { fg = p.comment },
    NeoTreeTitleBar = { fg = p.on_primary, bg = p.primary, bold = true },
    NeoTreeWinSeparator = { fg = p.outline_variant, bg = p.surface_container },

    -- Oil.nvim
    OilDir = { fg = p.info, bold = true },
    OilDirIcon = { fg = p.info },
    OilLink = { fg = p.tertiary, underline = true },
    OilLinkTarget = { fg = p.on_surface_variant },
    OilSocket = { fg = p.hint },
    OilFile = { fg = p.on_surface },
    OilCreate = { fg = p.ok },
    OilDelete = { fg = p.error_fg },
    OilMove = { fg = p.warn },
    OilCopy = { fg = p.info },
    OilChange = { fg = p.warn },
    OilRestore = { fg = p.ok },
    OilPurge = { fg = p.error_fg, bold = true },
    OilTrash = { fg = p.error_fg },
    OilTrashSourcePath = { fg = p.comment },
}

for group, opts in pairs(groups) do
    nvim_set_hl(0, group, opts)
end

-- Terminal palette
vim.g.terminal_color_0 = is_light and p.on_surface or p.surface_container
vim.g.terminal_color_1 = p.error_fg
vim.g.terminal_color_2 = p.ok
vim.g.terminal_color_3 = p.warn
vim.g.terminal_color_4 = p.info
vim.g.terminal_color_5 = p.tertiary
vim.g.terminal_color_6 = p.secondary_fg
vim.g.terminal_color_7 = is_light and p.surface_container or p.on_surface
vim.g.terminal_color_8 = p.comment
vim.g.terminal_color_9 = p.error_fg
vim.g.terminal_color_10 = p.ok
vim.g.terminal_color_11 = p.warn
vim.g.terminal_color_12 = p.info
vim.g.terminal_color_13 = p.primary_fg
vim.g.terminal_color_14 = p.hint
vim.g.terminal_color_15 = is_light and p.surface or p.on_surface

-- Live-reload when sync-glass-colors.sh updates nvim-palette.lua
vim.api.nvim_create_autocmd("Signal", {
    pattern = "SIGUSR1",
    group = vim.api.nvim_create_augroup("tonal_live_reload", { clear = true }),
    callback = function()
        vim.schedule(function()
            pcall(vim.cmd.colorscheme, "tonal")
        end)
    end,
})
