# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   dshell-ctl - unified zero-GC C++20 helper binary for dshell-quickshell
#   dtheme     - inspiration-driven adaptive theme engine (delegated via DTHEME_DIR)
# Note: volume / brightness / mic / lock OSD is handled natively by overlays/OsdOverlay.qml.
PREFIX     ?= $(HOME)/.local
DTHEME_DIR ?= $(HOME)/Projects/dtheme
CXX        ?= g++
CXXFLAGS   ?= -O2 -std=c++20 -Wall -Wextra -D_FORTIFY_SOURCE=2 -fstack-protector-strong
LDFLAGS    ?= -pthread -lsqlite3 -ldl

DSHELL_CTL_SRCS := $(sort $(wildcard tools/dshell-ctl/*.cpp))
DSHELL_CTL_OBJS := $(patsubst tools/dshell-ctl/%.cpp,build/obj/%.o,$(DSHELL_CTL_SRCS))
DSHELL_CTL_DEPS := $(DSHELL_CTL_OBJS:.o=.d)

-include $(DSHELL_CTL_DEPS)

build/obj/%.o: tools/dshell-ctl/%.cpp
	@mkdir -p build/obj
	$(CXX) $(CXXFLAGS) -MMD -MP -c $< -o $@

build/dshell-ctl: $(DSHELL_CTL_OBJS)
	@mkdir -p build
	$(CXX) $(CXXFLAGS) $(DSHELL_CTL_OBJS) $(LDFLAGS) -o $@

helper: build/dshell-ctl

install-helper: build/dshell-ctl
	install -Dm755 build/dshell-ctl "$(PREFIX)/bin/dshell-ctl"

install-sddm:
	install -d /usr/share/sddm/themes/quickshell-lock
	install -m644 sddm/quickshell-lock/*.qml /usr/share/sddm/themes/quickshell-lock/
	install -m644 sddm/quickshell-lock/*.js /usr/share/sddm/themes/quickshell-lock/

all: build/dshell-ctl
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" all; else echo "Note: dtheme not found at '$(DTHEME_DIR)'; built dshell-ctl only." >&2; fi

install: install-helper
	@if [ -d "$(DTHEME_DIR)" ] && [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; else echo "Note: dtheme not found at '$(DTHEME_DIR)'; installed dshell-ctl only." >&2; fi

test-ctl: build/dshell-ctl
	@echo "==> Running dshell-ctl isolated unit/smoke tests..."
	@python3 -c 'import atexit, json, os, shutil, subprocess, tempfile; \
		binp = os.path.abspath("build/dshell-ctl"); \
		td = tempfile.mkdtemp(prefix="dshell-ctl-test-"); \
		atexit.register(shutil.rmtree, td, True); \
		env = dict(os.environ, XDG_DATA_HOME=os.path.join(td, "data"), XDG_CONFIG_HOME=os.path.join(td, "cfg"), XDG_RUNTIME_DIR=os.path.join(td, "run")); \
		os.makedirs(env["XDG_RUNTIME_DIR"], exist_ok=True); \
		af = os.path.join(td, "atomic.json"); \
		r = subprocess.run([binp, "atomic-write", af], input="{\"ok\":1}\n", text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and open(af).read().strip() == "{\"ok\":1}", r.stderr; \
		jl = os.path.join(td, "events.jsonl"); \
		open(jl, "w").write("{\"id\":7,\"type\":\"a\"}\n"); \
		r = subprocess.run([binp, "tail-jsonl", jl, "-1"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and r.stdout.strip().startswith("INIT ") and r.stdout.strip().endswith(" 7"), r.stdout + r.stderr; \
		off = r.stdout.strip().split()[1]; \
		open(jl, "a").write("{\"id\":8,\"type\":\"b\"}\n"); \
		r = subprocess.run([binp, "tail-jsonl", jl, off], text=True, capture_output=True, env=env); \
		lines = [l for l in r.stdout.splitlines() if l.strip()]; \
		assert r.returncode == 0 and lines[0].endswith(" 1") and "\"id\":8" in lines[1], r.stdout + r.stderr; \
		r = subprocess.run([binp, "nightlight", "shader-path", "3400"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and os.path.isfile(r.stdout.strip()), r.stdout + r.stderr; \
		pkg = os.path.join(td, "sample-widget"); os.makedirs(pkg); \
		open(os.path.join(pkg, "manifest.json"), "w").write(json.dumps({"schemaVersion":1,"id":"test_pkg","name":"Test Pkg","version":"1.0.0","category":"Utilities","entry":"Widget.qml","permissions":[{"id":"storage","reason":"test"},{"id":"network","reason":"test"}]})); \
		open(os.path.join(pkg, "Widget.qml"), "w").write("import QtQuick\nItem {}\n"); \
		open(os.path.join(pkg, "helper.js"), "w").write("function ok() { return 1; }\n"); \
		r = subprocess.run([binp, "widget", "register", pkg, "--no-notify"], text=True, capture_output=True, env=env); \
		d1 = json.loads(r.stdout); assert r.returncode == 0 and d1.get("ok"), r.stdout + r.stderr; \
		h1 = d1["widget"]["qmlSha256"]; \
		r = subprocess.run([binp, "widget", "approve", "test_pkg", "--all", "--no-notify"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "net", "test_pkg", "http://127.0.0.1:17891/"], text=True, capture_output=True, env=env); \
		assert r.returncode != 0 and json.loads(r.stdout).get("denied") is True, r.stdout + r.stderr; \
		open(os.path.join(pkg, "helper.js"), "w").write("function ok() { return 2; }\n"); \
		r = subprocess.run([binp, "widget", "register", pkg, "--no-notify"], text=True, capture_output=True, env=env); \
		d2 = json.loads(r.stdout); assert r.returncode == 0 and d2["widget"]["qmlSha256"] != h1, r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "kv-set", "test_pkg", "data", "k1", "{\"v\":42}"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0, r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "kv-get", "test_pkg", "data", "k1"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("value") == {"v": 42}, r.stdout + r.stderr; \
		r = subprocess.run([binp, "widget", "remove", "test_pkg", "--no-notify"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "battery-history"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and isinstance(json.loads(r.stdout), dict), r.stdout + r.stderr; \
		r = subprocess.run([binp, "dsearch-settings", "get"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and isinstance(json.loads(r.stdout), dict), r.stdout + r.stderr; \
		r = subprocess.run([binp, "dsearch-settings", "toml-set", "paths.roots", json.dumps(["/tmp/a", "/tmp/b"])], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		r = subprocess.run([binp, "dsearch-settings", "toml-set", "resources.max_cpu_load_per_core", "0.75"], text=True, capture_output=True, env=env); \
		assert r.returncode == 0 and json.loads(r.stdout).get("ok"), r.stdout + r.stderr; \
		toml_txt = open(os.path.join(env["XDG_CONFIG_HOME"], "dsearch", "config.toml")).read(); \
		assert "\"/tmp/a\"" in toml_txt and "max_cpu_load_per_core = 0.75" in toml_txt, toml_txt; \
		fp = os.path.join(td, "peekdir"); os.makedirs(os.path.join(fp, "sub")); open(os.path.join(fp, "a.txt"), "w").write("hi"); open(os.path.join(fp, ".hidden"), "w").write("x"); \
		r = subprocess.run([binp, "folder-peek", fp, "10"], text=True, capture_output=True, env=env); \
		pd = json.loads(r.stdout); assert r.returncode == 0 and pd.get("ok") and pd.get("total") == 2 and any(it["name"] == "sub" and it["isDir"] is True for it in pd["items"]) and all(not it["name"].startswith(".") for it in pd["items"]), r.stdout + r.stderr; \
		mg = shutil.which("magick") or shutil.which("convert"); \
		img = os.path.join(td, "dot.png"); \
		[subprocess.run([mg, "-size", "4x4", "xc:#112233", img], check=True) for _ in ([1] if mg else [])]; \
		rs = [subprocess.run([binp, "sample-color", img, "0.5", "0.5"], text=True, capture_output=True, env=env) for _ in ([1] if mg else [])]; \
		assert (not rs) or (rs[0].returncode == 0 and json.loads(rs[0].stdout) == {"r": 17, "g": 34, "b": 51}), rs[0].stdout + rs[0].stderr; \
		print("dshell-ctl tests OK (atomic-write, tail-jsonl, nightlight, widget CRUD/KV/hash/scope, battery-history, dsearch-settings, folder-peek, sample-color).")'

check: build/dshell-ctl test-ctl
	@echo "==> Linting QML files with qmllint..."
	@find . -maxdepth 4 -name '*.qml' \
		-not -path './.git/*' \
		-not -path './sddm/*' \
		-not -path './widgets/examples/*' \
		-exec grep -L "IpcHandler" {} + | xargs /usr/bin/qmllint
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
	@echo "==> Validating JSON manifests & data files..."
	@python3 -c 'import glob, json; files = sorted(glob.glob("widgets/builtin/*/manifest.json") + glob.glob("data/*.json")); [json.load(open(f)) for f in files]; print(f"Validated {len(files)} JSON files.")'
	@echo "==> Checking widget worker & shell helper scripts..."
	@set -e; for s in widgets/builtin/*/worker.sh; do if [ -f "$$s" ]; then sh -n "$$s"; fi; done
	@set -e; for p in scripts/*.py; do if [ -f "$$p" ]; then python3 -B -m py_compile "$$p"; fi; done
	@echo "==> Verifying SQLite widget registry..."
	@./build/dshell-ctl widget list | python3 -c 'import sys, json; d = json.load(sys.stdin); ws = d.get("widgets", []); bad = [w["id"] for w in ws if w.get("auditFlags")]; assert d.get("ok") and not bad, f"Audit flags: {bad}"; print(f"Registry OK: {len(ws)} widgets, 0 audit flags.")'
	@if [ -d sddm/quickshell-lock ] && [ -d /usr/share/sddm/themes/quickshell-lock ]; then \
		ok=1; \
		for f in sddm/quickshell-lock/*.qml sddm/quickshell-lock/*.js; do \
			[ -f "$$f" ] || continue; \
			t="/usr/share/sddm/themes/quickshell-lock/$$(basename "$$f")"; \
			cmp -s "$$f" "$$t" || ok=0; \
		done; \
		[ "$$ok" = 1 ] && echo "SDDM theme OK (in sync)." \
			|| echo "NOTE: SDDM theme differs from repo; run '\''sudo make install-sddm'\'' to sync."; \
	fi
	@echo "==> All checks passed!"

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)" ] || [ -d "$(DTHEME_DIR)" ]; then \
		if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" clean; fi; \
	fi

.PHONY: all install clean check test-ctl helper install-helper install-sddm
