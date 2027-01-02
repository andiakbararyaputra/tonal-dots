function tmp --description 'Create a scratch directory in XDG_RUNTIME_DIR and cd into it'
    set -l base /tmp
    if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
        set base "$XDG_RUNTIME_DIR"
    end

    set -l today (date +%Y%m%d)
    set -l dir (mktemp -d "$base/tonal-scratch-$today-XXXXXX"); or return 1
    cd -- "$dir"; and printf '%s\n' "$dir"
end
