# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   dtheme - inspiration-driven adaptive theme engine (delegated via DTHEME_DIR)
# Note: volume / brightness / mic / lock OSD is handled natively by overlays/OsdOverlay.qml.
PREFIX     ?= $(HOME)/.local
DTHEME_DIR ?= $(HOME)/Projects/dtheme

define check_dtheme
	@if [ ! -d "$(DTHEME_DIR)" ] || [ ! -f "$(DTHEME_DIR)/Makefile" ]; then \
		echo "Error: dtheme source repository not found at '$(DTHEME_DIR)' (missing Makefile)." >&2; \
		echo "Clone dtheme there or override the path, e.g.:" >&2; \
		echo "  make DTHEME_DIR=/path/to/dtheme $@" >&2; \
		exit 1; \
	fi
endef

all:
	$(check_dtheme)
	$(MAKE) -C "$(DTHEME_DIR)" all

install:
	$(check_dtheme)
	$(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then \
		$(MAKE) -C "$(DTHEME_DIR)" clean; \
	else \
		echo "Note: dtheme not found at '$(DTHEME_DIR)'; skipped dtheme clean." >&2; \
	fi

.PHONY: all install clean
