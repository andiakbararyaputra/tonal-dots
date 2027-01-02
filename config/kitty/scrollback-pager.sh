#!/usr/bin/env bash
# Fast (<50ms) read-only Neovim scrollback pager for Kitty.
# Invoked as: scrollback-pager.sh INPUT_LINE_NUMBER CURSOR_LINE CURSOR_COLUMN
set -euo pipefail

input_line="${1:-0}"
cursor_line="${2:-0}"
cursor_col="${3:-0}"

[[ "$input_line" =~ ^[0-9]+$ ]] || input_line=0
[[ "$cursor_line" =~ ^[0-9]+$ ]] || cursor_line=0
[[ "$cursor_col" =~ ^[0-9]+$ ]] || cursor_col=0

tmpfile="$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/kitty-scrollback.XXXXXX")"
trap 'rm -f "$tmpfile"' EXIT INT TERM HUP

# Strip ANSI CSI/OSC/escape sequences and CRs cleanly so search & yank work on plain text.
if command -v perl >/dev/null 2>&1; then
    perl -pe '
        s/\e\][^\a\e]*(?:\a|\e\\)//g;
        s/\e\[[0-?]*[ -\/]*[@-~]//g;
        s/\e[()][A-Za-z0-9]//g;
        s/\e[@-Z\\-_]//g;
        s/\r//g;
    ' > "$tmpfile"
else
    sed -E \
        -e $'s/\x1b\\][^\a\x1b]*(\a|\x1b\\\\)//g' \
        -e $'s/\x1b\\[[0-9;?]*[ -/]*[@-~]//g' \
        -e $'s/\x1b[()][A-Za-z0-9]//g' \
        -e $'s/\r//g' > "$tmpfile"
fi

nvim_jump=""
if (( input_line > 0 && cursor_line > 0 )); then
    target_line=$(( input_line + cursor_line - 1 ))
    target_col=$(( cursor_col > 0 ? cursor_col - 1 : 0 ))
    nvim_jump="lua local m = vim.api.nvim_buf_line_count(0); local t = math.min(${input_line}, m); local l = math.min(${target_line}, m); vim.cmd('normal! ' .. t .. 'Gzt'); local line = vim.api.nvim_buf_get_lines(0, l - 1, l, true)[1] or ''; vim.api.nvim_win_set_cursor(0, { l, math.min(${target_col}, math.max(0, #line - 1)) })"
elif (( input_line > 0 )); then
    nvim_jump="lua local t = math.min(${input_line}, vim.api.nvim_buf_line_count(0)); vim.cmd('normal! ' .. t .. 'Gzt')"
else
    nvim_jump="normal! gg"
fi

nvim -u NONE -n -i NONE -R \
    -c "setlocal nomodifiable readonly buftype=nofile noswapfile nobackup nowritebackup" \
    -c "setlocal nonumber norelativenumber nolist signcolumn=no laststatus=0 scrolloff=2" \
    -c "set clipboard=unnamedplus ignorecase smartcase shortmess+=F" \
    -c "nnoremap <silent> q :qa!<CR>" \
    -c "nnoremap <silent> <Esc> :nohlsearch<CR>" \
    -c "$nvim_jump" \
    "$tmpfile" </dev/tty
