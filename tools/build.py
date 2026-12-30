"""Package the manifest, bindings, runtime Lua, textures and credits. Test that ZIP."""

import argparse
from pathlib import Path
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

import loot_update

ROOT = Path(__file__).resolve().parents[1]
NAME = "LockIn"
ADDON = ROOT / NAME
MANIFEST = NAME + ".toc"
BINDINGS = "Bindings.xml"
DEST = ROOT / "dist"
EDITOR_ICONS = """
Adds Ready ReadyGlint HeaderWash SideWash BossLine BossCrest BossChevron Arrow ArrowActive Baseline Clear Close Compass Copy CopyDark Down Enemy Erase EraseActive
Button ButtonHot ButtonActive ButtonGold ButtonGoldHot ButtonStop ButtonStopHot Eye
EraseSelection GuideDPS GuideHealer GuideTank Handle Head Healer Map DPS Minimap
Move MoveActive Next Pin PortraitRing Prev Redo Right Selection Tank Undo
More Broadcast Stop ZoomIn ZoomOut Team Collapse Expand UndoSmall
Phase PhaseHot PhaseActive PhaseIndex WindowRim LoadLayout CopyNext CopyMap RangeFill RangeZone RangePulse RangePool
PickerSearch PickerGallery PickerList PickerSpotlight PickerRaid PickerCheck PickerShade
RedoSmall FlagStack Crosshair Settings Pencil Versions ScreenBoth ScreenLeader ScreenMember UnitDot
""".split()


def media_files():
    index_path = ROOT / "tools/hyjal/source/asset-index.json"
    # These simulator-only files never ship. A source checkout can build
    # the game archive without access to the private reference mirror.
    if index_path.is_file():
        spell_names = json.loads(index_path.read_text(encoding="utf-8"))["spellImages"]
    else:
        spell_names = {p.stem for p in (ADDON / "Media" / "Spells").glob("*.tga")}
        if len(spell_names) != 88:
            raise ValueError("Incomplete simulator spell set")
    expected = {
        *(f"Media/Arenas/{i:02d}.tga" for i in range(1, 14)),
        *(f"Media/Marks/{i}.tga" for i in range(1, 9)),
        *(f"Media/Spells/{icon}.tga" for icon in spell_names),
        *(f"Media/UI/{key}.tga" for key in EDITOR_ICONS),
        *(f"Media/UI/Emote{i:02d}.tga" for i in range(1,11)),
    }
    textures = set()
    for path in (ADDON / "Media").rglob("*.tga"):
        name = path.relative_to(ADDON).as_posix()
        if (not re.fullmatch(r"Media/(Arenas|Marks|Spells|UI)/[A-Za-z0-9_-]+\.tga", name)
                or path.is_symlink() or ADDON.resolve() not in path.resolve().parents):
            raise ValueError(f"Invalid media path: {name}")
        textures.add(name)
    if textures != expected:
        raise ValueError(f"Missing or stale textures: {sorted(textures ^ expected)}")
    # The in-game guide gets its textures from the client. The original
    # supplied icons are useful to the simulator only.
    return ["Media/Credits.txt", *sorted(k for k in textures if not k.startswith("Media/Spells/"))]


def release_data(name):
    path = ADDON / name
    if path.is_symlink() or ADDON.resolve() not in path.resolve().parents:
        raise ValueError(f"Invalid source path: {name}")
    if not name.endswith(".tga"):
        data = path.read_text(encoding="utf-8").encode("utf-8")
        assert b"\x00" not in data and not data.startswith(b"\xef\xbb\xbf")
        return data
    # This project writes uncompressed bottom-up RGB and RGBA TGA textures.
    # Never normalize line endings in these binary files.
    data = path.read_bytes()
    ident, palette, mode, w, h, depth, flags = struct.unpack_from("<BBB9xHHBB", data)
    if ((ident, palette, mode) != (0, 0, 2) or (depth, flags) not in {(24, 0), (32, 8)}
            or not all(0 < n <= 1024 and n & (n - 1) == 0 for n in (w, h))
            or len(data) != 18 + w * h * (depth // 8)):
        raise ValueError(f"Invalid TGA header or size: {name}")
    if name.startswith("Media/Arenas/") and (w, h) != (1024, 1024):
        raise ValueError(f"Invalid map dimensions: {name}")
    return data


def addon_files():
    text = (ADDON / MANIFEST).read_text(encoding="utf-8")
    assert "## Interface: 16001" in text
    assert "## Title: Lock In!\n" in text
    assert "## X-Curse-Project-ID: 1917139\n" in text
    assert "## SavedVariablesPerCharacter: LockInDB" in text
    assert r"## IconTexture: Interface\AddOns\LockIn\Media\UI\Minimap.tga" in text
    version = re.search(r"^## Version: ([\d.]+)$", text, re.MULTILINE)[1]
    assert f'version="{version}"' in (ADDON / "Main.lua").read_text(encoding="utf-8")
    files = [line.strip() for line in text.splitlines() if line.strip() and not line.startswith("#")]
    assert len(files) == len(set(files)) and files[-4:] == ["Main.lua", "Plans.lua", "Handoff.lua", "Launcher.lua"]
    assert all(re.fullmatch(r"[A-Za-z0-9_]+\.lua", name) for name in files)
    assert set(files) == {path.name for path in ADDON.glob("*.lua")}
    # WoW discovers Bindings.xml separately, so it doesn't appear in the TOC.
    root = ET.fromstring(release_data(BINDINGS))
    children = [child for child in root if child.tag.rsplit("}", 1)[-1] == "Binding"]
    keys = [entry.get("name", "").strip() for entry in children]
    if (root.tag.rsplit("}", 1)[-1] != "Bindings" or not keys
            or len(children) != len(root) or len(keys) != len(set(keys)) or not all(keys)):
        raise ValueError("Invalid or duplicate binding in Bindings.xml")
    launcher = (ADDON / "Launcher.lua").read_text(encoding="utf-8")
    for key, binding in zip(keys, children):
        action = (binding.text or "").strip()
        if (f"BINDING_NAME_{key}" not in launcher or not re.fullmatch(r"LockIn_\w+\(\)", action)
                or action[:-2] not in launcher):
            raise ValueError(f"Missing or invalid action for {key}")
    return [MANIFEST, BINDINGS, *files, *media_files()]


def run_tests(unpacked):
    code = 'EC_ROOT = "' + unpacked.as_posix().replace('"', r'\"') + '"\ndofile("tests/run.lua")'
    try:
        from lupa.lua51 import LuaRuntime
    except ImportError:
        lua = shutil.which("lua5.1") or shutil.which("lua")
        if not lua:
            raise SystemExit("Tests require Lua 5.1 on PATH or the Python package lupa.")
        subprocess.run([lua, "-e", 'assert(_VERSION=="Lua 5.1")\n' + code], check=True)
    else:
        LuaRuntime().execute(code)


def main(test_only=False):
    if not __debug__:
        raise SystemExit("Run without -O so release checks stay enabled.")
    os.chdir(ROOT)
    if test_only:
        for name in addon_files():
            release_data(name)
        run_tests(ADDON)
        print("Source checks passed. No ZIP created.")
        return
    review = loot_update.require_approval(ROOT)
    print(f"Approved loot review {review}")
    names = addon_files()
    manifest = (ADDON / MANIFEST).read_text(encoding="utf-8")
    version = re.search(r"^## Version: ([\d.]+)$", manifest, re.MULTILINE)[1]
    archive = NAME + "-" + version + "-Forever.zip"
    with tempfile.TemporaryDirectory(prefix="lockin-release-") as scratch:
        temp = Path(scratch)
        with ZipFile(temp / archive, "w", compression=ZIP_DEFLATED) as z:
            for name in names:
                entry = ZipInfo(NAME + "/" + name, date_time=(2026, 12, 28, 0, 0, 0))
                entry.create_system = 3
                entry.external_attr = 0o100644 << 16
                data = release_data(name)
                z.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
        with ZipFile(temp / archive) as z:
            assert z.testzip() is None
            assert z.namelist() == [NAME + "/" + n for n in names]
            z.extractall(temp)
        run_tests(temp / NAME)
        if loot_update.require_approval(ROOT) != review:
            raise SystemExit("Loot review changed during testing. Rebuild the reviewed package.")
        DEST.mkdir(exist_ok=True)
        shutil.copyfile(temp / archive, DEST / archive)
        assert (DEST / archive).read_bytes() == (temp / archive).read_bytes()
        print(f"Verified {DEST / archive} ({(DEST / archive).stat().st_size:,} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--test", action="store_true", help="Test local sources without a ZIP or approval")
    main(test_only=parser.parse_args().test)
