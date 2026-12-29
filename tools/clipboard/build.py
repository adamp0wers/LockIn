"""Build and test the optional Windows helper without starting it or accessing the clipboard.

Run on Windows after building the versioned preview. Requires .NET Framework 4.8,
Node with sharp and Playwright, and an installed Edge (or EC_BROWSER).
"""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DIST = ROOT / "dist"
SOURCES = ("Program.cs", "MapWatcher.cs", "MarkedMap.cs", "Screenshot.cs")


def compiler():
    windows = Path(os.environ["WINDIR"])
    for framework in ("Framework64", "Framework"):
        path = windows / "Microsoft.NET" / framework / "v4.0.30319" / "csc.exe"
        if path.is_file():
            return path
    raise SystemExit("Install .NET Framework 4.8 with its C# compiler.")


def manifest_version():
    manifest = ROOT / "EncounterCoordinator" / "EncounterCoordinator.toc"
    text = manifest.read_text(encoding="utf-8")
    versions = re.findall(r"^## Version: ([0-9]+\.[0-9]+\.[0-9]+)$", text, re.MULTILINE)
    if len(versions) != 1:
        raise ValueError("Expected one major.minor.patch version in the addon's TOC.")
    return versions[0]


def package(archive, files):
    # An explicit allowlist keeps the test executable, fixtures and local paths out.
    with ZipFile(archive, "w") as output:
        for name, data in files.items():
            entry = ZipInfo("MapClipboard/" + name, date_time=(2026, 12, 28, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            output.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(archive) as result:
        if result.testzip() or result.namelist() != ["MapClipboard/" + name for name in files]:
            raise ValueError("Unexpected or damaged files in the Windows archive.")
        for name, data in files.items():
            if result.read("MapClipboard/" + name) != data:
                raise ValueError(f"Archive content changed for {name}.")


def main():
    version = manifest_version()
    prefix = f"EncounterCoordinator-{version}"
    preview = DIST / f"{prefix}-preview.html"
    if not preview.is_file():
        raise SystemExit(f"Build {preview.name} before packaging Map Clipboard.")
    csc = compiler()
    with tempfile.TemporaryDirectory(prefix="ec-map-clipboard-") as scratch:
        temp = Path(scratch)
        icon = temp / "StarGuide.ico"
        fixture = temp / "native.png"
        sample = temp / f"{prefix}-map.png"
        exe = temp / "MapClipboard.exe"
        tests = temp / "ClipboardTests.exe"
        archive = temp / f"{prefix}-MapClipboard-Windows.zip"
        metadata = temp / "AssemblyInfo.cs"
        metadata.write_text(
            'using System.Reflection;\n'
            '[assembly: AssemblyTitle("Map Clipboard")]\n'
            '[assembly: AssemblyProduct("Encounter Coordinator")]\n'
            f'[assembly: AssemblyVersion("{version}.0")]\n'
            f'[assembly: AssemblyFileVersion("{version}.0")]\n'
            f'[assembly: AssemblyInformationalVersion("{version}")]\n',
            encoding="ascii",
        )

        # Compile the exact source snapshot shipped in the ZIP.
        sources = [temp / name for name in SOURCES]
        for source in sources:
            shutil.copyfile(HERE / source.name, source)
        subprocess.run(["node", HERE / "icon.cjs", icon], cwd=ROOT, check=True)
        flags = [csc, "/nologo", "/langversion:5", "/warnaserror+", "/optimize+",
                 "/r:System.Drawing.dll", "/r:System.Windows.Forms.dll"]
        subprocess.run([*flags, "/target:winexe", f"/out:{exe}", f"/win32icon:{icon}",
                        *sources, metadata], cwd=temp, check=True)
        subprocess.run([*flags, "/target:exe", f"/out:{tests}",
                        "/main:EncounterCoordinator.ClipboardTools.ClipboardTests",
                        *sources, ROOT / "tests" / "clipboard.cs"], cwd=temp, check=True)

        # Use the preview's actual Lua map card and an in-process clipboard sink.
        subprocess.run(["node", ROOT / "tests" / "native_capture.cjs", fixture],
                       cwd=ROOT, check=True, env=dict(os.environ, EC_PREVIEW=str(preview)))
        subprocess.run([tests, fixture, sample], cwd=temp, check=True)
        package(archive, {
            exe.name: exe.read_bytes(),
            "README.txt": (HERE / "README.txt").read_bytes(),
            **{"source/" + path.name: path.read_bytes() for path in [*sources, metadata, icon]},
        })
        for asset in (sample, archive):
            shutil.copyfile(asset, DIST / asset.name)
            print(f"Built {asset.name} ({asset.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
