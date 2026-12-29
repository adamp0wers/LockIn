// Build the two comparison pages. Linked portraits are optional, with local
// markers for offline use. No remote images are fetched by this builder.
// Run with Node and sharp. The game addon and simulator are independent of this page.
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const sharp = require("sharp");
const {strict: assert} = require("node:assert");
const root = path.resolve(__dirname, "../..");
const source = path.join(root,"tools/hyjal/source");
const media = path.join(root,"LockIn/Media");
const read = file => fs.readFileSync(file,"utf8");
const data = name => JSON.parse(read(path.join(source,name + ".json")));
const index = data("asset-index");

// Combine both source damage slots into one consecutive series. Only the
// in-memory placement fields change. Coordinates and encounter text are kept.
function roomPlans() {
    const plans=data("roomPlans");
    for(const room of plans){
        for(const phase of [...room.views,...(room.small||[])]){
            const fields=phase[2].trim().split(/\s+/);
            assert.equal(fields.length%3,0);
            for(let i=0;i<fields.length;i+=3){
                if(/^[MR]\d*$/.test(fields[i]))fields[i]="D";
                assert(/^[THD]\d*$/.test(fields[i]));
            }
            phase[2]=fields.join(" ");
        }
    }
    return plans;
}

function original(file) {
    const mime = {".webp":"webp",".jpg":"jpeg",".png":"png"}[path.extname(file)];
    const resolved = path.resolve(source,file);
    assert(mime && resolved.startsWith(path.join(source,"assets") + path.sep));
    return "data:image/" + mime + ";base64," + fs.readFileSync(resolved).toString("base64");
}

async function texture(key) {
    if (key==="CompassSouth") {
        const pixels=await require("../hyjal_art/build.cjs").southCompass();
        const png=await sharp(pixels,{raw:{width:128,height:128,channels:4}}).png().toBuffer();
        return "data:image/png;base64,"+png.toString("base64");
    }
    if (key==="Minimap") key="Choice31";
    const src = fs.readFileSync(path.join(media,"UI",key+".tga"));
    const width=src.readUInt16LE(12),height=src.readUInt16LE(14);
    assert(src[2]===2 && src[16]===32 && src[17]===8);
    const pixels=Buffer.alloc(width*height*4);
    for (let y=0;y<height;y++) {
        for (let x=0;x<width;x++) {
            const i=(y*width+x)*4,j=18+((height-y-1)*width+x)*4;
            pixels[i]=src[j+2];pixels[i+1]=src[j+1];pixels[i+2]=src[j];pixels[i+3]=src[j+3];
        }
    }
    const png=await sharp(pixels,{ raw:{width,height,channels:4} }).png().toBuffer();
    return "data:image/png;base64," + png.toString("base64");
}

async function main() {
    const sprites=["Compass","CompassSouth","Enemy","Tank","Healer","DPS","GuideTank","GuideHealer","GuideDPS","Minimap","PortraitRing",
        "Move","MoveActive","Arrow","ArrowActive","Erase","EraseActive","UndoSmall","RedoSmall","Map","Expand","Collapse","Prev","Next","Close","Down"];
    const spellIndex=data("spellIndex");
    const assets={
        bosses:data("encounters"), plans:roomPlans(), pins:data("floorPins"),
        spells:{},icons:{},
        portraits:JSON.parse(read(path.join(root,"tools/hyjal_art/source/portraits.json"))),
        arenas:index.gameAssets.arena.map(original),
        floors:index.gameAssets.floor.map(original),
        marks:Object.fromEntries(Object.entries(index.raidIcons).map(([key,value])=>[key,original(value)])),
        ui:Object.fromEntries(await Promise.all(sprites.map(async key=>[key,await texture(key)]))),
        credits:read(path.join(media,"Credits.txt"))
    };
    assert.equal(assets.bosses.length,13);
    assert.equal(assets.pins.length,assets.bosses.length);
    assert.equal(assets.floors.length,4);
    for (const boss of assets.bosses) {
        const entries=assets.spells[boss.slug]={};
        for (const [key,detail] of boss.moves) {
            if(!detail)continue;
            const entry=spellIndex[boss.slug][key];
            if(key==="Kathris emerges" && entry.target==="npc=254472"){
                // This is an encounter transition. The only optional artwork
                // is the actual creature portrait, shared with the next boss.
                entries[key]={display:assets.portraits[7].faces[0],short:"NPC"};
            }else if(key==="Fragmented Souls" && entry.target==="spell=1270187"){
                // The linked spell is Soul Vigor, a separate buff.
                entries[key]={short:"Souls"};
            }else{
                const match=/^spell=(\d+)$/.exec(entry.target);
                assert(match && entry.label===key+" · Spell "+match[1],"Unmatched spell "+key);
                const file=index.spellImages[entry.icon];
                assert(file && file.startsWith("assets/spells/"),"Missing spell image "+key);
                assets.icons[entry.icon] ??= original(file);
                entries[key]=entry;
            }
        }
    }
    const part=file=>read(path.join(__dirname,file));
    const scripts=[part("../preview/portraits.js"),part("navigation.js")].join("\n");
    assert(!/<\/script/i.test(scripts));
    const html=part("page.html")
        .replace("/*STYLE*/",()=>part("navigation.css")+"\n"+part("variants.css"))
        .replace("/*ASSETS*/",()=>JSON.stringify(assets).replaceAll("<","\\u003c"))
        .replace("/*SCRIPT*/",()=>scripts);
    const dest=path.join(root,"dist","LockIn-navigation.html");
    fs.mkdirSync(path.dirname(dest),{recursive:true});
    fs.writeFileSync(dest,html);
    fs.writeFileSync(path.join(root,"dist","LockIn-fonts.html"),html
        .replace('data-preview="layouts"','data-preview="fonts"')
        .replace("Navigation layouts","Pinned briefing fonts")
        .replace("Navigation layout","Font selection"));
    console.log("Built "+dest+" ("+fs.statSync(dest).size.toLocaleString("en-US")+" bytes)");
}
main().catch(e=>{console.error(e);process.exitCode=1});
