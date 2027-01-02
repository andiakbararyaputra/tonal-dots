function frg --description 'Live ripgrep + fzf search with bat preview; Enter opens match in $EDITOR'
    if not command -q rg
        echo 'frg: ripgrep (rg) is not installed' >&2
        if status is-interactive
            commandline -f repaint
        end
        return 1
    end
    if not command -q fzf
        echo 'frg: fzf is not installed' >&2
        if status is-interactive
            commandline -f repaint
        end
        return 1
    end

    set -l initial_query (string join ' ' -- $argv)
    set -l rg_prefix 'rg --column --line-number --no-heading --color=always --smart-case'
    set -l preview_cmd 'sed -n "{2}p" {1}'
    if command -q bat
        set preview_cmd 'bat --color=always --style=numbers --highlight-line {2} {1}'
    end

    set -lx SHELL /bin/sh
    set -l selection (
        fzf --disabled --ansi \
            --query "$initial_query" \
            --delimiter : \
            --prompt 'rg ❯ ' \
            --bind "start:reload:$rg_prefix {q} || true" \
            --bind "change:reload:sleep 0.05; $rg_prefix {q} || true" \
            --preview "$preview_cmd" \
            --preview-window 'up,60%,border-bottom,+{2}+3/3,~3'
    )

    if test -n "$selection"
        set -l parts (string split -m 2 ':' -- "$selection")
        set -l file "$parts[1]"
        set -l line "$parts[2]"
        if test -n "$file"; and test -n "$line"
            set -l editor nvim
            if set -q EDITOR; and test -n "$EDITOR"
                set editor (string split ' ' -- "$EDITOR")
            end
            $editor "+$line" -- "$file"
        end
    end

    if status is-interactive
        commandline -f repaint
    end
end
