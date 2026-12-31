"""Review a Lock In! export and optionally make its saved phases the starter maps.

    python tools/raid_defaults.py setup.txt
    python tools/raid_defaults.py setup.txt --apply

The first command is read-only. Both run the addon's real parser and saved-only
filter with an offline Lua 5.1 client. No text from the file is executed.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "LockIn" / "DefaultSetup.lua"

# The Lua source is constant. Input is passed as a string argument.
REVIEW = r"""
local root,text=...
EC_ROOT=root.."/LockIn"
local World=dofile(root.."/tests/client.lua")
local w=World.new(1,"SOLO")
local c=w:add(1,{welcomed=true})
local EC,app=c.EC,c.app
local S,H=EC.RaidSetup,EC.Hyjal
local db,source=S.parse(text)
if not db then return nil,source end
local code,problem=S.forDefaults(app,db)
if not code then return nil,problem end
local defaults,info=S.parse(code)
if not defaults then return nil,info end
if S.forDefaults(app,defaults)~=code then return nil,"The saved-only template could not round trip." end

local lines,people={},{}
lines[1]=string.format("Bosses %d  |  Layouts %d  |  Saved phases %d  |  Custom warnings %d",
    info.bosses,info.layouts,info.saved,info.warnings)
lines[2]=string.format("Phases without a checkpoint %d  |  Saved phases with newer drafts %d",
    source.phases-source.saved,source.different)
lines[3]="Only saved phases, their assignments and warning overrides become defaults."
for i,encounter in ipairs(H.encounters) do
    for v=0,H.roomPlans[i].small and 1 or 0 do
        local small=v==1
        local p=app:raidPlan(defaults,i,small)
        local labels={}
        for j,id in ipairs(p.phaseIds) do
            local k=S.phaseKey(app:mapKey(i,small),id)
            if defaults.baselines[k] then
                labels[#labels+1]=p.phaseNames[j]
                for _,marker in ipairs(p.pages[j].tokens) do
                    if marker.kind=="p" then people[marker.name]=true end
                end
            end
        end
        local label=encounter.n..(small and " (alternate)" or "")
        local start=H.roomPlans[i].small and defaults.variants[i]==small and " [selected]" or ""
        local detail=#labels>0 and table.concat(labels,", ") or "original starting positions"
        lines[#lines+1]=string.format("%02d  %s%s  -  %s",i,label,start,detail)
    end
    if defaults.warnings[i] then lines[#lines+1]="    Warning  -  "..defaults.warnings[i] end
end
local names={}
for name in pairs(people) do names[#names+1]=name end
table.sort(names)
if #names>0 then
    lines[#lines+1]="Named player assignments will be public  -  "..table.concat(names,", ")
end
lines[#lines+1]="Review free-text labels and warnings for personal details before publishing."
return code,table.concat(lines,"\n")
"""


def compile_setup(text: str, root: Path = ROOT) -> tuple[str, str]:
    try:
        from lupa.lua51 import LuaRuntime
    except ImportError as exc:
        raise RuntimeError("This tool needs the project's Lua 5.1 test dependency, lupa.") from exc
    runtime = LuaRuntime(unpack_returned_tuples=True)
    code, report = runtime.execute(REVIEW, root.as_posix(), text)
    if code is None:
        raise ValueError(report)
    return code, report


def module(code: str) -> str:
    if not re.fullmatch(r"LOCKIN1-[0-9a-f]{8}-[A-Za-z0-9_-]+", code):
        raise ValueError("Unexpected setup format.")
    # A single Lua string constant would produce an unreadable diff.
    lines = [
        "local _,EC=...",
        "-- Generated with tools/raid_defaults.py from reviewed saved phases.",
        "EC.DefaultSetup=table.concat({",
    ]
    lines.extend('    "' + code[i:i + 108] + '",' for i in range(0, len(code), 108))
    return "\n".join([*lines, "})", ""])


def write_module(code: str, target: Path) -> None:
    content = module(code).encode("ascii")
    if target.is_symlink():
        raise ValueError("Refusing to replace a linked defaults file.")
    if target.exists() and target.read_bytes() == content:
        return
    with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".tmp", delete=False) as out:
        temporary = Path(out.name)
        out.write(content)
    try:
        temporary.replace(target)
    finally:
        temporary.unlink(missing_ok=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path, help="UTF-8 text file containing the full LOCKIN1- export")
    parser.add_argument("--apply", action="store_true", help="replace only LockIn/DefaultSetup.lua")
    args = parser.parse_args()
    try:
        if args.file.stat().st_size > 2300003:
            raise ValueError("The export file is too large.")
        text = args.file.read_text(encoding="utf-8-sig")
        code, report = compile_setup(text)
        print(report)
        if args.apply:
            write_module(code, TARGET)
            print("Updated LockIn/DefaultSetup.lua. Run python tools/build.py --test before packaging.")
        else:
            print("Review only. No files changed.")
    except (OSError, RuntimeError, ValueError) as exc:
        print(f"Setup rejected. {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
