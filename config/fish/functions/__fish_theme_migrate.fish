function __fish_theme_migrate
    functions -e __fish_theme_migrate
    if not set -q __fish_initialized; or test "$__fish_initialized" -ge 4300 2>/dev/null
        return 0
    end
    if status list-files functions/__fish_theme_migrate.fish &>/dev/null
        status get-file functions/__fish_theme_migrate.fish | source
        __fish_theme_migrate $argv
    end
end
