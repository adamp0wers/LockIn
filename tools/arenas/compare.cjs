// Local visual check. Both images use the normalized crop from Canvas.lua.
// Paths are deliberately relative so none of the source renders is embedded.
"use strict";
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const {ROOT,OUT,pad}=require("./render.cjs");
const source=path.join(ROOT,"tools/hyjal/source");
const index=require(path.join(source,"asset-index.json"));
const plans=require(path.join(source,"roomPlans.json"));
const encounters=require(path.join(source,"encounters.json"));
const rows=plans.map((plan,i)=>{
    const id=pad(i+1),ref=index.gameAssets.arena[i],name=encounters[i].n;
    assert.match(ref,/^assets\/arenas\/\d\d-[a-z0-9-]+\.webp$/);
    assert(fs.existsSync(path.join(source,ref)) && fs.existsSync(path.join(OUT,id+".webp")));
    return {id,name,crop:plan.crop||[0,0,640],newMap:"../tools/arenas/compiled/"+id+".webp",reference:"../tools/hyjal/source/"+ref};
});
assert.equal(rows.length,13);
const template=fs.readFileSync(path.join(__dirname,"compare.html"),"utf8");
const page=template.replace("/*ARENAS*/",JSON.stringify(rows).replaceAll("<","\\u003c"));
const dest=path.join(ROOT,"dist/EncounterCoordinator-arenas.html");
if(process.argv.includes("--check"))assert.equal(fs.readFileSync(dest,"utf8"),page,"Rebuild the comparison");
else fs.writeFileSync(dest,page);
console.log("13 private map comparisons, identical framing for both layers.");
