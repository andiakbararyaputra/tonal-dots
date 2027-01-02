# Fish Tab completions for the standalone `tonal` CLI (autoloaded on demand; zero startup cost).

function __tonal_needs_subcmd
    not __fish_seen_subcommand_from status theme look mode eco game dnd caffeine nightlight pomo preset qr ocr rec notes snippet wifi reload doctor help
end

function __tonal_complete_presets
    set -l state_home "$HOME/.local/state"
    if set -q XDG_STATE_HOME; and test -n "$XDG_STATE_HOME"
        set state_home "$XDG_STATE_HOME"
    end
    set -l file "$state_home/noctalia/workspace-presets.json"
    if test -s "$file"; and command -q jq
        jq -r '(.presets // {}) | keys[]' "$file" 2>/dev/null
    end
end

function __tonal_complete_snippets
    set -l state_home "$HOME/.local/state"
    if set -q XDG_STATE_HOME; and test -n "$XDG_STATE_HOME"
        set state_home "$XDG_STATE_HOME"
    end
    set -l file "$state_home/noctalia/pinned-snippets.json"
    if test -s "$file"; and command -q jq
        jq -r 'if type == "array" then .[] | select(.label != null and .label != "") | .label else empty end' "$file" 2>/dev/null
    end
end

complete -c tonal -f

# Top-level commands
complete -c tonal -n __tonal_needs_subcmd -a status     -d 'Show desktop status summary & RSS'
complete -c tonal -n __tonal_needs_subcmd -a theme      -d 'Get or switch dark/light theme'
complete -c tonal -n __tonal_needs_subcmd -a look       -d 'Get, set, or cycle Liquid Glass preset'
complete -c tonal -n __tonal_needs_subcmd -a mode       -d 'Toggle or set desktop modes'
complete -c tonal -n __tonal_needs_subcmd -a eco        -d 'Toggle/set Eco Mode'
complete -c tonal -n __tonal_needs_subcmd -a game       -d 'Toggle/set Gaming Mode'
complete -c tonal -n __tonal_needs_subcmd -a dnd        -d 'Toggle/set Do Not Disturb'
complete -c tonal -n __tonal_needs_subcmd -a caffeine   -d 'Toggle/set Caffeine'
complete -c tonal -n __tonal_needs_subcmd -a nightlight -d 'Toggle/set Night Light'
complete -c tonal -n __tonal_needs_subcmd -a pomo       -d 'Control Desk Clock Pomodoro timer'
complete -c tonal -n __tonal_needs_subcmd -a preset     -d 'Manage workspace layout presets'
complete -c tonal -n __tonal_needs_subcmd -a qr         -d 'Scan, share, or print QR codes'
complete -c tonal -n __tonal_needs_subcmd -a ocr        -d 'Capture screen region OCR to clipboard'
complete -c tonal -n __tonal_needs_subcmd -a rec        -d 'Start, stop, or inspect screen recording'
complete -c tonal -n __tonal_needs_subcmd -a notes      -d 'Open, edit, or append Quick Notes'
complete -c tonal -n __tonal_needs_subcmd -a snippet    -d 'List, copy, or pin clipboard snippets'
complete -c tonal -n __tonal_needs_subcmd -a wifi       -d 'List Wi-Fi networks or open picker'
complete -c tonal -n __tonal_needs_subcmd -a reload     -d 'Reload Hyprland, Noctalia & sync hooks'
complete -c tonal -n __tonal_needs_subcmd -a doctor     -d 'Run tonal-dots health diagnostics'
complete -c tonal -n __tonal_needs_subcmd -a help       -d 'Show usage help'
complete -c tonal -n __tonal_needs_subcmd -s h -l help  -d 'Show usage help'

# theme
complete -c tonal -n '__fish_seen_subcommand_from theme; and __fish_is_nth_token 2' -a dark   -d 'Switch to dark theme'
complete -c tonal -n '__fish_seen_subcommand_from theme; and __fish_is_nth_token 2' -a light  -d 'Switch to light theme'
complete -c tonal -n '__fish_seen_subcommand_from theme; and __fish_is_nth_token 2' -a toggle -d 'Toggle dark/light theme'
complete -c tonal -n '__fish_seen_subcommand_from theme; and __fish_is_nth_token 2' -a get    -d 'Print current theme mode'

# look
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a crystal   -d 'Crystal Liquid Glass preset'
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a editorial -d 'Editorial Liquid Glass preset'
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a zen       -d 'Zen Liquid Glass preset'
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a ink       -d 'Ink Liquid Glass preset'
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a cycle     -d 'Cycle to next look preset'
complete -c tonal -n '__fish_seen_subcommand_from look; and __fish_is_nth_token 2' -a get       -d 'Print current look preset'

# mode & direct mode shorthands
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 2' -a eco        -d 'Eco Mode (48Hz + low GPU)'
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 2' -a game       -d 'Gaming Mode'
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 2' -a dnd        -d 'Do Not Disturb'
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 2' -a caffeine   -d 'Caffeine (idle inhibitor)'
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 2' -a nightlight -d 'Night Light warmth filter'
complete -c tonal -n '__fish_seen_subcommand_from mode; and __fish_is_nth_token 3' -a 'on off toggle'
complete -c tonal -n '__fish_seen_subcommand_from eco game dnd caffeine nightlight; and __fish_is_nth_token 2' -a 'on off toggle'

# pomo
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_is_nth_token 2' -a toggle -d 'Start, pause, resume, or confirm next focus'
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_is_nth_token 2' -a start  -d 'Start focus timer (optional minutes)'
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_is_nth_token 2' -a skip   -d 'Skip to next Pomodoro phase'
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_is_nth_token 2' -a reset  -d 'Stop and reset Pomodoro cycles'
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_is_nth_token 2' -a status -d 'Print live Pomodoro status'
complete -c tonal -n '__fish_seen_subcommand_from pomo; and __fish_seen_subcommand_from start; and __fish_is_nth_token 3' -a '15 25 50' -d 'Focus duration (minutes)'

# preset
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_is_nth_token 2' -a list   -d 'List saved workspace presets'
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_is_nth_token 2' -a load   -d 'Restore a workspace preset'
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_is_nth_token 2' -a save   -d 'Save current workspace as preset'
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_is_nth_token 2' -a delete -d 'Delete a workspace preset'
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_is_nth_token 2' -a menu   -d 'Open Quick Hub preset menu'
complete -c tonal -n '__fish_seen_subcommand_from preset; and __fish_seen_subcommand_from load save delete; and __fish_is_nth_token 3' -a '(__tonal_complete_presets)' -d 'Workspace preset'

# qr
complete -c tonal -n '__fish_seen_subcommand_from qr; and __fish_is_nth_token 2' -a scan  -d 'Scan QR code from screen region'
complete -c tonal -n '__fish_seen_subcommand_from qr; and __fish_is_nth_token 2' -a clip  -d 'Generate QR PNG from clipboard'
complete -c tonal -n '__fish_seen_subcommand_from qr; and __fish_is_nth_token 2' -a wifi  -d 'Share active Wi-Fi credentials as QR'
complete -c tonal -n '__fish_seen_subcommand_from qr; and __fish_is_nth_token 2' -a menu  -d 'Open QR toolkit menu'
complete -c tonal -n '__fish_seen_subcommand_from qr; and __fish_is_nth_token 2' -l tty   -d 'Render UTF-8 QR in terminal'
complete -c tonal -n '__fish_seen_subcommand_from qr; and contains -- --tty (commandline -opc); and __fish_is_nth_token 3' -a clip -d 'Encode clipboard contents'

# rec
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_is_nth_token 2' -a toggle     -d 'Toggle screen recording or open menu'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_is_nth_token 2' -a region     -d 'Record selected screen region'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_is_nth_token 2' -a fullscreen -d 'Record fullscreen output'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_is_nth_token 2' -a stop       -d 'Stop active screen recording'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_is_nth_token 2' -a status     -d 'Show recording status'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_seen_subcommand_from region fullscreen' -l audio -d 'Include desktop audio'
complete -c tonal -n '__fish_seen_subcommand_from rec; and __fish_seen_subcommand_from region fullscreen' -l mic   -d 'Include microphone audio'

# notes
complete -c tonal -n '__fish_seen_subcommand_from notes; and __fish_is_nth_token 2' -a open -d 'Toggle Quick Notes scratchpad overlay'
complete -c tonal -n '__fish_seen_subcommand_from notes; and __fish_is_nth_token 2' -a edit -d 'Edit scratch.md in $EDITOR'
complete -c tonal -n '__fish_seen_subcommand_from notes; and __fish_is_nth_token 2' -a path -d 'Print scratch.md path'
complete -c tonal -n '__fish_seen_subcommand_from notes; and __fish_is_nth_token 2' -a cat  -d 'Print scratch.md contents'
complete -c tonal -n '__fish_seen_subcommand_from notes; and __fish_is_nth_token 2' -a add  -d 'Append a timestamped note'

# snippet
complete -c tonal -n '__fish_seen_subcommand_from snippet; and __fish_is_nth_token 2' -a list -d 'List pinned snippets'
complete -c tonal -n '__fish_seen_subcommand_from snippet; and __fish_is_nth_token 2' -a copy -d 'Copy pinned snippet to clipboard'
complete -c tonal -n '__fish_seen_subcommand_from snippet; and __fish_is_nth_token 2' -a pin  -d 'Pin clipboard or stdin text'
complete -c tonal -n '__fish_seen_subcommand_from snippet; and __fish_is_nth_token 2' -a menu -d 'Open Quick Hub snippets menu'
complete -c tonal -n '__fish_seen_subcommand_from snippet; and __fish_seen_subcommand_from copy; and __fish_is_nth_token 3' -a '(__tonal_complete_snippets)' -d 'Pinned snippet'

# wifi
complete -c tonal -n '__fish_seen_subcommand_from wifi; and __fish_is_nth_token 2' -a list -d 'List Wi-Fi networks in terminal'
complete -c tonal -n '__fish_seen_subcommand_from wifi; and __fish_is_nth_token 2' -a menu -d 'Open Quick Hub Wi-Fi picker'
