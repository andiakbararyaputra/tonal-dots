function cb --description 'Universal Wayland clipboard helper (copy stdin/file or paste)'
    if test (count $argv) -gt 0
        switch "$argv[1]"
            case -h --help
                echo 'usage: <cmd> | cb   (copy stdin)'
                echo '       cb <file>    (copy file contents)'
                echo '       cb [-p]      (paste clipboard)'
                return 0
            case -p --paste
                if not command -q wl-paste
                    echo 'cb: wl-paste is not installed' >&2
                    return 1
                end
                wl-paste
                return $status
        end

        if test (count $argv) -eq 1; and test -f "$argv[1]"
            if not command -q wl-copy
                echo 'cb: wl-copy is not installed' >&2
                return 1
            end
            wl-copy < "$argv[1]"
            return $status
        end

        echo "cb: file not found: $argv[1]" >&2
        return 1
    end

    if not isatty stdin
        if not command -q wl-copy
            echo 'cb: wl-copy is not installed' >&2
            return 1
        end
        wl-copy
    else
        if not command -q wl-paste
            echo 'cb: wl-paste is not installed' >&2
            return 1
        end
        wl-paste
    end
end
