"""Read-only local packaging checks. This script never uploads anything."""

from pathlib import Path
import re
import struct
import sys
from zipfile import ZipFile

sys.dont_write_bytecode = True
import build
import loot_update

TITLE = "Lock In!"
NAME = build.NAME


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check(archive, avatar):
    review = loot_update.require_approval(build.ROOT)
    expected = build.addon_files()
    with ZipFile(archive) as package:
        entries = package.namelist()
        require(len(set(p.casefold() for p in entries)) == len(entries), "Duplicate file path")
        require(set(entries) == {NAME + "/" + p for p in expected},
                "Archive must contain only the current addon in one matching root folder")
        require(package.testzip() is None, "Archive integrity check failed")
        for item in expected:
            require(Path(item).suffix in {".toc", ".lua", ".xml", ".tga", ".txt"},
                    f"Unexpected file type in {item}")
            require(not item.startswith(("Media/Fonts/", "Media/Spells/")), f"Local-only asset {item}")
            require(package.read(NAME + "/" + item) == build.release_data(item), f"Stale copy of {item}")
        toc = package.read(NAME + "/" + NAME + ".toc").decode("utf-8")
        fields = dict(re.findall(r"^## (.+?): (.+)$", toc, re.MULTILINE))
        require(fields.get("Title") == TITLE and fields.get("Interface") == "16001",
                "Check the project title and Forever interface")
        require(fields.get("SavedVariablesPerCharacter") == "LockInDB",
                "Character settings key changed")
        art = fields["IconTexture"].replace("\\", "/").removeprefix("Interface/AddOns/")
        require(art == NAME + "/Media/UI/Minimap.tga" and art in entries, "Incorrect launcher artwork")
        require(package.read(NAME + "/FontConfig.lua").decode().strip().endswith("EC.useSegoeUI=false"),
                "Release must use the standard game font configuration")
        require(package.read(NAME + "/Media/Credits.txt").startswith(TITLE.encode()),
                "Review the bundled credits")
    logo = avatar.read_bytes()
    require(logo.startswith(b"\x89PNG\r\n\x1a\n") and logo[12:16] == b"IHDR"
            and struct.unpack_from(">II", logo, 16) == (400, 400), "Expected 400 × 400 PNG avatar")
    listing = build.ROOT / "docs" / "curseforge"
    require((listing / "LISTING.md").read_text(encoding="utf-8").splitlines()[0] == "# " + TITLE,
            "Listing title must match the project")
    require((listing / "CHANGELOG.md").read_text(encoding="utf-8").splitlines()[0] ==
            f"# {TITLE} {fields['Version']}", "Update the changelog for this version")
    print(f"PASS  {TITLE} {fields['Version']} · interface {fields['Interface']} · {len(entries)} files")
    print(f"PASS  Loot review {review}")
    print(f"PASS  {archive.name} · {archive.stat().st_size:,} bytes · correct root and TOC")
    print(f"PASS  {avatar.name} · 400 × 400 PNG · listing and changelog match")
    print("Local checks only. Review rights, license and in-game testing in docs/CURSEFORGE.md.")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so the release builder's assertions stay enabled.")
    text = (build.ADDON / build.MANIFEST).read_text(encoding="utf-8")
    version = re.search(r"^## Version: ([\d.]+)$", text, re.MULTILINE)[1]
    check(build.DEST / f"{NAME}-{version}-Forever.zip", build.DEST / f"{NAME}-400.png")
