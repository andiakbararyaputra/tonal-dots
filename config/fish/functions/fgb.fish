function fgb --description 'Interactive git branch, remote, and worktree switcher with git log preview'
    if not command -q git; or not command -q fzf
        echo 'fgb: git and fzf are required' >&2
        return 1
    end

    if not git rev-parse --is-inside-work-tree >/dev/null 2>&1
        echo 'fgb: not inside a git repository' >&2
        return 1
    end

    set -l cur_top (git rev-parse --show-toplevel 2>/dev/null)
    set -l items

    # Linked worktrees (excluding current worktree)
    set -l wt_path ''
    set -l wt_branch ''
    for line in (git worktree list --porcelain 2>/dev/null)
        if string match -q 'worktree *' -- "$line"
            set wt_path (string replace 'worktree ' '' -- "$line")
            set wt_branch ''
        else if string match -q 'branch refs/heads/*' -- "$line"
            set wt_branch (string replace 'branch refs/heads/' '' -- "$line")
        else if test -z "$line"
            if test -n "$wt_path"; and test "$wt_path" != "$cur_top"
                set -l ref (test -n "$wt_branch"; and echo "$wt_branch"; or echo HEAD)
                set -l label (test -n "$wt_branch"; and echo "$wt_branch -> $wt_path"; or echo "$wt_path")
                set -a items (printf 'worktree\t%s\t%s\t\e[36m[wt]\e[0m %s' "$ref" "$wt_path" "$label")
            end
            set wt_path ''
            set wt_branch ''
        end
    end
    if test -n "$wt_path"; and test "$wt_path" != "$cur_top"
        set -l ref (test -n "$wt_branch"; and echo "$wt_branch"; or echo HEAD)
        set -l label (test -n "$wt_branch"; and echo "$wt_branch -> $wt_path"; or echo "$wt_path")
        set -a items (printf 'worktree\t%s\t%s\t\e[36m[wt]\e[0m %s' "$ref" "$wt_path" "$label")
    end

    # Local branches
    for br in (git for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads 2>/dev/null)
        set -a items (printf 'local\t%s\t\t\e[32m[local]\e[0m %s' "$br" "$br")
    end

    # Remote branches (skipping symbolic HEAD pointers)
    for rbr in (git for-each-ref --sort=-committerdate --format='%(refname:short)' refs/remotes 2>/dev/null)
        string match -q '*/HEAD' -- "$rbr"; and continue
        set -a items (printf 'remote\t%s\t\t\e[35m[remote]\e[0m %s' "$rbr" "$rbr")
    end

    if test (count $items) -eq 0
        echo 'fgb: no branches found' >&2
        return 1
    end

    set -lx SHELL /bin/sh
    set -l tab \t
    set -l picked (
        printf '%s\n' $items |
            fzf --ansi --reverse --delimiter "$tab" --with-nth 4 \
                --prompt 'branch ❯ ' \
                --preview 'git log --oneline --graph --decorate --color=always -n 40 {2}' \
                --preview-window 'right,55%,border-left'
    )
    test -n "$picked"; or return 0

    set -l parts (string split "$tab" -- "$picked")
    set -l kind "$parts[1]"
    set -l ref "$parts[2]"
    set -l target_path "$parts[3]"

    switch "$kind"
        case worktree
            cd -- "$target_path"
        case local
            git switch -- "$ref"
        case remote
            set -l local_name (string replace -r '^[^/]+/' '' -- "$ref")
            if git show-ref --verify --quiet "refs/heads/$local_name" 2>/dev/null
                git switch -- "$local_name"
            else
                git switch --track "$ref"
            end
    end
end
