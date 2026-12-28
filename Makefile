# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   dctl   - unified native V helper binary for dshell-quickshell (in DCTL_DIR)
#   dtheme - inspiration-driven adaptive theme engine (delegated via DTHEME_DIR)
# Note: volume / brightness / mic / lock OSD is handled natively by overlays/OsdOverlay.qml.
PREFIX     ?= $(HOME)/.local
DCTL_DIR   ?= $(HOME)/Projects/dctl
DTHEME_DIR ?= $(HOME)/Projects/dtheme

helper:
	$(MAKE) -C "$(DCTL_DIR)" build

install-helper:
	$(MAKE) -C "$(DCTL_DIR)" PREFIX="$(PREFIX)" install
	ln -sf "$(PREFIX)/bin/dctl" "$(PREFIX)/bin/dtheme-host"

install-sddm:
	@[ -d /usr/share/sddm/themes/quickshell-lock ] || install -d -m2775 /usr/share/sddm/themes/quickshell-lock
	install -m664 sddm/quickshell-lock/*.qml /usr/share/sddm/themes/quickshell-lock/
	install -m664 sddm/quickshell-lock/*.js /usr/share/sddm/themes/quickshell-lock/
	@if [ -f "$$HOME/.local/share/fonts/lucide.ttf" ]; then install -m664 "$$HOME/.local/share/fonts/lucide.ttf" /usr/share/sddm/themes/quickshell-lock/lucide.ttf; fi

all: helper
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" all; else echo "Note: dtheme not found at '$(DTHEME_DIR)'; built dctl only." >&2; fi

install: install-helper
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; else echo "Note: dtheme not found at '$(DTHEME_DIR)'; installed dctl only." >&2; fi

test-ctl: helper
	@echo "==> Running dctl isolated unit/smoke tests..."
	@DCTL_BIN="$(DCTL_DIR)/dctl" python3 -B -m unittest discover -s tests -p "test_*.py" -v

check: helper test-ctl
	@echo "==> Linting QML files with qmllint..."
	@find . -maxdepth 4 -name '*.qml' \
		-not -path './.git/*' \
		-not -path './sddm/*' \
		-not -path './widgets/examples/*' \
		-exec grep -L "IpcHandler" {} + | xargs /usr/bin/qmllint
	@echo "==> Linting SDDM theme QML files with qmllint..."
	@if [ -d sddm/quickshell-lock ]; then /usr/bin/qmllint sddm/quickshell-lock/*.qml; fi
	@echo "==> Linting IpcHandler QML files with qmllint (normalizing typed IPC signatures)..."
	@find . -maxdepth 4 -name '*.qml' \
		-not -path './.git/*' \
		-not -path './sddm/*' \
		-not -path './widgets/examples/*' \
		-exec grep -l "IpcHandler" {} + | python3 -c 'import atexit, os, re, shutil, subprocess, sys, tempfile; \
		td = tempfile.mkdtemp(prefix="qmllint-ipc-"); atexit.register(shutil.rmtree, td, True); \
		files = [l.strip() for l in sys.stdin if l.strip()]; \
		norm = lambda s: re.sub(r"(\bfunction\s+[A-Za-z_]\w*\s*)\(([^)]*)\)\s*:\s*[A-Za-z_]\w*", lambda m: m.group(1) + "(" + re.sub(r"\s*:\s*[A-Za-z_]\w*", "", m.group(2)) + ")", s); \
		dsts = [os.path.join(td, os.path.relpath(p, ".")) for p in files]; \
		[os.makedirs(os.path.dirname(d), exist_ok=True) for d in dsts]; \
		[open(d, "w").write(norm(open(p).read())) for p, d in zip(files, dsts)]; \
		r = subprocess.run(["/usr/bin/qmllint"] + dsts); \
		assert r.returncode == 0, f"qmllint failed on IpcHandler files (rc={r.returncode})"; \
		print(f"Linted {len(dsts)} IpcHandler QML files cleanly.")'
	@echo "==> Checking software-backend QML compatibility (no unguarded ShaderEffect/ClippingRectangle/MultiEffect)..."
	@python3 -B tests/check_software_backend.py
	@echo "==> Auditing dual-theme IconMap coverage (Material & Brutalist)..."
	@python3 -B tests/check_icons.py
	@echo "==> Checking QML & Hyprland structural invariants..."
	@python3 -B tests/check_invariants.py
	@echo "==> Validating JSON manifests & data files..."
	@python3 -c 'import glob, json; files = sorted(glob.glob("widgets/builtin/*/manifest.json") + glob.glob("data/*.json")); [json.load(open(f)) for f in files]; print(f"Validated {len(files)} JSON files.")'
	@echo "==> Checking widget worker & shell helper scripts..."
	@set -e; for s in widgets/builtin/*/worker.sh; do if [ -f "$$s" ]; then sh -n "$$s"; fi; done
	@set -e; for p in scripts/*.py; do if [ -f "$$p" ]; then python3 -B -m py_compile "$$p"; fi; done
	@echo "==> Verifying SQLite widget registry..."
	@"$(DCTL_DIR)/dctl" widget list | python3 -c 'import sys, json; d = json.load(sys.stdin); ws = d.get("widgets", []); bad = [w["id"] for w in ws if w.get("auditFlags")]; assert d.get("ok") and not bad, f"Audit flags: {bad}"; print(f"Registry OK: {len(ws)} widgets, 0 audit flags.")'
	@if [ -d sddm/quickshell-lock ] && [ -d /usr/share/sddm/themes/quickshell-lock ]; then \
		synced=0; ok=1; \
		for f in sddm/quickshell-lock/*.qml sddm/quickshell-lock/*.js; do \
			[ -f "$$f" ] || continue; \
			t="/usr/share/sddm/themes/quickshell-lock/$$(basename "$$f")"; \
			if ! cmp -s "$$f" "$$t"; then \
				if [ -w /usr/share/sddm/themes/quickshell-lock ] && install -m664 "$$f" "$$t"; then \
					synced=1; \
				else \
					ok=0; \
				fi; \
			fi; \
		done; \
		if [ -f "$$HOME/.local/share/fonts/lucide.ttf" ]; then \
			t="/usr/share/sddm/themes/quickshell-lock/lucide.ttf"; \
			if ! cmp -s "$$HOME/.local/share/fonts/lucide.ttf" "$$t"; then \
				if [ -w /usr/share/sddm/themes/quickshell-lock ] && install -m664 "$$HOME/.local/share/fonts/lucide.ttf" "$$t"; then \
					synced=1; \
				else \
					ok=0; \
				fi; \
			fi; \
		fi; \
		if [ "$$ok" = 1 ] && [ "$$synced" = 1 ]; then echo "SDDM theme auto-synced and OK."; \
		elif [ "$$ok" = 1 ]; then echo "SDDM theme OK (in sync)."; \
		else echo "NOTE: SDDM theme differs from repo; run '\''make install-sddm'\'' to sync."; fi; \
	fi
	@echo "==> All checks passed!"

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)" ] || [ -d "$(DTHEME_DIR)" ]; then \
		if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" clean; fi; \
	fi

.PHONY: all install clean check test-ctl helper install-helper install-sddm
