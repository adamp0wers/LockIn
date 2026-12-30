"""Offline regression tests for the release review. No game, network or ZIP required."""

from dataclasses import replace
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import build
import curseforge_check
import loot_review as compare
import loot_sources as sites
import loot_update as updater

FIRST = 249790
GRASP = 278209
NEW = 9000001


def canonical(url):
    return f'<link rel="canonical" href="{url}">'


def wowhead(source=FIRST, count=5, copies=1, **fields):
    row = dict(id=GRASP, name="Test Fist", quality=4, level=70, classs=2, subclass=13, slot=13,
               count=count, modes={"0": {"count": count, "outof": 50}})
    row.update(fields)
    data = json.dumps([row] * copies)
    tab = "contains" if source == sites.CACHE else "drops"
    meta = json.dumps({str(GRASP): {"name_enus": "Test Fist", "quality": 4}})
    return (canonical(sites.primary_url(source)) + f"WH.Gatherer.addData(3, 16, {meta});"
            f"new Listview({{template:'item', id:'{tab}', _totalCount:50, data:{data}}});")


def icy(boss):
    return (canonical(sites.icy_url(boss)) + '<table><tr><th>Item Level</th></tr><tr><td>'
            f'<span class="spell_icon_span q4" data-iv-tooltip="wowf/item/{GRASP}">'
            '<img src="/icons/1234.webp">Test Fist</span></td><td>Weapon</td><td>70</td></tr></table>')


def method():
    page = canonical(sites.METHOD)
    for boss in range(1, len(sites.BOSSES)):
        anchor = sites.method_url(boss).split("#")[1]
        page += (f'<table aria-labelledby="{anchor}"><tr><td><a href="{sites.WOWHEAD}item={GRASP}">'
                 'Test Fist</a></td><td>Weapon</td></tr></table>')
    return page


class ParseTests(unittest.TestCase):
    def test_boss_and_chest_observations(self):
        for source in (FIRST, sites.CACHE):
            for count in (-1, 0, 5):
                with self.subTest(source=source, count=count):
                    table = sites.parse_wowhead(wowhead(source, count), source)
                    self.assertEqual(table.sample, 50)
                    self.assertEqual(table.items[GRASP].kind, "Fist Weapon")
                    self.assertEqual(table.items[GRASP].count, count if count > 0 else None)

    def test_reject_ambiguous_invalid_or_wrong_branch_data(self):
        page = wowhead()
        for invalid in (page.replace("/forever/", "/classic/"), page.replace("3, 16,", "3, 4,"),
                        page.replace("drops", "contains"), page + page, page[:-4],
                        page.replace('"count": 5', '"count": 5, "count": 5'),
                        page.replace("_totalCount:50", "_totalCount:51"), wowhead(copies=2),
                        wowhead(count=True), wowhead(count=51), wowhead(count=-2), wowhead(outof=0),
                        wowhead(modes={"0": {"count": 4, "outof": 50}}),
                        wowhead(name="|cFFFF0000Test"), wowhead(name="</script>")):
            with self.subTest(page=invalid[-180:]), self.assertRaises((ValueError, KeyError)):
                sites.parse_wowhead(invalid, FIRST)

    def test_guide_identity_and_complete_rows(self):
        self.assertEqual(sites.parse_icy(icy(1), 1)[GRASP]["icon"], 1234)
        self.assertEqual(sites.parse_method(method())[13][GRASP], "Test Fist")
        with self.assertRaises(ValueError):
            sites.parse_icy(icy(1), 2)
        with self.assertRaises(ValueError):
            sites.parse_icy(icy(1).replace("1234.webp", "bad.webp"), 1)
        with self.assertRaises(ValueError):
            sites.parse_method(method().replace("forever/item=", "classic/item=", 1))
        with self.assertRaises(ValueError):
            sites.parse_method(method().replace("the-wild-king-heading", "missing"))

    def test_one_failed_page_is_explicit_and_does_not_stop_other_checks(self):
        pages = {sites.primary_url(s): wowhead(s) for s in sites.SOURCES}
        pages.update({sites.icy_url(b): icy(b) for b in range(1, len(sites.BOSSES))})
        pages[sites.METHOD] = method()
        failed = sites.primary_url(FIRST)

        def get(url):
            if url == failed:
                raise TimeoutError("offline")
            return pages[url]

        primary, guides, secondary, errors = compare.collect(get, 0, lambda s: None)
        self.assertEqual((len(primary), len(guides), len(secondary)), (13, 13, 13))
        self.assertEqual([e["url"] for e in errors], [failed])


class Snapshot(unittest.TestCase):
    def setUp(self):
        self.local = updater.read_lua(updater.read(ROOT / updater.LUA))
        self.primary, self.icy, self.method = {}, {}, {}
        for source, (boss, _) in sites.SOURCES.items():
            table = self.local[source]
            self.primary[source] = sites.Table(table.sample, {})
            for item in table.items.values():
                self.observe(source, item)
        self.grasp = self.local[FIRST].items[GRASP]

    def observe(self, source, item):
        boss = sites.SOURCES[source][0]
        self.primary[source].items[item.id] = replace(item, icon=None)
        self.icy.setdefault(boss, {})[item.id] = dict(name=item.name, icon=item.icon,
                                                     quality=item.quality, level=item.level)
        self.method.setdefault(boss, {})[item.id] = item.name

    def result(self):
        return compare.compare(self.local, self.primary, self.icy, self.method, [])

    @staticmethod
    def row(report, uid):
        return next(row for row in report["rows"] if row["id"] == uid)


class ComparisonTests(Snapshot):
    def test_council_keeps_two_samples_and_quest_stays_separate(self):
        first, second = 250085, 250083
        self.primary[first].sample += 1
        leaf = self.local[0].items[sites.LEAF]
        self.primary[FIRST].items[sites.LEAF] = replace(leaf, count=1)
        proposal, report = self.result()
        self.assertEqual(proposal[second], self.local[second])
        self.assertEqual(proposal[0], self.local[0])
        self.assertNotIn(sites.LEAF, proposal[FIRST].items)
        self.assertEqual(self.row(report, sites.LEAF)["status"], "Quest")
        self.assertEqual({r["source"] for r in report["rows"] if r["status"] == "Updated"}, {first})

    def test_missing_shrinking_lost_or_conflicting_observation_holds_whole_source(self):
        for condition in ("missing", "shrinking", "unmeasured", "conflicting"):
            with self.subTest(condition=condition):
                self.setUp()
                first = self.primary[FIRST]
                first.sample += 1
                if condition == "missing":
                    first.items.pop(GRASP)
                elif condition == "shrinking":
                    first.sample -= 2
                elif condition == "unmeasured":
                    first.items[GRASP] = replace(self.grasp, count=None)
                else:
                    self.observe(250076, self.grasp)
                proposal, report = self.result()
                self.assertEqual(proposal, self.local)
                self.assertTrue(report["findings"])
                self.assertTrue(report["sources"][0]["held"])

    def test_new_drops_require_confirmation_supported_type_and_measured_count(self):
        for index, change in enumerate(("icy", "method", "kind", "count", "quality", "name", "level", "boss")):
            uid = NEW + index
            self.observe(FIRST, replace(self.grasp, id=uid))
            if change == "icy":
                self.icy[1].pop(uid)
            elif change == "method":
                self.method[1].pop(uid)
            elif change == "boss":
                self.method[4][uid] = self.grasp.name
            elif change in ("name", "level"):
                self.icy[1][uid][change] = "Mismatch"
            else:
                item = self.primary[FIRST].items[uid]
                self.primary[FIRST].items[uid] = replace(item, **{change: None})
        proposal, report = self.result()
        self.assertEqual(proposal, self.local)
        self.assertEqual(sum(r["status"] == "Candidate" for r in report["rows"]), 8)

    def test_first_measurement_and_known_exceptions(self):
        waist = 272403
        self.local[250076].items[waist] = replace(self.local[250076].items[waist], count=None)
        self.primary[250076].items[waist] = replace(self.primary[250076].items[waist], count=None)
        self.method[11][278408] = self.method[12].pop(278408)
        self.method[12][sites.UPGRADE] = "Bough of the World Tree"
        self.icy[13][280603]["name"] = "Gray Druid Moose Mount"
        proposal, report = self.result()
        self.assertEqual(proposal, self.local)
        self.assertEqual({x["id"] for x in report["known"]}, {waist, 278408, sites.UPGRADE, 280603})
        self.assertFalse(report["findings"])
        self.primary[250076].items[waist] = replace(self.primary[250076].items[waist], count=1)
        proposal, report = self.result()
        self.assertEqual(self.row(report, waist)["status"], "Updated")
        self.assertEqual(proposal[250076].items[waist].count, 1)
        self.assertNotIn(waist, {x["id"] for x in report["known"]})

    def test_guide_only_item_and_metadata_are_flagged_without_overwriting_names(self):
        self.method[1][NEW] = "Guide only"
        self.primary[FIRST].items[GRASP] = replace(self.grasp, name="New name", level=500, icon=None)
        proposal, report = self.result()
        self.assertEqual(proposal, self.local)
        self.assertEqual({x["id"] for x in report["findings"]}, {NEW, GRASP})


class ReleaseTests(Snapshot):
    def setUp(self):
        super().setUp()
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.folder = self.root / updater.REVIEW
        for name in (*updater.FILES, updater.TOC, "dist/LockIn-400.png"):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, target)
        self.originals = self.contents()

    def contents(self):
        return {name: (self.root / name).read_bytes() for name in updater.FILES}

    def review(self, errors=None):
        result = self.primary, self.icy, self.method, errors or []
        with patch.object(updater, "collect", return_value=result):
            return updater.review(self.root)

    def test_empty_review_still_needs_an_explicit_decision(self):
        code, report = self.review()
        self.assertFalse(report["files"])
        self.assertEqual(report["patch"], "")
        self.assertIn("No loot changes", updater.read(self.folder / "review.html"))
        with self.assertRaisesRegex(SystemExit, "pending"):
            updater.require_approval(self.root)
        self.assertEqual(updater.approve(code, root=self.root), [])
        self.assertEqual(updater.require_approval(self.root), code)
        self.assertEqual(self.contents(), self.originals)

    def test_exact_diff_applied_once_and_rereview_is_idempotent(self):
        self.primary[FIRST].sample += 5
        self.observe(FIRST, replace(self.grasp, count=self.grasp.count + 1))
        self.observe(FIRST, replace(self.grasp, id=NEW, name='Test "Quoted" Fist', count=2))
        code, report = self.review()
        self.assertEqual(self.contents(), self.originals)
        self.assertEqual(report["proposed"], report["current"] + 1)
        self.assertIn(str(NEW), report["patch"])
        self.assertEqual(updater.read(self.folder / "changes.diff"), report["patch"])
        self.assertIn("Loot changes to review", updater.read(self.folder / "review.html"))
        self.assertEqual(set(updater.approve(code, root=self.root)), set(report["files"]))
        self.assertEqual(updater.require_approval(self.root), code)
        for name, content in report["files"].items():
            self.assertEqual(updater.read(self.root / name), content)
        updated = updater.read_lua(updater.read(self.root / updater.LUA))
        self.assertEqual(updated[FIRST].items[NEW].name, 'Test "Quoted" Fist')
        self.assertEqual(updated[FIRST].items[GRASP].count, self.grasp.count + 1)
        self.assertEqual(updated[0], self.local[0])
        with self.assertRaises(ValueError):
            updater.approve(code, root=self.root)
        new_code, second = self.review()
        self.assertFalse(second["patch"])
        with self.assertRaisesRegex(ValueError, "ID"):
            updater.approve(code, root=self.root)
        self.assertNotEqual(new_code, code)

    def test_incomplete_review_only_allows_explicit_keep(self):
        self.primary[FIRST].sample += 100
        del self.primary[250076]
        code, report = self.review([dict(url=sites.primary_url(250076), reason="Timeout <script>bad()</script>")])
        self.assertTrue(report["files"])
        page = updater.read(self.folder / "review.html")
        self.assertIn("Incomplete source check", page)
        self.assertNotIn("<script>bad()", page)
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            updater.approve(code, root=self.root)
        self.assertEqual(updater.approve(code, keep=True, root=self.root), [])
        self.assertEqual(updater.require_approval(self.root), code)
        self.assertEqual(self.contents(), self.originals)

    def test_report_file_edits_or_new_local_changes_invalidate_approval(self):
        code, _ = self.review()
        for name in ("review.html", "review.json", "changes.diff"):
            path = self.folder / name
            data = path.read_bytes()
            path.write_bytes(data + b" ")
            with self.subTest(name=name), self.assertRaises(ValueError):
                updater.approve(code, root=self.root)
            path.write_bytes(data)
        path = self.root / compare.DOC
        path.write_bytes(self.originals[compare.DOC] + b"\n")
        with self.assertRaisesRegex(ValueError, "changed after review"):
            updater.approve(code, root=self.root)
        path.write_bytes(self.originals[compare.DOC])
        updater.approve(code, root=self.root)
        for name in updater.FILES:
            path = self.root / name
            path.write_bytes(self.originals[name] + b"\n")
            with self.subTest(name=name), self.assertRaisesRegex(SystemExit, "changed after approval"):
                updater.require_approval(self.root)
            path.write_bytes(self.originals[name])
        toc = self.root / updater.TOC
        toc.write_text(updater.read(toc).replace("## Version: ", "## Version: 9."), encoding="utf-8")
        with self.assertRaisesRegex(SystemExit, "Version changed"):
            updater.require_approval(self.root)

    def test_interrupted_refresh_cancels_previous_approval(self):
        code, _ = self.review()
        updater.approve(code, root=self.root)
        with patch.object(updater, "collect", side_effect=KeyboardInterrupt), self.assertRaises(KeyboardInterrupt):
            updater.review(self.root)
        with self.assertRaisesRegex(SystemExit, "collecting"):
            updater.require_approval(self.root)

    def test_write_failure_rolls_back_partial_application(self):
        self.primary[FIRST].sample += 5
        code, _ = self.review()
        write = updater.atomic

        def fail_doc(path, text):
            if path == self.root / compare.DOC:
                raise OSError("test failure")
            write(path, text)

        with patch.object(updater, "atomic", side_effect=fail_doc), self.assertRaisesRegex(OSError, "test failure"):
            updater.approve(code, root=self.root)
        self.assertEqual(self.contents(), self.originals)
        with self.assertRaisesRegex(SystemExit, "pending"):
            updater.require_approval(self.root)

    def test_builder_and_curseforge_check_stop_before_zip_access(self):
        with (patch.object(build, "ROOT", self.root), patch.object(build.os, "chdir"),
              patch.object(build, "addon_files", side_effect=AssertionError("Reached package inputs"))):
            for state in ("missing", "pending"):
                with self.subTest(state=state), self.assertRaisesRegex(SystemExit, state):
                    build.main()
                with self.subTest(state=state), self.assertRaisesRegex(SystemExit, state):
                    curseforge_check.check(None, None)
                if state == "missing":
                    self.review()
            self.assertFalse(list(self.root.rglob("*.zip")))


if __name__ == "__main__":
    unittest.main()
