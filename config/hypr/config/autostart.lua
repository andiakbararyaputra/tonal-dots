-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

hl.on("hyprland.start", function ()
    local home = os.getenv("HOME")
    hl.exec_cmd("uwsm app -- noctalia")
    hl.exec_cmd("uwsm app -- " .. home .. "/.config/hypr/scripts/mpris-playing.sh")
    hl.exec_cmd(home .. "/.config/noctalia/hooks/power-profile.sh")
end)
