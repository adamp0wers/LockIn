// Export individual original launcher illustrations as WoW button textures.
// No part of the icon set substitutes for a spell or creature portrait.
"use strict";
const fs = require("node:fs"), path = require("node:path"), assert = require("node:assert/strict");
const sharp = require("sharp");
const {tga} = require("../hyjal_art/build.cjs");
const arrows = require("./arrows.cjs");
const focus = require("./focus.cjs");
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
const focusStart = names.length + arrows.length + 1;
async function compileChoice(num,defaultChoice) {
    const number=String(num).padStart(2,"0");
    const flat=focus[num-focusStart];
    const vector=flat || arrows[num-names.length-1];
    const source=vector?vector.svg:path.join(__dirname,"source",number+".png");
    const info=await sharp(source).metadata();
    assert(info.width===info.height && info.width>=(vector?256:512));
    // Preserve the legacy rim on 01–30. The flat icons include their own edge.
    // Rasterize the frame at 4x, then export straight-alpha BGRA for WoW.
    const mask=Buffer.from('<svg width="256" height="256"><circle cx="128" cy="128" r="126" fill="white"/></svg>');
    const rim=Buffer.from('<svg width="256" height="256"><defs><linearGradient id="g" x1=".25" y1="0" x2=".68" y2="1"><stop stop-color="#ffdfa0"/><stop offset=".45" stop-color="#97622c"/><stop offset=".75" stop-color="#f1c365"/><stop offset="1" stop-color="#865323"/></linearGradient></defs>'+
        '<g fill="none" cx="128" cy="128"><circle cx="128" cy="128" r="116.5" fill="none" stroke="#120e0b" stroke-width="19"/><circle cx="128" cy="128" r="116.5" stroke="url(#g)" stroke-width="10"/></g></svg>');
    const face=vector?sharp(source):sharp(source).resize(222,222).extend({top:17,right:17,bottom:17,left:17,extendWith:"copy"});
    if(flat){
        const avatar=await sharp(source,{density:450}).resize(400,400).png().toBuffer();
        write(path.join(root,"dist","LockIn-"+number+".png"),avatar);
        if(num===defaultChoice)write(path.join(root,"dist","LockIn-400.png"),avatar);
    }
    const framed=flat?source:await face.ensureAlpha().composite([{input:mask,blend:"dest-in"},{input:rim}]).png().toBuffer();
    const raw=await sharp(framed).resize(64,64,{kernel:sharp.kernel.lanczos3}).ensureAlpha().raw().toBuffer();
    assert(raw[3]===0 && raw[(32*64+32)*4+3]===255);
    const target=path.join(root,"LockIn","Media","UI","Choice"+number+".tga");
    write(target,tga(raw,64,64));
    const png=await sharp(raw,{raw:{width:64,height:64,channels:4}}).png().toBuffer();
    return {num,number,name:vector?vector.name:names[num-1],src:dataUri(png)};
}
// The documentation sheet uses the same 64 px images as the WoW textures.
// Opt in because label rendering depends on locally available fonts.
async function comparisonSheet(choices){
    const layers=[];
    for(const [i,choice] of choices.entries()){
        const x=66+i*112;
        const label=Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="108" height="22">'+
            '<text x="54" y="16" text-anchor="middle" font-family="Segoe UI" font-size="14" fill="#e7e4db">'+
            choice.number+"  "+choice.name+'</text></svg>');
        layers.push({input:label,top:85,left:x-54});
        const png=Buffer.from(choice.src.split(",")[1],"base64");
        for(const [size,top] of [[60,17],[34,126],[16,178]]){
            const input=await sharp(png).resize(size,size).png().toBuffer();
            layers.push({input,top,left:x-size/2});
        }
    }
    const create={width:choices.length*112+20,height:212,channels:4,background:"#222733"};
    write(path.join(root,"dist","LockIn-icons.png"),await sharp({create}).composite(layers).png().toBuffer());
}
async function main(){
    if(!check)fs.mkdirSync(path.join(root,"dist"),{recursive:true});
    const items=[];
    const file=path.join(__dirname,"picker.html");
    const terrain=fs.readFileSync(path.join(root,"tools/arenas/compiled/01.webp"));
    const toc=fs.readFileSync(path.join(root,"LockIn/LockIn.toc"),"utf8");
    const version=toc.match(/## Version: ([\d.]+)/)[1];
    const launcher=fs.readFileSync(path.join(root,"LockIn/Launcher.lua"),"utf8");
    const [,count,defaultChoice]=launcher.match(/local ICON_SIZE,ICON_COUNT,DEFAULT_ICON=\d+,(\d+),(\d+)/);
    assert.equal(Number(count),names.length+arrows.length+focus.length);
    for(let i=1;i<=Number(count);i++)items.push(await compileChoice(i,Number(defaultChoice)));
    assert.equal(new Set(items.map(i=>i.src)).size,items.length);
    assert.equal(items[Number(defaultChoice)-1].name,"Lock In!");
    assert(toc.includes("## Title: Lock In!\n")||toc.includes("## Title: Lock In!\r\n"));
    assert(toc.includes("Choice"+defaultChoice+".tga"));
    if(process.argv.includes("--sheet"))await comparisonSheet(items.slice(focusStart-1));
    const html=fs.readFileSync(file,"utf8").replace(/\r\n/g,"\n")
        .replace("/*TERRAIN*/",dataUri(terrain,"webp")).replaceAll("@@VERSION@@",version);
    for(const [page,choices] of [["icons",items.slice(0,names.length)],["arrows",[items[14],...items.slice(names.length,focusStart-1)]],["focus",items.slice(focusStart-1)]]){
        const content=html.replace("/*ICON_DATA*/",JSON.stringify(choices)).replaceAll("@@PAGE@@",page);
        write(path.join(root,"dist","LockIn-"+page+".html"),Buffer.from(content));
    }
    console.log((check?"Verified":"Built")+" "+items.length+" minimap choices, avatar and three icon galleries.");
}
main().catch(err=>{console.error(err);process.exitCode=1;});
