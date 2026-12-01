---@type any
local assert = assert

local mason_sync = require("config.mason_sync")

local function package(opts)
  return {
    is_installed = function()
      return opts.installed
    end,
    get_latest_version = opts.get_latest_version,
    get_installed_version = opts.get_installed_version,
    check_new_version = opts.check_new_version,
  }
end

describe("config.mason_sync", function()
  it("queues missing packages without checking versions", function()
    -- given
    local to_install = {}
    local pkg = package({ installed = false })

    -- when
    local pending = mason_sync.queue_install_or_update("stylua", pkg, to_install, function() end, function() end)

    -- then
    assert.is_false(pending)
    assert.are.same({ "stylua" }, to_install)
  end)

  it("queues outdated Mason v2 packages with the latest version", function()
    -- given
    local to_install = {}
    local pkg = package({
      installed = true,
      get_latest_version = function()
        return "2.0.0"
      end,
      get_installed_version = function()
        return "1.0.0"
      end,
    })

    -- when
    local pending = mason_sync.queue_install_or_update(
      "lua-language-server",
      pkg,
      to_install,
      function() end,
      function() end
    )

    -- then
    assert.is_false(pending)
    assert.are.same({ "lua-language-server@2.0.0" }, to_install)
  end)

  it("skips current Mason v2 packages", function()
    -- given
    local to_install = {}
    local pkg = package({
      installed = true,
      get_latest_version = function()
        return "2.0.0"
      end,
      get_installed_version = function()
        return "2.0.0"
      end,
    })

    -- when
    local pending = mason_sync.queue_install_or_update(
      "lua-language-server",
      pkg,
      to_install,
      function() end,
      function() end
    )

    -- then
    assert.is_false(pending)
    assert.are.same({}, to_install)
  end)

  it("queues outdated Mason v1 packages after the async version check", function()
    -- given
    local to_install = {}
    local pending_count = 0
    local done = false
    local pkg = package({
      installed = true,
      check_new_version = function(_, callback)
        callback(true, { version = "3.0.0" })
      end,
    })

    -- when
    local pending = mason_sync.queue_install_or_update("stylua", pkg, to_install, function()
      pending_count = pending_count + 1
    end, function()
      pending_count = pending_count - 1
      done = true
    end)

    -- then
    assert.is_true(pending)
    assert.are.equal(0, pending_count)
    assert.is_true(done)
    assert.are.same({ "stylua@3.0.0" }, to_install)
  end)

  -- vim.wait stand-in: evaluates the condition once, after pending callbacks ran.
  local function fake_wait(_, condition)
    return condition()
  end

  local function fake_registry(packages)
    return {
      refresh = function(callback)
        callback()
      end,
      get_package = function(name)
        return packages[name] or error("unknown package " .. name)
      end,
    }
  end

  it("refreshes the registry and reports success", function()
    assert.is_true(mason_sync.refresh_registry(fake_registry({}), fake_wait))
  end)

  it("reports a registry refresh that never finishes", function()
    -- given
    local registry = { refresh = function() end }

    -- then
    assert.is_false(mason_sync.refresh_registry(registry, fake_wait))
  end)

  it("filters npm tools without npm and unknown registry packages", function()
    -- given
    local tools = { "stylua", "prettier", "gone" }
    local npm_tools = { prettier = true }
    local function has_package(tool)
      return tool ~= "gone"
    end

    -- then
    assert.are.same({ "stylua" }, mason_sync.filter_tools(tools, npm_tools, false, has_package))
    assert.are.same({ "stylua", "prettier" }, mason_sync.filter_tools(tools, npm_tools, true, has_package))
    assert.are.same(tools, mason_sync.filter_tools(tools, npm_tools, true, nil))
  end)

  it("installs missing and outdated packages in one MasonInstall call", function()
    -- given
    local registry = fake_registry({
      stylua = package({ installed = false }),
      shfmt = package({
        installed = true,
        check_new_version = function(_, callback)
          callback(true, { latest_version = "3.0.0", version = "3.0.0" })
        end,
      }),
    })
    local commands, logs = {}, {}

    -- when
    local installed = mason_sync.install_sync(registry, { "stylua", "shfmt", "missing" }, {
      wait = fake_wait,
      cmd = function(c)
        table.insert(commands, c)
      end,
      log = function(msg)
        table.insert(logs, msg)
      end,
    })

    -- then
    assert.are.same({ "stylua", "shfmt@3.0.0" }, installed)
    assert.are.same({ "MasonInstall --sync stylua shfmt@3.0.0" }, commands)
    assert.is_true(vim.tbl_contains(logs, "unknown package missing"))
  end)

  it("runs no MasonInstall when everything is current", function()
    -- given
    local registry = fake_registry({
      stylua = package({
        installed = true,
        get_latest_version = function()
          return "1.0.0"
        end,
        get_installed_version = function()
          return "1.0.0"
        end,
      }),
    })
    local commands = {}

    -- when
    local installed = mason_sync.install_sync(registry, { "stylua" }, {
      wait = fake_wait,
      cmd = function(c)
        table.insert(commands, c)
      end,
    })

    -- then
    assert.are.same({}, installed)
    assert.are.same({}, commands)
  end)
end)
