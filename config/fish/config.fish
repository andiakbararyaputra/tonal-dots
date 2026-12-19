# Environment (also applies to non-interactive shells)
fish_add_path -g ~/.local/bin ~/.cargo/bin ~/go/bin
set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx MANROFFOPT -c
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
set -gx BAT_THEME ansi

if status is-interactive
    # Adaptive ANSI palette synced with Noctalia Dark/Light terminal themes
    set -g fish_color_normal normal
    set -g fish_color_command blue
    set -g fish_color_keyword magenta
    set -g fish_color_quote green
    set -g fish_color_redirection cyan
    set -g fish_color_end yellow
    set -g fish_color_error red
    set -g fish_color_param normal
    set -g fish_color_option cyan
    set -g fish_color_comment brblack
    set -g fish_color_selection --background=brblack
    set -g fish_color_search_match --background=brblack
    set -g fish_color_operator cyan
    set -g fish_color_escape magenta
    set -g fish_color_autosuggestion brblack
    set -g fish_color_valid_path --underline
    set -g fish_pager_color_progress brblack
    set -g fish_pager_color_prefix cyan --bold --underline
    set -g fish_pager_color_completion normal
    set -g fish_pager_color_description brblack
    set -g fish_pager_color_selected_background --background=brblack

    # Prompt, direnv, zoxide, fzf (init scripts cached in ~/.cache/fish)
    __cached_source starship init fish --print-full-init
    __cached_source direnv hook fish
    __cached_source zoxide init fish --cmd cd

    set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
    set -gx FZF_DEFAULT_OPTS "--color=16 --height=45% --layout=reverse --border=rounded --margin=1,2 --padding=0,1 --info=inline-right --prompt='❯ ' --pointer='▸' --marker='•'"
    set -gx FZF_CTRL_T_COMMAND $FZF_DEFAULT_COMMAND
    set -gx FZF_CTRL_T_OPTS "--preview 'bat --color=always --style=numbers --line-range=:300 {}'"
    set -gx FZF_ALT_C_COMMAND 'fd --type d --hidden --follow --exclude .git'
    set -gx FZF_ALT_C_OPTS "--preview 'eza --tree --level=2 --icons=always --color=always {}'"
    __cached_source fzf --fish

    # Collapse previous prompts to just the prompt character
    function starship_transient_prompt_func
        starship module character $argv
    end
    functions -q enable_transience && enable_transience

    # Notify when commands longer than 10s finish (from cachyos-fish-config)
    set -g __done_min_cmd_duration 10000
    test -f /usr/share/cachyos-fish-config/conf.d/done.fish
    and source /usr/share/cachyos-fish-config/conf.d/done.fish

    # Better ls
    type -q eza && alias ls='eza --icons=auto --group-directories-first'

    # Abbrs
    abbr lg 'lazygit'
    abbr gd 'git diff'
    abbr ga 'git add'
    abbr gaa 'git add .'
    abbr gc 'git commit'
    abbr gcam 'git commit -am'
    abbr gl 'git log --oneline --graph --decorate'
    abbr gs 'git status'
    abbr gst 'git stash'
    abbr gsp 'git stash pop'
    abbr gp 'git push'
    abbr gpl 'git pull'
    abbr gsw 'git switch'
    abbr gsm --function __abbr_git_switch_default
    abbr gb 'git branch'
    abbr gbd 'git branch -d'
    abbr gco 'git checkout'
    abbr gsh 'git show'

    abbr l 'ls'
    abbr ll 'eza --icons=auto --group-directories-first --long --git --header --no-user'
    abbr la 'ls -a'
    abbr lla 'eza --icons=auto --group-directories-first --long --git --header --no-user -a'
    abbr lt 'eza --icons=auto --group-directories-first --tree --level=2'
    abbr ff 'fastfetch'
end
