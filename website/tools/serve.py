#!/usr/bin/env python3
"""Preview the site locally, served the way Cloudflare Pages and Netlify serve it.

Run from site/ (--root is relative to site/):
    python3 tools/serve.py                       # public/ at http://127.0.0.1:8765/
    python3 tools/serve.py --root . --port 8766  # all of site/, the design mockups included

Clean URLs, as on the hosts:
    /dir/        -> dir/index.html
    /name        -> name.html, else a 301 to /name/ when name/index.html exists
    /name.html   -> 301 to /name   (/dir/index.html -> 301 to /dir/)
    /name/       -> 301 to /name when only name.html exists
    missing      -> 404.html with status 404 (plain text when there is no 404.html)
Paths are case-sensitive, as on the hosts, even on a case-insensitive disk. Dotfiles (except
.well-known/), _headers and _redirects are never served.

Every block of <root>/_headers whose pattern matches the path applies (Netlify and Cloudflare
syntax: an unindented URL pattern with * and :placeholder wildcards, then indented "Name: value"
lines; "! Name" drops a header an earlier block set), so CSP problems show up here first. Two
local differences: Cache-Control is always no-store, and the CSP loses upgrade-insecure-requests,
which over plain http:// can make a browser try the stylesheet over https and fail to load it.

Ctrl+C stops it. check_site.py reuses resolve() and the _headers parser from this file.
"""
from __future__ import annotations

import argparse
import datetime as dt
import http.server
import os
import re
import signal
import socket
import sys
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit

SITE = Path(__file__).resolve().parent.parent

MIME = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".svg": "image/svg+xml",
    ".webp": "image/webp",
    ".avif": "image/avif",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".ico": "image/x-icon",
    ".xml": "application/xml; charset=utf-8",
    ".txt": "text/plain; charset=utf-8",
    ".md": "text/markdown; charset=utf-8",
    ".json": "application/json",
    ".webmanifest": "application/manifest+json",
    ".woff2": "font/woff2",
    ".pdf": "application/pdf",
}
NEVER_SERVED = {"_headers", "_redirects"}
HEADER_NAME_RE = re.compile(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+")

Rule = tuple[re.Pattern[str], list[tuple[str, str | None]]]


def _existing(root: Path, parts: list[str]) -> Path | None:
    """root/parts when it is a file spelled exactly so (the hosts are case-sensitive), else None."""
    path = root
    for part in parts:
        try:
            if part not in os.listdir(path):
                return None
        except OSError:  # not a folder, or unreadable
            return None
        path = path / part
    return path if path.is_file() else None


def resolve(root: Path, url_path: str) -> tuple[str, Path | str | None]:
    """Map a decoded URL path to ("file", Path), ("redirect", URL path) or ("missing", None)."""
    if not url_path.startswith("/"):
        return "missing", None
    parts = url_path[1:].split("/")
    trailing = parts[-1] == ""
    segs = parts[:-1] if trailing else parts
    for seg in segs:
        if seg in ("", ".", "..") or "\\" in seg or "\0" in seg or (
                seg.startswith(".") and seg != ".well-known"):
            return "missing", None
    if segs and segs[0] in NEVER_SERVED:
        return "missing", None
    if trailing:
        page = _existing(root, [*segs, "index.html"])
        if page:
            return "file", page
        if segs and _existing(root, [*segs[:-1], segs[-1] + ".html"]):
            return "redirect", "/" + "/".join(segs)
        return "missing", None
    name = segs[-1]
    folder = "/" + "".join(seg + "/" for seg in segs[:-1])
    if name.endswith(".html"):
        if not _existing(root, segs):
            return "missing", None
        return "redirect", folder if name == "index.html" else folder + name[:-5]
    if "." not in name:
        if name == "index" and _existing(root, [*segs[:-1], "index.html"]):
            return "redirect", folder
        page = _existing(root, [*segs[:-1], name + ".html"])
        if page:
            return "file", page
        if _existing(root, [*segs, "index.html"]):
            return "redirect", f"{folder}{name}/"
    found = _existing(root, segs)
    return ("file", found) if found else ("missing", None)


def _url_pattern(text: str) -> re.Pattern[str]:
    """A _headers URL pattern as a regex: * matches anything, :name one path segment."""
    if "://" in text:  # https://host/path patterns: only the path matters here
        text = "/" + text.split("://", 1)[1].partition("/")[2]
    regex = "".join(
        ".*" if token == "*" else "[^/]+" if token.startswith(":") and len(token) > 1
        else re.escape(token)
        for token in re.split(r"(\*|:[A-Za-z]\w*)", text)
    )
    return re.compile(f"^{regex}$")


def load_header_rules(root: Path) -> tuple[list[Rule], list[str]]:
    """Parse <root>/_headers. Returns (rules, problems); a rule is (pattern, [(name, value)]),
    where a None value removes the header ("! Name")."""
    path = root / "_headers"
    rules: list[Rule] = []
    problems: list[str] = []
    if not path.is_file():
        return rules, problems
    current: Rule | None = None
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        text = raw.strip()
        if not text or text.startswith("#"):
            continue
        if not raw[0].isspace():
            current = (_url_pattern(text), [])
            rules.append(current)
            continue
        name, sep, value = text.lstrip("!").partition(":")
        if current is None:
            problems.append(f"_headers:{number}: header line before any URL pattern")
        elif text.startswith("!") and HEADER_NAME_RE.fullmatch(text[1:].strip()):
            current[1].append((text[1:].strip(), None))
        elif sep and HEADER_NAME_RE.fullmatch(name.strip()):
            current[1].append((name.strip(), value.strip()))
        else:
            problems.append(f"_headers:{number}: not a 'Name: value' line: {text}")
    return rules, problems


def headers_for(rules: list[Rule], url_path: str) -> list[tuple[str, str]]:
    """The headers of every rule matching url_path, in order; a repeated name joins with ", "."""
    merged: dict[str, tuple[str, list[str]]] = {}
    for pattern, headers in rules:
        if pattern.match(url_path):
            for name, value in headers:
                if value is None:
                    merged.pop(name.lower(), None)
                else:
                    merged.setdefault(name.lower(), (name, []))[1].append(value)
    return [(name, ", ".join(values)) for name, values in merged.values()]


def _local_csp(value: str) -> str:
    directives = [d.strip() for d in value.split(";") if d.strip()]
    return "; ".join(d for d in directives if d.lower() != "upgrade-insecure-requests")


class Handler(http.server.BaseHTTPRequestHandler):
    root: Path = SITE / "public"
    server_version = "serve.py"

    def version_string(self) -> str:
        return self.server_version

    def do_GET(self) -> None:
        self._serve(send_body=True)

    def do_HEAD(self) -> None:
        self._serve(send_body=False)

    def _serve(self, send_body: bool) -> None:
        url = urlsplit(self.path)
        path = unquote(url.path) or "/"
        kind, target = resolve(self.root, path)
        extra: list[tuple[str, str]] = []
        if kind == "redirect":
            location = quote(str(target)) + (f"?{url.query}" if url.query else "")
            status, body, ctype, note = 301, b"", MIME[".txt"], f"-> {location}"
            extra.append(("Location", location))
        elif kind == "file":
            assert isinstance(target, Path)
            status, body = 200, target.read_bytes()
            ctype = MIME.get(target.suffix.lower(), "application/octet-stream")
            note = target.relative_to(self.root).as_posix()
        else:
            page = _existing(self.root, ["404.html"])
            status, note = 404, "404.html" if page else ""
            body, ctype = (page.read_bytes(), MIME[".html"]) if page else (b"404 Not Found\n", MIME[".txt"])
        rules, _ = load_header_rules(self.root)  # read on every request, so edits apply at once
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        for name, value in extra:
            self.send_header(name, value)
        for name, value in headers_for(rules, path):
            if name.lower() == "cache-control":
                continue
            if name.lower() == "content-security-policy":
                value = _local_csp(value)
            self.send_header(name, value)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if send_body:
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass
        print(f"{dt.datetime.now():%H:%M:%S}  {status}  {self.command} {self.path}"
              + (f"  {note}" if note else ""), flush=True)

    def log_request(self, code: int | str = "-", size: int | str = "-") -> None:
        pass  # _serve prints its own shorter line

    def log_message(self, format: str, *args: object) -> None:  # noqa: A002 (stdlib signature)
        print(f"{dt.datetime.now():%H:%M:%S}  {format % args}", file=sys.stderr, flush=True)


def _interrupt(signum: int, frame: object) -> None:
    raise KeyboardInterrupt


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Preview the static site with the hosts' clean URLs and _headers.")
    parser.add_argument("--root", default="public",
                        help="folder to serve, relative to site/ (default: public)")
    parser.add_argument("--port", type=int, default=8765, help="default: 8765")
    parser.add_argument("--host", default="127.0.0.1", help="default: 127.0.0.1 (this Mac only)")
    args = parser.parse_args(argv)

    root = (SITE / args.root).resolve()
    if not root.is_dir():
        print(f"serve.py: no such folder: {root}", file=sys.stderr)
        return 1
    Handler.root = root

    class Server(http.server.ThreadingHTTPServer):
        address_family = socket.AF_INET6 if ":" in args.host else socket.AF_INET

    try:
        server = Server((args.host, args.port), Handler)
    except OSError as exc:
        print(f"serve.py: cannot listen on {args.host}:{args.port} ({exc.strerror or exc}). "
              "Is another server running there? Try another --port.", file=sys.stderr)
        return 1
    signal.signal(signal.SIGTERM, _interrupt)

    if root == SITE:
        label = "site/"
    elif root.is_relative_to(SITE):
        label = f"site/{root.relative_to(SITE).as_posix()}/"
    else:
        label = f"{root}/"
    host = f"[{args.host}]" if ":" in args.host else args.host
    print(f"Serving {label} at http://{host}:{args.port}/  (Ctrl+C to stop)", flush=True)
    rules, problems = load_header_rules(root)
    print(f"Headers: {len(rules)} rule(s) from _headers, plus Cache-Control: no-store"
          if rules else "Headers: no _headers file, only Cache-Control: no-store", flush=True)
    for problem in problems:
        print(f"warning: {problem}", file=sys.stderr, flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.", flush=True)
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
