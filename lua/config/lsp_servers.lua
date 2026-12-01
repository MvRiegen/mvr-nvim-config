-- Which LSP servers to enable and which of them Mason installs.
-- Plain functions over an injected environment so they can be unit tested;
-- lua/plugins/mason.lua consumes them.
local M = {}

local four_gib = 4 * 1024 * 1024 * 1024

local npm_servers = {
  "jsonls",
  "yamlls",
  "ts_ls",
  "html",
  "bashls",
  "dockerls",
  "docker_compose_language_service",
}

-- Used when mason-lspconfig cannot provide its own server -> package mapping.
M.fallback_packages = {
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

function M.is_low_memory(total_bytes)
  return type(total_bytes) == "number" and total_bytes < four_gib
end

function M.parse_meminfo(text)
  if type(text) ~= "string" then
    return nil
  end
  local kb = tonumber(text:match("MemTotal:%s+(%d+)%s+kB"))
  return kb and kb * 1024 or nil
end

function M.total_memory_bytes(uv)
  uv = uv or vim.uv
  if type(uv.get_total_memory) == "function" then
    local total = uv.get_total_memory()
    if type(total) == "number" and total > 0 then
      return total
    end
  end
  local fd = uv.fs_open("/proc/meminfo", "r", 438)
  if not fd then
    return nil
  end
  local data = uv.fs_read(fd, 4096, 0)
  uv.fs_close(fd)
  return M.parse_meminfo(data)
end

--- env fields (all booleans):
---   has_npm, has_java, is_arm64, is_linux_arm64, is_freebsd, low_memory
--- Returns `servers` (everything to configure) and `mason_servers` (the subset
--- Mason installs; FreeBSD has no Mason builds of clangd, lua_ls and lemminx).
function M.select(env)
  local servers = { "lua_ls", "pyright", "puppet", "ruby_lsp" }

  -- groovyls runs on the JVM and is too heavy for small arm64 boards.
  local small_arm64 = env.is_arm64 and env.low_memory
  if env.has_java and not small_arm64 then
    table.insert(servers, "groovyls")
  end
  -- Linux arm64 gets clangd/lemminx from lua/plugins/platform-tools.lua.
  if not env.is_linux_arm64 then
    table.insert(servers, "clangd")
    table.insert(servers, "lemminx")
  end
  if env.has_npm then
    vim.list_extend(servers, npm_servers)
  end

  local mason_servers = servers
  if env.is_freebsd then
    mason_servers = {}
    for _, server in ipairs(servers) do
      if server ~= "clangd" and server ~= "lua_ls" and server ~= "lemminx" then
        table.insert(mason_servers, server)
      end
    end
  end

  return servers, mason_servers
end

--- Maps lspconfig server names to Mason package names, deduplicated.
function M.mason_packages(servers, mapping)
  mapping = mapping or M.fallback_packages
  local out, seen = {}, {}
  for _, server in ipairs(servers) do
    local pkg = mapping[server] or server
    if not seen[pkg] then
      seen[pkg] = true
      table.insert(out, pkg)
    end
  end
  return out
end

return M
