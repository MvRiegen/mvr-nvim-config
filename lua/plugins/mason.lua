local lua_ls_setup = {
  settings = {
    Lua = {
      runtime = {
        version = "LuaJIT",
      },
      diagnostics = {
        -- Get the language server to recognize the `vim` global
        globals = { "vim" },
      },
      workspace = {
        -- Neovim runtime and libuv types. A fixed list instead of every runtime
        -- path: cheap to build and keeps lua_ls from indexing unrelated files.
        library = { vim.env.VIMRUNTIME, "${3rd}/luv/library" },
        checkThirdParty = false,
      },
    },
  },
}

local mason_sync = require("config.mason_sync")
local tooling = require("config.tooling")

-- Standardkonfiguration mit Icons setzen
return {
  {
    "williamboman/mason.nvim",
    event = "VimEnter",
    config = function()
      require("mason").setup({
        max_concurrent_installers = 1,
        ui = {
          icons = {
            package_installed = "*",
            package_pending = "~",
            package_uninstalled = " ",
          },
        },
      })
    end,
  },
  {
    "williamboman/mason-lspconfig.nvim",
    dependencies = { "williamboman/mason.nvim", "neovim/nvim-lspconfig" },
    -- Loading the Mason registry takes ~50ms; do it after the first redraw.
    -- vim.lsp.enable() still attaches to buffers opened before that.
    event = "VeryLazy",
    cmd = { "MasonLspInstallSync" },
    config = function()
      local lsp = vim.lsp
      local mason_lspconfig = require("mason-lspconfig")
      local uv = vim.uv or vim.loop
      -- Only Linux arm64 needs the clangd/lemminx workarounds; Apple Silicon gets Mason builds.
      local is_aarch64 = tooling.is_linux_arm64()
      local is_freebsd = tooling.is_freebsd()
      local four_gib = 4 * 1024 * 1024 * 1024

      local function read_text(path, max_bytes)
        local fd = uv.fs_open(path, "r", 438)
        if not fd then
          return nil
        end
        local data = uv.fs_read(fd, max_bytes or 4096, 0)
        uv.fs_close(fd)
        if type(data) ~= "string" then
          return nil
        end
        return data:gsub("%z", "")
      end

      local function total_memory_bytes()
        if type(uv.get_total_memory) == "function" then
          local total = uv.get_total_memory()
          if type(total) == "number" and total > 0 then
            return total
          end
        end
        local meminfo = read_text("/proc/meminfo", 4096)
        if not meminfo then
          return nil
        end
        local kb = tonumber(meminfo:match("MemTotal:%s+(%d+)%s+kB"))
        if not kb then
          return nil
        end
        return kb * 1024
      end

      local total_memory = total_memory_bytes()
      local low_memory = (type(total_memory) == "number" and total_memory < four_gib) or false
      local small_arm64 = (tooling.is_arm64() and low_memory) or false
      local lemminx_jar = vim.fn.expand("~/.local/share/lemminx/lemminx.jar")
      local lemminx_available = vim.fn.filereadable(lemminx_jar) == 1
      local clangd_link = vim.fn.expand("~/.local/share/clangd/bin/clangd")
      local function resolve_clangd_cmd()
        if vim.fn.executable(clangd_link) == 1 then
          return clangd_link
        end
        if vim.fn.executable("clangd-16") == 1 then
          return vim.fn.exepath("clangd-16")
        end
        if vim.fn.executable("clangd") == 1 then
          return vim.fn.exepath("clangd")
        end
      end
      local clangd_cmd = resolve_clangd_cmd()
      local clangd_available = clangd_cmd ~= nil
      local java_available = vim.fn.executable("java") == 1

      local capabilities = vim.lsp.protocol.make_client_capabilities()
      local ok_cmp, cmp_lsp = pcall(require, "cmp_nvim_lsp")
      if ok_cmp then
        capabilities = cmp_lsp.default_capabilities(capabilities)
      end
      local function on_attach(client, bufnr)
        -- nvim-navic attaches itself via `lsp.auto_attach` (lua/plugins/navic.lua).
        local map = function(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
        end
        map("n", "K", vim.lsp.buf.hover, "LSP hover")
        map({ "n", "v" }, "<leader>ka", vim.lsp.buf.code_action, "Code action")
        map("n", "<leader>kr", vim.lsp.buf.rename, "Rename symbol")
        map("n", "gd", vim.lsp.buf.definition, "Goto definition")
        map("n", "gD", vim.lsp.buf.declaration, "Goto declaration")
        map("n", "gi", vim.lsp.buf.implementation, "Goto implementation")
        map("n", "gr", vim.lsp.buf.references, "Goto references")
        map("n", "gl", vim.diagnostic.open_float, "Line diagnostics")
        map("n", "[d", function()
          vim.diagnostic.jump({ count = -1, float = true })
        end, "Prev diagnostic")
        map("n", "]d", function()
          vim.diagnostic.jump({ count = 1, float = true })
        end, "Next diagnostic")

        if vim.lsp.inlay_hint and client:supports_method("textDocument/inlayHint") then
          pcall(vim.lsp.inlay_hint.enable, true, { bufnr = bufnr })
        end

        if vim.lsp.codelens and client:supports_method("textDocument/codeLens") then
          vim.lsp.codelens.enable(true, { bufnr = bufnr })
        end
      end

      local servers = {
        "lua_ls",
        "pyright",
        "puppet",
        "ruby_lsp",
      }
      if java_available and not small_arm64 then
        table.insert(servers, "groovyls")
      end
      if not is_aarch64 then
        table.insert(servers, "clangd")
        table.insert(servers, "lemminx")
      end
      if vim.fn.executable("npm") == 1 then
        vim.list_extend(servers, {
          "jsonls",
          "yamlls",
          "ts_ls",
          "html",
          "bashls",
          "dockerls",
          "docker_compose_language_service",
        })
      end

      local function without_servers(list, excluded)
        local filtered = {}
        for _, server in ipairs(list) do
          if not excluded[server] then
            filtered[#filtered + 1] = server
          end
        end
        return filtered
      end

      local mason_servers = servers
      if is_freebsd then
        mason_servers = without_servers(mason_servers, {
          clangd = true,
          lua_ls = true,
        })
      end

      local fallback_map = {
        lua_ls = "lua-language-server",
        jsonls = "json-lsp",
        yamlls = "yaml-language-server",
        ts_ls = "typescript-language-server",
        html = "html-lsp",
        bashls = "bash-language-server",
        ruby_lsp = "ruby-lsp",
        puppet = "puppet-language-server",
        dockerls = "dockerfile-language-server",
        docker_compose_language_service = "docker-compose-language-service",
        groovyls = "groovy-language-server",
      }

      local function mason_lsp_packages()
        local ok_mappings, mappings = pcall(mason_lspconfig.get_mappings)
        local mapping = ok_mappings and mappings.lspconfig_to_package or fallback_map
        local out = {}
        local seen = {}
        for _, server in ipairs(mason_servers) do
          local pkg = mapping[server] or server
          if pkg and not seen[pkg] then
            seen[pkg] = true
            table.insert(out, pkg)
          end
        end
        return out, ok_mappings and nil or tostring(mappings)
      end

      local function log_line(msg)
        local path = vim.fn.stdpath("state") .. "/mason-sync.log"
        vim.fn.writefile({ os.date("%F %T") .. " " .. msg }, path, "a")
      end

      log_line("mason-lspconfig loaded; data_dir=" .. vim.fn.stdpath("data"))
      log_line("mason-lspconfig small_arm64=" .. tostring(small_arm64))

      vim.api.nvim_create_user_command("MasonLspInstallSync", function()
        log_line("MasonLspInstallSync start")
        log_line("MasonLspInstallSync npm=" .. tostring(vim.fn.executable("npm") == 1))
        log_line("MasonLspInstallSync servers=" .. table.concat(servers, ", "))
        log_line("MasonLspInstallSync mason_servers=" .. table.concat(mason_servers, ", "))

        local packages, err = mason_lsp_packages()
        if not packages or #packages == 0 then
          log_line("MasonLspInstallSync no packages (" .. (err or "empty list") .. ")")
          return
        end
        log_line("MasonLspInstallSync packages=" .. table.concat(packages, ", "))

        local ok_registry, registry = pcall(require, "mason-registry")
        if not ok_registry then
          return
        end

        local refreshed = false
        registry.refresh(function()
          refreshed = true
        end)
        vim.wait(60000, function()
          return refreshed
        end, 100)

        local pending = 0
        local to_install = {}
        local done = false

        local function finalize()
          done = true
        end

        for _, name in ipairs(packages) do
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
          log_line("MasonLspInstallSync already installed")
          return
        end

        vim.cmd("MasonInstall --sync " .. table.concat(to_install, " "))
        log_line("MasonLspInstallSync changed=" .. table.concat(to_install, ", "))
      end, {})

      -- mason-lspconfig v2 has no handlers anymore: configure every server up
      -- front and let automatic_enable start the installed ones.
      local function configure_server(server)
        local opts = {
          capabilities = capabilities,
          on_attach = on_attach,
        }

        if server == "lua_ls" then
          opts = vim.tbl_deep_extend("force", lua_ls_setup, opts)
        end
        if server == "clangd" then
          if clangd_available then
            opts.cmd = { clangd_cmd }
          elseif is_aarch64 then
            return false
          end
        end
        if server == "lemminx" then
          if lemminx_available then
            opts.cmd = { "java", "-jar", lemminx_jar }
          elseif is_aarch64 then
            return false
          end
        end

        lsp.config(server, opts)
        return true
      end

      local excluded_servers = {}
      for _, server in ipairs(mason_servers) do
        if not configure_server(server) then
          table.insert(excluded_servers, server)
        end
      end

      mason_lspconfig.setup({
        -- Installation der LSPs für Lua, C und Python
        ensure_installed = mason_servers,
        automatic_enable = { exclude = excluded_servers },
      })

      if is_freebsd then
        if vim.fn.executable("lua-language-server") == 1 then
          lsp.config(
            "lua_ls",
            vim.tbl_deep_extend("force", lua_ls_setup, {
              capabilities = capabilities,
              on_attach = on_attach,
            })
          )
          lsp.enable("lua_ls")
        end

        if clangd_available then
          lsp.config("clangd", {
            cmd = { clangd_cmd },
            capabilities = capabilities,
            on_attach = on_attach,
          })
          lsp.enable("clangd")
        end
      end

      local function refresh_platform_ls()
        if not is_aarch64 then
          return
        end

        local lemminx_ready = vim.fn.filereadable(lemminx_jar) == 1
        local refreshed_clangd_cmd = resolve_clangd_cmd()

        if lemminx_ready then
          lsp.config("lemminx", {
            cmd = { "java", "-jar", lemminx_jar },
            capabilities = capabilities,
            on_attach = on_attach,
          })
          lsp.enable("lemminx")
        end
        if refreshed_clangd_cmd then
          lsp.config("clangd", {
            cmd = { refreshed_clangd_cmd },
            capabilities = capabilities,
            on_attach = on_attach,
          })
          lsp.enable("clangd")
        end
      end

      vim.api.nvim_create_autocmd("User", {
        pattern = "PlatformToolsUpdated",
        callback = refresh_platform_ls,
      })
      refresh_platform_ls()
    end,
  },
}
