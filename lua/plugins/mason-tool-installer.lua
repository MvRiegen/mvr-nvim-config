local tooling = require("config.tooling")
local mason_sync = require("config.mason_sync")

return {
  "WhoIsSethDaniel/mason-tool-installer.nvim",
  dependencies = { "williamboman/mason.nvim" },
  event = "VeryLazy",
  cmd = { "MasonToolsInstallSync" },
  config = function()
    local log = mason_sync.logger("mason-tools-sync.log")

    -- Filtering via registry.has_package needs a refreshed registry.
    local function available_tools(registry)
      local has_npm = vim.fn.executable("npm") == 1
      return mason_sync.filter_tools(tooling.mason_tools, tooling.npm_tools, has_npm, function(tool)
        return registry.has_package(tool)
      end)
    end

    vim.api.nvim_create_user_command("MasonToolsInstallSync", function()
      log("MasonToolsInstallSync start data_dir=" .. vim.fn.stdpath("data"))
      local ok_registry, registry = pcall(require, "mason-registry")
      if not ok_registry then
        log("MasonToolsInstallSync registry missing")
        return
      end
      log("MasonToolsInstallSync registry_refreshed=" .. tostring(mason_sync.refresh_registry(registry)))
      local tools = available_tools(registry)
      if #tools == 0 then
        log("MasonToolsInstallSync no tools after filtering")
        return
      end
      log("MasonToolsInstallSync tools=" .. table.concat(tools, ", "))
      mason_sync.install_sync(registry, tools, {
        log = function(msg)
          log("MasonToolsInstallSync " .. msg)
        end,
      })
    end, {})

    local mti = require("mason-tool-installer")
    -- The plugin's own VimEnter hook must not run before the tool list is known.
    -- The tool list holds Mason package names, so the mason-lspconfig name
    -- mapping is not needed; it would also force-load mason-lspconfig early.
    mti.setup({
      auto_update = false,
      run_on_start = false,
      integrations = { ["mason-lspconfig"] = false },
    })

    -- Refresh asynchronously so startup never blocks on the network, then install.
    local ok_registry, registry = pcall(require, "mason-registry")
    if not ok_registry then
      return
    end
    registry.refresh(vim.schedule_wrap(function()
      mti.setup({ ensure_installed = available_tools(registry) })
      vim.defer_fn(function()
        mti.check_install(false)
      end, 2000)
    end))
  end,
}
