function fgl --description 'Interactive git log browser with fzf (Ctrl-Y copies hash, Enter views commit)'
    if not command -q git; or not command -q fzf
        echo 'fgl: git and fzf are required' >&2
        if status is-interactive
            commandline -f repaint
        end
        return 1
    end

    if not git rev-parse --is-inside-work-tree >/dev/null 2>&1
        echo 'fgl: not inside a git repository' >&2
        if status is-interactive
            commandline -f repaint
        end
        return 1
    end

    set -lx SHELL /bin/sh
    set -l hash_expr 'echo {} | grep -oE "[a-f0-9]{7,}" | head -n 1'
    set -l preview_cmd "h=\$($hash_expr); [ -n \"\$h\" ] && git show --stat --patch --color=always \"\$h\""
    set -l view_cmd "h=\$($hash_expr); [ -n \"\$h\" ] && git show --stat --patch --color=always \"\$h\" | less -R"
    set -l copy_cmd "h=\$($hash_expr); [ -n \"\$h\" ] && printf '%s' \"\$h\" | wl-copy >/dev/null 2>&1"

    git log --graph --color=always \
        --format='%C(auto)%h%d %s %C(black)%C(bold)%cr %C(dim)%an%C(reset)' $argv |
        fzf --ansi --no-sort --reverse --tiebreak=index \
            --prompt 'git log ❯ ' \
            --header 'Enter: view commit · Ctrl-Y: copy hash' \
            --preview "$preview_cmd" \
            --preview-window 'right,60%,border-left' \
            --bind "ctrl-y:execute-silent($copy_cmd)+abort" \
            --bind "enter:execute($view_cmd)"

    if status is-interactive
        commandline -f repaint
    end
end
