# Development commands. Run `make setup` once; every other target uses only
# the pinned tools it installs into .tools/.
# Optional local overrides (gitignored), e.g. WOW_DIR and WOW_ADDONS_DIR.
-include local.mk
ifdef WOW_DIR
export WOW_DIR
endif
ifdef WOW_ADDONS_DIR
export WOW_ADDONS_DIR
endif

TOOLS := .tools
BIN := $(TOOLS)/bin
LUALS := $(TOOLS)/lua-language-server/bin/lua-language-server
LUALS_LOG := $(TOOLS)/luals-log
LUA := $(BIN)/lua

# Fails with a hint when a tool is missing, instead of "command not found".
need = @test -x $(1) || { echo "missing $(1): run 'make setup'" >&2; exit 1; }

.PHONY: setup test lint format format-check typecheck check package install-dev \
	install-selftest selftest-report

setup:
	sh scripts/setup.sh

test:
	$(call need,$(BIN)/busted)
	$(BIN)/busted

lint:
	$(call need,$(BIN)/luacheck)
	$(BIN)/luacheck .

format:
	$(call need,$(BIN)/stylua)
	$(BIN)/stylua .

format-check:
	$(call need,$(BIN)/stylua)
	$(BIN)/stylua --check .

typecheck:
	$(call need,$(LUALS))
	$(LUALS) --check=. --checklevel=Information --check_format=pretty \
		--configpath=.luarc.json --logpath=$(LUALS_LOG)

check: lint format-check test typecheck

# dist/KnownFoes-<version>.zip from the committed HEAD, validated against the TOC.
package:
	$(call need,$(LUA))
	sh scripts/package.sh

# Copies the working tree to $(WOW_ADDONS_DIR)/KnownFoes. FORCE=1 replaces a
# folder that is not a dev install.
install-dev:
	$(call need,$(LUA))
	sh scripts/install-dev.sh $(if $(FORCE),--force)

# Generates $(WOW_ADDONS_DIR)/KnownFoesSelfTest from the working tree. FORCE=1
# replaces a folder this target did not create.
install-selftest:
	$(call need,$(LUA))
	sh scripts/install-selftest.sh $(if $(FORCE),--force)

# Writes $(OUT)/selftest-report.md and contact-sheet.html from the results and
# screenshots under $(WOW_DIR). MOCKUP=<html> is shown beside the screenshots.
selftest-report:
	$(call need,$(LUA))
	sh scripts/selftest-report.sh
