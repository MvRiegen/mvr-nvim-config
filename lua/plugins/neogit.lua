return {
  "NeogitOrg/neogit",
  dependencies = {
    "nvim-lua/plenary.nvim", -- required
    "sindrets/diffview.nvim", -- optional - Diff integration
    -- Picker integration. Do not add fzf-lua or mini.pick here: lazy.nvim would
    -- install them and the automated update would push them into the lockfile.
    "nvim-telescope/telescope.nvim",
  },
  config = true,
  keys = {
    { "<leader>tg", "<cmd>Neogit<cr>", desc = "Toggle git" },
  },
}
