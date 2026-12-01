# mvr-nvim-config

Personal Neovim configuration with a clean, practical LSP/format/lint setup.

## Highlights

- LSP with Mason (pyright, clangd, lemminx, bashls, etc.)
- Formatter/Linter orchestration via Conform + nvim-lint
- Platform helpers for aarch64/amd64
- Project overrides with neoconf.nvim

## Requirements

- Neovim 0.12+
- git
- a C compiler, `tar` and `curl` for building Treesitter parsers; the
  `tree-sitter` CLI (0.26.1+) is installed by Mason
- Optional:
  - node/npm (for some LSPs and tools)
  - `shfmt`, `shellcheck` (shell formatting/lint)
  - `libxml2` (xmllint for XML formatting)
  - `checkmake` for Makefile lint (Mason auto-skips it on arm64)
  - on Windows, `luacheck` needs MSVC `cl` in `PATH` for build (this config
    only auto-skips Mason install of luacheck if `cl` is missing)
  - on FreeBSD, several Mason binary packages are skipped automatically;
    install `stylua`, `ruff`, `luacheck`, `shfmt`, `shellcheck`, `hadolint`,
    `lua-language-server`, and `clangd` from packages/ports if needed;
    checkmake has no port, use
    `go install github.com/mrtazz/checkmake/cmd/checkmake@latest`
  - on Linux arm64 and FreeBSD, lemminx (XML LSP) runs as a Java jar that the
    config downloads itself, so it needs `java` in `PATH`
  - on FreeBSD, Treesitter parsers need the CLI package (`devel/tree-sitter`
    is only the library): `pkg install tree-sitter-cli`

## Install

```sh
git clone https://github.com/MvRiegen/mvr-nvim-config ~/.config/nvim
```

Inside Neovim:

```vim
:Lazy sync
:MasonToolsInstallSync
:TSUpdate
```

## Headless update script

```sh
/usr/bin/nvim --headless \
  "+Lazy! sync" \
  "+MasonUpdate" \
  "+MasonToolsInstallSync" \
  "+MasonLspInstallSync" \
  "+PlatformToolsInstallSync" \
  "+TSUpdate" \
  "+qa"
```

## Project overrides (neoconf)

Create `.neoconf.json` in a project root:

```json
{
  "lspconfig": {
    "pyright": {
      "settings": {
        "python.analysis.typeCheckingMode": "basic"
      }
    }
  }
}
```

## License

MIT
