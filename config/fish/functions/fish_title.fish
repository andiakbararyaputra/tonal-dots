# Overrides pure's vendor fish_title, which depends on pure_* variables
function fish_title --argument-names last_command
    set -l folder $PWD
    if test -n "$HOME" -a "$HOME" != "/"
        if test "$folder" = "$HOME"
            set folder '~'
        else if string match -q -- "$HOME/*" "$folder"
            set folder (string replace -- "$HOME" '~' "$folder")
        end
    end
    if string match -rq '[[:cntrl:]]' -- "$folder"
        set folder (string replace -ra '[[:cntrl:]]' '' -- "$folder")
    end
    set -l current (status current-command)
    if test -n "$last_command"
        echo "$folder: $last_command - $current"
    else
        echo "$folder - $current"
    end
end
