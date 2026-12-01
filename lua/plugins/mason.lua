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

local lsp_servers = require("config.lsp_servers")
local mason_sync = require("config.mason_sync")
local tooling = require("config.tooling")

-- Standardkonfiguration mit Icons setzen
return {
  {
    "williamboman/mason.nvim",
    event = "VimEnter",
    -- Headless `+MasonUpdate` (update script) runs before VimEnter.
    cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUninstallAll", "MasonUpdate", "MasonLog" },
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
      -- Only Linux arm64 needs the clangd/lemminx workarounds; Apple Silicon gets Mason builds.
      local is_aarch64 = tooling.is_linux_arm64()
      local is_freebsd = tooling.is_freebsd()
      local low_memory = lsp_servers.is_low_memory(lsp_servers.total_memory_bytes())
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

      local servers, mason_servers = lsp_servers.select({
        has_npm = vim.fn.executable("npm") == 1,
        has_java = java_available,
        is_arm64 = tooling.is_arm64(),
        is_linux_arm64 = is_aarch64,
        is_freebsd = is_freebsd,
        low_memory = low_memory,
      })

      local log_line = mason_sync.logger("mason-sync.log")
      log_line("mason-lspconfig loaded; data_dir=" .. vim.fn.stdpath("data"))
      log_line("mason-lspconfig low_memory=" .. tostring(low_memory))

      vim.api.nvim_create_user_command("MasonLspInstallSync", function()
        log_line("MasonLspInstallSync start")
        log_line("MasonLspInstallSync servers=" .. table.concat(servers, ", "))
        log_line("MasonLspInstallSync mason_servers=" .. table.concat(mason_servers, ", "))

        local ok_mappings, mappings = pcall(mason_lspconfig.get_mappings)
        if not ok_mappings then
          log_line("MasonLspInstallSync using fallback mapping (" .. tostring(mappings) .. ")")
        end
        local packages = lsp_servers.mason_packages(mason_servers, ok_mappings and mappings.lspconfig_to_package or nil)
        log_line("MasonLspInstallSync packages=" .. table.concat(packages, ", "))

        local ok_registry, registry = pcall(require, "mason-registry")
        if not ok_registry then
          log_line("MasonLspInstallSync registry missing")
          return
        end
        log_line("MasonLspInstallSync registry_refreshed=" .. tostring(mason_sync.refresh_registry(registry)))
        mason_sync.install_sync(registry, packages, {
          log = function(msg)
            log_line("MasonLspInstallSync " .. msg)
          end,
        })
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

      -- lemminx comes from platform-tools on Linux arm64 and FreeBSD, clangd only
      -- on Linux arm64 (FreeBSD's clangd is set up above).
      local function refresh_platform_ls()
        if not is_aarch64 and not is_freebsd then
          return
        end

        local lemminx_ready = java_available and vim.fn.filereadable(lemminx_jar) == 1
        local refreshed_clangd_cmd = is_aarch64 and resolve_clangd_cmd() or nil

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
        group = vim.api.nvim_create_augroup("mvr_platform_ls", { clear = true }),
        pattern = "PlatformToolsUpdated",
        callback = refresh_platform_ls,
      })
      refresh_platform_ls()
    end,
  },
}
