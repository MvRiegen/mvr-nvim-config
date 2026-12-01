-- Validates lazy-lock.json: no merge conflict markers, valid JSON, and every
-- plugin entry pinned to a branch and a full commit hash.
-- Usage: nvim --headless -u NONE -l tests/check_lockfile.lua [lazy-lock.json]

local M = {}

---@param text string
---@return string[] errors
function M.check(text)
  local errors = {}

  local line_nr = 0
  for line in (text .. "\n"):gmatch("(.-)\r?\n") do
    line_nr = line_nr + 1
    if line:match("^<<<<<<<") or line:match("^=======$") or line:match("^>>>>>>>") then
      errors[#errors + 1] = ("line %d: merge conflict marker"):format(line_nr)
    end
  end
  if #errors > 0 then
    return errors
  end

  local ok, data = pcall(vim.json.decode, text)
  if not ok then
    return { "invalid JSON: " .. tostring(data) }
  end
  if type(data) ~= "table" or vim.islist(data) or next(data) == nil then
    return { "expected a non-empty JSON object" }
  end

  local names = vim.tbl_keys(data)
  table.sort(names)
  for _, name in ipairs(names) do
    local entry = data[name]
    if type(entry) ~= "table" then
      errors[#errors + 1] = ("%s: entry is not an object"):format(name)
    else
      if type(entry.branch) ~= "string" or entry.branch == "" then
        errors[#errors + 1] = ("%s: missing branch"):format(name)
      end
      if type(entry.commit) ~= "string" or not entry.commit:match("^%x+$") or #entry.commit ~= 40 then
        errors[#errors + 1] = ("%s: commit is not a 40-character hash"):format(name)
      end
    end
  end

  return errors
end

---@param path string
---@return integer exit_code
function M.main(path)
  local file = io.open(path, "r")
  if not file then
    io.stderr:write(("%s: cannot open file\n"):format(path))
    return 1
  end
  local text = file:read("*a")
  file:close()

  local errors = M.check(text)
  for _, err in ipairs(errors) do
    io.stderr:write(("%s: %s\n"):format(path, err))
  end
  if #errors == 0 then
    io.stdout:write(("%s: ok\n"):format(path))
    return 0
  end
  return 1
end

-- Run as a script only under `nvim -l`; `dofile` from the unit tests just gets the module.
local script_args = rawget(_G, "arg")
local script_name = type(script_args) == "table" and script_args[0]
if type(script_name) == "string" and script_name:match("check_lockfile%.lua$") then
  os.exit(M.main(script_args[1] or "lazy-lock.json"))
end

return M
