function fkill --description 'Interactive process killer using ps + fzf multi-select (default SIGTERM)'
    if not command -q fzf
        echo 'fkill: fzf is not installed' >&2
        return 1
    end

    set -l sig TERM
    if test (count $argv) -ge 1
        set sig (string replace -r '^-' '' -- "$argv[1]")
    end

    set -l user (id -un)
    set -l rows
    if test (id -u) -eq 0
        set rows (ps -eo pid=,ppid=,%cpu=,%mem=,stat=,comm=,args= --sort=-%mem)
    else
        set rows (ps -u "$user" -o pid=,ppid=,%cpu=,%mem=,stat=,comm=,args= --sort=-%mem)
    end

    set -l picked (
        printf '%s\n' $rows |
            fzf -m --reverse --height=50% \
                --prompt "kill -s $sig ❯ " \
                --header 'Tab: select multiple · Enter: send signal'
    )
    test (count $picked) -gt 0; or return 0

    set -l pids
    for line in $picked
        set -l trimmed (string trim -- "$line")
        set -l pid (string split -m 1 ' ' -- "$trimmed")[1]
        if string match -qr '^[0-9]+$' -- "$pid"
            set -a pids "$pid"
        end
    end

    if test (count $pids) -gt 0
        kill -s "$sig" -- $pids
    end
end
