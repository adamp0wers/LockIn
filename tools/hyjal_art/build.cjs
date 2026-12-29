/**
 * Compile UI glyphs for the Hyjal Summit board. The toolbar and map markers
 * follow the mockup. Role medallions follow the supplied raid icon reference.
 * Role IDs, floor numbers and captions are separate native WoW font strings.
 *
 * Run node tools/hyjal_art/build.cjs with sharp on the Node module path.
 * Use --check to compare committed textures without replacing them.
 */
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const sharp = require("sharp");
const output = path.resolve(__dirname, "../../LockIn/Media/UI");

const ink = "#0b1016", link = "#afcde3", selected = "#ffe0a4", gold = "#eac07e";
const shapes = new Map();
function sprite(name, viewBox, body, width = 64, height = width) {
    assert(!shapes.has(name), name);
    shapes.set(name, {viewBox, body, width, height});
}
const pathShape = (d, fill) => '<path d="' + d + '" fill="' + fill + '"/>';
function stroke(d, color = link, width = 1.8) {
    return '<path d="' + d + '" fill="none" stroke="' + color +
        '" stroke-width="' + width + '" stroke-linejoin="round" stroke-linecap="round"/>';
}
function circle(radius, fill, border, width = 1) {
    return '<circle r="' + radius + '" fill="' + fill + '"' +
        (border ? ' stroke="' + border + '" stroke-width="' + width + '"' : "") + '/>';
}

const unitBox = "-16 -16 32 32";
const emblemBox = "0 0 64 64";

// One 32-unit corner, mirrored four ways. The last four units of each
// arm are uniform, so the window can stretch them without distorting the cap.
const rimStops = [
    [0,"#030405"],[.23,"#030405"],[.25,"#6e4826"],[.34,"#dba967"],
    [.41,"#ffebae"],[.61,"#deb06a"],[.7,"#9b6937"],[.76,"#432a18"],
    [.81,"#090908"],[1,"#090908"]
].map(([x,c])=>`<stop offset="${x}" stop-color="${c}"/>`).join("");
sprite("WindowRim","0 0 32 32",
    '<defs><linearGradient id="h" x2="0" y2="1">'+rimStops+'</linearGradient>'+
    '<linearGradient id="v" x2="1" y2="0">'+rimStops+'</linearGradient></defs>'+
    pathShape("M0 0H32V8H8Z","url(#h)")+
    pathShape("M0 0V32H8V8Z","url(#v)")+
    pathShape("M1 1H14L20 4L14 7H7V14L4 20L1 14Z","#4c311d")+
    pathShape("M2 2H14L19 4H4V19L2 14Z","#ffe2a0")+
    pathShape("M4 4H19L14 6H6V14L4 19Z","#be8440")+
    pathShape("M4.5 1L8 4.5L4.5 8L1 4.5Z","#2d1c10")+
    pathShape("M4.5 2L7 4.5L4.5 7L2 4.5Z","#fff1bf")+
    pathShape("M4.5 4.5H7L4.5 7L2 4.5Z","#bf843c"));

// One short glint when the group becomes ready, behind the count.
sprite("ReadyGlint","0 0 64 64",'<defs><linearGradient id="g" x2="1" y2="0">'+
    '<stop stop-color="white" stop-opacity="0"/><stop offset=".43" stop-color="white"/>'+
    '<stop offset=".55" stop-color="white"/><stop offset="1" stop-color="white" stop-opacity="0"/>'+
    '</linearGradient></defs><path d="M24 0H64L40 64H0Z" fill="url(#g)"/>');

// Keep the title end dark. The right end meets the colored briefing rail.
for (const [key,axis] of [["HeaderWash",'x1="1" y1="0" x2="0" y2="0"'],["SideWash",'x2="0" y2="1"']]) {
    sprite(key,"0 0 128 128",'<defs><linearGradient id="g" '+axis+'>'+
        '<stop offset="0" stop-color="#fff"/><stop offset=".05" stop-color="#fff"/>'+
        '<stop offset=".43" stop-color="#fff" stop-opacity=".36"/>'+
        '<stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>'+
        '<rect width="128" height="128" fill="url(#g)"/>',128);
}

function mirror(body) {
    return '<g transform="translate(64 0) scale(-1 1)">' + body + '</g>';
}
function pair(body) {
    return body + mirror(body);
}
function plate(d, fill, border = "#05090e", width = 4) {
    return stroke(d, border, width) + pathShape(d, fill);
}
function metal(id, colors) {
    return '<defs><linearGradient id="' + id + '" x2=".3" y2="1">' +
        colors.map((c, i) => '<stop offset="' + i / (colors.length - 1) +
            '" stop-color="' + c + '"/>').join("") + '</linearGradient></defs>';
}
const gilt = metal("gilt", ["#fff6c2","#ffcd65","#fff3aa","#c6852a","#ffed9a","#9e5920"]);

// The tapered line follows the title's measured width. Its central jewel and
// the menu chevron have fixed proportions even on the longest boss names.
sprite("BossLine","0 0 256 64",[
    '<defs><linearGradient id="line"><stop stop-color="#ae632c" stop-opacity="0"/>'+
    '<stop offset=".28" stop-color="#d7984e"/><stop offset=".5" stop-color="#fff0a4"/>'+
    '<stop offset=".72" stop-color="#d7984e"/><stop offset="1" stop-color="#ae632c" stop-opacity="0"/></linearGradient></defs>',
    pathShape("M0 32 94 20H162L256 32 162 44H94Z","url(#line)"),
].join(""),256,64);
sprite("BossCrest","0 0 64 16",[
    gilt,
    pathShape("M0 8 20 5 26 7H38L44 5 64 8 44 10 38 9H26L20 10Z","url(#gilt)"),
    pathShape("M20 8 32 0 44 8 32 16Z","#3e1d0c"),
    pathShape("M21.5 8 32 1 42.5 8 32 15Z","url(#gilt)"),
    pathShape("M25.5 8 32 2.7 38.5 8 32 13.3Z","#643412"),
    pathShape("M26.3 8 32 3.8 37.7 8 32 12.2Z","#ee9138"),
    pathShape("M26.3 8 32 3.8 37.7 8Z","#ffe29a"),
    pathShape("M26.3 8 32 3.8V8Z","#fff9d0"),
].join(""),256,64);
sprite("BossChevron","0 0 20 20",[
    gilt,
    pathShape("M1 5 10 9 19 5 10 16Z","#40210e"),
    pathShape("M1 4.5 10 8 19 4.5 10 14.5Z","url(#gilt)"),
    pathShape("M1 4.5 10 8V14.5Z","#fff0b8"),
].join(""));

// The supplied Looking for Group reference has an 85-unit bronze ring
// and a 71-unit inset. The guide and board share the same silhouettes.
const roleBox = "-44 -44 88 88";
function role(name, symbol, colors) {
    const stops = [0, .54, .74, .86, .94, 1];
    const body = [
        '<defs><linearGradient id="bronze" x1=".14" y1=".16" x2=".82" y2=".85">',
        '<stop stop-color="#deb586"/><stop offset=".19" stop-color="#9e6c49"/>',
        '<stop offset=".53" stop-color="#5e3822"/><stop offset="1" stop-color="#28140d"/></linearGradient>',
        '<linearGradient id="lip" x1=".17" y1=".18" x2=".83" y2=".82">',
        '<stop stop-color="#250f09"/><stop offset=".4" stop-color="#3a2116"/>',
        '<stop offset=".76" stop-color="#805235"/><stop offset="1" stop-color="#b99162"/></linearGradient>',
        '<radialGradient id="well" cx=".50" cy=".49" r=".50">',
        colors.map((c, i) => '<stop offset="' + stops[i] + '" stop-color="' + c + '"/>').join(""),
        '</radialGradient></defs>',
        circle(43.6, "#0b0604"),
        circle(42.3, "url(#bronze)"),
        circle(38.5, "url(#lip)"),
        circle(35.5, "url(#well)"),
        stroke("M-30 -25Q-25 -32 -17 -35", "#ffdf9e", 1.5),
        symbol,
    ].join("");
    sprite(name, roleBox, body, 128);
    sprite("Guide" + name, roleBox, body, 64);
}

const shield = "M0 -22L22 -17Q23 12 0 29Q-23 12 -22 -17Z";
const inlay = "M0 -13L13.7 -9.6Q14 8 0 18.8Q-14 8 -13.7 -9.6Z";
role("Tank", [
    metal("gold", ["#fff1b6","#c38934","#eac264","#82501d","#e5b85c","#68411c"]),
    metal("blue", ["#759bd5","#274893","#142765","#3488b6"]),
    metal("steel", ["#c5dcff","#9cc8e7","#6382be","#305179","#457eae"]),
    '<g transform="translate(1.4 1.7)">', plate(shield, "#000000a0", "#00000080", 5), '</g>',
    plate(shield, "url(#gold)", "#1c1007", 2),
    plate("M0 -17.5L17.8 -13.5Q18 10 0 23.7Q-18 10 -17.8 -13.5Z", "url(#blue)", "#714416", 2),
    plate(inlay, "url(#steel)", "#101933", 2),
    pathShape("M-13.7 -9.6L0 -13 13.7 -9.6Q-2 -1 -8.3 10.3Q-14 1 -13.7 -9.6Z", "#ffffff34"),
    pathShape("M-7 11Q5 3 13.6 -7Q13 8 0 18.8Z", "#0e283b80"),
    stroke("M-21.1 -16.3L0 -21 13 -18 M-21 -15Q-21 -1 -15 10", "#fff0a6", 1.5),
    stroke("M-13 -9L0 -12 9 -10", "#d7eaff", 1),
].join(""), ["#174586","#0b3374","#062657","#041633","#01091b","#010309"]);

const cross = "M-6.75 -20H6.75V-6.75H20.25V6.75H6.75V20H-6.75V6.75H-20.25V-6.75H-6.75Z";
role("Healer", [
    '<defs><linearGradient id="lime" x1=".2" y1=".2" x2=".8" y2=".8">',
    '<stop stop-color="#b7cd5d"/><stop offset=".42" stop-color="#cccf9b"/>',
    '<stop offset=".75" stop-color="#aeb858"/><stop offset="1" stop-color="#78b252"/>',
    '</linearGradient></defs>',
    '<g transform="translate(1.4 1.8)">', stroke(cross, "#00100c33", 8),
    plate(cross, "#001811", "#000a0648", 4), '</g>',
    plate(cross, "url(#lime)", "#365d23", 1.7),
    stroke("M-19.5 5.4V-6H-6V-19.2H5.8 M-5.9 7V18.6 M6.5 -6H19.6", "#ffffbd", 1.5),
    stroke("M6 -18V-6.7 M19.4 -5V6H6V19.2H-6 M-7 6H-19.5", "#64b873", 1.5),
    stroke("M6 7V15M8 5.7H17", "#eef690", .85),
].join(""), ["#078778","#055447","#03392f","#022820","#01130f","#010706"]);

// A single sword. Work vertically, then angle the complete hilt and blade.
const sword = "M0 -33L5 -23V7H-5V-23Z";
const guard = "M-16 8L-13 6 -5 7 0 5 5 7 13 6 16 8 13 12 4 12 0 15 -4 12 -13 12Z";
role("DPS", [
    metal("silver", ["#a7a9a9","#808181","#e1e3e3","#acb1b1","#525252"]),
    metal("iron", ["#e0dfdf","#8f9191","#545555","#8d9090"]),
    '<g transform="translate(1 0) rotate(45)">',
    '<g transform="translate(2.2 0)">',
    stroke("M0 -26V23", "#10010138", 17), stroke("M-13 10H13", "#10010138", 13),
    stroke("M0 -26V25", "#10010158", 13), stroke("M-13 10H13", "#10010178", 9), '</g>',
    plate(sword, "url(#silver)", "#260605", 2),
    pathShape("M0 -33L5 -23V7H0Z", "#22272c50"),
    pathShape("M0 -33L-3 -23V6L-5 7V-23Z", "#f3f4f4"),
    pathShape("M4 -23L5 -22V7H3Z", "#ccf6ff"),
    stroke("M0 -26V4", "#373838", 1),
    plate("M-3.5 11H3.5V26H-3.5Z", "#ae1812", "#240707", 2),
    stroke("M-1.9 13V24", "#f55d43", 1.7),
    plate("M-5 23H5V28L2 31H-2L-5 28Z", "url(#iron)", "#2a0806", 1.5),
    pathShape("M-4 27H4L2 31H-2Z", "#b5241f"),
    plate(guard, "url(#iron)", "#240908", 2),
    stroke("M-14 8L-12.5 7H-5L0 6 M-4 12L0 14", "#e4eeee", 1.1),
    stroke("M4 11H13L15 8", "#dd4433", 1.7),
    '</g>',
].join(""), ["#a71212","#730909","#480505","#320404","#170202","#0b0101"]);

const horn = [
    plate("M6 4Q10 18 25 19L19 34Q-1 27 6 4Z", "#b31022"),
    pathShape("M6 4Q10 18 25 19L21 24Q8 20 6 4Z", "#ff8053"),
    pathShape("M6 4 11 14 7 16Z", "#fff1b0"),
    pathShape("M4 15Q8 27 23 28L19 34Q5 30 4 15Z", "#610f24"),
].join("");
const enemy = [
    metal("red", ["#ff8b63","#ff4231","#c40a23","#8e0723"]),
    pair(horn),
    plate("M32 6 46 11 53 26 50 35 53 44 44 48 42 57 32 61 22 57 20 48 11 44 14 35 11 26 18 11Z", "url(#red)", "#10070e", 5),
    pair(pathShape("M32 6 18 11 11 26 24 18Z", "#ff967b") +
        pathShape("M32 8 24 18 32 29Z", "#af092a") +
        pathShape("M12 25 27 29 32 36 21 38 12 44 16 35Z", "#730c24") +
        plate("M14 25 30 33Q28 42 18 37Z", "#200916", "#130715", 3.4) +
        pathShape("M17 29 28 34Q23 39 19 35Z", "#ffde3e") +
        pathShape("M17 29 28 34 20 33Z", "#fffec0") +
        pathShape("M11 44 24 40 19 47Z", "#ff8157")),
    pathShape("M32 36 37 44 32 42 27 44Z M19 46 32 48 45 46 40 56 32 58 24 56Z", "#180916"),
    pair(pathShape("M21 45 27 46 25 56Z M28 46 31 46 31 52 29 51Z", "#ffcca3")),
].join("");

sprite("Enemy", emblemBox, enemy, 128);

// Transparent center. The inner lip covers the edge of a portrait at r=.445.
sprite("PortraitRing", "-64 -64 128 128", [
    gilt,
    circle(56.9, "none", "#0d0907", 9.5),
    circle(57, "none", "url(#gilt)", 5.8),
    circle(57, "none", "#553116", 2.6),
    circle(54.4, "none", "#e0b263", 1.3),
    '<g transform="translate(-32 0)">',
    pair(plate("M-30 0 -25 -8 -20 0 -25 8Z", "url(#gilt)", "#231407", 2.6) +
        pathShape("M-30 0 -25 -8 -25 0Z", "#fff2c1") +
        pathShape("M-25 0 -20 0 -25 8Z", "#9a5324")),
    '</g>',
    plate("M-12 54 0 48 12 54 0 62Z", "url(#gilt)", "#221709", 2.8),
    plate("M-7 54 0 50 7 54 0 59Z", "#cd641d", "#44240c", 1.7),
    pathShape("M-7 54 0 50 7 54Z", "#ffdf73"),
    pathShape("M-7 54 0 50 0 54Z", "#fffde2"),
].join(""), 128);

const glyphs = {
    Move: "M5 3l14 10-7 1-4 7z",
    Arrow: "M4 20 20 4M9 4h11v11",
    Erase: "m3 14 11-11 7 7-10 11H9zM8 9l7 7M10 21h11",
    Undo: "M3 11h11a6 6 0 0 1 6 6v2M9 5l-6 6 6 6",
    Redo: "M21 11H10a6 6 0 0 0-6 6v2M15 5l6 6-6 6",
    Clear: "M3 6h18M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7",
    Close: "M5 5L19 19M5 19L19 5",
    Copy: "M8 8H21V21H8ZM15 5V3H3V15H5",
    Baseline: "M4 3h13l4 4v14H4zM8 3v6h8V3M8 21v-7h9v7",
};
const iconBox = "0 0 24 24";
for (const [name, d] of Object.entries(glyphs)) sprite(name, iconBox, stroke(d));
for (const name of ["Move", "Arrow", "Erase"]) sprite(name + "Active", iconBox, stroke(glyphs[name], selected));
sprite("CopyDark", iconBox, stroke("M7 7H21V21H7ZM16 4V3H4V13H5", "#221c11"));
sprite("Map", iconBox, stroke("M2 5 8.5 2 15.5 5 22 2V19L15.5 22 8.5 19 2 22Z M8.5 2V19M15.5 5V22", gold, 1.7));
sprite("Prev", iconBox, stroke("M21 12H3M9 6L3 12 9 18", "#ebebeb", 1.65));
sprite("Next", iconBox, stroke("M3 12H21M15 6L21 12 15 18", "#ebebeb", 1.65));
sprite("LoadLayout",iconBox,stroke("M2 19V5H9L12 8H20V10M2 19L5 11H23L20 19Z","#fff",1.8));
sprite("CopyNext",iconBox,stroke("M11 3H3V14H6M14 7H8V21H19V16M13 11H22M18 7L22 11L18 15","#fff",1.75));
sprite("CopyMap",iconBox,stroke("M7 5H4V21H20V5H17 M8 3H16V7H8Z M7 17L11 13L14 16L17 13 M15 10H16","#fff",1.85));
for (const [name, path] of Object.entries({
    Search:"M16.75 16.75L22 22M18 10.5a7.5 7.5 0 1 1-15 0a7.5 7.5 0 0 1 15 0Z",
    Gallery:"M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3ZM14 14h7v7h-7Z",
    List:"M8 5h13M8 12h13M8 19h13M3 5h1M3 12h1M3 19h1",
    Spotlight:"M2 4h20v16H2ZM11 5v14M15 8h4M15 12h4M15 16h3",
    Raid:"M2 21h20M4 20V10l3 2V6l5-4 5 4v6l3-2v10M10 21v-5l2-2 2 2v5M12 7v3",
    Check:"M4 12L10 18 21 6"
})) sprite("Picker"+name,iconBox,stroke(path,"#fff",name==="Check"?3:1.8));
sprite("PickerShade","0 0 128 128",'<defs><linearGradient id="s" x2="0" y2="1">'+
    '<stop stop-color="white" stop-opacity=".08"/><stop offset=".37" stop-color="white" stop-opacity=".12"/>'+
    '<stop offset=".75" stop-color="white" stop-opacity=".93"/><stop offset="1" stop-color="white"/>'+
    '</linearGradient></defs><rect width="128" height="128" fill="url(#s)"/>',128);
sprite("Right", iconBox, pathShape("M6 3L21 12 6 21Z", link));
sprite("Down", iconBox, pathShape("M3 6L12 21 21 6Z", link));

// Neutral alpha masks for the native controls. All small glyphs use a
// 24-unit grid with rounded joins, letting the client tint each state.
const line = (d, width = 1.95) => stroke(d, "#ffffff", width);
const dot = (x, y, r) => '<circle cx="' + x + '" cy="' + y + '" r="' + r + '" fill="#fff"/>';
const loop = (x, y, r) => '<circle cx="' + x + '" cy="' + y + '" r="' + r +
    '" fill="none" stroke="#fff" stroke-width="1.95"/>';
const panel = line("M4 4H20Q22 4 22 6V18Q22 20 20 20H4Q2 20 2 18V6Q2 4 4 4Z");
const lens = loop(10.25, 10.25, 7.4) + line("M15.6 15.6L21.4 21.4", 2.5);
const turn = line("M3 10L9 4M3 10L9 16M4 10H13Q21 10 21 19.5", 2.1);
// A pair of small helmets sit behind a larger one. Eye slits and the ready
// check are transparent cutouts so the icons need only one vertex color.
const cutout = d => '<path fill="#fff" fill-rule="evenodd" d="' + d + '"/>';
const rearHelm = cutout("M.8 5Q1.2 1.5 5.9 1.5Q10.6 1.5 11 5V8L5 12.3 1.8 10.3Z M2.3 4.9L5.9 6.4 9.5 4.9 9.1 7.25 6.8 8.15 5 8.15 2.7 7.25Z");
const adds = rearHelm + '<g transform="translate(24 0) scale(-1 1)">' + rearHelm + '</g>' +
    cutout("M5.2 14.9L8.6 11.7Q12 9.5 15.4 11.7L18.8 14.9 17.5 19.6 14.2 22.6H9.8L6.5 19.6Z M7 14L11.25 15.6V18.6L7.7 17.3Z M17 14L12.75 15.6V18.6L16.3 17.3Z");
const ready = cutout("M12 1A11 11 0 1 1 12 23A11 11 0 1 1 12 1Z " +
    "M5.6 13Q4.6 11.9 5.7 10.8T7.9 10.8L10.3 13.3 16.4 7.2Q17.5 6.1 18.6 7.2T18.6 9.4L11.4 16.8Q10.3 17.9 9.2 16.8Z");
const chrome = {
    Adds: adds,
    Ready: ready,
    GuideBook: line("M12 6Q7 3 2 4V18Q7 17 12 20Q17 17 22 18V4Q17 3 12 6V20"),
    More: dot(4.5, 12, 2) + dot(12, 12, 2) + dot(19.5, 12, 2),
    Broadcast: dot(12, 8.5, 2) + line("M7.4 5Q5 8.5 7.4 12M16.6 5Q19 8.5 16.6 12" +
        "M4.4 2.5Q.2 8.5 4.4 14.5M19.6 2.5Q23.8 8.5 19.6 14.5" +
        "M7.6 21.5L12 9.5 16.4 21.5M9 18H15", 1.8),
    Stop: '<rect x="4" y="4" width="16" height="16" rx="2.2" fill="#fff"/>',
    ZoomIn: lens + line("M7 10.25H13.5M10.25 7V13.5"),
    ZoomOut: lens + line("M7 10.25H13.5"),
    Team: loop(8.5, 7.2, 3.6) + line("M1.8 20Q1.8 14 8.5 14Q15.2 14 15.2 20" +
        "M15.6 4.2A3.45 3.45 0 0 1 15.6 11M17.7 14.3Q22 15 22 20"),
    Collapse: panel + line("M16 4V20M7.4 8.5L11 12 7.4 15.5"),
    Expand: panel + line("M16 4V20M10.6 8.5L7 12 10.6 15.5"),
    UndoSmall: turn,
    RedoSmall: '<g transform="translate(24 0) scale(-1 1)">' + turn + '</g>',
    FlagStack: line("M6 17V2.5L19.5 7 6 11.5") + dot(6, 21, 1.6) + dot(12, 21, 1.6) + dot(18, 21, 1.6),
    Crosshair: loop(12, 12, 7.5) + line("M12 1.5V7M12 17V22.5M1.5 12H7M17 12H22.5") + dot(12, 12, 1.6),
    Settings: loop(12, 12, 3.4) + line("M10 2H14L14.8 4.8 17 6 19.7 5.4 21.7 8.8 19.7 10.8V13.2" +
        "L21.7 15.2 19.7 18.6 17 18 14.8 19.2 14 22H10L9.2 19.2 7 18 4.3 18.6 2.3 15.2 4.3 13.2V10.8" +
        "L2.3 8.8 4.3 5.4 7 6 9.2 4.8Z", 1.8),
    Pencil: line("M3 21L4 15.5 16.5 3Q17.7 1.8 18.9 3L21 5.1Q22.2 6.3 21 7.5L8.5 20Z M14 5.5L18.5 10"),
    Versions: line("M3 16V3H16M7 7H21V21H7ZM10.3 14L13 16.7 17.9 11.8"),
    ScreenBoth: panel + line("M12 4V20"),
    ScreenLeader: line("M2 6L7.5 11 12 3 16.5 11 22 6 19.5 17H4.5Z M5.3 20.5H18.7"),
    ScreenMember: loop(12, 7.2, 4.1) + line("M4.2 21Q4.2 14.6 12 14.6Q19.8 14.6 19.8 21"),
};
for (const [name, body] of Object.entries(chrome)) sprite(name, iconBox, body);

// The iris, highlight and lid use white only so each control can tint the eye.
sprite("Eye", "-16 -16 32 32", [
    stroke("M-14 0Q0 -19 14 0Q0 19 -14 0Z", "#ffffff", 2.6),
    circle(3.9, "none", "#ffffff", 2.8),
    '<circle cx="-1.85" cy="-1.85" r="1.3" fill="#ffffff"/>',
].join(""));

// Draw each button as a single backdrop, leaving the entire face free for
// localized labels and icons. The rim is about one UI pixel at 130 x 33.
function button(name, rim, face, recess, shine) {
    const trim = "M10 1H246L255 10V54L246 63H10L1 54V10Z";
    const bed = "M11 3.6H245L252.4 11V53L245 60.4H11L3.6 53V11Z";
    const panel = "M12 5H244L251 12V52L244 59H12L5 52V12Z";
    sprite(name, "0 0 256 64", [
        metal("rim", rim),
        '<defs><linearGradient id="face" x2="0" y2="1">',
        '<stop stop-color="' + face[0] + '"/><stop offset=".42" stop-color="' + face[1] + '"/>',
        '<stop offset="1" stop-color="' + face[2] + '"/></linearGradient>',
        '<linearGradient id="light"><stop stop-color="' + shine + '" stop-opacity="0"/>',
        '<stop offset=".5" stop-color="' + shine + '"/>',
        '<stop offset="1" stop-color="' + shine + '" stop-opacity="0"/></linearGradient>',
        '<radialGradient id="shade" cx=".5" cy=".1" r=".69">',
        '<stop stop-opacity="0"/><stop offset=".61" stop-opacity="0"/>',
        '<stop offset="1" stop-opacity=".18"/></radialGradient></defs>',
        plate(trim, "url(#rim)", "#020203", 2),
        pathShape(bed, recess),
        pathShape(panel, "url(#face)"),
        pathShape(panel, "url(#shade)"),
        // Narrow facets along the clipped corners darken toward the bottom.
        pathShape("M5 12 12 5H244L251 12 242 8H14Z", "#ffffff30"),
        pathShape("M5 12 9 14V50L5 52Z M251 12 247 14V50L251 52Z", "#ffffff12"),
        pathShape("M5 52 14 55H242L251 52 244 59H12Z", "#00000042"),
        pathShape("M10 1H246L244 2.7H12Z", "url(#light)"),
        pathShape("M38 5H218L186 7H70Z", "url(#light)"),
        pathShape("M1 10 10 1 11 3.6 3.6 11Z M255 10 246 1 245 3.6 252.4 11Z", "#ffffff4a"),
    ].join(""), 256, 64);
}
const bronze = ["#ceb386","#897458","#ae9469","#57402a","#816344"];
const brightBronze = ["#f4da96","#bf8a47","#f9d781","#93612b","#d3a259"];
const brightGold = ["#fff2a1","#f7b249","#fff0a4","#ba7120","#ffca62"];
// The phase row is contiguous at any UI scale. Only the current phase
// gets the amber face. Keep the index and label as native font strings.
function phaseButton(key, high, low, rim, light, selected=false) {
    const body="M14 2H242L254 14V50L242 62H14L2 50V14Z";
    sprite(key,"0 0 256 64",[
        '<defs><linearGradient id="g" x2="0" y2="1"><stop stop-color="'+high+'"/>',
        '<stop offset="1" stop-color="'+low+'"/></linearGradient>',
        '<linearGradient id="s"><stop stop-color="'+light+'" stop-opacity="0"/>',
        '<stop offset=".5" stop-color="'+light+'"/><stop offset="1" stop-color="'+light+'" stop-opacity="0"/></linearGradient></defs>',
        stroke(body,"#00000093",4),pathShape(body,"url(#g)"),stroke(body,rim,2),
        stroke("M6 15L16 5H240L250 15",light,1.35),
        pathShape("M23 4H233L193 7H63Z","url(#s)"),
        selected?pathShape("M14 55H242L239 59H17Z","#a46229"):""
    ].join(""),256,64);
}
phaseButton("Phase", "#22232d", "#0c0c12", "#74624b", "#ffffff36");
phaseButton("PhaseHot", "#41372c", "#1d1612", "#dba965", "#ffe4ac8c");
phaseButton("PhaseActive", "#ffe6a3", "#e5ab55", "#ffd584", "#fff6cf",true);
sprite("PhaseIndex",unitBox,circle(15,"#141014","#ad8151",1)+circle(12.8,"#241c17","#473421",1));
button("Button", bronze, ["#262931","#141619","#090a0d"], "#100e0b", "#fff1c486");
button("ButtonHot", brightBronze, ["#45403a","#29251e","#17120e"], "#17120a", "#fff4c5be");
button("ButtonActive", brightGold, ["#694118","#42270e","#211407"], "#392008", "#fff4b1e0");
button("ButtonGold", brightGold, ["#ffeaa4","#f9cc72","#df993b"], "#93541c", "#fff9e1");
button("ButtonGoldHot", ["#ffffdf","#ffd96e","#fff9bd","#e99323","#ffe695"],
    ["#fff6c6","#ffe593","#ffbd52"], "#af7019", "#ffffff");
button("ButtonStop", ["#f79078","#b74e45","#e16853","#81362a","#af4e35"],
    ["#902b36","#6e1625","#3f0918"], "#340914", "#ffd394b8");
button("ButtonStopHot", ["#ffc596","#ed6449","#ff9674","#b6372c","#ef6b47"],
    ["#b83d3e","#982330","#5f0d1f"], "#4c1019", "#ffdbb8ce");

// Designed at 32 UI pixels. The dark outline around the route keeps it visible
// across both map folds when the minimap is scaled down.
sprite("Minimap", unitBox, [
    '<defs><linearGradient id="rim" x1="0" y1="0" x2="0.68" y2="1">',
    '<stop stop-color="#966037"/><stop offset=".19" stop-color="#ffedaa"/>',
    '<stop offset=".4" stop-color="#d5a259"/><stop offset=".72" stop-color="#8d5c2e"/>',
    '<stop offset=".91" stop-color="#ffda8d"/><stop offset="1" stop-color="#bc8446"/>',
    '</linearGradient></defs>',
    circle(15.7, "#000000dd"),
    circle(14.95, "url(#rim)"),
    circle(13.5, "#08090b", "#3d2817", .55),
    pathShape("M-8.8 -5.3 -3 -7.9 3 -5.7 8.8 -7.7V5.4L3 8 -3 5.9 -8.8 7.8Z", "#13212d"),
    pathShape("M-3 -7.9 3 -5.7V8L-3 5.9Z", "#08090b"),
    stroke("M-8.8 -5.3 -3 -7.9 3 -5.7 8.8 -7.7V5.4L3 8 -3 5.9 -8.8 7.8Z M-3 -7.9V5.9M3 -5.7V8", "#9eb3c0", 1.2),
    stroke("M-5.2 3.7 -1.25 -.25 1.05 1.35 6.05 -3.65", "#08090b", 4.2),
    pathShape("M6.9 -4.75L.05 -3.9 5.85 1.95Z", "#08090b"),
    stroke("M-5.2 3.7 -1.25 -.25 1.05 1.35 5.6 -3.2", "#ffd77c", 1.92),
    '<circle cx="-5.2" cy="3.7" r="1.75" fill="#ffdf8e" stroke="#08090b" stroke-width=".52"/>',
    pathShape("M6.6 -4.5 .9 -3.66 5.75 1.1Z", "#ffdf83"),
].join(""), 128);

// A single translucent texture keeps the map compass below movable pieces.
// Path lettering keeps the small cardinal points legible at different UI scales.
const compassIvory = "#fff6dd";
const compassParts = [
    circle(35, "#030509aa", "#08090b99", 1.5),
    circle(34, "none", "#f1d49799", 1),
    stroke("M-21 -21l4 4M21 -21l-4 4M-21 21l4 -4M21 21l-4 -4", "#eed5a08c", 1.35),
    circle(11, "none", "#e8cf987d", 1),
    // Faceted four-point rose with its north point and N in gold.
    pathShape("M0 -17L4 0H-4Z", "#ffdb84"),
    pathShape("M0 -17L4 0H0Z", "#db9138"),
    pathShape("M-15 0L0 -3.8 15 0 0 3.8Z M0 15L-3.8 0H3.8Z", "#f8edd6"),
    pathShape("M-15 0H15L0 3.8Z M0 15V0H3.8Z", "#b09d79"),
    circle(2.9, "#18191b", "#ffdd8d", 1.3),
    stroke("M-3.5 -20.8V-30.1L3.5 -20.8V-30.1", "#ffe09a", 2.25),
    stroke("M28.3 -4.4H22V4.4H28.3M22 0H27.2", compassIvory, 2.05),
    stroke("M3.15 21.1C1.2 19.6 -3.25 19.95 -3.25 22.25C-3.25 25.4 3.25 23.95 3.25 27C3.25 29.7 -1.25 30.1 -3.4 28.5", compassIvory, 2.05),
    stroke("M-30.2 -4.4L-27.9 4.4 -25 -3.1 -22.1 4.4 -19.8 -4.4", compassIvory, 1.95),
];
sprite("Compass", "-36 -36 72 72", compassParts.join(""), 128);
// Only the historical navigation comparison uses a south-up floor.
// Rotate the rose, then move the four upright letters to their new positions.
function southCompass() {
    const body = '<g transform="rotate(180)">' + compassParts.slice(0,-4).join("") + '</g>' +
        compassParts.slice(-4).map((letter,i) =>
            '<g transform="translate(' + ["0 51","-50 0","0 -51","50 0"][i] + ')">' + letter + '</g>').join("");
    return render({width:128,height:128,viewBox:"-36 -36 72 72",body});
}
const guideBox = "0 0 20 20";

// Neutral pin used for saved baselines.
const pinBox = "-48 -48 96 96";
sprite("Pin", pinBox,
    circle(47, "#09060740") + circle(45.5, "#0906075c") +
    circle(45, "#ffdf9e") + circle(42, "#322315", "#1b1411", 4), 128);
// Point right. Tip at (0.9, 0.5), notch at (0.308, 0.5) in normalized UVs.
const head = "M18 10L2 1.36 6.16 10 2 18.64Z";
sprite("Head", guideBox, stroke(head, "#11141c", 2.65) +
    pathShape(head, "#ffdf83") + stroke(head, "#ffdf83", 0.55));
sprite("Handle", "-5 -5 10 10", circle(3, "#fff2b8", "#141b23", 2.8) + circle(3, "#fff2b8"));
// Actual player positions are separate from editable role markers.
sprite("UnitDot", "-8 -8 16 16", circle(6.1, "#ffffff", "#04070a", 2.4));
// The board projects the circle into each arena's yard scale. Its outer
// line is drawn separately so the outline width is independent of radius.
sprite("RangeFill","-64 -64 128 128",'<defs><radialGradient id="range">'+
    '<stop offset="0" stop-color="white" stop-opacity=".44"/>'+
    '<stop offset=".8" stop-color="white" stop-opacity=".73"/>'+
    '<stop offset=".99" stop-color="white"/></radialGradient></defs>'+
    circle(64,"url(#range)"),128);
// Planning diagrams only. These white masks take the spell's color at runtime.
// A broken edge and outlying bubbles distinguish illustrative ground effects
// from exact, circular yard ranges. The dark interior stays translucent.
const poolContour="M-22-5Q-28-13-18-16L-11-16Q-9-23-4-21T6-20Q15-24 16-15Q17-11 21-9C28-8 28 1 22 4Q18 6 21 10C20 19 15 16 10 19C6 24-1 24-5 20Q-11 13-17 18C-24 18-26 11-22 8Q-29 3-22-5Z";
sprite("RangePool","-32 -32 64 64",
    '<defs><radialGradient id="p"><stop offset="0" stop-color="#151515" stop-opacity=".46"/>'+
    '<stop offset=".6" stop-color="#383838" stop-opacity=".74"/>'+
    '<stop offset=".82" stop-color="#ababab" stop-opacity=".72"/>'+
    '<stop offset="1" stop-color="white" stop-opacity=".25"/></radialGradient>'+
    '<radialGradient id="glow"><stop offset=".44" stop-color="white" stop-opacity=".48"/>'+
    '<stop offset=".86" stop-color="white" stop-opacity=".28"/><stop offset="1" stop-color="white" stop-opacity="0"/></radialGradient></defs>'+
    circle(31,"url(#glow)")+
    '<path d="'+poolContour+'" fill="url(#p)" stroke="#2e2e2e" stroke-width="2.6" stroke-opacity=".84"/>'+
    '<path d="'+poolContour+'" fill="none" stroke="white" stroke-width="1.7" stroke-dasharray="28 5 18 10 51 2" stroke-linecap="round"/>'+
    stroke("M-15 9Q-20-3-9-8M10 13Q16 11 17 5M-5-16L2-16","#d6d6d6",1.25)+
    '<g fill="white"><circle cx="-12" cy="4" r="2"/><circle cx="-1" cy="2" r="1.4"/>'+
    '<circle cx="5" cy="12" r="1.6"/><circle cx="-8" cy="-15" r="1.3"/>'+
    '<circle cx="-25" cy="-16" r="1.8"/><circle cx="21" cy="18" r="2"/><circle cx="16" cy="23" r="1.3"/>'+
    '<circle cx="-11" cy="23" r="1.3"/><circle cx="5" cy="-26" r="1.6"/></g>'+
    '<g fill="none" stroke="white" stroke-width="2.2"><circle cx="8" cy="-6" r="3.7"/><circle cx="-6" cy="9" r="2.1"/></g>',128);
sprite("RangeZone","-64 -64 128 128",
    '<defs><radialGradient id="z"><stop offset="0" stop-color="white" stop-opacity=".08"/>'+
    '<stop offset=".88" stop-color="white" stop-opacity=".34"/>'+
    '<stop offset="1" stop-color="white" stop-opacity=".52"/></radialGradient></defs>'+
    circle(62.65,"url(#z)","white",2.7),128);
sprite("RangePulse","-64 -64 128 128",
    '<g fill="none" stroke-width="3.2" stroke="white" stroke-linecap="round">'+
    '<circle r="40" stroke-dasharray="10 7.95"/><circle r="59" stroke-opacity=".74" stroke-dasharray="12 8.6"/></g>',128);
for (const [name, color] of [["Selection","#fff2b8"], ["EraseSelection","#ff877b"]]) {
    sprite(name, "-18 -18 36 36", circle(15.8, "none", "#141b23", 3.0) +
        circle(15.8, "none", color, 1.7));
}

// TGA image type 2, straight alpha, BGRA, bottom-left origin.
function tga(rgba, width, height) {
    assert([64, 128, 256].includes(width) && [64, 128].includes(height));
    assert.equal(rgba.length, width * height * 4);
    const result = Buffer.alloc(18 + rgba.length);
    result[2] = 2;
    result.writeUInt16LE(width, 12);
    result.writeUInt16LE(height, 14);
    result[16] = 32;
    result[17] = 8;
    let i = 18;
    for (let y = height - 1; y >= 0; y--) {
        for (let x = 0; x < width; x++) {
            const p = (y * width + x) * 4;
            result[i++] = rgba[p + 2];
            result[i++] = rgba[p + 1];
            result[i++] = rgba[p];
            result[i++] = rgba[p + 3];
        }
    }
    return result;
}

async function render({width, height, viewBox, body}) {
    // Supersample paths so small toolbar diagonals and fine rings stay legible.
    const source = '<svg xmlns="http://www.w3.org/2000/svg" width="' + (width * 4) +
        '" height="' + (height * 4) + '" viewBox="' + viewBox + '">' + body + '</svg>';
    return sharp(Buffer.from(source)).resize(width, height, {kernel:"lanczos3"})
        .ensureAlpha().raw().toBuffer();
}

async function main() {
    const checking = process.argv.includes("--check");
    if (!checking) fs.mkdirSync(output, {recursive:true});
    for (const [name, shape] of shapes) {
        const file = path.join(output, name + ".tga");
        const raw = await render(shape);
        assert(raw.some((v, i) => i % 4 === 3 && v === 255), "Empty sprite " + name);
        if(name==="WindowRim") assert(raw[shape.width*4-1]===255 && raw.at(-1)===0, "Open rim interior");
        else if(name==="HeaderWash") assert(raw[3]<4 && raw[shape.width*4-1]===255, "Header must be dark on the left");
        else if(name==="PickerShade") assert(raw[3]<25 && raw.at(-1)===255,"Picker gradient");
        else if(name.endsWith("Wash")) assert(raw[3]===255 && raw.at(-1)<4, "Gradient " + name);
        else assert(raw[3] === 0, "Opaque corner " + name);
        const bytes = tga(raw, shape.width, shape.height);
        if (checking) assert(bytes.equals(fs.readFileSync(file)), "Regenerate " + name);
        else if (!fs.existsSync(file) || !bytes.equals(fs.readFileSync(file))) fs.writeFileSync(file, bytes);
    }
    console.log((checking ? "Verified " : "Built ") + shapes.size + " UI sprites.");
}
module.exports={tga,southCompass};
if (require.main === module) main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
