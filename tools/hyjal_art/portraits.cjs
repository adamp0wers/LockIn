// CreatureDisplayInfo IDs used by the Forever client. No image files are
// downloaded or embedded. See Media/Credits.txt for the encounter records.
"use strict";
const path=require("node:path"),fs=require("node:fs"),assert=require("node:assert/strict");
const portraits=require("./source/portraits.json"),plans=require("../hyjal/source/roomPlans.json");
const dest=path.resolve(__dirname,"../../EncounterCoordinator/PortraitData.lua");
function lua(v) {
    if(Array.isArray(v))return "{"+v.map(lua).join(",")+"}";
    if(typeof v==="object")return "{"+Object.entries(v).map(([key,value])=>key+"="+lua(value)).join(", ")+"}";
    return JSON.stringify(v);
}
const lines=["-- Generated from tools/hyjal_art/source/portraits.json by portraits.cjs.","local _,EC=...","EC.PortraitData={"];
assert.equal(Object.keys(portraits).length,plans.length);
for(const [key,item] of Object.entries(portraits)){
    const plan=plans[+key-1];
    // A friendly objective has its own palette slot. Keep the original enemy
    // slots stable for saved boards and align phases with the handoff positions.
    if(item.friendly!==undefined) {
        assert(Number.isInteger(item.friendly)&&item.friendly>=1&&item.friendly<=item.faces.length);
        assert(item.names[item.friendly-1]?.trim());
        assert(item.phases.every(slots=>!slots.includes(item.friendly)));
    }
    if(item.faces.length>1) {
        assert.equal(item.faces.length,item.names.length);
        assert.equal(item.phases.length,plan.views.length);
        item.phases.forEach((slots,i)=>{
            assert.equal(slots.length,plan.views[i][3].length);
            if(plan.small)assert.equal(slots.length,plan.small[i][3].length);
            assert(slots.every(n=>n>=1&&n<=item.faces.length));
        });
    }else if(item.forms){
        assert.equal(item.forms.length,plan.views.length);
        assert.equal(item.forms.length,item.formNames.length);
    }
    assert([...item.faces,...(item.forms||[])].every(n=>Number.isSafeInteger(n)&&n>0));
    lines.push("    ["+key+"]="+lua(item)+",");
}
lines.push("}","");
if(process.argv.includes("--check"))assert.equal(fs.readFileSync(dest,"utf8").replaceAll("\r",""),lines.join("\n"));
else fs.writeFileSync(dest,lines.join("\n"));
console.log("13 encounters, "+Object.values(portraits).flatMap(p=>[...p.faces,...(p.forms||[])]).length+" in-game creature displays");
