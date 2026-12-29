// Export individual original launcher illustrations as WoW button textures.
// No part of the icon set substitutes for a spell or creature portrait.
"use strict";
const fs = require("node:fs"), path = require("node:path"), assert = require("node:assert/strict");
const sharp = require("sharp");
const {tga} = require("../hyjal_art/build.cjs");
const arrows = require("./arrows.cjs");
const root=path.resolve(__dirname,"../..");
const check=process.argv.includes("--check");
const names=["Compass","Crimson Standard","War Table","Rally Horn","Crossed Blades",
    "Moon Owl","Emerald Stag","Night Raven","Amber Dragon","Elder Tree",
    "Strategy","Rune Eye","Waypoint","Rally Crown","Pathfinder",
    "Torch","War Drum","Signal","Pocket Captain","Skyreach"];
function write(file,data) {
    if(check) assert(fs.readFileSync(file).equals(data), "Stale "+file);
    else if(!fs.existsSync(file)||!fs.readFileSync(file).equals(data)) fs.writeFileSync(file,data);
}
const dataUri=(b,t="png")=>"data:image/"+t+";base64,"+b.toString("base64");
async function compileChoice(num) {
    const number=String(num).padStart(2,"0");
    const arrow=arrows[num-names.length-1];
    const source=arrow?arrow.svg:path.join(__dirname,"source",number+".png");
    const info=await sharp(source).metadata();
    assert(info.width===info.height && info.width>=(arrow?256:512));
    // One common circular hit-area, a dark keyline and a slim warm rim.
    // Rasterize the frame at 4x, then export straight-alpha BGRA for WoW.
    const mask=Buffer.from('<svg width="256" height="256"><circle cx="128" cy="128" r="126" fill="white"/></svg>');
    const rim=Buffer.from('<svg width="256" height="256"><defs><linearGradient id="g" x1=".25" y1="0" x2=".68" y2="1"><stop stop-color="#ffdfa0"/><stop offset=".45" stop-color="#97622c"/><stop offset=".75" stop-color="#f1c365"/><stop offset="1" stop-color="#865323"/></linearGradient></defs>'+
        '<g fill="none" cx="128" cy="128"><circle cx="128" cy="128" r="116.5" fill="none" stroke="#120e0b" stroke-width="19"/><circle cx="128" cy="128" r="116.5" stroke="url(#g)" stroke-width="10"/></g></svg>');
    const face=arrow?sharp(source):sharp(source).resize(222,222).extend({top:17,right:17,bottom:17,left:17,extendWith:"copy"});
    if(num===23){
        assert.equal(arrow.name,"Default");
        // Render the project avatar from the same vectors at 4x its upload
        // resolution. Keep the avatar outside the game archive.
        const render=svg=>sharp(svg,{density:450}).resize(1600,1600).png().toBuffer();
        const [art,cutout,outline]=await Promise.all([source,mask,rim].map(render));
        const logo=await sharp(art).ensureAlpha().composite([{input:cutout,blend:"dest-in"},{input:outline}]).png().toBuffer();
        const avatar=await sharp(logo).resize(400,400).png().toBuffer();
        write(path.join(root,"dist","EncounterCoordinator-400.png"),avatar);
    }
    const framed=await face.ensureAlpha().composite([{input:mask,blend:"dest-in"},{input:rim}]).png().toBuffer();
    const raw=await sharp(framed).resize(64,64,{kernel:sharp.kernel.lanczos3}).ensureAlpha().raw().toBuffer();
    assert(raw[3]===0 && raw[(32*64+32)*4+3]===255);
    const target=path.join(root,"EncounterCoordinator","Media","UI","Choice"+number+".tga");
    write(target,tga(raw,64,64));
    const png=await sharp(raw,{raw:{width:64,height:64,channels:4}}).png().toBuffer();
    return {num,number,name:arrow?arrow.name:names[num-1],src:dataUri(png)};
}
async function main(){
    const items=[];
    for(let i=1;i<=names.length+arrows.length;i++) items.push(await compileChoice(i));
    assert.equal(new Set(items.map(i=>i.src)).size,30);
    const file=path.join(__dirname,"picker.html");
    const terrain=fs.readFileSync(path.join(root,"tools/hyjal/source/assets/arenas/01-bandalar.webp"));
    const toc=fs.readFileSync(path.join(root,"EncounterCoordinator/EncounterCoordinator.toc"),"utf8");
    const version=toc.match(/## Version: ([\d.]+)/)[1];
    const launcher=fs.readFileSync(path.join(root,"EncounterCoordinator/Launcher.lua"),"utf8");
    const [,count,defaultChoice]=launcher.match(/local ICON_SIZE,ICON_COUNT,DEFAULT_ICON=\d+,(\d+),(\d+)/);
    assert.equal(Number(count),items.length);
    assert.equal(Number(defaultChoice),23);
    assert(toc.includes("## Title: Encounter Coordinator\n")||toc.includes("## Title: Encounter Coordinator\r\n"));
    assert(toc.includes("Choice"+defaultChoice+".tga"));
    const html=fs.readFileSync(file,"utf8").replace(/\r\n/g,"\n")
        .replace("/*TERRAIN*/",dataUri(terrain,"webp")).replaceAll("@@VERSION@@",version);
    for(const [page,choices] of [["icons",items.slice(0,names.length)],["arrows",[items[14],...items.slice(names.length)]]]){
        const content=html.replace("/*ICON_DATA*/",JSON.stringify(choices)).replaceAll("@@PAGE@@",page);
        write(path.join(root,"dist","EncounterCoordinator-"+page+".html"),Buffer.from(content));
    }
    console.log((check?"Verified":"Built")+" 30 minimap choices, original picker and arrow comparison.");
}
main().catch(err=>{console.error(err);process.exitCode=1;});
