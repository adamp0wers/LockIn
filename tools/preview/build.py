"""Make a standalone offline demo with two copies of the actual release ZIP."""

import base64
import hashlib
import io
import json
from pathlib import Path
import re
import tarfile
from urllib.request import urlopen
from zipfile import ZipFile
import zlib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DIST = ROOT / "dist"
SOURCE = ROOT / "tools" / "hyjal" / "source"
# The first package supplies the compiled runtime. The others supply its notices.
PACKAGES = {
    "fengari-web": ("0.1.4", "f+W/Csx9VNyKttxYjZnk6290+Pcs7w7noDVhkuPEt0e51GWoD32vSNHFXhZYzTe8Ni/bhbk5VocNV1RBIgO5iA=="),
    "fengari": ("0.1.4", "6ujqUuiIYmcgkGz8MGAdERU57EIluGGPSUgGPTsco657EHa+srq0S3/YUl/r9kx1+D+d4rGfYObd+m8K22gB1g=="),
    "fengari-interop": ("0.1.2", "8iTvaByZVoi+lQJhHH9vC+c/Yaok9CwOqNQZN6JrVpjmWwW4dDkeblBXhnHC+BoI6eF4Cy5NKW3z6ICEjvgywQ=="),
    "sprintf-js": ("1.1.2", "VE0SOVEHCk7Qc8ulkWw3ntAzXuqf7S2lvwQaDLRnUeIEaKNQJzV6BwmLKhOqT61aGhfUMrXeaBk+oDGCzvhcug=="),
}


def runtime():
    notices = []
    for name, (version, digest) in PACKAGES.items():
        url = f"https://registry.npmjs.org/{name}/-/{name}-{version}.tgz"
        with urlopen(url, timeout=20) as response:
            archive = response.read()
        if base64.b64encode(hashlib.sha512(archive).digest()).decode() != digest:
            raise ValueError(f"Checksum mismatch for {name}")
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as package:
            notice = package.extractfile("package/LICENSE").read().decode()
            notices.append(name + "\n" + notice.strip())
            if name == "fengari-web":
                source = package.extractfile("package/dist/fengari-web.js").read().decode()
    # Use the equivalent static factory so local viewing needs no eval permission.
    source = source.replace('Function("return ()=>void 0;")', '(()=>()=>void 0)')
    return "/*\n" + "\n\n".join(notices) + "\n*/\n" + source


def read(path):
    return path.read_text(encoding="utf-8")


def release_path():
    toc = "EncounterCoordinator/EncounterCoordinator.toc"
    version = re.search(r"^## Version: ([\d.]+)$", read(ROOT / toc), re.MULTILINE)[1]
    return DIST / f"EncounterCoordinator-{version}-Forever.zip"


def art_files():
    """Map WoW texture names to the compact originals used to produce them."""
    index = json.loads(read(SOURCE / "asset-index.json"))
    marks = ["Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull"]
    for i in range(1, 14):
        yield f"Arenas/{i:02d}", f"{i:02d}.webp"
    for i, key in enumerate(marks, 1):
        yield f"Marks/{i}", index["raidIcons"][key]


def spell_textures():
    """Associate real spell records with the verified game FileDataIDs."""
    sources = json.loads(read(SOURCE / "spell-textures.json"))
    spells = json.loads(read(SOURCE / "spellIndex.json"))
    skip = {entry["name"] for entry in sources["sources"]["excludedRows"]}
    by_spell, ids = {}, sources["icons"]
    for entries in spells.values():
        for name, spec in entries.items():
            if name in skip:
                continue
            spell = re.fullmatch(r"spell=(\d+)", spec["target"])
            if not spell or spec["icon"] not in ids:
                raise ValueError(f"Unverified spell icon for {name}")
            by_spell[int(spell[1])] = ids[spec["icon"]]
    assert len(by_spell) == 98 and len(ids) == len(set(by_spell.values())) == 86
    return by_spell, ids


def media(path):
    """Embed the supplied WebP/PNG/JPEG assets and lossless game UI sprites."""
    images = {}
    mirrors = dict(art_files())
    # Match only the handoff's spell rows. The two phase/NPC rows are not spells.
    index = json.loads(read(SOURCE / "asset-index.json"))
    for icon, texture_id in spell_textures()[1].items():
        assert index["spellImages"][icon] == "assets/spells/" + icon + ".jpg"
        src = SOURCE / index["spellImages"][icon]
        images[f"spells/{texture_id}"] = "data:image/jpeg;base64," + base64.b64encode(src.read_bytes()).decode()
    mime = {".jpg": "jpeg", ".png": "png", ".webp": "webp"}
    with ZipFile(path) as z:
        for name in z.namelist():
            match = re.fullmatch(r"EncounterCoordinator/Media/([A-Za-z]+/[\w-]+)\.tga", name)
            if not match:
                continue
            key = match[1]
            texture = z.read(name)
            if texture != (ROOT / name).read_bytes():
                raise ValueError(f"Stale texture {name}. Run tools/build.py first.")
            if key.startswith("UI/"):
                # UI sprites come directly from the release, with no extra web copy.
                if texture[2] != 2 or texture[16] != 32 or texture[17] != 8:
                    raise ValueError(f"Expected uncompressed bottom-up BGRA texture {name}")
                raw, prefix = zlib.compress(texture, level=9), "tga:"
            else:
                arena = key.startswith("Arenas/")
                folder = ROOT / "tools/arenas/compiled" if arena else SOURCE
                original = (folder / mirrors.pop(key)).resolve()
                if (folder if arena else SOURCE / "assets").resolve() not in original.parents:
                    raise ValueError(f"Unexpected source {original}")
                raw = original.read_bytes()
                prefix = f"data:image/{mime[original.suffix]};base64,"
            images[key.lower()] = prefix + base64.b64encode(raw).decode()
    if mirrors:
        raise ValueError(f"Missing textures {sorted(mirrors)}")
    return images


def simulation(path=None):
    path = path or release_path()
    files = []
    with ZipFile(path) as z:
        for name in z.namelist():
            if name == "EncounterCoordinator/Bindings.xml" or re.fullmatch(
                    r"EncounterCoordinator/Media/(Credits\.txt|[A-Za-z]+/[\w-]+\.tga)", name):
                continue
            if not re.fullmatch(r"EncounterCoordinator/[A-Za-z_]+\.(lua|toc)", name):
                raise ValueError(f"Unexpected file {name}")
            source = z.read(name).decode()
            if source != read(ROOT / name):
                raise ValueError(f"Stale release for {name}. Run tools/build.py first.")
            if "]====]" in source:
                raise ValueError("Lua delimiter collision")
            files.append(f'["{name}"]=[====[{source}]====],')
    # Adapt the Lua 5.1 fixture's file reader to the embedded Lua 5.3 runtime.
    return "\n".join([
        "local files={", *files, "}",
        r'local io={lines=function(name) return assert(files[name]):gmatch("[^\r\n]+") end}',
        'local function loadfile(path) return files[path] and path end',
        'local function setfenv(path,env) return assert(load(files[path],"@"..path,"t",env)) end',
        "local World=(function()", read(ROOT / "tests/client.lua"), "end)()",
        "local spellTextures={" + ",".join(f"[{k}]={v}" for k,v in spell_textures()[0].items()) + "}",
        read(HERE / "bridge.lua"),
    ])


def assemble(path, js):
    source = simulation(path)
    if "</script" in js.lower():
        raise ValueError("Unexpected inline script boundary")
    template = read(HERE / "page.html")
    art = json.dumps(media(path), separators=(",", ":"))
    embedded = json.dumps(source).replace("</", r"<\/")
    template = template.replace("/*PORTRAIT_LINKS*/", read(HERE / "portraits.js"))
    template = template.replace("/*PORTRAIT_TABLE*/", read(ROOT / "tools/hyjal_art/source/portraits.json"))
    return template.replace("/*FENGARI_RUNTIME*/", js).replace(
        "/*LUA_BUNDLE*/", embedded).replace("/*WOW_MEDIA*/", art)


def main():
    path = release_path()
    html = assemble(path, runtime()).encode("utf-8")
    versioned = DIST / path.name.replace("-Forever.zip", "-preview.html")
    for dest in (versioned, DIST / "EncounterCoordinator-preview.html", DIST / "EncounterCoordinator-arena-preview.html",
                 DIST / "EncounterCoordinator-pickers.html"):
        dest.write_bytes(html)
        print(f"Built {dest} ({dest.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
