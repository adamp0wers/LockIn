"""Compare observed loot with the installed addon without running any Lua or JavaScript."""

from __future__ import annotations

from collections import defaultdict
from dataclasses import asdict, astuple, replace
from datetime import date
import json
import re
import time
from http.client import HTTPException

from loot_sources import (
    BOSSES, LEAF, METHOD, SOURCES, UPGRADE, Item, Table, check, clean_name,
    fetch, icy_url, method_url, parse_icy, parse_method, parse_wowhead, positive, primary_url,
)

LUA = "LockIn/LootData.lua"
DOC = "docs/hyjal/LOOT.md"
CREDITS = "LockIn/Media/Credits.txt"
FILES = (LUA, DOC, CREDITS)
MONTHS = "January February March April May June July August September October November December".split()


def collect(get=fetch, delay=.6, emit=print):
    """Always fetch fresh pages in a real review. Missing pages stay explicit."""
    errors = []

    def load(url, parser, *args):
        emit(f"Reading {url}")
        try:
            return parser(get(url), *args)
        except (OSError, HTTPException, ValueError, TypeError, KeyError, IndexError, RecursionError) as exc:
            errors.append({"url": url, "reason": f"{type(exc).__name__} {str(exc)[:210]}"})
            emit(f"  Could not verify {errors[-1]['reason']}")
        finally:
            if delay:
                time.sleep(delay)

    primary, guides = {}, {}
    for source in SOURCES:
        table = load(primary_url(source), parse_wowhead, source)
        if table:
            primary[source] = table
    for boss in range(1, len(BOSSES)):
        items = load(icy_url(boss), parse_icy, boss)
        if items:
            guides[boss] = items
    method = load(METHOD, parse_method) or {}
    return primary, guides, method, errors


def read_lua(lua):
    """Only accept the explicit source(...) and item(...) data format."""
    tables, seen = {}, set()
    source = None
    for line in lua.splitlines():
        if line.startswith("source("):
            m = re.fullmatch(r"source\((\d+),(\d+|nil),(\d+|nil)\)(?: -- .*)?", line)
            check(m, "invalid source in LootData.lua")
            boss = int(m[1])
            if boss == 0:
                check(m[2] == m[3] == "nil", "expected shared quest source")
                source, sample = 0, None
            else:
                source, sample = int(m[2]), positive(int(m[3]), "local sample")
                check(source in SOURCES and SOURCES[source][0] == boss, f"wrong source for boss {boss}")
            check(source not in tables, f"repeated source {source}")
            tables[source] = Table(sample, {})
        elif line.startswith("item("):
            check(source is not None and line.endswith(")"), "item outside a loot table")
            # Lua nil and JSON null are the only difference in our literal arguments.
            args = re.sub(r'"(?:\\.|[^"\\])*"|(?<=,)nil(?=,|$)',
                          lambda m: "null" if m[0] == "nil" else m[0], line[5:-1])
            item = Item(*json.loads("[" + args + "]"))
            positive(item.id, "local item ID")
            clean_name(item.name)
            positive(item.icon, "local texture ID")
            check(item.id not in seen, f"duplicate local item {item.id}")
            seen.add(item.id)
            if item.count is not None:
                check(source and positive(item.count, "local count") <= tables[source].sample,
                      f"impossible local sample for {item.id}")
            tables[source].items[item.id] = item
        elif source is not None:
            check(not line.strip() or line.startswith("-- "), "unrecognized loot data line")
    check(set(tables) == set(SOURCES) | {0} and all(t.items for t in tables.values()),
          "incomplete local loot table")
    check(set(tables[0].items) == {LEAF}, "review shared quest handling")
    return tables


def render_lua(original, tables, day):
    old_header = original.split("\n-- Bandalar\n", 1)
    check(len(old_header) == 2, "missing loot header")
    header = substitute(r"(?m)^(-- WoW Forever [\d.]+, Hyjal Summit, ).+\.$",
                        lambda m: m[1] + day + ".", old_header[0])
    lines = [header.rstrip()]
    previous = None
    for source, (boss, name) in SOURCES.items():
        if boss != previous:
            lines.extend(("", "-- " + BOSSES[boss]))
        previous = boss
        table = tables[source]
        lines.append(f"source({boss},{source},{table.sample}) -- {name}")
        for item in table.items.values():
            values = astuple(item)
            if item.classes is None:
                values = values[:-1]
            args = ",".join("nil" if v is None else json.dumps(v, ensure_ascii=False) for v in values)
            lines.append("item(" + args + ")")
    # Quest eligibility cannot be inferred from boss or cache sample sizes.
    shared = original.split("\n-- Quest drop shared across Hyjal\n")
    check(len(shared) == 2, "missing shared quest block")
    result = "\n".join(lines) + "\n\n-- Quest drop shared across Hyjal\n" + shared[1]
    check(read_lua(result) == tables, "generated Lua failed the round-trip check")
    return result


def substitute(pattern, replacement, src):
    result, n = re.subn(pattern, replacement, src)
    check(n == 1, "expected a single matching documentation field: " + pattern)
    return result


def render_notes(original, tables, day):
    """Keep the source attribution, denominators and date in step with the Lua."""
    out, count, measured = [], 0, 0
    for boss in range(1, len(BOSSES)):
        refs, items = [], []
        for uid, (index, title) in SOURCES.items():
            if index == boss:
                table = tables[uid]
                refs.append(f"[{title}]({primary_url(uid)}) ({table.sample:,})")
                items.extend(table.items.values())
        observed = sum(i.count is not None for i in items)
        count += len(items)
        measured += observed
        out.append(f"| {boss:02} · {BOSSES[boss]} | {len(items)} | {observed} | "
                   f"{' and '.join(refs)} | [Icy Veins]({icy_url(boss)}) · [Method]({method_url(boss)}) |")
    doc = substitute(r"(?m)^(\*\*WoW Forever [\d.]+ · ).+\*\*$", lambda m: m[1] + day + "**", original)
    doc = substitute(r"(?m)^The 13 encounter tables cover .+$",
                     f"The 13 encounter tables cover {count} boss-specific items. Of these, {measured} have usable "
                     f"observations. One additional quest item can drop across the raid. The **Boss** filter includes "
                     f"it on each encounter. **Raid** lists it once, for a total of {count+1} distinct item IDs.", doc)
    return substitute(r"(?m)(?:^\| \d{2} · .+\n){13}", "\n".join(out) + "\n", doc)


def updates(originals, before, after, stamp):
    if before == after:
        return {}
    d = date.fromisoformat(stamp[:10])
    day = f"{d.day} {MONTHS[d.month - 1]} {d.year}"
    candidates = {
        LUA: render_lua(originals[LUA], after, day),
        DOC: render_notes(originals[DOC], after, day),
        CREDITS: substitute(r"(?m)^(\* WoW Forever [\d.]+, checked )[^.]+(\. The individual Wowhead)$",
                            lambda m: m[1] + day + m[2], originals[CREDITS]),
    }
    return {name: text for name, text in candidates.items() if text != originals[name]}


def value(item, sample):
    if item is None:
        return None
    return {**asdict(item), "sample": sample if item.count is not None else None}


def compare(local, primary, icy, method, errors):
    """Propose measured changes only. Never merge two sources or remove an item."""
    rows, sources, findings, known = [], [], [], []
    proposed = dict(local)
    owners = {uid: source for source, t in local.items() for uid in t.items}
    locations = defaultdict(list)
    for source, table in primary.items():
        for uid in table.items:
            locations[uid].append(source)

    def note(group, boss, uid, name, message):
        group.append(dict(boss=boss, id=uid, name=name, message=message))

    for source, (boss, label) in SOURCES.items():
        old, fresh = local[source], primary.get(source)
        info = dict(source=source, boss=boss, name=label, before=old.sample,
                    after=fresh.sample if fresh else None, items=len(old.items),
                    found=len(fresh.items) if fresh else None, held=False)
        sources.append(info)
        if not fresh:
            info["held"] = True
            for uid, item in old.items.items():
                rows.append(dict(source=source, boss=boss, id=uid, name=item.name, status="Unavailable",
                                 old=value(item, old.sample), new=None))
            continue

        # A missing item must not keep its old count against a new denominator.
        # Hold the entire affected table, including any other rate changes.
        if fresh.sample < old.sample:
            info["held"] = True
            note(findings, boss, None, label, "Sample shrank. Keep this source together until verified.")
        for uid, existing in old.items.items():
            incoming = fresh.items.get(uid)
            if not incoming:
                info["held"] = True
                note(findings, boss, uid, existing.name, "Missing from its source. No automatic removal.")
            elif existing.count and incoming.count is None:
                info["held"] = True
                note(findings, boss, uid, existing.name, "A previously measured drop has lost its count.")
        for uid, item in fresh.items.items():
            if uid == LEAF:
                continue
            if len(locations[uid]) > 1 or owners.get(uid, source) != source:
                info["held"] = True
                note(findings, boss, uid, item.name, "Conflicting sources. Check the assignment manually.")

        candidate = Table(fresh.sample, {})
        for uid in [*old.items, *sorted(fresh.items.keys() - old.items.keys() - {LEAF})]:
            prev, new = old.items.get(uid), fresh.items.get(uid)
            guide = icy.get(boss, {}).get(uid)
            if new:
                new = replace(new, icon=guide["icon"] if guide else None)
            status = "Same"
            if new is None:
                status = "Missing"
            else:
                issue = []
                if not new.kind or new.quality not in (2, 4, 5) or (new.slot is None and new.kind not in ("Book", "Mount")):
                    issue.append("Unrecognized item type, slot or quality.")
                if not guide:
                    issue.append("Icy Veins does not confirm this item on this boss.")
                else:
                    if guide["name"] != new.name:
                        if uid == 280603 and guide["name"] == "Gray Druid Moose Mount" and new.name == "Mossmane Groverunner":
                            note(known, boss, uid, new.name, "Icy Veins uses an older mount name. The item ID matches.")
                        else:
                            issue.append(f'Icy Veins calls it “{guide["name"]}”.')
                    if guide["quality"] != new.quality or guide["level"] not in (None, new.level):
                        issue.append("Icy Veins disagrees on level or quality.")
                if boss not in method:
                    if not prev:
                        issue.append("Method could not confirm the new drop.")
                elif uid not in method[boss]:
                    if uid == 278408 and boss == 12 and uid in method.get(11, {}):
                        note(known, boss, uid, new.name, "Method lists Council. Wowhead and Icy Veins place it in Dreambound Cache.")
                    else:
                        issue.append("Method omits this assignment.")
                elif method[boss][uid] != new.name:
                    issue.append(f'Method calls it “{method[boss][uid]}”.')
                if prev:
                    # Preserve curated metadata. Never rename or reclassify a live item silently.
                    differences = []
                    for field in ("name", "level", "quality", "kind", "slot", "classes", "icon"):
                        a, b = getattr(prev, field), getattr(new, field)
                        if a != b and (field != "icon" or b is not None):
                            differences.append(f"{field} {a} → {b}")
                    if differences:
                        issue.append("Local details retained. " + ", ".join(differences) + ".")
                    if prev.count and new.count and new.count < prev.count:
                        issue.append("Published count decreased. Check the change before approval.")
                    if prev.count != new.count or (new.count and old.sample != fresh.sample):
                        status = "Held" if info["held"] else "Updated"
                    candidate.items[uid] = replace(prev, count=new.count)
                else:
                    if new.count is None or uid == UPGRADE:
                        issue.append("Unmeasured listing or quest upgrade. Check before adding.")
                    if any(uid in ids and b != boss for guides in (icy, method) for b, ids in guides.items()):
                        issue.append("A guide also assigns this new item to a different encounter.")
                    if issue or info["held"]:
                        status = "Candidate"
                    else:
                        status = "New"
                        candidate.items[uid] = new
                if issue:
                    note(findings, boss, uid, new.name, " ".join(issue))
                if uid == 272403 and new.count is None:
                    note(known, boss, uid, new.name, "Wowhead still has no measured drop. The rate stays blank.")
            rows.append(dict(source=source, boss=boss, id=uid, name=(new or prev).name, status=status,
                             old=value(prev, old.sample), new=value(new, fresh.sample)))
        if not info["held"]:
            proposed[source] = candidate

    for provider, guides in (("Icy Veins", icy), ("Method", method)):
        for boss, items in guides.items():
            ids = [s for s, (b, _) in SOURCES.items() if b == boss]
            if not all(s in primary for s in ids):
                continue
            observed = {uid for s in ids for uid in primary[s].items}
            for uid in sorted(items.keys() - observed - {LEAF}):
                name = items[uid] if provider == "Method" else items[uid]["name"]
                if provider == "Method" and boss == 11 and uid == 278408 and 673725 in locations[uid]:
                    continue  # Already explained against the cache table.
                if provider == "Method" and boss == 12 and uid == UPGRADE:
                    note(known, boss, uid, name, "Method includes a later quest upgrade. Keep it outside direct boss loot.")
                else:
                    note(findings, boss, uid, name, f"{provider} lists this item here without a matching Wowhead row.")

    leaf = local[0].items[LEAF]
    rows.append(dict(source=0, boss=0, id=LEAF, name=leaf.name, status="Quest",
                     old=value(leaf, None), new=None))
    return proposed, dict(rows=rows, sources=sources, findings=findings, known=known, errors=errors,
                         wowhead=len(primary), icy=len(icy), method=len(method),
                         current=len(owners), proposed=sum(len(t.items) for t in proposed.values()))
