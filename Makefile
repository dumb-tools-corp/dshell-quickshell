# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   dshell-ctl - unified zero-GC C++20 helper binary for dshell-quickshell
#   dtheme     - inspiration-driven adaptive theme engine (delegated via DTHEME_DIR)
# Note: volume / brightness / mic / lock OSD is handled natively by overlays/OsdOverlay.qml.
PREFIX     ?= $(HOME)/.local
DTHEME_DIR ?= $(HOME)/Projects/dtheme
CXX        ?= g++
CXXFLAGS   ?= -O2 -std=c++20 -Wall -Wextra

define check_dtheme
	@if [ ! -d "$(DTHEME_DIR)" ] || [ ! -f "$(DTHEME_DIR)/Makefile" ]; then \
		echo "Error: dtheme source repository not found at '$(DTHEME_DIR)' (missing Makefile)." >&2; \
		echo "Clone dtheme there or override the path, e.g.:" >&2; \
		echo "  make DTHEME_DIR=/path/to/dtheme $@" >&2; \
		exit 1; \
	fi
endef

DSHELL_CTL_SRCS := $(wildcard tools/dshell-ctl/*.cpp)
DSHELL_CTL_HDRS := $(wildcard tools/dshell-ctl/*.hpp)

build/dshell-ctl: $(DSHELL_CTL_SRCS) $(DSHELL_CTL_HDRS)
	@mkdir -p build
	$(CXX) $(CXXFLAGS) -pthread $(DSHELL_CTL_SRCS) -o $@

helper: build/dshell-ctl

install-helper: build/dshell-ctl
	install -Dm755 build/dshell-ctl "$(PREFIX)/bin/dshell-ctl"

all: build/dshell-ctl
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then 		$(MAKE) -C "$(DTHEME_DIR)" all; 	else 		echo "Note: dtheme not found at '$(DTHEME_DIR)'; built dshell-ctl only." >&2; 	fi

install: install-helper
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then 		$(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; 	else 		echo "Note: dtheme not found at '$(DTHEME_DIR)'; installed dshell-ctl only." >&2; 	fi

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then \
		$(MAKE) -C "$(DTHEME_DIR)" clean; \
	else \
		echo "Note: dtheme not found at '$(DTHEME_DIR)'; skipped dtheme clean." >&2; \
	fi

.PHONY: all install clean helper install-helper
