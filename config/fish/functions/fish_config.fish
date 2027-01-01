function fish_config --description 'Fast-path startup default theme load; delegate interactive calls upstream'
    if test (builtin count $argv) -eq 4 \
        -a "$argv[1]" = theme \
        -a "$argv[2]" = choose \
        -a "$argv[3]" = default \
        -a "$argv[4]" = --no-override
        # Set default.theme variables not overridden by config.fish (honoring --no-override)
        set -q fish_color_cancel; or set -g fish_color_cancel -r
        set -q fish_color_cwd; or set -g fish_color_cwd green
        set -q fish_color_cwd_root; or set -g fish_color_cwd_root red
        set -q fish_color_history_current; or set -g fish_color_history_current --bold
        set -q fish_color_host; or set -g fish_color_host normal
        set -q fish_color_host_remote; or set -g fish_color_host_remote yellow
        set -q fish_color_status; or set -g fish_color_status red
        set -q fish_color_user; or set -g fish_color_user brgreen
        return 0
    end

    functions -e fish_config
    if status list-files functions/fish_config.fish &>/dev/null
        status get-file functions/fish_config.fish | source
    else if test -r "$__fish_data_dir/functions/fish_config.fish"
        source "$__fish_data_dir/functions/fish_config.fish"
    end
    fish_config $argv
end
