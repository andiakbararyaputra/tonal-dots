-- Applies the tonal colorscheme under lazy.nvim.
-- Not using lazy.nvim? Put colors/tonal.lua on your runtimepath and call
-- vim.cmd.colorscheme("tonal") yourself.
--
-- vim.g.tonal_transparent = false  -- opaque background, default true

-- VimEnter so plugins shipping highlight groups have loaded first
vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    group = vim.api.nvim_create_augroup("tonal_colorscheme", { clear = true }),
    callback = function()
        if vim.g.colors_name ~= "tonal" then
            pcall(vim.cmd.colorscheme, "tonal")
        end
    end,
})

-- optional = true so this only applies if LazyVim is already installed
return {
    { "LazyVim/LazyVim", optional = true, opts = { colorscheme = "tonal" } },
}
