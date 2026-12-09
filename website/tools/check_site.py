#!/usr/bin/env python3
"""Check public/ before publishing. Exits 1 when there are errors; warnings are listed apart.

    python3 tools/check_site.py

Every page: <html lang> (and the expected one on each page of the URL map), <title>, meta
description, viewport, exactly one <h1>, no skipped heading levels, <img> with alt, width and
height, no style= or <style>, no JavaScript (<script>, on*= handlers, javascript: links), no
external resources and nothing the CSP in _headers blocks, https:// for links to other sites,
rel="noopener" with target="_blank", unique ids, internal links and #anchors that resolve with
the hosts' clean-URL rules (the resolver of serve.py), canonical URLs on base_url, reciprocal
hreflang for the three page pairs, European Portuguese in pt-PT text (Brazilian words are
errors), British spelling in English text (warnings), and the policy's draft marks.
Stylesheets: no remote url(), @import or @font-face, no data: URLs the CSP blocks, no missing
local files. Site-wide: the planned pages exist and are exactly what tools/build_site.py writes
(nothing in public/ is edited by hand), no template leftovers ({{ or }}), none of the app's
former names (FORMER_NAMES in build_site.py) in the pages, sitemap.xml, robots.txt or _headers
(only warnings on the privacy pages while the policy drafts in docs/legal still have them),
sitemap.xml and robots.txt on base_url, every screen in export_screens.py's SCREENS in
img/screens/pt and /en, and each page's weight (HTML + its CSS + its images) under 1 MB.
"""
from __future__ import annotations

import ast
import json
import re
import sys
import unicodedata
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urljoin, urlsplit

from build_site import (DRAFT_MARKS, LEGAL, LEGAL_DIR, PAGES, PAIRS, PUBLIC, BuildError,
                        former_names, load_site, render_all, shown_text, url_path)
from serve import headers_for, load_header_rules, resolve

TOOLS = Path(__file__).resolve().parent
WEIGHT_LIMIT = 1024 * 1024
PLANNED = {path: out for out, (path, _) in PAGES.items() if path}
TEXT_SUFFIXES = {".html", ".css", ".xml", ".txt", ".svg", ".json", ".webmanifest"}
# The app's former names live in FORMER_NAMES in build_site.py, shared with --final-legal.
# They are looked for in every page and in these files.
FORMER_NAME_FILES = ("sitemap.xml", "robots.txt", "_headers")

# Brazilian Portuguese -> European Portuguese. Whole words in any case; plurals count too.
BRAZILIAN = {
    "você": "tu", "vocês": "tu", "tela": "ecrã", "celular": "telemóvel", "cadastro": "registo",
    "cadastrar": "registar", "salvar": "guardar", "usuário": "utilizador", "arquivo": "ficheiro",
    "senha": "palavra-passe", "aplicativo": "app", "registro": "registo", "contato": "contacto",
    "equipe": "equipa", "planejar": "planear", "econômico": "económico", "câmera": "câmara",
    "ônibus": "autocarro",
}
BRAZILIAN_RE = re.compile(
    r"(?<!\w)(?:" + "|".join(sorted(map(re.escape, BRAZILIAN), key=len, reverse=True))
    + r")(?:e?s)?(?!\w)", re.I)
US_SPELLINGS = [(re.compile(rf"(?<!\w){pattern}(?!\w)", re.I), british) for pattern, british in (
    (r"color(?:s|ed|ful|ing)?", "colour"),
    (r"favorites?", "favourite"),
    (r"organiz(?:e|es|ed|ing|ation|ations)", "organise"),
    (r"center(?:s|ed)?", "centre"),
    (r"behaviors?", "behaviour"),
    (r"analyz(?:e|es|ed|ing)", "analyse"),
    (r"catalogs?", "catalogue"),
)]

VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source",
        "track", "wbr"}
TEXT_ATTRS = ("alt", "title", "aria-label", "placeholder")
PAGE_RELS = {"canonical", "alternate", "author", "license", "help", "me", "next", "prev", "search"}
ICON_RELS = {"icon", "shortcut", "apple-touch-icon", "apple-touch-icon-precomposed", "mask-icon"}
BLOCKABLE = {"iframe": "frame-src", "frame": "frame-src", "object": "object-src",
             "embed": "object-src", "video": "media-src", "audio": "media-src"}
CSS_URL_RE = re.compile(r"url\(\s*(?:\"([^\"]*)\"|'([^']*)'|([^)\s]*))\s*\)", re.I)
CSS_IMPORT_RE = re.compile(r"@import\s+(?:url\(\s*)?[\"']?([^\"')\s;]+)", re.I)
FONT_FACE_RE = re.compile(r"@font-face\s*\{[^}]*\}", re.I)
SCREEN_RE = re.compile(r"^/img/screens/(pt|en)/([\w-]+)\.webp$")


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def error(self, where: str, message: str) -> None:
        self.errors.append(f"{where}: {message}")

    def warn(self, where: str, message: str) -> None:
        self.warnings.append(f"{where}: {message}")


class PageParser(HTMLParser):
    """Collects what the checks need from one HTML file."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.lang: str | None = None
        self.title: list[str] = []
        self.titles = 0
        # (tag, attributes, line, language, enclosing picture/video/audio as (tag, line))
        self.elements: list[tuple[str, dict[str, str], int, str | None, tuple[str, int] | None]] = []
        self.headings: list[tuple[int, int]] = []
        self.texts: list[tuple[str | None, str, int]] = []
        self.scripts: list[tuple[dict[str, str], str, int]] = []
        self.ids: dict[str, int] = {}
        self.anchors: set[str] = set()
        self.duplicates: list[tuple[str, int, int]] = []
        self._stack: list[tuple[str, str | None]] = []
        self._containers: list[tuple[str, int]] = []
        self._raw: tuple[str, dict[str, str], int, list[str]] | None = None
        self._in_title = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        a = {name: value or "" for name, value in attrs}
        line = self.getpos()[0]
        lang = a.get("lang") or (self._stack[-1][1] if self._stack else self.lang)
        if tag == "html":
            self.lang = lang = a.get("lang") or None
        self.elements.append((tag, a, line, lang, self._containers[-1] if self._containers else None))
        if a.get("id"):
            if a["id"] in self.ids:
                self.duplicates.append((a["id"], line, self.ids[a["id"]]))
            else:
                self.ids[a["id"]] = line
            self.anchors.add(a["id"])
        if tag == "a" and a.get("name"):
            self.anchors.add(a["name"])
        for key in TEXT_ATTRS:
            if a.get(key):
                self.texts.append((lang, a[key], line))
        if tag == "meta" and a.get("content") and (
                a.get("name", "").lower() == "description"
                or a.get("property", "").lower() in ("og:title", "og:description", "og:image:alt")):
            self.texts.append((lang, a["content"], line))
        if len(tag) == 2 and tag[0] == "h" and tag[1] in "123456":
            self.headings.append((int(tag[1]), line))
        if tag == "title":
            self.titles += 1
            self._in_title = True
        if tag in ("script", "style"):
            self._raw = (tag, a, line, [])
        if tag in ("picture", "video", "audio"):
            self._containers.append((tag, line))
        if tag not in VOID:
            self._stack.append((tag, lang))

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self.handle_starttag(tag, attrs)
        if tag not in VOID:  # <path/> and friends in inline SVG
            self.handle_endtag(tag)

    def handle_endtag(self, tag: str) -> None:
        if tag == "title":
            self._in_title = False
        if self._raw and self._raw[0] == tag:
            if tag == "script":
                self.scripts.append((self._raw[1], "".join(self._raw[3]), self._raw[2]))
            self._raw = None
        if self._containers and self._containers[-1][0] == tag:
            self._containers.pop()
        for k in range(len(self._stack) - 1, -1, -1):
            if self._stack[k][0] == tag:
                del self._stack[k:]
                break

    def handle_data(self, data: str) -> None:
        if self._raw:
            self._raw[3].append(data)
            return
        if self._in_title:
            self.title.append(data)
        if data.strip():
            self.texts.append((self._stack[-1][1] if self._stack else self.lang, data,
                               self.getpos()[0]))

    def links(self, rel: str) -> list[tuple[dict[str, str], int]]:
        return [(a, line) for tag, a, line, *_ in self.elements
                if tag == "link" and rel in a.get("rel", "").lower().split()]

    def alternates(self) -> dict[str, tuple[str, int]]:
        return {a["hreflang"].lower(): (a.get("href", ""), line)
                for a, line in self.links("alternate") if a.get("hreflang")}


def resource_urls(tag: str, a: dict[str, str], container: tuple[str, int] | None) -> list[tuple[str, str]]:
    """The URLs an element makes the browser fetch, each with the CSP directive governing it."""
    found: list[tuple[str, str]] = []

    def srcset(value: str, directive: str) -> None:
        for candidate in value.split(","):
            if candidate.strip():
                found.append((candidate.split()[0], directive))

    if tag in ("img", "source"):
        directive = "media-src" if tag == "source" and container and container[0] != "picture" \
            else "img-src"
        if "src" in a:
            found.append((a["src"], directive))
        if "srcset" in a:
            srcset(a["srcset"], directive)
    elif tag in ("video", "audio", "track"):
        if "src" in a:
            found.append((a["src"], "media-src"))
        if a.get("poster"):
            found.append((a["poster"], "img-src"))
    elif tag == "script" and "src" in a:
        found.append((a["src"], "script-src"))
    elif tag in ("iframe", "frame", "embed") and "src" in a:
        found.append((a["src"], "frame-src" if tag != "embed" else "object-src"))
    elif tag == "object" and "data" in a:
        found.append((a["data"], "object-src"))
    elif tag == "input" and a.get("type", "").lower() == "image" and "src" in a:
        found.append((a["src"], "img-src"))
    elif tag == "link" and "href" in a:
        rels = set(a.get("rel", "").lower().split())
        if "stylesheet" in rels:
            found.append((a["href"], "style-src"))
        elif rels & ICON_RELS:
            found.append((a["href"], "img-src"))
        elif "manifest" in rels:
            found.append((a["href"], "manifest-src"))
        elif rels & {"preload", "prefetch", "modulepreload", "preconnect", "dns-prefetch"}:
            kinds = {"style": "style-src", "image": "img-src", "font": "font-src"}
            found.append((a["href"], kinds.get(a.get("as", ""), "script-src")))
        elif rels and not rels <= PAGE_RELS:
            found.append((a["href"], "default-src"))
    return found


def csp_allows(csp: dict[str, list[str]] | None, directive: str, kind: str) -> bool:
    """Whether the CSP lets a same-site ("self") or data: ("data") resource through `directive`."""
    if csp is None:
        return True
    chain = ("frame-src", "child-src", "default-src") if directive == "frame-src" \
        else (directive, "default-src")
    sources = next((csp[name] for name in chain if name in csp), None)
    if sources is None:
        return True
    if kind == "data":
        return "data:" in sources
    return "'self'" in sources or "*" in sources or "https:" in sources


def screens_listed() -> list[str]:
    """SCREENS from export_screens.py, read without running it."""
    tree = ast.parse((TOOLS / "export_screens.py").read_text(encoding="utf-8"))
    for node in tree.body:
        targets = node.targets if isinstance(node, ast.Assign) else \
            [node.target] if isinstance(node, ast.AnnAssign) else []
        if any(isinstance(t, ast.Name) and t.id == "SCREENS" for t in targets) and node.value:
            return [str(name) for name in ast.literal_eval(node.value)]
    raise ValueError("no SCREENS list")


def kb(size: int) -> str:
    return f"{size / 1024:.1f} KB"


class Checker:
    def __init__(self, settings: dict, report: Report) -> None:
        self.name, self.domain = settings["name"], settings["domain"]
        self.base = settings["base_url"]
        self.hosts = {settings["domain"].lower(), "www." + settings["domain"].lower()}
        self.report = report
        self.rules, self.header_problems = load_header_rules(PUBLIC)
        self.pages: dict[str, PageParser] = {}
        self.css: dict[str, set[str]] = {}        # stylesheet -> the files it pulls in, itself too
        self.weights: dict[str, tuple[int, int, int]] = {}
        self.screens: list[tuple[str, str, str, int]] = []  # (page, lang folder, name, line)

    # Helpers -------------------------------------------------------------------------------

    def csp_for(self, path: str) -> dict[str, list[str]] | None:
        for name, value in headers_for(self.rules, path):
            if name.lower() == "content-security-policy":
                return {d.split()[0].lower(): [s.lower() for s in d.split()[1:]]
                        for d in value.split(";") if d.strip()}
        return None

    def classify(self, url: str, page_path: str) -> tuple[str, str, str, str]:
        """(kind, path, fragment, scheme). kind: internal, external, data, mailto, tel,
        javascript, empty or other; path is the decoded URL path of an internal URL."""
        value = url.strip()
        if not value:
            return "empty", "", "", ""
        scheme = re.match(r"([A-Za-z][A-Za-z0-9+.-]*):", value)
        if scheme and scheme.group(1).lower() not in ("http", "https"):
            name = scheme.group(1).lower()
            return (name if name in ("data", "mailto", "tel", "javascript") else "other"), "", "", name
        parts = urlsplit(urljoin(self.base + page_path, value))
        kind = "internal" if (parts.hostname or "").lower() in self.hosts else "external"
        return kind, unquote(parts.path) or "/", unquote(parts.fragment), parts.scheme

    def follow(self, path: str) -> tuple[str | None, str | None]:
        """(file in public/ or None, the first redirect on the way, if any)."""
        first = None
        for _ in range(5):
            kind, target = resolve(PUBLIC, path)
            if kind == "file":
                return Path(target).relative_to(PUBLIC).as_posix(), first
            if kind != "redirect":
                break
            first, path = first or str(target), str(target)
        return None, first

    def target(self, at: str, url: str, path: str) -> str | None:
        """Resolve an internal URL, reporting a missing target or a redirect."""
        found, redirect = self.follow(path)
        if found is None:
            planned = PLANNED.get(redirect or path)
            self.report.error(at, f"{url}: " + (f"{planned} is not built yet" if planned else "not found"))
        elif redirect:
            self.report.warn(at, f"{url} redirects to {redirect}; link to that instead")
        return found

    # Pages ---------------------------------------------------------------------------------

    def check_page(self, rel: str, p: PageParser) -> None:
        r, page_path = self.report, url_path(rel)
        expected = PAGES.get(rel, (None, None))[1]
        if not p.lang:
            r.error(rel, "<html> has no lang attribute")
        elif expected and p.lang.lower() != expected.lower():
            r.error(rel, f'<html lang="{p.lang}">, expected "{expected}"')
        if not "".join(p.title).strip():
            r.error(rel, "no <title>, or an empty one")
        elif p.titles > 1:
            r.error(rel, f"{p.titles} <title> elements")
        metas = [a for tag, a, *_ in p.elements if tag == "meta"]
        if not any(m.get("name", "").lower() == "description" and m.get("content", "").strip()
                   for m in metas):
            r.error(rel, 'no <meta name="description" content="...">')
        if not any(m.get("name", "").lower() == "viewport"
                   and "width=device-width" in m.get("content", "").replace(" ", "") for m in metas):
            r.error(rel, 'no <meta name="viewport" content="width=device-width, initial-scale=1">')
        h1 = sum(1 for level, _ in p.headings if level == 1)
        if h1 != 1:
            r.error(rel, f"{h1} <h1> elements; a page needs exactly one")
        previous = 0
        for level, line in p.headings:
            if previous == 0 and level != 1:
                r.warn(f"{rel}:{line}", f"the first heading is <h{level}>, not <h1>")
            elif previous and level > previous + 1:
                r.error(f"{rel}:{line}", f"<h{level}> after <h{previous}> skips a heading level")
            previous = level
        for hid, line, first in p.duplicates:
            r.error(f"{rel}:{line}", f'duplicate id="{hid}" (first on line {first})')
        for attrs, body, line in p.scripts:
            if attrs.get("type", "").lower() == "application/ld+json":
                try:
                    json.loads(body)
                except json.JSONDecodeError as exc:
                    r.error(f"{rel}:{line}", f"JSON-LD is not valid JSON ({exc.msg})")

        csp = self.csp_for(page_path)
        css: set[str] = set()
        images: dict[tuple[str, int], set[str]] = {}
        for tag, a, line, _, container in p.elements:
            self.check_element(rel, page_path, csp, tag, a, line, container, css, images)
        self.check_canonical(rel, p)
        self.check_words(rel, p)

        size = lambda name: (PUBLIC / name).stat().st_size  # noqa: E731
        css_files = set().union(*(self.css.get(name, {name}) for name in css)) if css else set()
        html_kb = (PUBLIC / rel).stat().st_size
        css_kb = sum(size(name) for name in css_files)
        img_kb = sum(max(size(name) for name in group) for group in images.values() if group)
        self.weights[rel] = (html_kb, css_kb, img_kb)
        if html_kb + css_kb + img_kb > WEIGHT_LIMIT:
            r.warn(rel, f"weighs {kb(html_kb + css_kb + img_kb)} with its CSS and images (over 1 MB)")

    def check_element(self, rel: str, page_path: str, csp: dict | None, tag: str,
                      a: dict[str, str], line: int, container: tuple[str, int] | None,
                      css: set[str], images: dict[tuple[str, int], set[str]]) -> None:
        r, at = self.report, f"{rel}:{line}"
        for name in a:
            if name.startswith("on"):
                r.error(at, f"{name}= on <{tag}>: the site has no JavaScript")
        if "style" in a:
            r.error(at, f"style= on <{tag}>: the CSP (style-src 'self') blocks inline styles; use a class")
        if tag == "style":
            r.error(at, "<style>: the CSP blocks inline CSS; put it in /assets/site.css")
        if tag == "script" and a.get("type", "").lower() != "application/ld+json":
            r.error(at, "<script>: the site has no JavaScript, and the CSP blocks it")
        if tag == "img":
            if "alt" not in a:
                r.error(at, '<img> without alt (alt="" when it is decorative)')
            for dim in ("width", "height"):
                if not a.get(dim, "").strip().isdigit():
                    r.error(at, f"<img> without a numeric {dim}")
        if tag in BLOCKABLE and not csp_allows(csp, BLOCKABLE[tag], "self"):
            r.error(at, f"<{tag}>: the CSP blocks it ({BLOCKABLE[tag]} falls back to default-src 'none')")
        if tag == "form" and csp and csp.get("form-action") == ["'none'"]:
            r.error(at, "<form>: the CSP's form-action 'none' blocks sending it")
        if tag == "base" and csp and csp.get("base-uri") == ["'none'"]:
            r.error(at, "<base>: the CSP's base-uri 'none' blocks it")
        if tag == "meta" and (a.get("property", "").lower() in ("og:image", "twitter:image")
                              or a.get("name", "").lower() == "twitter:image"):
            kind, path, _, _ = self.classify(a.get("content", ""), page_path)
            if kind == "internal":
                self.target(at, a.get("content", ""), path)
            else:
                r.warn(at, f"social image not on this site: {a.get('content', '')}")
        for url, directive in resource_urls(tag, a, container):
            kind, path, _, scheme = self.classify(url, page_path)
            if kind == "external":
                r.error(at, f"<{tag}> loads {url} from another site: the site makes no external requests")
            elif kind == "data":
                if not csp_allows(csp, directive, "data"):
                    r.error(at, f"<{tag}> uses a data: URL, which the CSP ({directive}) blocks")
            elif kind != "internal":
                r.error(at, f"<{tag}> has an unusable URL: {url}")
            else:
                if scheme == "http":
                    r.error(at, f"http:// URL in <{tag}>: {url}")
                if not csp_allows(csp, directive, "self"):
                    r.error(at, f"<{tag}> {url}: the CSP blocks it ({directive})")
                found = self.target(at, url, path)
                if found and directive == "style-src":
                    css.add(found)
                elif found and tag in ("img", "source", "video", "input"):
                    key = container if container and container[0] == "picture" else ("file", found)
                    images.setdefault(key, set()).add(found)
                if screen := SCREEN_RE.match(path):
                    self.screens.append((rel, screen.group(1), screen.group(2), line))
        if tag == "a" and "href" in a:
            self.check_link(rel, at, page_path, a)

    def check_link(self, rel: str, at: str, page_path: str, a: dict[str, str]) -> None:
        r, href = self.report, a["href"].strip()
        if a.get("target", "").lower() == "_blank" and \
                not {"noopener", "noreferrer"} & set(a.get("rel", "").lower().split()):
            r.error(at, f'target="_blank" without rel="noopener": {href}')
        kind, path, fragment, scheme = self.classify(href, page_path)
        if kind == "javascript":
            r.error(at, "javascript: link: the site has no JavaScript")
        elif kind == "empty":
            r.warn(at, "<a> with an empty href")
        elif kind == "other":
            r.warn(at, f"unusual link: {href}")
        elif kind == "external" and scheme == "http":
            r.error(at, f"insecure link {href}: use https://")
        elif kind == "internal":
            if scheme == "http":
                r.error(at, f"http:// link to this site: {href}")
            if rel == "404.html" and not re.match(r"(?i)([a-z][a-z0-9+.-]*:|/|#)", href):
                r.warn(at, f"relative link {href} on the 404 page breaks on nested URLs; start it with /")
            if href.startswith("#"):
                if not fragment:
                    r.warn(at, 'href="#" goes nowhere')
                elif fragment not in self.pages[rel].anchors and fragment.lower() != "top":
                    r.error(at, f"{href}: no such id on this page")
                return
            found = self.target(at, href, path)
            if found in self.pages and fragment and fragment.lower() != "top" \
                    and fragment not in self.pages[found].anchors:
                r.error(at, f"{href}: no id {fragment!r} in {found}")

    def check_canonical(self, rel: str, p: PageParser) -> None:
        r, canon = self.report, p.links("canonical")
        if rel == "404.html":
            if canon:
                r.warn(f"{rel}:{canon[0][1]}", "a 404 page should not declare a canonical URL")
            return
        own = self.base + url_path(rel)
        if not canon:
            r.error(rel, f'no <link rel="canonical" href="{own}">')
        elif len(canon) > 1:
            r.error(rel, f"{len(canon)} canonical links")
        else:
            href, line = canon[0][0].get("href", ""), canon[0][1]
            if not (href == self.base or href.startswith(self.base + "/")):
                r.error(f"{rel}:{line}", f"canonical {href} is not on {self.base}")
            elif href != own:
                r.error(f"{rel}:{line}", f"canonical {href} should be {own}")

    def check_words(self, rel: str, p: PageParser) -> None:
        r = self.report
        for lang, text, line in p.texts:
            text, low = unicodedata.normalize("NFC", text), (lang or "").lower()
            if low.startswith("pt"):
                for m in BRAZILIAN_RE.finditer(text):
                    word = m.group(0).lower()
                    key = next(w for w in (word, word[:-1], word[:-2]) if w in BRAZILIAN)
                    r.error(f"{rel}:{line + text.count(chr(10), 0, m.start())}",
                            f'Brazilian Portuguese "{m.group(0)}": in pt-PT, "{BRAZILIAN[key]}"')
            elif low.startswith("en"):
                for pattern, british in US_SPELLINGS:
                    for m in pattern.finditer(text):
                        r.warn(f"{rel}:{line + text.count(chr(10), 0, m.start())}",
                               f'US spelling "{m.group(0)}": British English has "{british}"')
        text = " ".join(t for _, t, _ in p.texts)
        marks = ", ".join(f"{text.count(m)} {m}" for m in DRAFT_MARKS if m in text)
        if marks:
            notice = any("legal-notice" in a.get("class", "").split() for _, a, *_ in p.elements)
            if notice:
                r.warn(rel, f"the policy still has {marks}: fine under the draft notice, "
                            "not for the final version")
            else:
                r.error(rel, f"the text has {marks} and no draft notice")

    # Site-wide -----------------------------------------------------------------------------

    def check_planned(self) -> None:
        legal = {out: name for name, out in LEGAL.values()}
        for out, (path, _) in PAGES.items():
            if not (PUBLIC / out).is_file():
                source = f"docs/legal/{legal[out]}" if out in legal else f"src/pages/{out}"
                served = path or "every missing URL"
                self.report.error(out, f"missing ({served}): not built yet; add {source} and run "
                                       "tools/build_site.py")

    def check_headers(self) -> None:
        if not (PUBLIC / "_headers").is_file():
            self.report.error("_headers", "missing: the CSP and the security headers live there")
            return
        self.report.errors.extend(self.header_problems)
        if self.csp_for("/") is None:
            self.report.error("_headers", "no Content-Security-Policy for /*")

    def check_pairs(self) -> None:
        r, paired = self.report, set()
        for pt_file, en_file in PAIRS:
            paired |= {pt_file, en_file}
            pt_url, en_url = self.base + url_path(pt_file), self.base + url_path(en_file)
            expected = {"pt-pt": ("pt-PT", pt_url), "en": ("en", en_url),
                        "x-default": ("x-default", pt_url)}
            for page, other in ((pt_file, en_file), (en_file, pt_file)):
                if page not in self.pages:
                    continue
                found = self.pages[page].alternates()
                for key, (label, url) in expected.items():
                    if key not in found:
                        r.error(page, f'no <link rel="alternate" hreflang="{label}" href="{url}">')
                    elif found[key][0] != url:
                        r.error(f"{page}:{found[key][1]}",
                                f'hreflang="{label}" points to {found[key][0]}, expected {url}')
                for key in sorted(set(found) - set(expected)):
                    r.warn(f"{page}:{found[key][1]}", f'unexpected hreflang="{key}"')
                if other not in self.pages:
                    r.error(page, f"hreflang is not reciprocal yet: {other} ({url_path(other)}) "
                                  "is not built")
        for page, p in self.pages.items():  # alternates elsewhere must point back as well
            if page in paired:
                continue
            for key, (href, line) in p.alternates().items():
                kind, path, _, _ = self.classify(href, url_path(page))
                target = self.follow(path)[0] if kind == "internal" else None
                if target is None:
                    r.error(f"{page}:{line}", f"hreflang {key} -> {href}: not a page of this site")
                elif target != page and self.base + url_path(page) not in [
                        h for h, _ in self.pages[target].alternates().values()]:
                    r.error(f"{page}:{line}", f"hreflang {key} -> {href}, which does not point back")

    def check_css(self, name: str) -> set[str]:
        """Check one stylesheet and its local @imports once; return the files it pulls in."""
        if name in self.css:
            return self.css[name]
        self.css[name] = {name}  # guards against @import loops
        r, path, files = self.report, "/" + name, {name}
        csp = self.csp_for("/")
        text = (PUBLIC / name).read_text(encoding="utf-8", errors="replace")
        text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
        fonts = [m.span() for m in FONT_FACE_RE.finditer(text)]
        imports = [m.span() for m in CSS_IMPORT_RE.finditer(text)]
        for m in CSS_IMPORT_RE.finditer(text):
            at, url = f"{name}:{text.count(chr(10), 0, m.start()) + 1}", m.group(1)
            if re.match(r"(?i)(https?:)?//", url):
                r.error(at, f"@import of a remote stylesheet: {url}")
                continue
            kind, target_path, _, _ = self.classify(url, path)
            found = self.target(at, url, target_path) if kind == "internal" else None
            if found and found.endswith(".css"):
                files |= self.check_css(found)
        for m in CSS_URL_RE.finditer(text):
            url = (m.group(1) or m.group(2) or m.group(3) or "").strip()
            at = f"{name}:{text.count(chr(10), 0, m.start()) + 1}"
            if not url or url.startswith("#") or any(a <= m.start() < b for a, b in imports):
                continue
            in_font = any(a <= m.start() < b for a, b in fonts)
            if re.match(r"(?i)(https?:)?//", url):
                r.error(at, f"{'@font-face' if in_font else 'url()'} points off-site: {url}")
            elif url.lower().startswith("data:"):
                directive = "font-src" if in_font else "img-src"
                if not csp_allows(csp, directive, "data"):
                    r.error(at, f"data: URL in url(): the CSP ({directive}) blocks it")
            else:
                kind, target_path, _, _ = self.classify(url, path)
                found = self.target(at, url, target_path) if kind == "internal" else None
                if found:
                    files.add(found)
        self.css[name] = files
        return files

    def check_build(self) -> None:
        """public/ must hold exactly what tools/build_site.py writes."""
        r = self.report
        try:
            draft = render_all(LEGAL_DIR, False)
        except BuildError as exc:
            for line in str(exc).splitlines():
                r.error("src", f"tools/build_site.py fails: {line}")
            return
        try:
            final = render_all(LEGAL_DIR, True)
        except BuildError:
            final = None  # refused while the policy has draft marks
        for out, text in draft.files.items():
            path = PUBLIC / out
            if path.is_file() and path.read_text(encoding="utf-8") != text and (
                    final is None or path.read_text(encoding="utf-8") != final.files.get(out)):
                r.error(out, "differs from what tools/build_site.py writes: rebuild it "
                             "(public/ is generated, never edited by hand)")
        for path in sorted(PUBLIC.rglob("*.html")):
            out = path.relative_to(PUBLIC).as_posix()
            if out not in draft.files:
                r.error(out, "has no source in src/pages (public/*.html is generated)")
        for warning in draft.warnings:
            r.warn("build", warning)

    def check_leftovers(self) -> None:
        for path in sorted(PUBLIC.rglob("*")):
            if not path.is_file() or (path.suffix not in TEXT_SUFFIXES
                                      and path.name not in ("_headers", "_redirects")):
                continue
            name = path.relative_to(PUBLIC).as_posix()
            text = path.read_text(encoding="utf-8", errors="replace")
            hits = list(re.finditer(r"\{\{" if path.suffix in (".css", ".json") else r"\{\{|\}\}", text))
            for m in hits[:3]:
                self.report.error(f"{name}:{text.count(chr(10), 0, m.start()) + 1}",
                                  f"template leftover {m.group(0)}: fix src/ and run tools/build_site.py")
            if len(hits) > 3:
                self.report.error(name, f"{len(hits) - 3} more template leftovers")

    def check_former_names(self) -> None:
        """The app's former names and domains, one report per line. On a privacy page, a name
        that its policy draft in docs/legal still uses is a warning: that text is the policy's."""
        r = self.report
        drafts = {out: LEGAL_DIR / name for name, out in LEGAL.values()}
        paths = sorted(PUBLIC.rglob("*.html")) + [PUBLIC / name for name in FORMER_NAME_FILES]
        for path in paths:
            if not path.is_file():
                continue
            name = path.relative_to(PUBLIC).as_posix()
            hits: dict[int, list[str]] = {}
            for line, found in former_names(path.read_text(encoding="utf-8", errors="replace")):
                if found not in hits.setdefault(line, []):
                    hits[line].append(found)
            if not hits:
                continue
            draft = drafts.get(name)
            # Only what the page shows counts: a name in a draft's HTML comment is not on the page.
            in_draft = {found.lower() for _, found in former_names(shown_text(
                draft.read_text(encoding="utf-8", errors="replace")))} \
                if draft and draft.is_file() else set()
            fix = "edit public/_headers" if name == "_headers" else \
                "fix src/ and run tools/build_site.py"
            for line, names in hits.items():
                for policy in (True, False):
                    group = [n for n in names if (n.lower() in in_draft) == policy]
                    if not group:
                        continue
                    label = f"former name{'s' if len(group) > 1 else ''} " + \
                        ", ".join(f'"{n}"' for n in group)
                    if policy:
                        r.warn(f"{name}:{line}", f"{label}: the drafts in docs/legal still use the "
                                                 f"old name ({draft.name}); this page follows once "
                                                 "they are renamed and the site is rebuilt")
                    else:
                        r.error(f"{name}:{line}", f"{label}: the app is {self.name} now, at "
                                                  f"{self.domain}; {fix}")

    def check_sitemap(self) -> None:
        r, path = self.report, PUBLIC / "sitemap.xml"
        if not path.is_file():
            r.error("sitemap.xml", "missing: run tools/build_site.py")
        else:
            try:
                root = ET.parse(path).getroot()
            except ET.ParseError as exc:
                r.error("sitemap.xml", f"not valid XML ({exc})")
                root = None
            ns = {"s": "http://www.sitemaps.org/schemas/sitemap/0.9",
                  "x": "http://www.w3.org/1999/xhtml"}
            for entry in root.findall("s:url", ns) if root is not None else []:
                urls = [entry.findtext("s:loc", "", ns).strip()]
                urls += [link.get("href", "") for link in entry.findall("x:link", ns)]
                for url in urls:
                    if not url.startswith(self.base + "/"):
                        r.error("sitemap.xml", f"{url} is not on {self.base}")
                    elif self.follow(unquote(urlsplit(url).path))[0] is None:
                        r.error("sitemap.xml", f"{url} is not a page of the site")
        robots = PUBLIC / "robots.txt"
        if not robots.is_file():
            r.error("robots.txt", "missing: run tools/build_site.py")
        elif f"sitemap: {self.base}/sitemap.xml".lower() not in robots.read_text(encoding="utf-8").lower():
            r.warn("robots.txt", f"no 'Sitemap: {self.base}/sitemap.xml' line")

    def check_screens(self) -> None:
        r = self.report
        try:
            names = screens_listed()
        except (OSError, SyntaxError, ValueError) as exc:
            r.error("tools/export_screens.py", f"cannot read SCREENS ({exc})")
            return
        for lang in ("pt", "en"):
            for name in names:
                if not (PUBLIC / "img" / "screens" / lang / f"{name}.webp").is_file():
                    r.error(f"img/screens/{lang}", f"{name}.webp is missing: run tools/export_screens.py")
        for page, lang, name, line in self.screens:
            if name not in names:
                r.warn(f"{page}:{line}", f"img/screens/{lang}/{name}.webp is not in export_screens.py's "
                                         "SCREENS, so it is never refreshed")
            page_lang = (self.pages[page].lang or "").lower()
            if page != "404.html" and page_lang and lang != ("pt" if page_lang.startswith("pt") else "en"):
                r.warn(f"{page}:{line}", f"a {self.pages[page].lang} page shows the {lang} capture of {name}")
        if self.screens:
            unused = sorted(set(names) - {name for _, _, name, _ in self.screens})
            if unused:
                r.warn("tools/export_screens.py", "in SCREENS but on no page: " + ", ".join(unused))


def main() -> int:
    if not PUBLIC.is_dir():
        print(f"check_site.py: {PUBLIC} not found", file=sys.stderr)
        return 1
    try:
        settings = load_site()
    except BuildError as exc:
        print(f"check_site.py: {exc}", file=sys.stderr)
        return 1
    report = Report()
    checker = Checker(settings, report)
    checker.check_planned()
    checker.check_headers()
    checker.check_build()
    for path in sorted(PUBLIC.rglob("*.html")):
        name = path.relative_to(PUBLIC).as_posix()
        parser = PageParser()
        try:
            parser.feed(path.read_text(encoding="utf-8"))
            parser.close()
        except UnicodeDecodeError as exc:
            report.error(name, f"not UTF-8 ({exc.reason})")
            continue
        checker.pages[name] = parser
    for path in sorted(PUBLIC.rglob("*.css")):
        checker.check_css(path.relative_to(PUBLIC).as_posix())
    for name, parser in checker.pages.items():
        checker.check_page(name, parser)
    checker.check_pairs()
    checker.check_leftovers()
    checker.check_former_names()
    checker.check_sitemap()
    checker.check_screens()

    print(f"Checked {len(checker.pages)} pages and {len(checker.css)} stylesheets in public/.")
    if checker.weights:
        print("\nPage weight (HTML + CSS + images):")
        for name, (html_size, css_size, img_size) in checker.weights.items():
            total = html_size + css_size + img_size
            print(f"  {name:<18} {kb(html_size):>9} + {kb(css_size):>9} + {kb(img_size):>9}"
                  f" = {kb(total):>9}")
    for title, lines in (("Errors", report.errors), ("Warnings", report.warnings)):
        if lines:
            print(f"\n{title} ({len(lines)}):")
            for line in lines:
                print(f"  {line}")
    print(f"\n{len(report.errors)} errors, {len(report.warnings)} warnings."
          + (" Fix the errors before publishing." if report.errors else ""))
    return 1 if report.errors else 0


if __name__ == "__main__":
    sys.exit(main())
