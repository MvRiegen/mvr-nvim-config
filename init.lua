-- No remote plugins are used, so skip the Python/Node/Ruby/Perl providers
-- (saves startup time and silences their :checkhealth warnings).
vim.g.loaded_python3_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_perl_provider = 0

require("config.lazy")
require("config.keymaps")

-- general settings

-- line numbering
vim.wo.number = true

-- UI tweaks for a VSCode-like look
vim.opt.laststatus = 3 -- global statusline
vim.opt.fillchars:append({ eob = " " }) -- hide ~ on empty lines
vim.opt.termguicolors = true
vim.opt.signcolumn = "yes"
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.updatetime = 300
vim.opt.timeoutlen = 500
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- Highlight yank for feedback
vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("mvr_yank_highlight", { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})

-- Diagnostics tuning
vim.diagnostic.config({
  virtual_text = { severity = vim.diagnostic.severity.WARN },
  float = { border = "rounded" },
  update_in_insert = false,
})
