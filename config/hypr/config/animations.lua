-- Default curves and animations, see https://wiki.hypr.land/configuring/core/animations/
-- Exports apply_default() / apply_eco() so Eco Mode can tighten transitions cleanly
-- and restore the exact default curves/speeds on exit or reload.

local M = {}

-- Default beziers
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })
hl.curve("overshoot",      { type = "bezier", points = { {0.5, 0.9},   {0.1, 1.1}   } })
hl.curve("ecoSnap",        { type = "bezier", points = { {0.2, 0.9},   {0.2, 1.0}   } })
hl.curve("glassOut",       { type = "bezier", points = { {0.16, 1},    {0.3, 1}     } })
hl.curve("softDecel",      { type = "bezier", points = { {0.22, 1},    {0.36, 1}    } })

-- Default springs (tuned for crisp, low-frame-count settle without spring tail)
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 560, dampening = 38 })
hl.curve("rubber",         { type = "spring", mass = 1, stiffness = 200, dampening = 15 })

function M.apply_default()
    hl.animation({ leaf = "global",              enabled = true, speed = 2.6, bezier = "quick"                        })
    hl.animation({ leaf = "windows",             enabled = true, speed = 2.6, spring = "easy",         style = "slide" })
    hl.animation({ leaf = "windowsIn",           enabled = true, speed = 2.5, spring = "easy",         style = "popin 88%" })
    hl.animation({ leaf = "windowsOut",          enabled = true, speed = 2.0, bezier = "quick",        style = "popin 85%" })
    hl.animation({ leaf = "windowsMove",         enabled = true, speed = 2.6, spring = "easy" })
    hl.animation({ leaf = "layersIn",            enabled = true, speed = 2.2, bezier = "glassOut",     style = "popin 92%" })
    hl.animation({ leaf = "layersOut",           enabled = true, speed = 1.8, bezier = "quick",        style = "fade" })
    hl.animation({ leaf = "fade",                enabled = true, speed = 2.2, bezier = "quick"                        })
    hl.animation({ leaf = "fadeLayersIn",        enabled = true, speed = 2.0, bezier = "glassOut"                     })
    hl.animation({ leaf = "fadeLayersOut",       enabled = true, speed = 1.6, bezier = "quick"                        })
    hl.animation({ leaf = "border",              enabled = true, speed = 3.2, bezier = "softDecel"                    })
    hl.animation({ leaf = "fadeGlow",            enabled = true, speed = 2.6, bezier = "softDecel"                    })
    hl.animation({ leaf = "fadeDim",             enabled = true, speed = 2.6, bezier = "softDecel"                    })
    hl.animation({ leaf = "fadeShadow",          enabled = true, speed = 2.6, bezier = "softDecel"                    })
    hl.animation({ leaf = "zoomFactor",          enabled = true, speed = 2.5, bezier = "easeOutQuint"                 })
    hl.animation({ leaf = "workspaces",          enabled = true, speed = 3.8, bezier = "easeOutQuint", style = "slide" })
    hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 2.0, bezier = "quick",        style = "slide top" })
    hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 1.8, bezier = "quick",        style = "slide bottom" })
end

function M.apply_eco()
    -- Keep animations enabled for spatial orientation, with fast settle & no spring oscillation.
    hl.animation({ leaf = "global",              enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "windows",             enabled = true, speed = 1.2, bezier = "ecoSnap", style = "slide"     })
    hl.animation({ leaf = "windowsIn",           enabled = true, speed = 1.2, bezier = "ecoSnap", style = "popin 92%" })
    hl.animation({ leaf = "windowsOut",          enabled = true, speed = 1.0, bezier = "ecoSnap", style = "popin 92%" })
    hl.animation({ leaf = "windowsMove",         enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "layersIn",            enabled = true, speed = 1.2, bezier = "ecoSnap", style = "popin 92%" })
    hl.animation({ leaf = "layersOut",           enabled = true, speed = 1.0, bezier = "ecoSnap", style = "fade"      })
    hl.animation({ leaf = "fade",                enabled = true, speed = 1.0, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "fadeLayersIn",        enabled = true, speed = 1.1, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "fadeLayersOut",       enabled = true, speed = 1.0, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "border",              enabled = true, speed = 1.4, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "fadeGlow",            enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "fadeDim",             enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "fadeShadow",          enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "zoomFactor",          enabled = true, speed = 1.2, bezier = "ecoSnap"                      })
    hl.animation({ leaf = "workspaces",          enabled = true, speed = 1.6, bezier = "ecoSnap", style = "slide"     })
    hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 1.2, bezier = "ecoSnap", style = "slide top" })
    hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 1.0, bezier = "ecoSnap", style = "slide bottom" })
end

M.apply_default()

return M
