return {
  "nvim-telescope/telescope.nvim",
  version = "0.2.2",
  cmd = "Telescope",
  dependencies = {
    "nvim-lua/plenary.nvim",
    -- Also used by dropbar.nvim; built there with `make`.
    "nvim-telescope/telescope-fzf-native.nvim",
  },
  opts = {
    defaults = {
      mappings = {
        i = {
          -- Mit j und k die Suche navigieren
          ["<c-h>"] = "which_key",
          ["<c-j>"] = "move_selection_next",
          ["<c-k>"] = "move_selection_previous",
        },
      },
    },
  },
  config = function(_, opts)
    local telescope = require("telescope")
    telescope.setup(opts)
    -- The native sorter needs a compiled library; keep the Lua sorter if the build failed.
    pcall(telescope.load_extension, "fzf")
  end,
  keys = {
    { "<leader>ff", "<cmd>Telescope find_files<cr>", desc = "Find Files" },
    { "<leader>fg", "<cmd>Telescope live_grep<cr>", desc = "Live Grep" },
    { "<leader>fd", "<cmd>Telescope buffers<cr>", desc = "Buffers" },
  },
}
