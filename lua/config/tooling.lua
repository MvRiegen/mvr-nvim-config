local M = {}

function M.is_arm64_machine(machine)
  if type(machine) ~= "string" then
    return false
  end

  machine = machine:lower()
  return machine == "aarch64" or machine == "arm64"
end

local function machine_arch()
  local uv = vim.uv
  if not uv or type(uv.os_uname) ~= "function" then
    return ""
  end
  local uname = uv.os_uname()
  local machine = uname and uname.machine or ""
  if type(machine) ~= "string" then
    return ""
  end
  return machine:lower()
end

local function system_name()
  local uv = vim.uv
  if not uv or type(uv.os_uname) ~= "function" then
    return ""
  end
  local uname = uv.os_uname()
  local sysname = uname and uname.sysname or ""
  if type(sysname) ~= "string" then
    return ""
  end
  return sysname:lower()
end

function M.is_arm64()
  return M.is_arm64_machine(machine_arch())
end

-- Linux on arm64 (e.g. Raspberry Pi) lacks Mason builds for some tools; macOS on
-- Apple Silicon does not, so it must not be treated the same way.
function M.is_linux_arm64_system(sysname, machine)
  return type(sysname) == "string" and sysname:lower() == "linux" and M.is_arm64_machine(machine)
end

function M.is_linux_arm64()
  return M.is_linux_arm64_system(system_name(), machine_arch())
end

function M.is_freebsd_system(sysname)
  return type(sysname) == "string" and sysname:lower() == "freebsd"
end

function M.is_freebsd()
  if M.is_freebsd_system(system_name()) then
    return true
  end
  return vim.fn.has("freebsd") == 1
end

function M.is_windows()
  return vim.fn.has("win32") == 1 or vim.fn.has("win64") == 1
end

function M.has_msvc_cl()
  return vim.fn.executable("cl") == 1
end

M.formatter_exec = {
  stylua = "stylua",
  ruff_format = "ruff",
  ruff_organize_imports = "ruff",
  phpcbf = "phpcbf",
  rubocop = "rubocop",
  prettier = "prettier",
  ["puppet-lint"] = "puppet-lint",
  xmllint = "xmllint",
  shfmt = "shfmt",
}

M.formatters_by_ft = {
  lua = { "stylua" },
  python = { "ruff_format", "ruff_organize_imports" },
  php = { "phpcbf" },
  ruby = { "rubocop" },
  puppet = { "puppet-lint" },
  markdown = { "prettier" },
  json = { "prettier" },
  yaml = { "prettier" },
  typescript = { "prettier" },
  xml = { "xmllint" },
  html = { "prettier" },
  ["*"] = { "trim_whitespace" },
  sh = { "shfmt" },
  bash = { "shfmt" },
  zsh = { "shfmt" },
}

M.linters_by_ft = {
  lua = { "luacheck" },
  python = { "ruff" },
  php = { "phpcs" },
  markdown = { "markdownlint" },
  puppet = { "puppet-lint" },
  ruby = { "rubocop" },
  yaml = { "yamllint" },
  json = { "jsonlint" },
  typescript = { "eslint_d" },
  html = { "htmlhint" },
  xml = { "xmllint" },
  sh = { "shellcheck" },
  bash = { "shellcheck" },
  make = { "checkmake" },
  dockerfile = { "hadolint" },
}

M.default_mason_tools = {
  "stylua",
  "ruff",
  "phpcbf",
  "rubocop",
  "prettier",
  "luacheck",
  "phpcs",
  "markdownlint",
  "yamllint",
  "jsonlint",
  "eslint_d",
  "htmlhint",
  "puppet-lint",
  "shfmt",
  "shellcheck",
  "checkmake",
  "hadolint",
  -- nvim-treesitter (main branch) builds parsers with the tree-sitter CLI.
  "tree-sitter-cli",
}

local function without_tools(tools, excluded)
  local filtered = {}
  for _, tool in ipairs(tools) do
    if not excluded[tool] then
      filtered[#filtered + 1] = tool
    end
  end
  return filtered
end

function M.filter_mason_tools(tools, opts)
  opts = opts or {}
  local filtered = without_tools(tools, {})

  if opts.is_arm64 then
    filtered = without_tools(filtered, { checkmake = true })
  end

  if opts.is_windows and not opts.has_msvc_cl then
    filtered = without_tools(filtered, { luacheck = true })
  end

  if opts.is_freebsd then
    filtered = without_tools(filtered, {
      stylua = true,
      ruff = true,
      luacheck = true,
      shfmt = true,
      shellcheck = true,
      hadolint = true,
      checkmake = true,
      ["tree-sitter-cli"] = true,
    })
  end

  return filtered
end

M.mason_tools = M.filter_mason_tools(M.default_mason_tools, {
  is_arm64 = M.is_arm64(),
  is_freebsd = M.is_freebsd(),
  is_windows = M.is_windows(),
  has_msvc_cl = M.has_msvc_cl(),
})

M.npm_tools = {
  prettier = true,
  markdownlint = true,
  jsonlint = true,
  eslint_d = true,
  htmlhint = true,
}

function M.unwrap_cmd(cmd)
  if type(cmd) == "table" then
    return cmd[1]
  end
  return cmd
end

function M.is_executable(cmd)
  cmd = M.unwrap_cmd(cmd)
  if type(cmd) ~= "string" then
    return true
  end
  return vim.fn.executable(cmd) == 1
end

-- Returns PATH with Mason's bin dir in front, or nil when it is already there.
-- Mason itself only does this once it is loaded (VimEnter); nvim-treesitter needs
-- the Mason tree-sitter CLI earlier, when `nvim file.py` triggers a parser install.
function M.path_with_mason_bin(path, bin_dir, is_windows)
  local sep = is_windows and ";" or ":"
  path = path or ""
  for entry in vim.gsplit(path, sep, { plain = true }) do
    if entry == bin_dir then
      return nil
    end
  end
  if path == "" then
    return bin_dir
  end
  return bin_dir .. sep .. path
end

function M.add_mason_bin_to_path()
  local new_path = M.path_with_mason_bin(vim.env.PATH, vim.fn.stdpath("data") .. "/mason/bin", M.is_windows())
  if new_path then
    vim.env.PATH = new_path
  end
end

return M
