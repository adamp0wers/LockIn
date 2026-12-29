#!/usr/bin/env node
// node tools/hyjal_art/emotes.cjs [--check]
// The order below is shared by the reaction menu, map and network protocol.
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const sharp = require("sharp");
const {tga} = require("./build.cjs");
const out = path.resolve(__dirname, "../../EncounterCoordinator/Media/UI");
const size = 64;
const ink = "#271524", dark = "#391a1b";
const fill = (d, paint, edge = "none", width = 0) =>
    `<path d="${d}" fill="${paint}" stroke="${edge}" stroke-width="${width}"/>`;
const line = (d, paint = dark, width = 3.8) => fill(d, "none", paint, width);
const oval = (x, y, rx, ry, paint, edge = "none", width = 0) =>
    `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="${paint}" stroke="${edge}" stroke-width="${width}"/>`;
const group = (transform, body) => `<g transform="${transform}">${body}</g>`;
const both = body => body + group("translate(64 0) scale(-1 1)", body);
const stops = colors => colors.map((c, i) =>
    `<stop offset="${i / (colors.length - 1)}" stop-color="${c}"/>`).join("");
const linear = (id, colors) =>
    `<linearGradient id="${id}" x2="0" y2="1">${stops(colors)}</linearGradient>`;
const defs = [
    '<defs>',
    '<radialGradient id="sun" cx=".41" cy=".27" r=".75">',
    stops(["#fff6a2","#ffe548","#ffcd20","#ffac13","#ee7617"]),
    '</radialGradient>',
    linear("rose", ["#ff749b","#ff254d","#c4063d"]),
    linear("fire", ["#eb341b","#ff5920","#ff9320","#ffca28"]),
    linear("water", ["#45dcff","#259dfc","#1763e1"]),
    linear("palm", ["#fff285","#ffcd35","#ff9723"]),
    linear("back", ["#ffc835","#ef891a","#c9550c"]),
    linear("yes", ["#c5ff86","#56ed85","#18c268","#0a8849"]),
    linear("no", ["#bf2a48","#f54c52","#ff7963","#ffbe90"]),
    '</defs>',
].join("");

// Shape the fingers with a scalloped outside edge and short interior creases.
// The down vote reverses the hand and the light direction together.
function vote(up) {
    const hand = [
        fill("M13 25L21 23Q27 19 29 9C31 -1 42 3 41 13L39 22H52Q62 23 58 31" +
            "Q63 36 57 41Q60 46 54 50Q55 56 47 57H31Q23 57 15 52Z",
            up ? "url(#yes)" : "url(#no)", ink, 3.7),
        line("M58 31H47M57 41H46M54 50H44", up ? "#087443" : "#ae2638", 2.7),
        line("M39 22L31 25M21 29Q31 26 33 16", up ? "#ccffac" : "#f26866", 2.4),
        up ? line("M31 12Q33 3 37 9M43 25H53", "#f1ffe0", 2.6) :
            line("M24 52Q29 54 42 53M48 52H51", "#ffddd0", 2.5),
        fill("M5 25H16Q18 25 18 28V54Q18 57 15 57H5Q3 57 3 54V28Q3 25 5 25Z",
            up ? "#109b65" : "#b62b46", ink, 3.5),
        line("M7 29V49", up ? "#74f5ad" : "#ff735a", 2.2),
        oval(12, 50, 2.7, 2.7, "#fff7d6"),
    ].join("");
    return up ? hand : group("translate(0 64) scale(1 -1)", hand);
}

function face(features, angry = false) {
    return oval(32, 32, 28.2, 28.2, angry ? "url(#fire)" : "url(#sun)", ink, 3.6) +
        line("M12 18Q18 8 31 7", angry ? "#ff9e55" : "#fff8b0", 2.6) +
        fill("M10 45Q31 67 54 45Q33 73 10 45Z", "#c64d142e") + features;
}
const blush = both(oval(14, 37, 7.4, 4.2, "#ff642e87"));
const tongue = d => fill(d, "#ff6676");
const cry = face([
    both(line("M12 20Q18 20 23 14", "#743914", 3.5)),
    both(fill("M12 29Q16 26 22 29L21 51Q24 59 18 60Q10 62 11 54Z", "url(#water)", "#112949", 2.2) +
        line("M15 33L14 53", "#a3f7ff", 2.6)),
    both(line("M10.5 29Q18 24 24.5 29", dark, 4.4)),
    fill("M23 45Q24 34 32 34Q40 34 41 45Q41 51 32 49Q23 51 23 45Z", dark),
    tongue("M26 46Q32 39 38 46Q32 49 26 46Z"),
].join(""));
const laugh = face([
    blush,
    both(line("M13 19L24 25 13 29", dark, 5)),
    fill("M11 33Q32 38 53 33Q49 55 32 55Q15 55 11 33Z", dark, dark, 1.7),
    fill("M14 35Q32 39 50 35L47 40Q32 44 17 40Z", "#fffceb"),
    tongue("M21 49Q32 41 43 49Q32 58 21 49Z"),
].join(""));
const heart = fill("M19 34C16 31 5 25 7 18C8 12 16 11 19 17C22 11 30 13 30 19Q31 25 19 34Z",
    "url(#rose)", "#6c1024", 1.9) + line("M10.2 19Q11 15 15 16", "#ffe8db", 2.3);
const love = face(blush + both(heart) +
    fill("M16 37Q32 41 48 37Q45 53 32 53Q19 53 16 37Z", dark) +
    tongue("M23 48Q32 41 41 48Q32 54 23 48Z"));

const hand = "M25 59L13 47 4 34Q1 28 7 28L3 21Q2 16 8 17Q7 11 13 12Q14 7 19 10" +
    "L33 26 33 19Q35 14 39 18L45 33Q46 40 51 45L33 61Z";
const clap = group("translate(1.6 1.6) scale(.95)", [
    group("translate(11 -5)", fill(hand, "url(#back)", ink, 3.2)),
    fill(hand, "url(#palm)", ink, 3.4),
    line("M8 17L20 32M13 12L25 28M7 28L15 38M33 26L31 30Q27 36 32 42", "#9b4915", 2.4),
    line("M17 13L29 27M35.5 21L38 29", "#fffbd1", 2.1),
    line("M40 9L43 3M49 14L55 8M54 22L61 20", ink, 6),
    line("M40 9L43 3M49 14L55 8M54 22L61 20", "#fff671", 3.1),
].join(""));

const wow = face([
    both(line("M13 16Q18 10 24 13", "#793516", 2.8)),
    both(oval(20.5, 25, 7.7, 9.2, "#fffdf2", dark, 2) +
        oval(21.8, 26.5, 4, 6, dark) + oval(23, 24.5, 1.4, 2, "#fff")),
    oval(32, 44.5, 8.5, 10.2, dark),
    oval(32, 50, 4, 2, "#b5304c"),
].join(""));
const thinking = face([
    line("M12 20Q15 12 25 15M37 21Q44 26 51 23", dark, 3.9),
    oval(21, 25.5, 3.5, 4.9, dark),
    oval(44, 30.3, 3.5, 4.3, dark),
    line("M23 39Q30 34 40 39", dark, 3.4),
    fill("M24 59Q17 57 15 44C14 38 20 37 22 42L25 48 44 42C50 40 53 47 47 50L39 53" +
        "Q42 60 34 61Z", "url(#palm)", dark, 3.1),
    line("M25 51L43 45", "#fff29a", 2.2),
].join(""));
const angry = face([
    both(fill("M12 21L27 28Q27 36 19 35Q11 34 12 21Z", "#fff6dc") +
        oval(22.5, 29, 3.7, 5.2, dark)),
    both(line("M10.5 19L27 27.5", dark, 5.6)),
    line("M20 47Q32 35 44 47", dark, 4.7),
].join(""), true);

const celebrate = [
    group("translate(1 10) scale(.83)", face(blush +
        both(line("M12 28Q18 18 25 27", dark, 4.6)) + oval(34, 42, 6.7, 5.8, dark))),
    fill("M7 3L35 16Q28 28 10 32Z", "#9154ff", ink, 2.8),
    line("M10.5 16L20 11M12 26L29 16", "#ffe64b", 4.5),
    oval(7, 6.5, 3.4, 3.4, "#ff6277", ink, 2),
    fill("M31 43L56 37Q63 43 58 51L31 47Z", "#36c7ed", ink, 2.6),
    line("M40 43L42 46M48 41L51 47", "#fff7b1", 3),
    line("M41 7L43 12M55 17L59 13M56 25L60 27M14 55L10 59", ink, 6),
    line("M41 7L43 12M14 55L10 59", "#4eecce", 3.2),
    line("M55 17L59 13M56 25L60 27", "#ff5582", 3.2),
].join("");

const emotes = [vote(true), vote(false), cry, laugh, love, clap, wow, thinking, angry, celebrate];
async function main() {
    const checking = process.argv.includes("--check");
    assert.equal(emotes.length, 10);
    if (!checking) fs.mkdirSync(out, {recursive: true});
    for (const [i, art] of emotes.entries()) {
        const name = "Emote" + String(i + 1).padStart(2, "0") + ".tga";
        const file = path.join(out, name);
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 64 64" ' +
            'stroke-linecap="round" stroke-linejoin="round">' + defs + art + '</svg>';
        const raw = await sharp(Buffer.from(svg)).resize(size, size, {kernel: "lanczos3"})
            .ensureAlpha().raw().toBuffer();
        assert(raw.some((v, k) => k % 4 === 3 && v === 255), "Empty " + name);
        // Keep a clear edge so scaling will not smear the artwork onto the map.
        for (let n = 0; n < size; n++) {
            for (const p of [n, size * (size - 1) + n, n * size, (n + 1) * size - 1]) {
                assert(raw[4 * p + 3] < 4, "Clipped edge on " + name);
            }
        }
        const bytes = tga(raw, size, size);
        if (checking) assert(bytes.equals(fs.readFileSync(file)), "Regenerate " + name);
        else if (!fs.existsSync(file) || !fs.readFileSync(file).equals(bytes)) fs.writeFileSync(file, bytes);
    }
    console.log((checking ? "Verified " : "Built ") + emotes.length + " reaction sprites.");
}
if (require.main === module) main().catch(err => {
    console.error(err);
    process.exitCode = 1;
});
