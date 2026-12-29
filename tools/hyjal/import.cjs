#!/usr/bin/env node
// Import the supplied guide data and icons alongside our own boss arenas.
// The guide's scripts and generated page aren't run or packaged.
// Rebuild from the local mirror with
//   node tools/hyjal/import.cjs
// Pass a source handoff ZIP to refresh the mirror, or --check to compare.

"use strict";
const fs = require("node:fs/promises");
const path = require("node:path");
const assert = require("node:assert/strict");
const sharp = require("sharp");

const addon = path.resolve(__dirname, "../../EncounterCoordinator");
const source = path.join(__dirname, "source");
const json = ["encounters", "roomPlans", "spellIndex", "asset-index"];
const marks = ["Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull"];
const wings = ["The Rootspire", "Verdant Labyrinth", "Undergrove", "Southern Peaks", "Final ascent"];

function media(index, encounters) {
    const files = [];
    function add(original, target, type) {
        assert.match(original, /^assets\/(arenas|markers|spells)\/[a-z0-9_-]+\.(webp|png|jpg)$/);
        files.push({ original, target: "Media/" + target + ".tga", type });
    }
    const { arena } = index.gameAssets;
    assert.equal(arena.length, encounters.length);
    arena.forEach((file, i) => {
        const n = String(i + 1).padStart(2, "0");
        assert.equal(file, "assets/arenas/" + n + "-" + encounters[i].slug + ".webp");
        add(file, "Arenas/" + n, "map");
    });
    for (const [icon, file] of Object.entries(index.spellImages)) {
        assert.equal(file, "assets/spells/" + icon + ".jpg");
        add(file, "Spells/" + icon, "spell");
    }
    marks.forEach((key, i) => {
        const file = index.raidIcons[key];
        assert.equal(file, "assets/markers/" + key.toLowerCase() + ".png");
        add(file, "Marks/" + (i + 1), "mark");
    });
    return files;
}

function validate(data, index) {
    const { encounters, roomPlans, spellIndex } = data;
    assert.equal(encounters.length, 13);
    assert.equal(roomPlans.length, encounters.length);
    const icons = new Set();
    let layouts = 0, abilities = 0;
    encounters.forEach((boss, i) => {
        const room = roomPlans[i];
        assert.ok(boss.n && wings[boss.w]);
        assert.equal(boss.roles.length, 3);
        assert.equal(!!boss.small, !!room.small);
        const [x,y,w] = room.crop || [0,0,640];
        assert.ok(x >= 0 && y >= 0 && w > 0 && x + w <= 640 && y + w * 360/640 <= 360);
        for (const views of [room.views, room.small].filter(Boolean)) {
            assert.ok(views.length > 0 && views.length <= 4);
            for (const [title, note, , enemies] of views) {
                assert.ok(title && note && enemies.length);
                for (const [u,v] of enemies) {
                    assert.ok(u >= x && u <= x + w && v >= y && v <= y + w * 360/640);
                }
                layouts++;
            }
        }
        const spells = spellIndex[boss.slug];
        for (const [name, description] of boss.moves) {
            if (!description) continue;
            assert.ok(spells[name] && index.spellImages[spells[name].icon], name);
            icons.add(spells[name].icon);
            abilities++;
        }
        for (const name of Object.keys(boss.small?.changes || {})) assert.ok(spells[name], name);
    });
    assert.equal(layouts, 25);
    assert.equal(abilities, 100);
    assert.equal(icons.size, Object.keys(index.spellImages).length);
}

// Array literals are 1-based in Lua. Numeric field values, including the
// guide's zero-based wing indices, stay exactly as supplied.
function lua(value, indent = "") {
    if (typeof value === "string") {
        assert.doesNotMatch(value, /[\x00-\x1f|]/, "Unexpected control or WoW formatting in source");
        return JSON.stringify(value);
    }
    if (typeof value === "number" && Number.isFinite(value)) return String(value);
    assert.ok(value && typeof value === "object");
    const next = indent + "    ";
    const entries = Array.isArray(value)
        ? value.map(v => lua(v, next))
        : Object.entries(value).map(([k, v]) => {
            const key = /^[a-zA-Z_][a-zA-Z_0-9]*$/.test(k) ? k : "[" + lua(k) + "]";
            return key + "=" + lua(v, next);
        });
    const inline = "{" + entries.join(", ") + "}";
    if (!inline.includes("\n") && inline.length + indent.length <= 160) return inline;
    return "{\n" + next + entries.join(",\n" + next) + ",\n" + indent + "}";
}

async function texture(bytes, type) {
    const src = sharp(bytes, {limitInputPixels: 1024 * 1024});
    const { width, height } = await src.metadata();
    const size = type === "map" ? 1024 : 64;
    assert.equal(width, type === "spell" ? 56 : size);
    assert.equal(height, width);
    // The arena images stay at their full 1024-square resolution.
    // Their texture coordinates are applied in Lua. Only the non-power-of-two
    // spell JPEGs require a size change to fit a WoW texture.
    if (type === "spell") src.resize(size, size, {kernel: "lanczos3"});
    const ch = type === "mark" ? 4 : 3;
    const raw = await (ch === 4 ? src.ensureAlpha() : src.removeAlpha()).raw().toBuffer();
    assert.equal(raw.length, size * size * ch);
    const tga = Buffer.alloc(18 + raw.length);
    tga[2] = 2; // uncompressed truecolor, bottom-left origin
    tga.writeUInt16LE(size, 12);
    tga.writeUInt16LE(size, 14);
    tga[16] = 8 * ch;
    tga[17] = ch === 4 ? 8 : 0;
    let out = 18;
    for (let y = size - 1; y >= 0; y--) {
        for (let x = 0, p = y * size * ch; x < size; x++, p += ch) {
            tga[out++] = raw[p + 2];
            tga[out++] = raw[p + 1];
            tga[out++] = raw[p];
            if (ch === 4) tga[out++] = raw[p + 3];
        }
    }
    return tga;
}

async function main() {
    const args = process.argv.slice(2);
    const check = args.includes("--check");
    const paths = args.filter(s => s !== "--check");
    if (paths.length > 1) throw new Error("Expected at most one handoff ZIP");
    const zip = paths.length ? await require("jszip").loadAsync(await fs.readFile(paths[0])) : null;
    async function save(filename, bytes) {
        const current = await fs.readFile(filename).catch(err => {
            if (err.code !== "ENOENT") throw err;
        });
        if (current?.equals(bytes)) return;
        if (check) throw new Error("Not up to date: " + filename);
        await fs.mkdir(path.dirname(filename), {recursive: true});
        await fs.writeFile(filename, bytes);
    }
    async function read(file) {
        const filename = path.join(source, file);
        if (!zip) return fs.readFile(filename);
        const entry = zip.file("src/" + file);
        assert.ok(entry && !entry.dir && entry.unsafeOriginalName === "src/" + file, file);
        const bytes = await entry.async("nodebuffer");
        await save(filename, bytes);
        return bytes;
    }
    const data = {};
    for (const key of json) data[key] = JSON.parse((await read(key + ".json")).toString("utf8"));
    const index = data["asset-index"];
    delete data["asset-index"];
    data.wings = wings;
    validate(data, index);
    const files = media(index, data.encounters);
    const code = "-- Generated from the supplied Hyjal Summit handoff by tools/hyjal/import.cjs.\n" +
        "-- See Media/Credits.txt for art and guide sources.\n" +
        "local _, EC = ...\nEC.Hyjal = " + lua(data) + "\n";
    for (const {original, target, type} of files) {
        // A refresh may keep the reference maps for private comparisons.
        // Never turn those renders back into the shipped arena backgrounds.
        const arena = /^Media\/Arenas\/(\d\d)\.tga$/.exec(target);
        if (zip && arena) await read(original);
        const bytes = arena
            ? await fs.readFile(path.join(__dirname, "../arenas/compiled", arena[1] + ".webp"))
            : await read(original);
        await save(path.join(addon, target), await texture(bytes, type));
    }
    await save(path.join(addon, "Hyjal.lua"), Buffer.from(code));
    console.log((check ? "Verified " : "Imported ") + "13 encounters, 25 layouts, 100 abilities, " + files.length + " textures.");
}
main().catch(err => { console.error(err); process.exitCode = 1; });
