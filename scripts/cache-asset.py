#!/usr/bin/env python3
"""Local disk cache for remote images (MPRIS cover art) and clipboard link previews.

Subcommands:
  image        --url <http(s)://...> [--bucket media-art|link-previews] [--max-entries 100]
  link-preview --url <http(s)://...> [--assets-dir <dir>] [--ttl 86400] [--max-entries 120]

All output is a single JSON document on stdout. Cache hits return immediately
without touching the network. Every downloaded asset is validated, size-capped,
written atomically into ~/.cache/quickshell/<bucket>/, and LRU-evicted.
"""

from __future__ import annotations

import hashlib
import html as html_lib
import ipaddress
import json
import os
import re
import socket
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from _common import JsonArgumentParser, emit

USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"
)
MAX_IMAGE_BYTES = 4 * 1024 * 1024
MAX_HTML_BYTES = 200 * 1024
FETCH_TIMEOUT = 4.0

LOCAL_ENGINE_DOMAINS = {
    "duckduckgo.com": "duckduckgo.svg",
    "google.com": "google.svg",
    "brave.com": "brave.svg",
    "search.brave.com": "brave.svg",
    "startpage.com": "startpage.svg",
    "kagi.com": "kagi.svg",
    "perplexity.ai": "perplexity.svg",
}

CONTENT_TYPE_EXT = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/webp": ".webp",
    "image/gif": ".gif",
    "image/svg+xml": ".svg",
    "image/x-icon": ".ico",
    "image/vnd.microsoft.icon": ".ico",
    "image/avif": ".avif",
}


def _cache_root(bucket: str) -> Path:
    safe_bucket = re.sub(r"[^A-Za-z0-9_-]", "", bucket or "media-art") or "media-art"
    xdg = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    d = Path(xdg) / "quickshell" / safe_bucket
    d.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(d, 0o700)
    except OSError:
        pass
    return d


def _is_public_host(host: str) -> bool:
    h = (host or "").strip().lower().rstrip(".")
    if not h or h == "localhost" or h.endswith((".local", ".lan", ".internal", ".home", ".arpa", ".localhost")):
        return False
    try:
        ip = ipaddress.ip_address(h)
        return ip.is_global
    except ValueError:
        pass
    if "." not in h:
        return False
    try:
        infos = socket.getaddrinfo(h, None, proto=socket.IPPROTO_TCP)
    except OSError:
        return False
    if not infos:
        return False
    for info in infos:
        addr = info[4][0]
        try:
            ip = ipaddress.ip_address(addr)
            if not ip.is_global:
                return False
        except ValueError:
            return False
    return True


def _validate_http_url(raw: str) -> str:
    url = str(raw or "").strip()
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme.lower() not in ("http", "https") or not parsed.hostname:
        return ""
    if not _is_public_host(parsed.hostname):
        return ""
    return url


def _detect_image_ext(data: bytes, content_type: str, url: str) -> str:
    ct = (content_type or "").split(";", 1)[0].strip().lower()
    if ct in CONTENT_TYPE_EXT:
        return CONTENT_TYPE_EXT[ct]
    head = data[:32]
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if head.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if head.startswith((b"GIF87a", b"GIF89a")):
        return ".gif"
    if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return ".webp"
    if head.startswith((b"\x00\x00\x01\x00", b"\x00\x00\x02\x00")):
        return ".ico"
    stripped = data[:256].lstrip()
    if stripped.startswith((b"<svg", b"<?xml")) and b"<svg" in data[:1024].lower():
        return ".svg"
    path_ext = os.path.splitext(urllib.parse.urlsplit(url).path)[1].lower()
    if path_ext in (".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".ico"):
        return ".jpg" if path_ext == ".jpeg" else path_ext
    return ""


def _atomic_write_bytes(dest: Path, data: bytes) -> None:
    fd, tmp_name = tempfile.mkstemp(prefix=".tmp-", dir=str(dest.parent))
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        try:
            os.chmod(tmp_name, 0o600)
        except OSError:
            pass
        os.replace(tmp_name, dest)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _evict_lru(cache_dir: Path, max_entries: int) -> None:
    if max_entries <= 0:
        return
    try:
        files = [p for p in cache_dir.iterdir() if p.is_file() and not p.name.startswith(".tmp-")]
        if len(files) <= max_entries:
            return
        files.sort(key=lambda p: p.stat().st_mtime, reverse=True)
        for old in files[max_entries:]:
            try:
                old.unlink()
            except OSError:
                pass
    except OSError:
        pass


def _find_cached_image(cache_dir: Path, prefix: str) -> Path | None:
    try:
        for p in cache_dir.glob(prefix + ".*"):
            if p.is_file() and p.suffix != ".json" and p.stat().st_size > 0:
                return p
    except OSError:
        pass
    return None


def _fetch_bytes(url: str, max_bytes: int, accept: str) -> tuple[bytes, str, str]:
    valid = _validate_http_url(url)
    if not valid:
        return b"", "", ""
    req = urllib.request.Request(
        valid,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": accept,
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=FETCH_TIMEOUT) as resp:
            final_url = resp.geturl() or valid
            if not _validate_http_url(final_url):
                return b"", "", ""
            ct = str(resp.headers.get("Content-Type") or "")
            data = resp.read(max_bytes + 1)
            if len(data) > max_bytes:
                return b"", "", ""
            return data, ct, final_url
    except (urllib.error.URLError, OSError, ValueError):
        return b"", "", ""


def cache_image_url(url: str, bucket: str = "media-art", max_entries: int = 100, prefix: str = "") -> tuple[str, bool]:
    clean = str(url or "").strip()
    if not clean:
        return "", False
    if clean.startswith("file://"):
        local = urllib.parse.unquote(clean[7:])
        return (local if os.path.isfile(local) else ""), True

    cache_dir = _cache_root(bucket)
    key = prefix or hashlib.sha1(clean.encode("utf-8")).hexdigest()[:24]
    existing = _find_cached_image(cache_dir, key)
    if existing is not None:
        try:
            existing.touch()
        except OSError:
            pass
        return str(existing), True

    data, ct, final_url = _fetch_bytes(clean, MAX_IMAGE_BYTES, "image/*,*/*;q=0.5")
    if not data:
        return "", False
    ext = _detect_image_ext(data, ct, final_url or clean)
    if not ext:
        return "", False

    dest = cache_dir / (key + ext)
    _atomic_write_bytes(dest, data)
    _evict_lru(cache_dir, max_entries)
    return str(dest), False


def _extract_attr(tag: str, name: str) -> str:
    m = re.search(rf"""\b{name}\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))""", tag, re.I)
    if not m:
        return ""
    return html_lib.unescape((m.group(1) or m.group(2) or m.group(3) or "").strip())


def _parse_html_meta(html_text: str, base_url: str) -> dict[str, str]:
    meta = {"title": "", "description": "", "image": "", "favicon": "", "siteName": ""}
    head_m = re.search(r"<head\b[^>]*>([\s\S]*?)</head>", html_text, re.I)
    head = head_m.group(1) if head_m else html_text[:65536]

    for m in re.finditer(r"<meta\b[^>]*>", head, re.I):
        tag = m.group(0)
        key = (_extract_attr(tag, "property") or _extract_attr(tag, "name")).lower()
        val = _extract_attr(tag, "content")
        if not key or not val:
            continue
        if key in ("og:title", "twitter:title") and not meta["title"]:
            meta["title"] = val
        elif key == "og:site_name" and not meta["siteName"]:
            meta["siteName"] = val
        elif key in ("og:description", "twitter:description", "description") and not meta["description"]:
            meta["description"] = val
        elif key in ("og:image", "twitter:image", "twitter:image:src") and not meta["image"]:
            meta["image"] = urllib.parse.urljoin(base_url, val)

    if not meta["title"]:
        tm = re.search(r"<title\b[^>]*>([\s\S]*?)</title>", head, re.I)
        if tm:
            meta["title"] = re.sub(r"\s+", " ", html_lib.unescape(tm.group(1))).strip()

    for m in re.finditer(r"<link\b[^>]*>", head, re.I):
        tag = m.group(0)
        rel = _extract_attr(tag, "rel").lower()
        href = _extract_attr(tag, "href")
        if not href or "icon" not in rel:
            continue
        if not meta["favicon"] or rel in ("icon", "shortcut icon"):
            meta["favicon"] = urllib.parse.urljoin(base_url, href)

    return meta


def _bundled_icon_for_domain(domain: str, assets_dir: str) -> str:
    if not assets_dir or not domain:
        return ""
    d = domain.lower().lstrip("www.")
    fname = LOCAL_ENGINE_DOMAINS.get(d, "")
    if not fname:
        for known, icon_file in LOCAL_ENGINE_DOMAINS.items():
            if d == known or d.endswith("." + known):
                fname = icon_file
                break
    if not fname:
        return ""
    cand = Path(assets_dir) / fname
    return str(cand) if cand.is_file() else ""


def cmd_image(args) -> int:
    path, cached = cache_image_url(args.url, bucket=args.bucket, max_entries=args.max_entries)
    if not path:
        emit({"ok": False, "url": args.url, "path": "", "cached": False})
        return 0
    emit({"ok": True, "url": args.url, "path": path, "fileUrl": "file://" + path, "cached": cached})
    return 0


def cmd_link_preview(args) -> int:
    url = _validate_http_url(args.url)
    parsed_u = urllib.parse.urlsplit(args.url.strip())
    domain = (parsed_u.hostname or "").lower()
    if domain.startswith("www."):
        domain = domain[4:]

    bundled_fav = _bundled_icon_for_domain(domain, args.assets_dir or "")
    if not url:
        emit({
            "ok": True,
            "cached": True,
            "url": args.url,
            "domain": domain,
            "title": domain or args.url,
            "siteName": "",
            "description": "",
            "faviconUrl": ("file://" + bundled_fav) if bundled_fav else "",
            "imageUrl": "",
        })
        return 0

    cache_dir = _cache_root("link-previews")
    key = hashlib.sha1(url.encode("utf-8")).hexdigest()[:24]
    meta_file = cache_dir / (key + ".json")
    now = time.time()

    if meta_file.is_file():
        try:
            saved = json.loads(meta_file.read_text(encoding="utf-8"))
            age = now - float(saved.get("ts") or 0)
            if age < args.ttl:
                fav_path = str(saved.get("faviconPath") or "")
                img_path = str(saved.get("imagePath") or "")
                if not fav_path and bundled_fav:
                    fav_path = bundled_fav
                if fav_path and not os.path.isfile(fav_path):
                    fav_path = bundled_fav
                if img_path and not os.path.isfile(img_path):
                    img_path = ""
                meta_file.touch()
                emit({
                    "ok": True,
                    "cached": True,
                    "url": url,
                    "domain": domain,
                    "title": str(saved.get("title") or domain or url),
                    "siteName": str(saved.get("siteName") or ""),
                    "description": str(saved.get("description") or ""),
                    "faviconUrl": ("file://" + fav_path) if fav_path else "",
                    "imageUrl": ("file://" + img_path) if img_path else "",
                })
                return 0
        except (OSError, ValueError, TypeError):
            pass

    data, _ct, final_url = _fetch_bytes(url, MAX_HTML_BYTES, "text/html,application/xhtml+xml;q=0.9,*/*;q=0.5")
    html_text = data.decode("utf-8", errors="replace") if data else ""
    parsed = _parse_html_meta(html_text, final_url or url) if html_text else {
        "title": "", "description": "", "image": "", "favicon": "", "siteName": ""
    }

    fav_path = bundled_fav
    if not fav_path:
        fav_candidates = []
        if parsed["favicon"]:
            fav_candidates.append(parsed["favicon"])
        origin = f"{parsed_u.scheme}://{parsed_u.netloc}"
        fav_candidates.append(origin + "/favicon.ico")
        for idx, cand in enumerate(fav_candidates):
            p, _ = cache_image_url(
                cand,
                bucket="link-previews",
                max_entries=args.max_entries * 3,
                prefix=f"{key}_fav{idx}",
            )
            if p:
                fav_path = p
                break

    img_path = ""
    if parsed["image"]:
        img_path, _ = cache_image_url(
            parsed["image"],
            bucket="link-previews",
            max_entries=args.max_entries * 3,
            prefix=f"{key}_img",
        )

    record = {
        "ts": now,
        "url": url,
        "domain": domain,
        "title": parsed["title"] or parsed["siteName"] or domain or url,
        "siteName": parsed["siteName"],
        "description": parsed["description"],
        "faviconPath": fav_path,
        "imagePath": img_path,
    }
    try:
        _atomic_write_bytes(meta_file, json.dumps(record, ensure_ascii=False).encode("utf-8"))
        _evict_lru(cache_dir, args.max_entries * 3)
    except OSError:
        pass

    emit({
        "ok": True,
        "cached": False,
        "url": url,
        "domain": domain,
        "title": record["title"],
        "siteName": record["siteName"],
        "description": record["description"],
        "faviconUrl": ("file://" + fav_path) if fav_path else "",
        "imageUrl": ("file://" + img_path) if img_path else "",
    })
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = JsonArgumentParser(description="Local disk cache for remote images and link previews")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_img = sub.add_parser("image")
    p_img.add_argument("--url", required=True)
    p_img.add_argument("--bucket", default="media-art")
    p_img.add_argument("--max-entries", type=int, default=100)

    p_link = sub.add_parser("link-preview")
    p_link.add_argument("--url", required=True)
    p_link.add_argument("--assets-dir", default="")
    p_link.add_argument("--ttl", type=int, default=86400)
    p_link.add_argument("--max-entries", type=int, default=120)

    try:
        args = parser.parse_args(argv)
    except ValueError as exc:
        emit({"ok": False, "error": str(exc)})
        return 1

    if args.cmd == "image":
        return cmd_image(args)
    return cmd_link_preview(args)


if __name__ == "__main__":
    raise SystemExit(main())
