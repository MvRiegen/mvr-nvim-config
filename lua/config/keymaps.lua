vim.opt.mouse = "a"

-- Nvim-Tree
vim.keymap.set("n", "<leader>s", "<cmd>NvimTreeToggle<cr>", { silent = true, desc = "NvimTree toggle" })
vim.keymap.set("n", "<leader>d", "<cmd>NvimTreeFocus<cr>", { silent = true, desc = "NvimTree focus" })
vim.keymap.set("n", "<leader>c", "<cmd>NvimTreeClose<cr>", { silent = true, desc = "NvimTree close" })

-- Quick quit: close NvimTree if open, then quit all
local function smart_quit()
  local ok, api = pcall(require, "nvim-tree.api")
  if ok then
    api.tree.close()
  end
  vim.cmd("qa")
end
vim.keymap.set("n", "<leader>qq", smart_quit, { desc = "Quit all (close tree)" })
