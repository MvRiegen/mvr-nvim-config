---@type any
local assert = assert

local lsp_servers = require("config.lsp_servers")

local function env(overrides)
  return vim.tbl_extend("force", {
    has_npm = false,
    has_java = false,
    is_arm64 = false,
    is_linux_arm64 = false,
    is_freebsd = false,
    low_memory = false,
  }, overrides or {})
end

local function contains(list, value)
  return vim.tbl_contains(list, value)
end

describe("config.lsp_servers", function()
  it("selects the base servers plus clangd and lemminx by default", function()
    -- when
    local servers, mason_servers = lsp_servers.select(env())

    -- then
    assert.are.same({ "lua_ls", "pyright", "puppet", "ruby_lsp", "clangd", "lemminx" }, servers)
    assert.are.same(servers, mason_servers)
  end)

  it("adds the npm servers when npm is available", function()
    -- when
    local servers = lsp_servers.select(env({ has_npm = true }))

    -- then
    assert.is_true(contains(servers, "ts_ls"))
    assert.is_true(contains(servers, "docker_compose_language_service"))
  end)

  it("adds groovyls with java unless on a low-memory arm64 machine", function()
    assert.is_true(contains(lsp_servers.select(env({ has_java = true })), "groovyls"))
    assert.is_true(contains(lsp_servers.select(env({ has_java = true, is_arm64 = true })), "groovyls"))
    assert.is_true(contains(lsp_servers.select(env({ has_java = true, low_memory = true })), "groovyls"))
    assert.is_false(
      contains(lsp_servers.select(env({ has_java = true, is_arm64 = true, low_memory = true })), "groovyls")
    )
    assert.is_false(contains(lsp_servers.select(env()), "groovyls"))
  end)

  it("leaves clangd and lemminx to platform-tools on Linux arm64", function()
    -- when
    local servers = lsp_servers.select(env({ is_arm64 = true, is_linux_arm64 = true }))

    -- then
    assert.is_false(contains(servers, "clangd"))
    assert.is_false(contains(servers, "lemminx"))
  end)

  it("keeps clangd, lua_ls and lemminx out of Mason on FreeBSD", function()
    -- when
    local servers, mason_servers = lsp_servers.select(env({ is_freebsd = true }))

    -- then
    assert.is_true(contains(servers, "clangd"))
    assert.is_true(contains(servers, "lua_ls"))
    assert.is_true(contains(servers, "lemminx"))
    assert.is_false(contains(mason_servers, "clangd"))
    assert.is_false(contains(mason_servers, "lua_ls"))
    assert.is_false(contains(mason_servers, "lemminx"))
    assert.is_true(contains(mason_servers, "pyright"))
  end)

  it("maps servers to Mason packages without duplicates", function()
    -- when
    local packages = lsp_servers.mason_packages({ "lua_ls", "pyright", "lua_ls" })

    -- then
    assert.are.same({ "lua-language-server", "pyright" }, packages)
  end)

  it("prefers the given mapping over the fallback", function()
    -- when
    local packages = lsp_servers.mason_packages({ "lua_ls" }, { lua_ls = "custom-lua" })

    -- then
    assert.are.same({ "custom-lua" }, packages)
  end)

  it("treats less than 4 GiB as low memory", function()
    assert.is_true(lsp_servers.is_low_memory(2 * 1024 * 1024 * 1024))
    assert.is_false(lsp_servers.is_low_memory(8 * 1024 * 1024 * 1024))
    assert.is_false(lsp_servers.is_low_memory(nil))
  end)

  it("parses MemTotal from /proc/meminfo", function()
    assert.are.equal(2048 * 1024, lsp_servers.parse_meminfo("MemTotal:        2048 kB\nMemFree: 1 kB\n"))
    assert.is_nil(lsp_servers.parse_meminfo("garbage"))
    assert.is_nil(lsp_servers.parse_meminfo(nil))
  end)

  it("prefers libuv's total memory over /proc/meminfo", function()
    -- given
    local uv = {
      get_total_memory = function()
        return 123
      end,
      fs_open = function()
        error("must not read /proc/meminfo")
      end,
    }

    -- then
    assert.are.equal(123, lsp_servers.total_memory_bytes(uv))
  end)
end)
