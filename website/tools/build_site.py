#!/usr/bin/env python3
"""Build every page of the site into public/ from src/.

    python3 tools/build_site.py                 # the privacy policy drafts keep a "draft" notice
    python3 tools/build_site.py --final-legal   # the owner approved the policy: drop the notice

Sources, in site/src/:
  site.json             the one place for the app's name, domain and contact details
  pages/**/*.html       one file per page, at its output path (pages/en/index.html ->
                        public/en/index.html); its <html lang> sets the page's language
  partials/             shared pieces: name.<lang>.html, else name.html
  templates/legal.html  the shell of the two privacy pages

Template tags:
  {{key}}, {{a.b}}  a value from site.json, HTML-escaped. An object keyed by language (such as
                    store_name) gives the value for the page's language.
  {{page.*}}        computed for each page: path, url, lang, alt_lang, alt_path and alt_url (the
                    same page in the other language, else that language's home), plus pt_url
                    and en_url on the three paired pages, for hreflang.
  {{g:FEM|MASC}}    picks by pt_gender, for Portuguese agreement: {{g:A|O}} {{name}}.
  {{> name}}        includes partials/name.<lang>.html, falling back to partials/name.html.
Unknown keys or partials and malformed tags stop the build with the file and line, before
anything is written.

The privacy pages (/privacidade, /privacy) come from docs/legal/politica-de-privacidade.md and
docs/legal/privacy-policy.md through the Markdown subset below. Until --final-legal they carry
a draft notice, and --final-legal refuses while a [A CONFIRMAR] or [DATA] mark is left, or the
app's former name or domain (FORMER_NAMES) outside an HTML comment; while a file is missing,
the page is a placeholder with no legal text, only the controller and the privacy contact from
site.json. The build also writes sitemap.xml (the built
pages with their hreflang alternates; lastmod is the date of each page's newest source) and
robots.txt, both from base_url.

Classes in the generated legal HTML, for site.css: .legal, .legal-notice, .legal-toc,
.table-wrap, and .align-left / .align-center / .align-right on table cells.
"""
from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import re
import sys
import unicodedata
from pathlib import Path
from urllib.parse import urlsplit

SITE = Path(__file__).resolve().parent.parent
SRC = SITE / "src"
PUBLIC = SITE / "public"
LEGAL_DIR = SITE.parent / "docs" / "legal"

# The URL map: output file -> (clean URL path, language). The hosts serve x.html at /x.
PAGES = {
    "index.html": ("/", "pt-PT"),
    "en/index.html": ("/en/", "en"),
    "privacidade.html": ("/privacidade", "pt-PT"),
    "privacy.html": ("/privacy", "en"),
    "suporte.html": ("/suporte", "pt-PT"),
    "support.html": ("/support", "en"),
    "404.html": (None, None),  # served for every missing URL
}
# (pt-PT, en) pages that are each other's hreflang alternates.
PAIRS = (("index.html", "en/index.html"), ("privacidade.html", "privacy.html"),
         ("suporte.html", "support.html"))
LEGAL = {"pt-PT": ("politica-de-privacidade-1.0.md", "privacidade.html"),
         "en": ("privacy-policy-1.0.md", "privacy.html")}
REQUIRED = ("name", "pt_gender", "domain", "base_url", "email", "controller", "country", "year")
# Open decisions in the policy drafts (docs/legal/LEIA-ME.md): no final page while one is left.
DRAFT_MARKS = ("[A CONFIRMAR]", "[DATA]", "[TO CONFIRM]", "[DATE]")
# The app's former names and domains (Resta became Safeday on 24 Nov 2026, and Safeday became
# Saldray on screen on 27 Nov 2026; the domain stays safeday.pt, so "Safeday" is a brand entry
# only, which never matches the lowercase domain). An entry with a dot is a
# domain, found in any case; any other is a brand, a whole word in that exact case, and not when
# it is the Portuguese verb ("Restam", "Restam-te", "Resta-te"). --final-legal refuses a policy
# that still has one, and check_site.py flags them in public/. On a rename, add the old ones here.
FORMER_NAMES = ("Resta", "resta.pt", "getresta.app", "Safeday")

# The privacy pages' own words. Each value is a template: {{name}}, {{g:..}} and the rest work.
UI = {
    "pt-PT": {
        "title": "Política de Privacidade",
        "description": "Política de privacidade {{g:da|do}} {{name}}: que dados a app trata, "
                       "para quê e quais são os teus direitos.",
        "placeholder_description": "A política de privacidade {{g:da|do}} {{name}} está em "
                                   "preparação.",
        "draft_notice": "<strong>Rascunho:</strong> texto ainda por aprovar.",
        "placeholder_notice": "<strong>Em preparação.</strong> A política de privacidade "
                              "{{g:da|do}} {{name}} está a ser escrita e aparece aqui quando "
                              "estiver pronta.",
        "placeholder_body": "<p>Responsável pelo tratamento dos dados: {{controller}}, "
                            "{{country}}.</p>\n<p>Contacto para questões de privacidade: "
                            '<a href="mailto:{{email}}">{{email}}</a></p>',
        "toc": "Índice",
    },
    "en": {
        "title": "Privacy Policy",
        "description": "{{name}}’s privacy policy: what data the app processes, why, and "
                       "your rights.",
        "placeholder_description": "{{name}}’s privacy policy is in preparation.",
        "draft_notice": "<strong>Draft:</strong> not yet approved.",
        "placeholder_notice": "<strong>In preparation.</strong> {{name}}’s privacy policy is "
                              "being written and will appear here when it is ready.",
        "placeholder_body": "<p>Data controller: {{controller}}, {{country}}.</p>\n"
                            '<p>Privacy contact: <a href="mailto:{{email}}">{{email}}</a></p>',
        "toc": "Contents",
    },
}

HTML_LANG_RE = re.compile(r"<html\b[^>]*?\blang\s*=\s*[\"']?([^\"'\s>]+)", re.I)
# Pronouns joined to a verb by a hyphen: "Resta-te" is the verb, not the brand.
CLITICS = "me|te|se|lhes?|nos|vos"


def former_name_re(names: tuple[str, ...] = FORMER_NAMES) -> re.Pattern[str]:
    """Matches the names in FORMER_NAMES as that comment defines them."""
    def alternatives(domains: bool) -> str:
        found = sorted((n for n in names if ("." in n) == domains), key=len, reverse=True)
        return "|".join(map(re.escape, found))

    parts = []
    if brands := alternatives(False):
        parts.append(rf"(?<!\w)(?:{brands})(?!\w|-(?:{CLITICS})(?![\w-]))")
    if domains := alternatives(True):
        parts.append(rf"(?i:(?<![\w-])(?:{domains})(?![\w-]))")
    return re.compile("|".join(parts) or r"(?!)")


FORMER_NAME_RE = former_name_re()


def former_names(text: str) -> list[tuple[int, str]]:
    """Each of the app's former names in text, as (line, the name as written)."""
    return [(text.count("\n", 0, m.start()) + 1, m.group(0)) for m in FORMER_NAME_RE.finditer(text)]


def shown_text(source: str) -> str:
    """A policy draft without its HTML comments, which are internal notes and never reach the
    page. Each comment keeps its line breaks, so line numbers stay those of the draft."""
    return re.sub(r"<!--.*?-->", lambda m: "\n" * m.group(0).count("\n"), source, flags=re.S)


class BuildError(Exception):
    """A problem that stops the build; the message names the file and line."""


class Raw(str):
    """HTML built by this script, inserted as it is (site.json values are always escaped)."""


def rel(path: Path) -> str:
    """A short path for messages: relative to site/, else to the project folder."""
    for base in (SITE, SITE.parent):
        try:
            return path.resolve().relative_to(base).as_posix()
        except ValueError:
            continue
    return str(path)


def url_path(out: str) -> str:
    """The clean URL path of an output file: index.html -> /, en/index.html -> /en/, a.html -> /a."""
    if out == "index.html" or out.endswith("/index.html"):
        return "/" + out[: -len("index.html")]
    return "/" + out.removesuffix(".html")


def is_pt(lang: str) -> bool:
    return lang.lower().startswith("pt")


def load_site(path: Path = SRC / "site.json") -> dict:
    """Read and check site.json; base_url comes back without a trailing slash."""
    try:
        site = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise BuildError(f"{rel(path)}: not found") from None
    except json.JSONDecodeError as exc:
        raise BuildError(f"{rel(path)}:{exc.lineno}: {exc.msg}") from None
    missing = [key for key in REQUIRED if key not in site]
    if missing:
        raise BuildError(f"{rel(path)}: missing {', '.join(missing)}")
    if site["pt_gender"] not in ("f", "m"):
        raise BuildError(f'{rel(path)}: pt_gender must be "f" or "m"')
    if {"page", "legal"} & site.keys():
        raise BuildError(f"{rel(path)}: the keys page and legal are reserved for the build")
    base = str(site["base_url"]).rstrip("/")
    if not base.startswith("https://") or urlsplit(base).hostname not in (
            site["domain"], "www." + site["domain"]) or urlsplit(base).path:
        raise BuildError(f"{rel(path)}: base_url must be https://{site['domain']} (no path)")
    return {**site, "base_url": base}


class Page:
    """One output page: its language, the sources it read and its {{page.*}} values."""

    def __init__(self, out: str, lang: str, site: dict) -> None:
        self.out, self.lang = out, lang
        self.sources: set[Path] = {SRC / "site.json"}
        self.legal: dict[str, Raw] | None = None
        base, path = site["base_url"], url_path(out)
        pair = next((p for p in PAIRS if out in p), None)
        alt_lang = "en" if is_pt(lang) else "pt-PT"
        if pair:
            alt_path = url_path(pair[1] if out == pair[0] else pair[0])
        else:
            alt_path = "/en/" if alt_lang == "en" else "/"
        self.values: dict[str, str] = {
            "path": path, "url": base + path, "lang": lang, "alt_lang": alt_lang,
            "alt_path": alt_path, "alt_url": base + alt_path,
        }
        if pair:
            self.values["pt_url"] = base + url_path(pair[0])
            self.values["en_url"] = base + url_path(pair[1])

    def lastmod(self) -> str:
        newest = max(p.stat().st_mtime for p in self.sources if p.is_file())
        return dt.date.fromtimestamp(newest).isoformat()


# ------------------------------------------------------------------------------------------
# Templates

TAG_RE = re.compile(r"\{\{(.*?)\}\}", re.S)
KEY_RE = re.compile(r"[A-Za-z_][\w-]*(?:\.[\w-]+)*")
NAME_RE = re.compile(r"[\w-]+")
LANG_KEY_RE = re.compile(r"[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*")


class Engine:
    """{{key}}, {{g:FEM|MASC}} and {{> partial}}; see the module docstring."""

    def __init__(self, site: dict, partials: Path = SRC / "partials") -> None:
        self.site, self.partials = site, partials

    def render(self, text: str, page: Page, origin: str, depth: int = 0) -> str:
        def where(pos: int) -> str:
            return f"{origin}:{text.count(chr(10), 0, pos) + 1}"

        def substitute(match: re.Match[str]) -> str:
            tag, at = match.group(1).strip(), where(match.start())
            if tag.startswith(">"):
                return self.partial(tag[1:].strip(), page, at, depth)
            if tag.startswith("g:"):
                choices = tag[2:].split("|")
                if len(choices) != 2:
                    raise BuildError(f"{at}: {match.group(0)} needs two choices, {{{{g:FEM|MASC}}}}")
                return choices[0] if self.site["pt_gender"] == "f" else choices[1]
            if not KEY_RE.fullmatch(tag):
                raise BuildError(f"{at}: malformed tag {match.group(0)}")
            value = self.lookup(tag, page, at)
            return value if isinstance(value, Raw) else html.escape(value)

        spans = [m.span() for m in TAG_RE.finditer(text)]
        for stray in re.finditer(r"\{\{|\}\}", text):
            if not any(start <= stray.start() < end for start, end in spans):
                raise BuildError(f"{where(stray.start())}: stray {stray.group(0)} (unclosed tag?)")
        return TAG_RE.sub(substitute, text)

    def lookup(self, key: str, page: Page, at: str) -> str:
        node: object = {**self.site, "page": page.values, "legal": page.legal or {}}
        for part in key.split("."):
            if isinstance(node, dict) and part not in node and self._by_language(node):
                node = self._pick(node, page.lang, key, at)
            if not isinstance(node, dict) or part not in node:
                raise BuildError(f"{at}: unknown key {{{{{key}}}}}")
            node = node[part]
        if isinstance(node, dict):
            if not self._by_language(node):
                raise BuildError(f"{at}: {{{{{key}}}}} is an object; name one of its keys")
            node = self._pick(node, page.lang, key, at)
        if isinstance(node, bool) or not isinstance(node, (str, int, float)):
            raise BuildError(f"{at}: {{{{{key}}}}} is not text")
        return node if isinstance(node, str) else str(node)

    @staticmethod
    def _by_language(node: dict) -> bool:
        return bool(node) and all(LANG_KEY_RE.fullmatch(key) for key in node)

    @staticmethod
    def _pick(node: dict, lang: str, key: str, at: str) -> object:
        by_lang = {k.lower(): v for k, v in node.items()}
        for candidate in (lang.lower(), lang.split("-")[0].lower()):
            if candidate in by_lang:
                return by_lang[candidate]
        raise BuildError(f"{at}: {{{{{key}}}}} has no value for the page's language, {lang}")

    def partial(self, name: str, page: Page, at: str, depth: int) -> str:
        if not NAME_RE.fullmatch(name):
            raise BuildError(f"{at}: malformed partial name {{{{> {name}}}}}")
        if depth >= 8:
            raise BuildError(f"{at}: partials nested 8 deep (does {name} include itself?)")
        for path in (self.partials / f"{name}.{page.lang}.html", self.partials / f"{name}.html"):
            if path.is_file():
                page.sources.add(path)
                text = path.read_text(encoding="utf-8").rstrip("\n")
                return self.render(text, page, rel(path), depth + 1)
        raise BuildError(f"{at}: unknown partial {{{{> {name}}}}} (no partials/{name}."
                         f"{page.lang}.html or partials/{name}.html)")


# ------------------------------------------------------------------------------------------
# Markdown subset for the privacy policy: ATX headings (with stable, unique ids), paragraphs,
# hard line breaks (two trailing spaces or a backslash), **bold**, *italic* and _italic_,
# `code`, [links](url) (http, https, mailto, relative paths and #anchors only; links to other
# sites get rel="noopener"), bare URLs and email addresses, nested lists (2- or 4-space
# indents), GFM pipe tables with alignment, blockquotes, horizontal rules and fenced code.
# All HTML in the source is escaped, and HTML comments (internal notes) are dropped.

BR = ""  # marks a hard line break until the inline pass is done
HEADING_RE = re.compile(r"^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$")
HR_RE = re.compile(r"^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$")
FENCE_RE = re.compile(r"^( {0,3})(`{3,}|~{3,})[ \t]*([^`]*?)[ \t]*$")
QUOTE_RE = re.compile(r"^ {0,3}> ?(.*)$")
LIST_RE = re.compile(r"^( *)([-*+]|\d{1,9}[.)])(?:[ \t]+(.*)|[ \t]*$)")
DELIM_RE = re.compile(r"^:?-+:?$")
RAW_TAG_RE = re.compile(r"</?[A-Za-z][A-Za-z0-9-]*(?:\s[^<>]*)?/?>")
INLINE_RE = re.compile(
    r"(?P<code>`+)(?P<code_body>.+?)(?<!`)(?P=code)(?!`)"
    r"|\\(?P<escaped>[!-/:-@\[-`{-~])"
    r"|<(?P<autolink>(?:https?://|mailto:)[^\s<>]+)>"
    r"|<(?P<autoemail>[\w.+-]+@[\w-]+(?:\.[\w-]+)+)>"
    r"|\[(?P<link_text>(?:\\.|[^\\\[\]]|\[(?:\\.|[^\\\[\]])*\])*)\]"
    r"\(\s*(?P<link_url><[^<>\n]*>|[^\s()]*(?:\([^\s()]*\)[^\s()]*)*)"
    r"(?:\s+\"(?P<link_title>[^\"]*)\")?\s*\)"
    r"|(?<![\w/@.])(?P<url>https?://[^\s<>]+)"
    r"|(?<![\w.+-])(?P<email>[\w.+-]+@[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,})(?![\w-])"
    r"|\*\*(?=\S)(?P<strong>.+?)(?<=\S)\*\*"
    r"|(?<![\w\\])__(?=\S)(?P<strong_u>.+?)(?<=\S)__(?!\w)"
    r"|\*(?=[^\s*])(?P<em>(?:\*\*(?=\S).+?(?<=\S)\*\*|[^*])+?)(?<=\S)\*(?!\*)"
    r"|(?<![\w\\])_(?=\S)(?P<em_u>.+?)(?<=\S)_(?!\w)",
    re.S,
)


def esc(text: str) -> str:
    return html.escape(text, quote=False)


def attr(text: str) -> str:
    return html.escape(text, quote=True)


def plain(fragment: str) -> str:
    """The text of an HTML fragment."""
    return html.unescape(re.sub(r"<[^>]+>", "", fragment))


def slugify(text: str) -> str:
    """A stable id from heading text: accents stripped, lowercase ASCII words joined by -."""
    decomposed = unicodedata.normalize("NFKD", re.sub(r"['’]", "", text))
    ascii_text = "".join(c for c in decomposed if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", "-", ascii_text.lower()).strip("-")


def indent_of(line: str) -> int:
    return len(line) - len(line.lstrip(" "))


def is_blank(line: str) -> bool:
    return not line.strip()


def list_match(line: str) -> re.Match[str] | None:
    return None if HR_RE.match(line) else LIST_RE.match(line)


def is_ordered(match: re.Match[str]) -> bool:
    return match.group(2)[-1] in ".)"


def split_row(line: str) -> list[str]:
    row = line.strip()
    row = row[1:] if row.startswith("|") else row
    row = row[:-1] if row.endswith("|") and not row.endswith("\\|") else row
    return [cell.strip().replace("\\|", "|") for cell in re.split(r"(?<!\\)\|", row)]


def table_start(lines: list[str], i: int) -> list[str] | None:
    """The column alignments when lines[i] is a table header followed by a delimiter row."""
    if i + 1 >= len(lines) or "|" not in lines[i] or "|" not in lines[i + 1]:
        return None
    delim = split_row(lines[i + 1])
    if not all(DELIM_RE.match(cell) for cell in delim) or len(split_row(lines[i])) != len(delim):
        return None
    return ["center" if c[0] == c[-1] == ":" else "right" if c[-1] == ":" else
            "left" if c[0] == ":" else "" for c in delim]


def starts_block(lines: list[str], i: int) -> bool:
    """Whether lines[i] interrupts a paragraph."""
    line = lines[i]
    if HEADING_RE.match(line) or HR_RE.match(line) or FENCE_RE.match(line) or QUOTE_RE.match(line):
        return True
    item = list_match(line)
    if item and item.group(3) and (not is_ordered(item) or item.group(2)[:-1] == "1"):
        return True
    return table_start(lines, i) is not None


def trim_url(url: str) -> str:
    """Drop the punctuation that ends a sentence rather than a bare URL."""
    while True:
        trimmed = url.rstrip(".,;:!?'\"*_~")
        if trimmed.endswith(")") and trimmed.count(")") > trimmed.count("("):
            trimmed = trimmed[:-1]
        if trimmed == url:
            return url
        url = trimmed


class Markdown:
    """Convert one document. convert() returns the body HTML and fills title_html, toc
    (the H2s as (id, text)) and warnings."""

    def __init__(self, site_hosts: set[str], reserved_ids: set[str]) -> None:
        self.hosts = {host.lower() for host in site_hosts}
        self.ids = set(reserved_ids)
        self.toc: list[tuple[str, str]] = []
        self.warnings: list[str] = []
        self.title_html = ""
        self._shift = 0
        self._last_level = 1

    def convert(self, text: str) -> str:
        text = text.replace("\r\n", "\n").replace("\r", "\n").replace(BR, "").lstrip("﻿")
        pos = 0
        while (start := text.find("<!--", pos)) >= 0:
            end = text.find("-->", start + 4)
            if end < 0:
                raise BuildError(f"line {text.count(chr(10), 0, start) + 1}: <!-- is never closed")
            pos = end + 3
        text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
        raw = sorted({m.group(0) for m in RAW_TAG_RE.finditer(text)})
        if raw:
            self.warnings.append("HTML is shown as text, not rendered: " + " ".join(raw[:5]))
        blocks = self.parse([line.expandtabs(4) for line in text.split("\n")])
        if blocks and blocks[0]["kind"] == "heading" and blocks[0]["level"] == 1:
            self.title_html = self.inline(blocks.pop(0)["text"])
        levels = [b["level"] for b in self.walk(blocks) if b["kind"] == "heading"]
        self._shift = 2 - min(levels) if levels and min(levels) < 2 else 0
        return self.render(blocks)

    # Blocks -------------------------------------------------------------------------------

    def walk(self, blocks: list[dict]):
        for block in blocks:
            yield block
            yield from self.walk(block.get("children", []))
            for item in block.get("items", []):
                yield from self.walk(item)

    def parse(self, lines: list[str]) -> list[dict]:
        blocks: list[dict] = []
        i, blank = 0, False
        while i < len(lines):
            line = lines[i]
            if is_blank(line):
                i, blank = i + 1, True
                continue
            if fence := FENCE_RE.match(line):
                block, i = self.parse_fence(lines, i, fence)
            elif heading := HEADING_RE.match(line):
                block = {"kind": "heading", "level": len(heading.group(1)),
                         "text": (heading.group(2) or "").strip()}
                i += 1
            elif HR_RE.match(line):
                block, i = {"kind": "hr"}, i + 1
            elif QUOTE_RE.match(line):
                block, i = self.parse_quote(lines, i)
            elif list_match(line):
                block, i = self.parse_list(lines, i)
            elif (aligns := table_start(lines, i)) is not None:
                block, i = self.parse_table(lines, i, aligns)
            else:
                start, i = i, i + 1
                while i < len(lines) and not is_blank(lines[i]) and not starts_block(lines, i):
                    i += 1
                block = {"kind": "para", "lines": lines[start:i]}
            block["blank_before"], blank = blank, False
            blocks.append(block)
        return blocks

    def parse_fence(self, lines: list[str], i: int, fence: re.Match[str]) -> tuple[dict, int]:
        indent, marks, info = len(fence.group(1)), fence.group(2), fence.group(3)
        closing = re.compile(r"^ {0,3}" + re.escape(marks[0]) + "{" + str(len(marks)) + r",}[ \t]*$")
        body, i = [], i + 1
        while i < len(lines) and not closing.match(lines[i]):
            body.append(lines[i][min(indent, indent_of(lines[i])):])
            i += 1
        return {"kind": "code", "info": info.split()[0] if info else "", "text": "\n".join(body)}, i + 1

    def parse_quote(self, lines: list[str], i: int) -> tuple[dict, int]:
        body: list[str] = []
        while i < len(lines):
            if quoted := QUOTE_RE.match(lines[i]):
                body.append(quoted.group(1))
            elif body and not is_blank(body[-1]) and not is_blank(lines[i]) \
                    and not starts_block(lines, i):
                body.append(lines[i])  # a lazy continuation line of a quoted paragraph
            else:
                break
            i += 1
        return {"kind": "quote", "children": self.parse(body)}, i

    def parse_list(self, lines: list[str], i: int) -> tuple[dict, int]:
        first = list_match(lines[i])
        base, ordered = len(first.group(1)), is_ordered(first)
        start = int(first.group(2)[:-1]) if ordered else 1
        items: list[list[dict]] = []
        loose = False

        def sibling(match: re.Match[str] | None) -> bool:
            return bool(match) and base <= len(match.group(1)) <= base + 1 \
                and is_ordered(match) == ordered

        while i < len(lines) and sibling(item := list_match(lines[i])):
            offset = item.start(3) if item.group(3) is not None else item.end(2) + 1
            body, i = [item.group(3) or ""], i + 1
            while i < len(lines):
                line = lines[i]
                if is_blank(line):
                    j = i
                    while j < len(lines) and is_blank(lines[j]):
                        j += 1
                    nxt = list_match(lines[j]) if j < len(lines) else None
                    if j < len(lines) and (indent_of(lines[j]) >= offset
                                           or (nxt and indent_of(lines[j]) >= base + 2)):
                        body.extend([""] * (j - i))  # the item goes on after the blank lines
                        i = j
                        continue
                    if sibling(nxt):
                        loose, i = True, j
                    break
                indent, nested = indent_of(line), list_match(line)
                if nested and indent <= base + 1:
                    break  # the next item of this list, or the end of it
                if indent >= offset or (nested and indent >= base + 2):
                    body.append(line[min(indent, offset):])
                elif body[-1].strip() and not starts_block(lines, i):
                    body.append(line.lstrip())  # a lazy continuation of the item's paragraph
                else:
                    break
                i += 1
            items.append(self.parse(body))
        loose = loose or any(block["blank_before"] for item in items for block in item[1:])
        return {"kind": "list", "ordered": ordered, "start": start, "items": items,
                "loose": loose}, i

    def parse_table(self, lines: list[str], i: int, aligns: list[str]) -> tuple[dict, int]:
        header, rows, i = split_row(lines[i]), [], i + 2
        while i < len(lines) and not is_blank(lines[i]) and not starts_block(lines, i):
            rows.append((split_row(lines[i]) + [""] * len(aligns))[:len(aligns)])
            i += 1
        return {"kind": "table", "aligns": aligns, "header": header, "rows": rows}, i

    # Rendering ----------------------------------------------------------------------------

    def render(self, blocks: list[dict], tight: bool = False) -> str:
        return "\n".join(self.render_block(block, tight) for block in blocks)

    def render_block(self, block: dict, tight: bool) -> str:
        kind = block["kind"]
        if kind == "para":
            text = self.paragraph(block["lines"])
            return text if tight else f"<p>{text}</p>"
        if kind == "heading":
            return self.heading(min(block["level"] + self._shift, 6), block["text"])
        if kind == "hr":
            return "<hr>"
        if kind == "code":
            lang = f' class="language-{attr(block["info"])}"' if block["info"] else ""
            return f"<pre><code{lang}>{esc(block['text'])}</code></pre>"
        if kind == "quote":
            return f"<blockquote>\n{self.render(block['children'])}\n</blockquote>"
        if kind == "list":
            tag = "ol" if block["ordered"] else "ul"
            start = f' start="{block["start"]}"' if block["ordered"] and block["start"] != 1 else ""
            items = "\n".join(f"<li>{self.render(item, tight=not block['loose'])}</li>"
                              for item in block["items"])
            return f"<{tag}{start}>\n{items}\n</{tag}>"
        return self.table(block)

    def heading(self, level: int, text: str) -> str:
        inner = self.inline(text)
        label = plain(inner)
        base, n = slugify(label) or "section", 2
        hid = base
        while hid in self.ids:
            hid, n = f"{base}-{n}", n + 1
        self.ids.add(hid)
        if level > self._last_level + 1:
            self.warnings.append(f"heading level jumps from h{self._last_level} to h{level}: {label}")
        self._last_level = level
        if level == 2:
            self.toc.append((hid, label))
        return f'<h{level} id="{hid}">{inner}</h{level}>'

    def paragraph(self, lines: list[str]) -> str:
        parts = []
        for k, line in enumerate(lines):
            text = line.strip()
            if k < len(lines) - 1:
                if line.endswith("  "):
                    text += BR
                elif text.endswith("\\") and not text.endswith("\\\\"):
                    text = text[:-1] + BR
            parts.append(text)
        return self.inline("\n".join(parts)).replace(BR + "\n", "<br>\n").replace(BR, "<br>")

    def table(self, block: dict) -> str:
        def row(cells: list[str], tag: str) -> str:
            out = []
            for align, cell in zip(block["aligns"], cells):
                scope = ' scope="col"' if tag == "th" else ""
                cls = f' class="align-{align}"' if align else ""
                out.append(f"<{tag}{scope}{cls}>{self.inline(cell)}</{tag}>")
            return "<tr>" + "".join(out) + "</tr>"

        body = "".join(f"\n{row(cells, 'td')}" for cells in block["rows"])
        tbody = f"\n<tbody>{body}\n</tbody>" if block["rows"] else ""
        return (f'<div class="table-wrap">\n<table>\n<thead>\n{row(block["header"], "th")}\n'
                f"</thead>{tbody}\n</table>\n</div>")

    # Inline -------------------------------------------------------------------------------

    def inline(self, text: str, links: bool = True) -> str:
        out, pos = [], 0
        while match := INLINE_RE.search(text, pos):
            out.append(esc(text[pos:match.start()]))
            piece, pos = self.inline_piece(match, links)
            out.append(piece)
        out.append(esc(text[pos:]))
        return "".join(out)

    def inline_piece(self, m: re.Match[str], links: bool) -> tuple[str, int]:
        if m.group("code") is not None:
            body = m.group("code_body").replace(BR, "").replace("\n", " ")
            if len(body) > 2 and body[0] == body[-1] == " " and body.strip():
                body = body[1:-1]
            return f"<code>{esc(body)}</code>", m.end()
        if m.group("escaped") is not None:
            return esc(m.group("escaped")), m.end()
        if m.group("autolink") is not None or m.group("autoemail") is not None:
            target = m.group("autolink") or "mailto:" + m.group("autoemail")
            label = esc(m.group("autolink") or m.group("autoemail"))
            return (self.anchor(target, label) if links else label), m.end()
        if m.group("link_url") is not None:
            label = self.inline(m.group("link_text"), links=False)
            if not links:
                return label, m.end()
            url = m.group("link_url")
            if url.startswith("<"):
                url = url[1:-1].strip().replace(" ", "%20")
            href = self.safe_href(url)
            if href is None:
                self.warnings.append("link removed (only http, https, mailto, relative paths and "
                                     f"#anchors are allowed): {url or '(empty)'}")
                return label, m.end()
            return self.anchor(href, label, m.group("link_title")), m.end()
        if m.group("url") is not None:
            url = trim_url(m.group("url"))
            if not urlsplit(url).hostname:
                return esc(m.group("url")), m.end()
            return (self.anchor(url, esc(url)) if links else esc(url)), m.start() + len(url)
        if m.group("email") is not None:
            email = m.group("email")
            return (self.anchor("mailto:" + email, esc(email)) if links else esc(email)), m.end()
        for name, tag in (("strong", "strong"), ("strong_u", "strong"), ("em", "em"), ("em_u", "em")):
            if m.group(name) is not None:
                return f"<{tag}>{self.inline(m.group(name), links)}</{tag}>", m.end()
        return esc(m.group(0)), m.end()

    def safe_href(self, url: str) -> str | None:
        if not url or url.startswith("//"):
            return None
        scheme = re.match(r"([A-Za-z][A-Za-z0-9+.-]*):", url)
        if scheme is None:
            return url  # a relative path or an #anchor
        name = scheme.group(1).lower()
        if name == "mailto":
            return url
        if name in ("http", "https") and urlsplit(url).hostname:
            if name == "http":
                self.warnings.append(f"insecure link, use https://: {url}")
            return url
        return None

    def anchor(self, href: str, label: str, title: str | None = None) -> str:
        attrs = f' href="{attr(href)}"'
        if title:
            attrs += f' title="{attr(title)}"'
        host = urlsplit(href).hostname if href.lower().startswith(("http://", "https://")) else None
        if host and host.lower() not in self.hosts:
            attrs += ' rel="noopener"'
        return f"<a{attrs}>{label}</a>"


# ------------------------------------------------------------------------------------------
# The build


def render_legal(engine: Engine, site: dict, lang: str, md_path: Path,
                 final: bool) -> tuple[str, Page, str, list[str]]:
    """One privacy page: (html, page, note for the summary, warnings)."""
    out = LEGAL[lang][1]
    page = Page(out, lang, site)
    template = SRC / "templates" / "legal.html"
    page.sources.add(template)

    def ui(key: str) -> str:
        return engine.render(UI[lang][key], page, f"build_site.py UI[{lang}][{key}]")

    warnings: list[str] = []
    if md_path.is_file():
        page.sources.add(md_path)
        doc = Markdown({site["domain"], "www." + site["domain"]}, {"legal-toc-title"})
        source = md_path.read_text(encoding="utf-8")
        try:
            content = doc.convert(source)
        except BuildError as exc:
            raise BuildError(f"{rel(md_path)}: {exc}") from None
        former: dict[str, list[int]] = {}
        for line, name in former_names(shown_text(source)):
            lines = former.setdefault(name if "." not in name else name.lower(), [])
            if line not in lines:
                lines.append(line)
        warnings = [f"{rel(md_path)}: {w}" for w in doc.warnings]
        title_html = doc.title_html or ui("title")
        notice = "" if final else ui("draft_notice")
        toc = ""
        if len(doc.toc) >= 2:
            items = "\n".join(f'<li><a href="#{hid}">{esc(text)}</a></li>' for hid, text in doc.toc)
            toc = (f'<nav class="legal-toc" aria-labelledby="legal-toc-title">\n'
                   f'<h2 id="legal-toc-title">{ui("toc")}</h2>\n<ol>\n{items}\n</ol>\n</nav>')
        description = ui("description")
        marks = ", ".join(f"{content.count(m)} {m}" for m in DRAFT_MARKS if m in content)
        refused = []
        if final and marks:
            refused.append(f"{rel(md_path)}: --final-legal refused, the text still has {marks} "
                           "(see docs/legal/LEIA-ME.md)")
        if final and former:
            where = "; ".join(f'"{name}" on line{"s" if len(lines) > 1 else ""} '
                              f'{", ".join(map(str, lines))}' for name, lines in former.items())
            refused.append(f"{rel(md_path)}: --final-legal refused, the text still uses the app's "
                           f"former name: {where} (the app is {site['name']} now, at "
                           f"{site['domain']})")
        if refused:
            raise BuildError("\n".join(refused))
        note = f"{'final' if final else 'draft'} from {rel(md_path)}"
        left = [f"{marks} left"] if marks else []
        if former:
            count = len({line for lines in former.values() for line in lines})
            left.append(f"former name on {count} line{'s' if count > 1 else ''}")
        note += f" ({'; '.join(left)})" if left else ""
    else:
        title_html, toc = ui("title"), ""
        notice, content = ui("placeholder_notice"), ui("placeholder_body")
        description = ui("placeholder_description")
        note = f"placeholder ({rel(md_path)} not found)"
    title = plain(title_html)
    doc_title = title if site["name"].lower() in title.lower() else f"{title} · {site['name']}"
    page.legal = {
        "title": Raw(title_html),
        "doc_title": Raw(esc(doc_title)),
        "description": Raw(description),
        "notice": Raw(f'<p class="legal-notice">{notice}</p>' if notice else ""),
        "toc": Raw(toc),
        "content": Raw(content),
    }
    text = engine.render(template.read_text(encoding="utf-8"), page, rel(template))
    return text, page, note, warnings


def sitemap(site: dict, pages: dict[str, Page]) -> str:
    order = [out for out in PAGES if out in pages] + sorted(set(pages) - set(PAGES))
    lines = ['<?xml version="1.0" encoding="UTF-8"?>',
             '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
             'xmlns:xhtml="http://www.w3.org/1999/xhtml">']
    for out in order:
        if out == "404.html":
            continue
        page = pages[out]
        lines += ["  <url>", f"    <loc>{attr(page.values['url'])}</loc>",
                  f"    <lastmod>{page.lastmod()}</lastmod>"]
        pair = next((p for p in PAIRS if out in p), None)
        if pair and all(p in pages for p in pair):
            pt_url, en_url = page.values["pt_url"], page.values["en_url"]
            for hreflang, url in (("pt-PT", pt_url), ("en", en_url), ("x-default", pt_url)):
                lines.append(f'    <xhtml:link rel="alternate" hreflang="{hreflang}" '
                             f'href="{attr(url)}"/>')
        lines.append("  </url>")
    return "\n".join([*lines, "</urlset>"]) + "\n"


class Build:
    """Everything one build produces, in memory: output path -> text, plus a summary."""

    def __init__(self) -> None:
        self.files: dict[str, str] = {}
        self.pages: dict[str, Page] = {}
        self.notes: dict[str, str] = {}
        self.warnings: list[str] = []


def render_all(legal_dir: Path = LEGAL_DIR, final_legal: bool = False) -> Build:
    """Render every output without writing anything. Raises BuildError listing every problem."""
    site = load_site()
    engine = Engine(site)
    build, errors = Build(), []
    pages_dir = SRC / "pages"
    legal_outputs = {out: name for name, out in LEGAL.values()}
    for path in sorted(pages_dir.rglob("*")) if pages_dir.is_dir() else []:
        if not path.is_file() or path.name.startswith("."):
            continue
        out = path.relative_to(pages_dir).as_posix()
        if path.suffix != ".html":
            build.warnings.append(f"{rel(path)}: not an .html page, ignored")
            continue
        if out in legal_outputs:
            errors.append(f"{rel(path)}: {out} is built from docs/legal/{legal_outputs[out]}; "
                          "delete this file")
            continue
        text = path.read_text(encoding="utf-8")
        lang = HTML_LANG_RE.search(text)
        if not lang or "{" in lang.group(1):
            errors.append(f'{rel(path)}: no <html lang="..."> (it picks partials and per-language '
                          "values)")
            continue
        page = Page(out, lang.group(1), site)
        page.sources.add(path)
        try:
            build.files[out] = engine.render(text, page, rel(path))
        except BuildError as exc:
            errors.append(str(exc))
            continue
        build.pages[out], build.notes[out] = page, "page"
    for lang, (md_name, out) in LEGAL.items():
        try:
            text, page, note, warnings = render_legal(engine, site, lang, legal_dir / md_name,
                                                      final_legal)
        except BuildError as exc:
            errors.append(str(exc))
            continue
        build.files[out], build.pages[out], build.notes[out] = text, page, note
        build.warnings += warnings
    if errors:
        raise BuildError("\n".join(errors))
    build.files["sitemap.xml"] = sitemap(site, build.pages)
    build.files["robots.txt"] = f"User-agent: *\nAllow: /\n\nSitemap: {site['base_url']}/sitemap.xml\n"
    return build


def write(path: Path, text: str) -> bool:
    """Write text unless the file already holds it; True when the file changed."""
    if path.is_file() and path.read_text(encoding="utf-8") == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")
    return True


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build public/ from src/: the pages, the privacy policy, sitemap.xml and "
                    "robots.txt.")
    parser.add_argument("--final-legal", action="store_true",
                        help="the owner approved the privacy policy: drop the draft notice "
                             "(refused while it has draft marks or the app's former name)")
    parser.add_argument("--source-dir", type=Path, default=LEGAL_DIR,
                        help=argparse.SUPPRESS)  # tests: read the policy from another folder
    args = parser.parse_args(argv)
    try:
        build = render_all(args.source_dir.resolve(), args.final_legal)
    except BuildError as exc:
        print("build_site.py: the build stopped and nothing was written:", file=sys.stderr)
        for line in str(exc).splitlines():
            print(f"  {line}", file=sys.stderr)
        return 1
    changed = sum(write(PUBLIC / out, text) for out, text in build.files.items())
    print(f"Built {len(build.pages)} pages into public/ ({changed} of {len(build.files)} files "
          "changed):")
    for out in [o for o in PAGES if o in build.pages] + sorted(set(build.pages) - set(PAGES)):
        print(f"  {out:<18} {build.pages[out].lang:<6} {build.notes[out]}")
    print(f"  {'sitemap.xml':<18} {build.files['sitemap.xml'].count('<loc>')} URLs")
    print(f"  {'robots.txt':<18}")
    missing = [out for out in PAGES if out not in build.files]
    if missing:
        print("Not in src/pages yet: " + ", ".join(missing))
    stale = sorted(p.relative_to(PUBLIC).as_posix() for p in PUBLIC.rglob("*.html")
                   if p.relative_to(PUBLIC).as_posix() not in build.files)
    for out in stale:
        build.warnings.append(f"public/{out} has no source in src/pages; delete it if it is old")
    if args.final_legal and any(n.startswith("placeholder") for n in build.notes.values()):
        build.warnings.append("--final-legal changes nothing on a placeholder page")
    for warning in build.warnings:
        print(f"warning: {warning}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
