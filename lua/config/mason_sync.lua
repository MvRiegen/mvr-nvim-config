local M = {}

local function version_from_info(version_info)
  if type(version_info) == "table" then
    return version_info.version
  end
  if type(version_info) == "string" then
    return version_info
  end
  return nil
end

local function package_spec(name, version)
  if type(version) == "string" and version ~= "" then
    return name .. "@" .. version
  end
  return name
end

local function safe_call(method, pkg)
  local ok, result = pcall(method, pkg)
  if ok then
    return result
  end
  return nil
end

function M.queue_install_or_update(name, pkg, to_install, on_pending_start, on_pending_done)
  on_pending_start = on_pending_start or function() end
  on_pending_done = on_pending_done or function() end

  if not pkg:is_installed() then
    table.insert(to_install, name)
    return false
  end

  if type(pkg.get_latest_version) == "function" and type(pkg.get_installed_version) == "function" then
    local latest_version = safe_call(pkg.get_latest_version, pkg)
    local installed_version = safe_call(pkg.get_installed_version, pkg)
    if latest_version and installed_version and latest_version ~= installed_version then
      table.insert(to_install, package_spec(name, latest_version))
    end
    return false
  end

  if type(pkg.check_new_version) == "function" then
    on_pending_start()
    pkg:check_new_version(function(ok, version_info)
      if ok then
        table.insert(to_install, package_spec(name, version_from_info(version_info)))
      end
      on_pending_done()
    end)
    return true
  end

  return false
end

-- Generous upper bound for network calls in the headless update script.
M.timeout_ms = 60000

--- Returns a function that appends timestamped lines to stdpath("state")/<filename>.
function M.logger(filename)
  local path = vim.fn.stdpath("state") .. "/" .. filename
  return function(msg)
    vim.fn.writefile({ os.date("%F %T") .. " " .. msg }, path, "a")
  end
end

--- Refreshes the Mason registry and blocks until it is done or times out.
function M.refresh_registry(registry, wait)
  wait = wait or vim.wait
  local refreshed = false
  registry.refresh(function()
    refreshed = true
  end)
  wait(M.timeout_ms, function()
    return refreshed
  end, 100)
  return refreshed
end

--- Drops npm-based tools without npm and tools the registry does not know.
--- `has_package` may be nil to skip the registry check.
function M.filter_tools(tools, npm_tools, has_npm, has_package)
  local out = {}
  for _, tool in ipairs(tools) do
    local npm_ok = has_npm or not npm_tools[tool]
    if npm_ok and (not has_package or has_package(tool)) then
      table.insert(out, tool)
    end
  end
  return out
end

--- Overrides for install_sync, mainly for tests.
---@class MasonSyncInstallOpts
---@field log fun(msg: string)|nil progress logger
---@field wait function|nil vim.wait replacement
---@field cmd fun(command: string)|nil vim.cmd replacement

--- Installs missing and outdated packages synchronously. Shared by the
--- MasonLspInstallSync and MasonToolsInstallSync commands; call
--- refresh_registry first so version checks see current data.
--- Returns the package specs passed to `MasonInstall --sync`.
---@param packages string[]
---@param opts? MasonSyncInstallOpts
---@return string[]
function M.install_sync(registry, packages, opts)
  opts = opts or {}
  ---@type fun(msg: string)
  local log = opts.log or function(_) end
  local wait = opts.wait or vim.wait
  local cmd = opts.cmd or function(command)
    vim.cmd(command)
  end

  local pending = 0
  local to_install = {}
  for _, name in ipairs(packages) do
    local ok_pkg, pkg = pcall(registry.get_package, name)
    if ok_pkg then
      M.queue_install_or_update(name, pkg, to_install, function()
        pending = pending + 1
      end, function()
        pending = pending - 1
      end)
    else
      log("unknown package " .. name)
    end
  end

  if pending > 0 then
    wait(M.timeout_ms, function()
      return pending == 0
    end, 100)
  end

  if #to_install == 0 then
    log("already installed")
    return to_install
  end

  cmd("MasonInstall --sync " .. table.concat(to_install, " "))
  log("changed=" .. table.concat(to_install, ", "))
  return to_install
end

return M
