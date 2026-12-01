# By default all checks run inside the CI image (Dockerfile.ci), so no local
# luarocks/MSVC/LuaLS setup is needed (building luacheck natively is painful on Windows).
# Use `make USE_DOCKER=0 <target>` to run with locally installed tools instead.
USE_DOCKER ?= 1
CI_IMAGE ?= nvim-linux
# Docker volume that keeps the plenary checkout between `make test` runs.
PLENARY_VOLUME ?= nvim-config-plenary
PLENARY_REV := 74b06c6c75e4eeb3108ec01852001636d85a932b

MINIMAL_INIT := tests/minimal_init.lua
UNIT_CMD := PlenaryBustedDirectory tests/unit { minimal_init = '$(MINIMAL_INIT)' }

# Reports and logs written by the Jenkins stages (see .gitignore).
REPORTS := luacheck.xml luacheck.log luacheck-checkstyle.xml luals.log luals-checkstyle.xml \
	unit.log unit-results.xml .nvimlog

LUALS_ARGS := --check . --checklevel=Warning --configpath=.luarc.json

# Each mode only sets the commands below; the targets are defined once further down.
ifeq ($(USE_DOCKER),1)

# Dockerfile.ci copies nothing from the build context, so send an empty one.
# Layer caching makes repeated runs a no-op.
IMAGE_CMD := docker build -q -t $(CI_IMAGE) - < Dockerfile.ci

# MSYS_NO_PATHCONV stops Git Bash/MSYS from mangling the container paths on Windows.
DOCKER_RUN := MSYS_NO_PATHCONV=1 docker run --rm -v "$(CURDIR):/work" -w /work $(CI_IMAGE)

LUACHECK := $(DOCKER_RUN) luacheck
STYLUA := $(DOCKER_RUN) stylua
LOCKFILE_CMD := $(DOCKER_RUN) nvim --headless -u NONE -l tests/check_lockfile.lua lazy-lock.json
# LuaLS resolves $VIMRUNTIME in .luarc.json; ask the container's nvim for it.
LUALS_CMD := $(DOCKER_RUN) sh -ec 'export VIMRUNTIME="$$(nvim --clean --headless +"lua io.write(vim.env.VIMRUNTIME)" +q)"; \
	exec lua-language-server $(LUALS_ARGS)'

# The script below is single-quoted for sh, so the unit command needs double quotes inside.
DOCKER_UNIT_CMD := PlenaryBustedDirectory tests/unit { minimal_init = \"$(MINIMAL_INIT)\" }

# Same isolated-HOME setup as the Jenkins Unit stage. plenary lives in the
# $(PLENARY_VOLUME) volume: cloned once, fetched only when PLENARY_REV is new.
TEST_SCRIPT := \
	export HOME=/tmp/home XDG_CONFIG_HOME=/tmp/config XDG_DATA_HOME=/tmp/data \
	  XDG_STATE_HOME=/tmp/state XDG_CACHE_HOME=/tmp/cache PLENARY_PATH=/cache/plenary.nvim; \
	mkdir -p $$HOME $$XDG_CONFIG_HOME $$XDG_DATA_HOME $$XDG_STATE_HOME $$XDG_CACHE_HOME; \
	[ -d $$PLENARY_PATH/.git ] || git clone -q --filter=blob:none https://github.com/nvim-lua/plenary.nvim $$PLENARY_PATH; \
	git -C $$PLENARY_PATH cat-file -e "$(PLENARY_REV)^{commit}" 2>/dev/null || git -C $$PLENARY_PATH fetch -q origin; \
	git -C $$PLENARY_PATH checkout -q $(PLENARY_REV); \
	nvim --headless -u $(MINIMAL_INIT) -c "$(DOCKER_UNIT_CMD)"

TEST_CMD := MSYS_NO_PATHCONV=1 docker run --rm -v "$(CURDIR):/work" -v "$(PLENARY_VOLUME):/cache" -w /work \
	$(CI_IMAGE) sh -ec '$(TEST_SCRIPT)'

else

MASON_BIN := $(HOME)/.local/share/nvim/mason/bin

# Prefer tools on PATH (CI image), fall back to local installs.
NVIM ?= nvim
LUACHECK ?= $(or $(shell command -v luacheck),$(wildcard $(HOME)/.luarocks/bin/luacheck),$(MASON_BIN)/luacheck)
LUALS ?= $(or $(shell command -v lua-language-server),$(MASON_BIN)/lua-language-server)
STYLUA ?= $(or $(shell command -v stylua),$(MASON_BIN)/stylua)
VIMRUNTIME ?= $(shell $(NVIM) --clean --headless +'lua io.write(vim.env.VIMRUNTIME)' +q)
LUALS_CMD = VIMRUNTIME="$(VIMRUNTIME)" $(LUALS) $(LUALS_ARGS)

# No image needed locally; an empty recipe line runs nothing.
IMAGE_CMD :=
LOCKFILE_CMD := $(NVIM) --headless -u NONE -l tests/check_lockfile.lua lazy-lock.json
TEST_CMD := $(NVIM) --headless -u $(MINIMAL_INIT) -c "$(UNIT_CMD)"

endif

.PHONY: all test lint format lockfile luals image clean

all: lockfile format lint luals test

image:
	$(IMAGE_CMD)

lockfile: image
	$(LOCKFILE_CMD)

lint: image
	$(LUACHECK) lua/ tests/ --config .luacheckrc

# Check only; run `stylua init.lua lua tests` to fix.
format: image
	$(STYLUA) --check init.lua lua tests

luals: image
	$(LUALS_CMD)

test: image
	$(TEST_CMD)

clean:
	rm -f $(REPORTS)
