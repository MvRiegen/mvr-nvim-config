local tooling = require("config.tooling")
local mason_sync = require("config.mason_sync")

return {
  "WhoIsSethDaniel/mason-tool-installer.nvim",
  dependencies = { "williamboman/mason.nvim" },
  event = "VeryLazy",
  cmd = { "MasonToolsInstallSync" },
  config = function()
    local function log_line(msg)
      local path = vim.fn.stdpath("state") .. "/mason-tools-sync.log"
      vim.fn.writefile({ os.date("%F %T") .. " " .. msg }, path, "a")
    end

    local function refresh_registry()
      local ok_registry, registry = pcall(require, "mason-registry")
      if not ok_registry then
        return false
      end
      local refreshed = false
      registry.refresh(function()
        refreshed = true
      end)
      vim.wait(60000, function()
        return refreshed
      end, 100)
      return refreshed
    end

    local function filtered_tools(skip_registry)
      local tools = vim.deepcopy(tooling.mason_tools)

      -- Skip npm-based tools if npm isn't available
      if vim.fn.executable("npm") == 0 then
        local filtered = {}
        for _, tool in ipairs(tools) do
          if not tooling.npm_tools[tool] then
            table.insert(filtered, tool)
          end
        end
        tools = filtered
      end

      if not skip_registry then
        local ok_registry, registry = pcall(require, "mason-registry")
        if ok_registry then
          local filtered = {}
          for _, tool in ipairs(tools) do
            if registry.has_package(tool) then
              table.insert(filtered, tool)
            end
          end
          tools = filtered
        end
      end

      return tools
    end

    vim.api.nvim_create_user_command("MasonToolsInstallSync", function()
      log_line("MasonToolsInstallSync start data_dir=" .. vim.fn.stdpath("data"))
      log_line("MasonToolsInstallSync npm=" .. tostring(vim.fn.executable("npm") == 1))
      local ok_registry, registry = pcall(require, "mason-registry")
      if not ok_registry then
        log_line("MasonToolsInstallSync registry missing")
        return
      end

      log_line("MasonToolsInstallSync registry_refreshed=" .. tostring(refresh_registry()))

      local tools = filtered_tools(false)
      if #tools == 0 then
        log_line("MasonToolsInstallSync no tools after filtering")
        return
      end
      log_line("MasonToolsInstallSync tools=" .. table.concat(tools, ", "))

      local pending = 0
      local to_install = {}
      local done = false

      local function finalize()
        done = true
      end

      for _, name in ipairs(tools) do
        local ok_pkg, pkg = pcall(registry.get_package, name)
        if ok_pkg then
          mason_sync.queue_install_or_update(name, pkg, to_install, function()
            pending = pending + 1
          end, function()
            pending = pending - 1
            if pending == 0 then
              finalize()
            end
          end)
        end
      end

      if pending == 0 then
        finalize()
      else
        vim.wait(60000, function()
          return done
        end, 100)
      end

      if #to_install == 0 then
        log_line("MasonToolsInstallSync already installed")
        return
      end

      vim.cmd("MasonInstall --sync " .. table.concat(to_install, " "))
      log_line("MasonToolsInstallSync changed=" .. table.concat(to_install, ", "))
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

    -- Filtering via registry.has_package needs a refreshed registry. Refresh it
    -- asynchronously so startup never blocks on the network, then install.
    local ok_registry, registry = pcall(require, "mason-registry")
    if not ok_registry then
      return
    end
    registry.refresh(vim.schedule_wrap(function()
      mti.setup({ ensure_installed = filtered_tools(false) })
      vim.defer_fn(function()
        mti.check_install(false)
      end, 2000)
    end))
  end,
}
