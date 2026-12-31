"""Exercise defaults generation in a disposable checkout. Never edit live defaults."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import raid_defaults


class DefaultTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for folder in ("tests", "tools", "LockIn"):
            (self.root / folder).mkdir()
        for name in ("tests/client.lua", "tools/raid_defaults.py", "LockIn/LockIn.toc"):
            shutil.copyfile(ROOT / name, self.root / name)
        for path in (ROOT / "LockIn").glob("*.lua"):
            shutil.copyfile(path, self.root / "LockIn" / path.name)
        self.target = self.root / "LockIn" / "DefaultSetup.lua"
        self.initial = self.target.read_bytes()
        self.input = self.root / "test export.txt"

    def lua(self, source):
        runtime = LuaRuntime(unpack_returned_tuples=True)
        return runtime.execute(
            'local root=... EC_ROOT=root.."/LockIn" '
            'local World=dofile(root.."/tests/client.lua") '
            'local w=World.new(1,"SOLO")\n' + source, self.root.as_posix())

    def command(self, *args):
        return subprocess.run([sys.executable, "-B", "-X", "utf8", str(self.root / "tools/raid_defaults.py"),
                               str(self.input), *args], cwd=self.root, text=True,
                              encoding="utf-8", capture_output=True, check=False)

    def test_round_trip_a_reviewed_template(self):
        code = self.lua("""
            local c=w:add(1,{welcomed=true})
            local a=c.app
            a.db.notes[1]="Private note"
            a.db.warnings={[1]="Attach star and spread"}
            a:selectBoss(1)
            a:renamePhase("First save")
            a:edit(function(_,p)
                p.tokens[2]={kind="p",x=113,y=211,name="Arden Vale",class=1}
            end)
            assert(a:saveBaseline())
            a:renamePhase("Unpublished")
            a:edit(function(_,p) p.tokens[2].name="Draft Player" end)
            assert(a:addPhase("Unsaved only"))
            return assert(c.EC.RaidSetup.export(a))
        """)
        self.input.write_text(code[:105] + "\r\n" + code[105:], encoding="utf-8-sig")
        result = self.command()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Review only", result.stdout)
        self.assertIn("Arden Vale", result.stdout)
        self.assertIn("Attach star and spread", result.stdout)
        self.assertIn("First save", result.stdout)
        for private in ("Private note", "Draft Player", "Unpublished", "Unsaved only"):
            self.assertNotIn(private, result.stdout)
        self.assertEqual(self.target.read_bytes(), self.initial)
        result = self.command("--apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        generated = self.target.read_bytes()
        self.assertNotEqual(generated, self.initial)
        self.lua("""
            local c=w:add(1)
            local a=c.app
            assert(a.db.warnings[1]=="Attach star and spread" and not a.db.notes[1])
            a:selectBoss(1)
            assert(#a.plan.phaseNames==1 and a.plan.phaseNames[1]=="First save")
            assert(a.plan.pages[1].tokens[2].name=="Arden Vale" and a:hasBaseline())
            local incoming=assert(c.EC.RaidSetup.parse(c.EC.DefaultSetup))
            assert(c.EC.RaidSetup.forDefaults(a,incoming)==c.EC.DefaultSetup)
            local old=w:add(1,{notes={"Keep me"}})
            assert(old.app.db.notes[1]=="Keep me" and not next(old.app.db.hyjal))
            a:renamePhase("My own draft")
            local again=w:add(1,a.db)
            assert(again.app.plan.phaseNames[1]=="My own draft")
        """)
        self.assertEqual(self.command("--apply").returncode, 0)
        self.assertEqual(self.target.read_bytes(), generated)

    def test_invalid_input_cannot_replace_the_module_or_run_code(self):
        for value in ('error("executed")', "LOCKIN1-00000000-invalid", "LOCKIN2-arbitrary"):
            self.input.write_text(value, encoding="utf-8")
            result = self.command("--apply")
            self.assertEqual(result.returncode, 1)
            self.assertIn("Setup rejected", result.stderr)
            self.assertNotIn("executed", result.stderr)
            self.assertEqual(self.target.read_bytes(), self.initial)
        with self.assertRaises(ValueError):
            raid_defaults.module('LOCKIN1-00000000-abc" .. error("unsafe")')


if __name__ == "__main__":
    unittest.main()
