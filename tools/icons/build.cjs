// The game launcher and CurseForge avatar share the same source artwork.
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const sharp = require("sharp");
const {tga} = require("../hyjal_art/build.cjs");
const root = path.resolve(__dirname, "../..");
const check = process.argv.includes("--check");

function write(file, data) {
    const target = path.join(root, file);
    const same = fs.existsSync(target) && fs.readFileSync(target).equals(data);
    if (check) assert(same, "Stale " + file);
    else if (!same) fs.writeFileSync(target, data);
}

async function main() {
    const source = fs.readFileSync(path.join(__dirname, "LockIn.svg"));
    const raw = await sharp(source).resize(64, 64, {kernel: sharp.kernel.lanczos3})
        .ensureAlpha().raw().toBuffer();
    assert(raw[3] === 0 && raw[(32 * 64 + 32) * 4 + 3] === 255);
    const avatar = await sharp(source, {density: 450}).resize(400, 400).png().toBuffer();
    if (!check) fs.mkdirSync(path.join(root, "dist"), {recursive: true});
    write("LockIn/Media/UI/Minimap.tga", tga(raw, 64, 64));
    write("dist/LockIn-400.png", avatar);
    console.log((check ? "Verified" : "Built") + " Lock In! minimap icon and avatar.");
}
main().catch(error => { console.error(error); process.exitCode = 1; });
