#!/usr/bin/env python3
"""Isolated unit and smoke tests for the native V dctl helper binary."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest


BIN_PATH = os.path.abspath(
    os.environ.get("DCTL_BIN")
    or os.path.expanduser("~/Projects/dctl/dctl")
)


class DctlTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.mkdtemp(prefix="dctl-test-")
        self.addCleanup(shutil.rmtree, self.td, True)
        self.env = dict(
            os.environ,
            XDG_DATA_HOME=os.path.join(self.td, "data"),
            XDG_CONFIG_HOME=os.path.join(self.td, "cfg"),
            XDG_CACHE_HOME=os.path.join(self.td, "cache"),
            XDG_RUNTIME_DIR=os.path.join(self.td, "run"),
        )
        os.makedirs(self.env["XDG_RUNTIME_DIR"], exist_ok=True)

    def run_ctl(self, *args, input_text=None):
        return subprocess.run(
            [BIN_PATH, *args],
            input=input_text,
            text=True,
            capture_output=True,
            env=self.env,
        )

    def test_atomic_write(self):
        af = os.path.join(self.td, "atomic.json")
        r = self.run_ctl("atomic-write", af, input_text='{"ok":1}\n')
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(af, "r", encoding="utf-8") as f:
            self.assertEqual(f.read().strip(), '{"ok":1}')

    def test_tail_jsonl(self):
        jl = os.path.join(self.td, "events.jsonl")
        with open(jl, "w", encoding="utf-8") as f:
            f.write('{"id":7,"type":"a"}\n')
        r = self.run_ctl("tail-jsonl", jl, "-1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        hdr = r.stdout.strip()
        self.assertTrue(hdr.startswith("INIT ") and hdr.endswith(" 7"), hdr)
        off = hdr.split()[1]

        with open(jl, "a", encoding="utf-8") as f:
            f.write('{"id":8,"type":"b"}\n')
        r = self.run_ctl("tail-jsonl", jl, off)
        lines = [ln for ln in r.stdout.splitlines() if ln.strip()]
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(lines[0].endswith(" 1"), lines)
        self.assertIn('"id":8', lines[1])

    def test_nightlight_shader_path(self):
        r = self.run_ctl("nightlight", "shader-path", "3400")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(os.path.isfile(r.stdout.strip()), r.stdout)

    def test_widget_lifecycle_and_kv(self):
        pkg = os.path.join(self.td, "sample-widget")
        os.makedirs(pkg)
        with open(os.path.join(pkg, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(
                {
                    "schemaVersion": 1,
                    "id": "test_pkg",
                    "name": "Test Pkg",
                    "version": "1.0.0",
                    "category": "Utilities",
                    "entry": "Widget.qml",
                    "permissions": [
                        {"id": "storage", "reason": "test"},
                        {"id": "network", "reason": "test"},
                    ],
                },
                f,
            )
        with open(os.path.join(pkg, "Widget.qml"), "w", encoding="utf-8") as f:
            f.write("import QtQuick\nItem {}\n")
        with open(os.path.join(pkg, "helper.js"), "w", encoding="utf-8") as f:
            f.write("function ok() { return 1; }\n")

        r = self.run_ctl("widget", "register", pkg, "--no-notify")
        d1 = json.loads(r.stdout)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(d1.get("ok"), d1)
        h1 = d1["widget"]["qmlSha256"]

        r = self.run_ctl("widget", "approve", "test_pkg", "--all", "--no-notify")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(json.loads(r.stdout).get("ok"))

        r = self.run_ctl("widget", "net", "test_pkg", "http://127.0.0.1:17891/")
        self.assertNotEqual(r.returncode, 0)
        self.assertIs(json.loads(r.stdout).get("denied"), True)

        with open(os.path.join(pkg, "helper.js"), "w", encoding="utf-8") as f:
            f.write("function ok() { return 2; }\n")
        r = self.run_ctl("widget", "register", pkg, "--no-notify")
        d2 = json.loads(r.stdout)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotEqual(d2["widget"]["qmlSha256"], h1)

        r = self.run_ctl("widget", "kv-set", "test_pkg", "data", "k1", '{"v":42}')
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        r = self.run_ctl("widget", "kv-get", "test_pkg", "data", "k1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(json.loads(r.stdout).get("value"), {"v": 42})

        r = self.run_ctl("widget", "remove", "test_pkg", "--no-notify")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(json.loads(r.stdout).get("ok"))

    def test_battery_history(self):
        r = self.run_ctl("battery-history")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIsInstance(json.loads(r.stdout), dict)

    def test_dsearch_settings_get_and_toml_set(self):
        r = self.run_ctl("dsearch-settings", "get")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        parsed = json.loads(r.stdout)
        self.assertIsInstance(parsed, dict)
        if shutil.which("dsearch"):
            self.assertNotIn("error", parsed, parsed)
            self.assertIn("embeddings_enabled", parsed)

        r = self.run_ctl("dsearch-settings", "toml-set", "paths.roots", json.dumps(["/tmp/a", "/tmp/b"]))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(json.loads(r.stdout).get("ok"))

        r = self.run_ctl("dsearch-settings", "toml-set", "resources.max_cpu_load_per_core", "0.75")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(json.loads(r.stdout).get("ok"))

        toml_path = os.path.join(self.env["XDG_CONFIG_HOME"], "dsearch", "config.toml")
        with open(toml_path, "r", encoding="utf-8") as f:
            toml_txt = f.read()
        self.assertIn('"/tmp/a"', toml_txt)
        self.assertIn("max_cpu_load_per_core = 0.75", toml_txt)

    def test_folder_peek(self):
        fp = os.path.join(self.td, "peekdir")
        os.makedirs(os.path.join(fp, "sub"))
        with open(os.path.join(fp, "a.txt"), "w", encoding="utf-8") as f:
            f.write("hi")
        with open(os.path.join(fp, ".hidden"), "w", encoding="utf-8") as f:
            f.write("x")
        r = self.run_ctl("folder-peek", fp, "10")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        pd = json.loads(r.stdout)
        self.assertTrue(pd.get("ok"))
        self.assertEqual(pd.get("total"), 2)
        self.assertTrue(any(it["name"] == "sub" and it["isDir"] is True for it in pd["items"]))
        self.assertTrue(all(not it["name"].startswith(".") for it in pd["items"]))

    def test_thumbnail_persistent_cache(self):
        mg = shutil.which("magick") or shutil.which("convert")
        if not mg:
            self.skipTest("ImageMagick not installed")
        src = os.path.join(self.td, "thumb-source.webp")
        subprocess.run([mg, "-size", "16x16", "xc:#445566", src], check=True)

        r = self.run_ctl("thumbnail", "--scale", "128", src)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        doc = json.loads(r.stdout)
        self.assertTrue(doc.get("ok"), doc)
        item = doc["items"][0]
        self.assertEqual(item["kind"], "image")
        thumb = item["thumbPath"]
        cache_dir = os.path.join(self.env["XDG_CACHE_HOME"], "dshell", "thumbs")
        self.assertTrue(thumb.startswith(cache_dir + os.sep), thumb)
        self.assertTrue(os.path.isfile(thumb))
        first_mtime = os.stat(thumb).st_mtime_ns

        # Thumbnails must survive runtime-cache cleanup (the old /tmp/qs-dock-thumbs path).
        shutil.rmtree(os.path.join(self.env["XDG_RUNTIME_DIR"], "qs-thumbs"), ignore_errors=True)
        r2 = self.run_ctl("thumbnail", "--scale", "128", src)
        self.assertEqual(r2.returncode, 0, r2.stdout + r2.stderr)
        item2 = json.loads(r2.stdout)["items"][0]
        self.assertEqual(item2["thumbPath"], thumb)
        self.assertEqual(os.stat(thumb).st_mtime_ns, first_mtime)

    def test_thumbnail_pdf_native_persistent(self):
        pdf = os.path.join(self.td, "native.pdf")
        content = b"0 0 1 rg 10 10 180 80 re f"
        objs = [
            b"<< /Type /Catalog /Pages 2 0 R >>",
            b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] /Contents 4 0 R >>",
            b"<< /Length " + str(len(content)).encode() + b" >>\nstream\n" + content + b"\nendstream",
        ]
        out = bytearray(b"%PDF-1.4\n")
        offsets = []
        for idx, obj in enumerate(objs, 1):
            offsets.append(len(out))
            out += f"{idx} 0 obj\n".encode() + obj + b"\nendobj\n"
        xref = len(out)
        out += f"xref\n0 {len(objs) + 1}\n".encode()
        out += b"0000000000 65535 f \n"
        for off in offsets:
            out += f"{off:010d} 00000 n \n".encode()
        out += f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
        with open(pdf, "wb") as f:
            f.write(out)

        # No external PDF CLI tools on PATH: rendering must be native to dctl.
        empty_bin = os.path.join(self.td, "emptybin")
        os.makedirs(empty_bin)
        env = dict(self.env, PATH=empty_bin)

        def run_no_path(*args):
            return subprocess.run([BIN_PATH, *args], text=True, capture_output=True, env=env)

        r = run_no_path("thumbnail", "--scale", "128", pdf)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        item = json.loads(r.stdout)["items"][0]
        self.assertEqual(item["kind"], "pdf")
        thumb = item["thumbPath"]
        cache_dir = os.path.join(self.env["XDG_CACHE_HOME"], "dshell", "thumbs")
        self.assertTrue(thumb.startswith(cache_dir + os.sep), thumb)
        with open(thumb, "rb") as f:
            self.assertEqual(f.read(8), b"\x89PNG\r\n\x1a\n")
        first_mtime = os.stat(thumb).st_mtime_ns

        # Survives runtime cache cleanup / reboot and reuses the persisted cache.
        shutil.rmtree(os.path.join(self.env["XDG_RUNTIME_DIR"], "qs-thumbs"), ignore_errors=True)
        r2 = run_no_path("thumbnail", "--scale", "128", pdf)
        self.assertEqual(r2.returncode, 0, r2.stdout + r2.stderr)
        item2 = json.loads(r2.stdout)["items"][0]
        self.assertEqual(item2["thumbPath"], thumb)
        self.assertEqual(os.stat(thumb).st_mtime_ns, first_mtime)

        r3 = run_no_path("doc-preview", "file", pdf)
        self.assertEqual(r3.returncode, 0, r3.stdout + r3.stderr)
        doc = json.loads(r3.stdout)
        self.assertEqual(doc.get("kind"), "pdf")
        self.assertEqual(doc.get("pageCount"), 1)

    def test_sample_color_and_webp_doc_preview(self):
        mg = shutil.which("magick") or shutil.which("convert")
        if not mg:
            self.skipTest("ImageMagick not installed")
        img = os.path.join(self.td, "dot.png")
        subprocess.run([mg, "-size", "4x4", "xc:#112233", img], check=True)
        r = self.run_ctl("sample-color", img, "0.5", "0.5")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(json.loads(r.stdout), {"r": 17, "g": 34, "b": 51})

        webp = os.path.join(self.td, "sample.webp")
        subprocess.run([mg, "-size", "16x16", "xc:#445566", webp], check=True)
        r = self.run_ctl("doc-preview", "file", webp, "--page", "1", "--scale", "200")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        doc = json.loads(r.stdout)
        self.assertEqual(doc.get("kind"), "image")
        self.assertTrue(str(doc.get("thumbPath", "")).endswith(".png"), doc)
        self.assertTrue(os.path.isfile(doc["thumbPath"]))

        wdir = os.path.join(self.td, "walls")
        os.makedirs(wdir)
        shutil.copy(img, os.path.join(wdir, "wall.png"))
        r = self.run_ctl("list-wallpapers", wdir)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        walls = json.loads(r.stdout)
        self.assertEqual(len(walls), 1)
        self.assertTrue(walls[0]["thumb"].startswith("file:///"), walls[0])


if __name__ == "__main__":
    unittest.main()
