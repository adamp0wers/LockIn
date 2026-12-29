"use strict";
// Package the addon's existing star artwork as a Windows icon.
// Small DIBs are readable by the .NET Framework compiler and shell at every
// common tray scaling. Explorer can use the large PNG for its tile view.
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const sharp = require("sharp");

function dib(rgba, side) {
    assert.equal(rgba.length, side * side * 4);
    const maskStride = Math.ceil(side / 32) * 4;
    const out = Buffer.alloc(40 + rgba.length + side * maskStride);
    out.writeUInt32LE(40, 0);
    out.writeUInt32LE(side, 4);
    out.writeUInt32LE(2 * side, 8); // combined color and mask height
    out.writeUInt16LE(1, 12);
    out.writeUInt16LE(32, 14);
    out.writeUInt32LE(rgba.length, 20);
    for (let y = 0; y < side; ++y) {
        for (let x = 0; x < side; ++x) {
            const src = ((side - 1 - y) * side + x) * 4;
            const dst = 40 + (y * side + x) * 4;
            out[dst] = rgba[src + 2];
            out[dst + 1] = rgba[src + 1];
            out[dst + 2] = rgba[src];
            out[dst + 3] = rgba[src + 3];
            if (!out[dst + 3]) out[40 + rgba.length + y * maskStride + (x >> 3)] |= 128 >> (x & 7);
        }
    }
    return out;
}

async function build(output) {
    assert(output, "Usage: node tools/clipboard/icon.cjs <StarGuide.ico>");
    const source = sharp(path.resolve(__dirname, "../../dist/EncounterCoordinator-400.png"));
    const meta = await source.metadata();
    assert.deepEqual([meta.width, meta.height, meta.hasAlpha], [400, 400, true]);

    const sizes = [16, 20, 24, 32, 40, 48, 64, 256];
    const header = Buffer.alloc(6 + sizes.length * 16);
    header.writeUInt16LE(1, 2); // ICO
    header.writeUInt16LE(sizes.length, 4);
    const chunks = [header];
    let offset = header.length;
    for (const [i, size] of sizes.entries()) {
        const art = source.clone().resize(size, size);
        const bytes = size === 256 ? await art.png({compressionLevel: 9}).toBuffer()
            : dib(await art.raw().toBuffer(), size);
        const index = 6 + i * 16;
        header[index] = header[index + 1] = size & 255;
        header.writeUInt16LE(1, index + 4);
        header.writeUInt16LE(32, index + 6);
        header.writeUInt32LE(bytes.length, index + 8);
        header.writeUInt32LE(offset, index + 12);
        chunks.push(bytes);
        offset += bytes.length;
    }
    fs.writeFileSync(output, Buffer.concat(chunks));
}

build(process.argv[2]).catch(error => { console.error(error); process.exitCode = 1; });
