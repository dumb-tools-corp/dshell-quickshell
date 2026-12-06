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
	$(CXX) $(CXXFLAGS) -pthread $(DSHELL_CTL_SRCS) -lsqlite3 -o $@

helper: build/dshell-ctl

install-helper: build/dshell-ctl
	install -Dm755 build/dshell-ctl "$(PREFIX)/bin/dshell-ctl"

install-sddm:
	install -Dm644 sddm/quickshell-lock/Main.qml /usr/share/sddm/themes/quickshell-lock/Main.qml

all: build/dshell-ctl
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then 		$(MAKE) -C "$(DTHEME_DIR)" all; 	else 		echo "Note: dtheme not found at '$(DTHEME_DIR)'; built dshell-ctl only." >&2; 	fi

install: install-helper
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then 		$(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; 	else 		echo "Note: dtheme not found at '$(DTHEME_DIR)'; installed dshell-ctl only." >&2; 	fi

test-ctl: build/dshell-ctl
	@echo "==> Running dshell-ctl isolated unit/smoke tests..."
	@python3 -c 'import json, os, subprocess, tempfile; \
		binp = os.path.abspath("build/dshell-ctl"); \
		td = tempfile.mkdtemp(prefix="dshell-ctl-test-"); \
		env = dict(os.environ, XDG_DATA_HOME=os.path.join(td, "data"), XDG_CONFIG_HOME=os.path.join(td, "cfg")); \
		af = os.path.join(td, "atomic.json"); \
		r = subprocess.run([binp, "atomic-write", af], input="{\"ok\":1}\n", text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and open(af).read().strip() == "{\"ok\":1}", r.stderr; \
		pkg = os.path.join(td, "sample-widget"); os.makedirs(pkg); \
		open(os.path.join(pkg, "manifest.json"), "w").write(json.dumps({"schemaVersion":1,"id":"test_pkg","name":"Test Pkg","version":"1.0.0","category":"Utilities","entry":"Widget.qml","permissions":[{"id":"storage","reason":"test"}]})); \
		open(os.path.join(pkg, "Widget.qml"), "w").write("import QtQuick\nItem {}\n"); \
		r = subprocess.run([binp, "widget", "register", pkg, "--no-notify"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "approve", "test_pkg", "--all", "--no-notify"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "kv-set", "test_pkg", "data", "k1", "{\"v\":42}"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0, r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "kv-get", "test_pkg", "data", "k1"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("value") == {"v": 42}, r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "remove", "test_pkg", "--no-notify"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "battery-history"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and isinstance(json.loads(r.stdout), dict), r.stdout + r.stderr; \
		import shutil; shutil.rmtree(td); \
		print("dshell-ctl tests OK (atomic-write, widget SQLite CRUD/KV, battery-history).")'

check: build/dshell-ctl test-ctl
	@echo "==> Linting QML files with qmllint (skipping IpcHandler files with typed ': void' signatures)..."
	@find . -maxdepth 4 -name '*.qml' \
		-not -path './.git/*' \
		-not -path './sddm/*' \
		-not -path './widgets/examples/*' \
		-exec grep -L "IpcHandler" {} + | xargs /usr/bin/qmllint
	@echo "==> Validating JSON manifests & data files..."
	@python3 -c 'import glob, json, sys; files = sorted(glob.glob("widgets/builtin/*/manifest.json") + glob.glob("data/*.json")); [json.load(open(f)) for f in files]; print(f"Validated {len(files)} JSON files.")'
	@echo "==> Checking widget worker & shell helper scripts..."
	@for s in widgets/builtin/*/worker.sh; do [ -f "$$s" ] && sh -n "$$s" || true; done
	@for p in scripts/*.py; do [ -f "$$p" ] && python3 -B -m py_compile "$$p" || true; done
	@echo "==> Verifying SQLite widget registry..."
	@./build/dshell-ctl widget list | python3 -c 'import sys, json; d = json.load(sys.stdin); ws = d.get("widgets", []); bad = [w["id"] for w in ws if w.get("auditFlags")]; assert d.get("ok") and not bad, f"Audit flags: {bad}"; print(f"Registry OK: {len(ws)} widgets, 0 audit flags.")'
	@if [ -f sddm/quickshell-lock/Main.qml ] && [ -f /usr/share/sddm/themes/quickshell-lock/Main.qml ]; then \
		cmp -s sddm/quickshell-lock/Main.qml /usr/share/sddm/themes/quickshell-lock/Main.qml \
			&& echo "SDDM theme OK (in sync)." \
			|| echo "NOTE: SDDM theme differs from repo; run 'sudo make install-sddm' to sync."; \
	fi
	@echo "==> All checks passed!"

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then \
		$(MAKE) -C "$(DTHEME_DIR)" clean; \
	else \
		echo "Note: dtheme not found at '$(DTHEME_DIR)'; skipped dtheme clean." >&2; \
	fi

.PHONY: all install clean check test-ctl helper install-helper install-sddm
