"""Public Hyjal loot sources. Read data only, never evaluate page scripts."""

from __future__ import annotations

import html
import json
import re
import time
from dataclasses import dataclass
from urllib.error import HTTPError, URLError
from urllib.parse import unquote, urlsplit
from urllib.request import Request, urlopen

BOSSES = (
    "Shared quest", "Bandalar", "Ancient of Decay", "Time-Lost Battalion",
    "Sylvestris Dusksong", "Old Gloomlurker", "Gharalis the Abyssal",
    "Kathris the Haunted", "Anara Chillwind", "Elder Minderel", "Tracker Stillwind",
    "Council of Thorns", "Nythus the Dreambound", "The Wild King",
)
SOURCES = {
    249790: (1, "Bandalar, Summit Guardian"), 250076: (2, "Ancient of Decay"),
    250081: (3, "Vaelorian"), 257638: (4, "Sylvestris Dusksong"),
    250070: (5, "Old Gloomlurker"), 250075: (6, "Gharalis the Abyssal"),
    250077: (7, "Kathris"), 249787: (8, "Anara Chillwind"),
    253861: (9, "Elder Minderel"), 250074: (10, "Tracker Stillwind"),
    250085: (11, "Mave Whisperwind"), 250083: (11, "Lady Starsong"),
    673725: (12, "Dreambound Cache"), 250079: (13, "Valdrus Blackthorne"),
}
CACHE = 673725
LEAF = 266436
UPGRADE = 266152
METHOD = ("https://www.method.gg/wow-forever/all-wow-forever-phase-1-raid-loot-"
          "hyjal-summit-the-barrow-deeps-and-onyxias-lair")
WOWHEAD = "https://www.wowhead.com/forever/"
LIMIT = 6 * 1024 * 1024

# These are Wowhead list-view numbers, including negative armor subclasses.
KINDS = {
    2: {0: "One-Handed Axe", 1: "Two-Handed Axe", 2: "Bow", 3: "Gun",
        4: "One-Handed Mace", 5: "Two-Handed Mace", 6: "Polearm",
        7: "One-Handed Sword", 8: "Two-Handed Sword", 10: "Staff",
        13: "Fist Weapon", 15: "Dagger", 16: "Thrown", 18: "Crossbow", 19: "Wand"},
    4: {-6: "Cloak", -5: "Off-hand Frill", -4: "Trinket", -3: "Amulet", -2: "Ring",
        1: "Cloth", 2: "Leather", 3: "Mail", 4: "Plate", 6: "Shield", 7: "Libram",
        8: "Idol", 9: "Totem"},
    9: {0: "Book"}, 12: {0: "Tier Token"}, 15: {5: "Mount"},
}
SLOTS = {0: None, 1: "Head", 2: "Neck", 3: "Shoulder", 5: "Chest", 6: "Waist",
         7: "Legs", 8: "Feet", 9: "Wrist", 10: "Hands", 11: "Finger", 12: "Trinket",
         13: "One-Hand", 14: "Off Hand", 15: "Ranged", 16: "Back", 17: "Two-Hand",
         21: "Main Hand", 22: "Off Hand", 23: "Held In Off-hand", 25: "Thrown", 28: "Relic"}
TOKEN_SLOTS = {7: "Shoulder", 10: "Feet", 13: "Chest"}
CLASSES = {1: "Warrior", 2: "Paladin", 4: "Hunter", 8: "Rogue", 16: "Priest",
           64: "Shaman", 128: "Mage", 256: "Warlock", 1024: "Druid"}


def slug(name):
    return name.lower().replace(",", "").replace(" ", "-")


def primary_url(source):
    kind = "object" if source == CACHE else "npc"
    return f"{WOWHEAD}{kind}={source}/{slug(SOURCES[source][1])}"


def icy_url(boss):
    return f"https://www.icy-veins.com/wow-forever/{slug(BOSSES[boss])}-boss-guide"


def method_url(boss):
    return METHOD + "#forever-raid-loot-hyjal-summit-1-" + slug(BOSSES[boss]) + "-heading"


def fetch(url):
    # Only the fixed, public catalog above is requested. No API tokens or cookies.
    req = Request(url.replace("=", "%3D"), headers={
        "User-Agent": "LockIn-Hyjal-Loot/1.0 (+https://github.com/adamp0wers/LockIn)",
        "Accept": "text/html", "Accept-Encoding": "identity",
    })
    for attempt in range(2):
        try:
            with urlopen(req, timeout=20) as response:
                dest = urlsplit(response.url)
                if (dest.scheme != "https" or dest.hostname != urlsplit(url).hostname
                        or response.status != 200 or response.headers.get_content_type() != "text/html"):
                    raise ValueError("unexpected response or redirect")
                data = response.read(LIMIT + 1)
                if len(data) > LIMIT:
                    raise ValueError("page exceeds size limit")
                return data.decode("utf-8")
        except HTTPError as exc:
            if attempt or exc.code not in {502, 503, 504}:
                raise
        except (URLError, TimeoutError, ConnectionError):
            if attempt:
                raise
        time.sleep(2)


def check(condition, message):
    if not condition:
        raise ValueError(message)


def positive(value, field):
    check(type(value) is int and 0 < value < 2**31, f"invalid {field}")
    return value


def clean_name(value):
    check(isinstance(value, str) and 0 < len(value) <= 140 and value == value.strip()
          and value.isprintable() and not any(c in value for c in "|<>"), "invalid item name")
    return value


@dataclass(frozen=True)
class Item:
    id: int
    name: str
    kind: str
    slot: str | None
    level: int
    quality: int
    icon: int | None
    count: int | None
    classes: str | None = None


@dataclass
class Table:
    sample: int | None
    items: dict[int, Item]


def canonical(page, expected):
    tag = re.search(r'<link\b(?=[^>]*\brel=["\x27]canonical["\x27])[^>]*\bhref=["\x27]([^"\x27]+)', page, re.I)
    check(tag and unquote(tag[1]).rstrip("/") == expected, f"wrong or missing canonical URL for {expected}")


def unique_pairs(pairs):
    fields = dict(pairs)
    check(len(fields) == len(pairs), "duplicate JSON key")
    return fields


def parse_wowhead(page, source):
    """Parse only the loot list and item metadata for Forever, game branch 16."""
    canonical(page, primary_url(source))
    tab = "contains" if source == CACHE else "drops"
    decoder = json.JSONDecoder(object_pairs_hook=unique_pairs)
    tables = []
    metadata = {}
    for match in re.finditer(r"WH\.Gatherer\.addData\(\s*3\s*,\s*16\s*,\s*", page):
        entries, _ = decoder.raw_decode(page, match.end())
        check(isinstance(entries, dict), "invalid item metadata")
        for key, entry in entries.items():
            check(key not in metadata or metadata[key] == entry, "conflicting metadata")
            metadata[key] = entry
    for section in re.split(r"\bnew\s+Listview\s*\(", page)[1:]:
        data = re.search(r"\bdata\s*:\s*(?=\[)", section[:4096])
        if not data:
            continue
        head = section[:data.start()]
        if not re.search(r"\bid\s*:\s*['\x22]" + tab + r"['\x22]", head):
            continue
        total = re.search(r"\b_totalCount\s*:\s*(\d+)\s*[,}]", head)
        check(total and re.search(r"\btemplate\s*:\s*['\x22]item['\x22]", head), "missing item sample")
        rows, stop = decoder.raw_decode(section, data.end())
        check(re.match(r"\s*}\s*\)", section[stop:]), "unexpected end of loot table")
        tables.append((positive(int(total[1]), "sample"), rows))
    check(len(tables) == 1, f"expected one {tab} table, found {len(tables)}")
    sample, rows = tables[0]
    check(isinstance(rows, list) and rows, "empty loot table")
    items = {}
    for row in rows:
        uid = positive(row["id"], "item ID")
        check(uid not in items, f"duplicate item {uid}")
        name = clean_name(row["name"])
        quality = positive(row["quality"], "quality")
        meta = metadata[str(uid)]
        check(name == meta["name_enus"] and quality == meta["quality"], f"item {uid} disagrees with metadata")
        count = row["count"]
        mode = row["modes"]["0"]
        check(type(count) is int and -1 <= count <= sample and type(mode["count"]) is int
              and mode["count"] == count and positive(mode["outof"], "mode sample") == sample
              and positive(row.get("outof", sample), "row sample") == sample,
              f"item {uid} has inconsistent counts or denominator")
        check(all(type(row[field]) is int for field in ("classs", "subclass", "slot")),
              f"item {uid} has invalid classification")
        kind = KINDS.get(row["classs"], {}).get(row["subclass"], "")
        slot = SLOTS.get(row["slot"])
        mask = row.get("reqclass", 0)
        check(type(mask) is int and 0 <= mask < 2**31, "invalid class restriction")
        classes = ", ".join(name for bit, name in CLASSES.items() if mask & bit) or None
        if kind == "Tier Token":
            slot = TOKEN_SLOTS.get(SOURCES[source][0])
            if not slot or not classes:
                kind = ""
        if row["slot"] not in SLOTS or (kind == "Tier Token" and mask & ~sum(CLASSES)):
            kind = ""
        # Wowhead uses -1 for an unmeasured listing. Never infer an observed zero.
        items[uid] = Item(uid, name, kind, slot, positive(row["level"], "item level"),
                          quality, None, count if count > 0 else None, classes)
    return Table(sample, items)


def text(fragment):
    return " ".join(html.unescape(re.sub("<[^>]*>", " ", fragment)).split())


def parse_icy(page, boss):
    canonical(page, icy_url(boss))
    matches = re.findall(r"<table\b[^>]*>(.*?)</table>", page, re.S | re.I)
    tables = [body for body in matches if "wowf/item/" in body and "Item Level" in body]
    check(len(tables) == 1, "missing or ambiguous Icy Veins loot table")
    items = {}
    for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", tables[0], re.S | re.I):
        if "<td" not in row:
            continue
        item = re.search(r'data-iv-tooltip="wowf/item/(\d+)"', row)
        icon = re.search(r"/icons/(\d+)\.webp", row)
        quality = re.search(r'\bspell_icon_span q(\d+)\b', row)
        cells = [text(x) for x in re.findall(r"<td\b[^>]*>(.*?)</td>", row, re.S)]
        check(item and icon and quality and len(cells) == 3, "unexpected Icy Veins row")
        uid = positive(int(item[1]), "guide item ID")
        check(uid not in items, f"duplicate guide ID {uid}")
        level = None if cells[2] == "-" else positive(int(cells[2]), "guide level")
        items[uid] = dict(name=clean_name(cells[0]), icon=positive(int(icon[1]), "icon"),
                          quality=positive(int(quality[1]), "guide quality"), level=level)
    check(items, "empty Icy Veins loot table")
    return items


def parse_method(page):
    canonical(page, METHOD)
    loot = {}
    for boss in range(1, len(BOSSES)):
        anchor = method_url(boss).split("#")[1]
        found = re.findall(r'<table\b[^>]*aria-labelledby="' + anchor + r'"[^>]*>(.*?)</table>', page, re.S)
        check(len(found) == 1, "missing Method table for " + BOSSES[boss])
        loot[boss] = {}
        for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", found[0], re.S | re.I):
            if not re.search(r"<td\b", row, re.I):
                continue
            links = re.findall(r'<a\b[^>]*href="https://www\.wowhead\.com/forever/item=(\d+)[^"]*"[^>]*>(.*?)</a>',
                               row, re.S)
            check(len(links) == 1, "unexpected Method row for " + BOSSES[boss])
            uid, name = links[0]
            uid = positive(int(uid), "Method item ID")
            check(uid not in loot[boss], f"duplicate Method item {uid}")
            loot[boss][uid] = clean_name(text(name))
        check(loot[boss], "empty Method table for " + BOSSES[boss])
    return loot
