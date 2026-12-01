local test_file = debug.getinfo(1, "S").source:sub(2)
local root = vim.fn.fnamemodify(test_file, ":p:h:h:h")
local lockfile = dofile(root .. "/tests/check_lockfile.lua")

---@type any
local assert = assert

local commit_a = string.rep("a", 40)
local commit_b = string.rep("b", 40)

local function entry(name, commit)
  return ('  "%s": { "branch": "main", "commit": "%s" }'):format(name, commit)
end

describe("tests.check_lockfile", function()
  it("accepts a valid lockfile", function()
    -- given
    local text = table.concat({ "{", entry("a.nvim", commit_a) .. ",", entry("b.nvim", commit_b), "}" }, "\n")

    -- when
    local errors = lockfile.check(text)

    -- then
    assert.are.same({}, errors)
  end)

  it("accepts the lockfile in the repository", function()
    -- given
    local file = assert(io.open(root .. "/lazy-lock.json", "r"))
    local text = file:read("*a")
    file:close()

    -- when
    local errors = lockfile.check(text)

    -- then
    assert.are.same({}, errors)
  end)

  it("reports merge conflict markers with line numbers", function()
    -- given
    local text = table.concat({
      "{",
      "<<<<<<< Updated upstream",
      entry("a.nvim", commit_a),
      "=======",
      entry("a.nvim", commit_b),
      ">>>>>>> Stashed changes",
      "}",
    }, "\n")

    -- when
    local errors = lockfile.check(text)

    -- then
    assert.are.same({
      "line 2: merge conflict marker",
      "line 4: merge conflict marker",
      "line 6: merge conflict marker",
    }, errors)
  end)

  it("reports invalid JSON", function()
    -- given
    local text = "{" .. entry("a.nvim", commit_a)

    -- when
    local errors = lockfile.check(text)

    -- then
    assert.are.equal(1, #errors)
    assert.is_truthy(errors[1]:find("^invalid JSON"))
  end)

  it("rejects an empty object", function()
    -- when
    local errors = lockfile.check("{}")

    -- then
    assert.are.same({ "expected a non-empty JSON object" }, errors)
  end)

  it("reports entries without branch or full commit hash", function()
    -- given
    local text = '{ "a.nvim": { "commit": "' .. commit_a .. '" }, "b.nvim": { "branch": "main", "commit": "abc" } }'

    -- when
    local errors = lockfile.check(text)

    -- then
    assert.are.same({ "a.nvim: missing branch", "b.nvim: commit is not a 40-character hash" }, errors)
  end)
end)
