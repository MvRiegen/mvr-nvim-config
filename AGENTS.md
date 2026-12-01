# AI Coding Agent Instructions

Personal Neovim config (Neovim 0.12+, lazy.nvim). The repo root is the config
directory (`~/.config/nvim`). See `README.md` for requirements and install
steps.

## Commands

```sh
make all       # lockfile + format + lint + luals + test
make lockfile  # lazy-lock.json: valid JSON, no conflict markers, pinned
make format    # stylua --check init.lua lua tests
make lint      # luacheck lua/ tests/
make luals     # lua-language-server --check (Warning level, .luarc.json)
make test      # plenary-busted over tests/unit (tests/minimal_init.lua)
```

- By default the Makefile runs everything inside the `Dockerfile.ci` image
  (built as `$(CI_IMAGE)`, default `nvim-linux`, with the repo mounted at
  `/work`). No local luarocks/MSVC/LuaLS is needed, which matters on Windows
  where building luacheck is painful. `make test` runs with an isolated HOME/XDG
  setup and keeps plenary (pinned to `PLENARY_REV`) in the Docker volume
  `$(PLENARY_VOLUME)`; `docker volume rm nvim-config-plenary` resets it.
- On Windows, `make lint` and `make luals` only work through Docker (the
  default). `make USE_DOCKER=0 test` is fine locally.
- `make USE_DOCKER=0 <target>` runs with local tools instead. Then `luacheck`
  / `lua-language-server` are resolved from PATH, then `~/.luarocks/bin`, then
  the Mason bin dir; override with `LUACHECK=` / `LUALS=` / `NVIM=`, and
  plenary must be at `$PLENARY_PATH` or `stdpath("data")/lazy/plenary.nvim`.
- Run a single spec (local tools):

  ```sh
  nvim --headless -u tests/minimal_init.lua \
    -c "PlenaryBustedFile tests/unit/tooling_spec.lua"
  ```

- `.luarc.json` loads the Neovim type definitions from `$VIMRUNTIME/lua`. The
  Makefile and Jenkinsfile set `VIMRUNTIME` from `nvim` before running LuaLS;
  a bare `lua-language-server --check` without it misses most type errors.
- Formatting: stylua (`.stylua.toml`: 120 cols, 2-space indent, double
  quotes), checked by `make format` and CI. Fix with
  `stylua init.lua lua tests`.
- CI (`Jenkinsfile`) does not use the Makefile. It runs the same tools
  directly inside `Dockerfile.ci` (lockfile and format check, lint, LuaLS, unit
  tests), then a headless startup check on Linux amd64/arm64 and Windows. Keep
  the Makefile docker commands and the Jenkinsfile stages in sync when changing
  either.

## Architecture

- `init.lua` requires `config.lazy` and `config.keymaps`, then sets UI options
  and diagnostics inline.
- `lua/config/lazy.lua` bootstraps lazy.nvim and imports every spec in
  `lua/plugins/` (one file per plugin, each returns a lazy spec).
  `lazy-lock.json` pins versions, and Renovate updates it.
- `lua/config/*.lua` holds plain helper modules that plugin specs consume.
  Keep logic here, not in the specs, so it can be unit tested:
  - `tooling.lua` is the single source of truth for formatters
    (`formatters_by_ft`), linters (`linters_by_ft`), Mason tools, and platform
    detection (`is_arm64`, `is_linux_arm64`, `is_freebsd`, `is_windows`).
    `filter_mason_tools` drops tools unsupported on arm64, FreeBSD, or Windows
    without MSVC `cl`. `conform.lua`, `nvim-lint.lua`,
    `mason-tool-installer.lua`, and `mason.lua` all read from it.
  - `lsp_servers.lua` selects the LSP servers (npm, Java, Linux arm64,
    FreeBSD, low memory) and maps them to Mason packages for `mason.lua`.
  - `mason_sync.lua` implements the blocking install/update behind
    `:MasonLspInstallSync` and `:MasonToolsInstallSync`, used by the headless
    update script.
  - `session_manager.lua` and `startup.lua` (clean-session flags
    `vim.g.no_session_autoload` / `NVIM_NO_SESSION`) support the matching
    plugin specs.
- `lua/plugins/platform-tools.lua` installs tools that Mason can't provide:
  the lemminx jar on Linux arm64 and FreeBSD, the clangd symlink on Linux
  arm64. Exposed via `:PlatformToolsInstallSync`.
- Per-project overrides go through neoconf.nvim.

## Tests

- Specs live in `tests/unit/*_spec.lua`. They load modules with
  `dofile(root .. "/lua/...")` or `require`, so cover new `config/` logic by
  stubbing `vim.*` and injecting inputs. Plugin specs under `lua/plugins/` are
  exercised the same way.
- `tests/check_lockfile.lua` validates `lazy-lock.json` (run via `nvim -l`,
  unit-tested in `check_lockfile_spec.lua`).
- `tests/plenary_to_junit.lua` and `tests/checkstyle_from_log.lua` convert
  output for Jenkins reports.
- `.luacheckrc` declares the globals `vim`, `describe`, and `it`, and ignores
  `_*` names.

## Notes

- Platform-specific behavior (Windows, arm64, FreeBSD) is handled by guards in
  `tooling.lua` and the plugin specs. Keep new tool additions consistent with
  those guards, and update `README.md` if the optional requirements change.
