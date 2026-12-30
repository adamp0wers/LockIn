// Use the offline preview's two real Lua clients. No requests for item art.
"use strict";
const {chromium}=require("playwright");
const {pathToFileURL}=require("node:url");
const path=require("node:path");
const assert=require("node:assert/strict");
const fs=require("node:fs");

// The reviewed snapshot supplies expectations. Do not pin observations
// to the counts from the developer's first research pass.
const loot=[];
let boss,sample;
for(const line of fs.readFileSync(path.join(__dirname,"../LockIn/LootData.lua"),"utf8").split(/\r?\n/)){
    const source=line.match(/^source\((\d+),\w+,(\w+)\)/);
    if(source){boss=Number(source[1]);sample=Number(source[2]);}
    if(!line.startsWith("item("))continue;
    const args=line.slice(5,-1).replace(/"(?:\\.|[^"\\])*"|(?<=,)nil(?=,|$)/g,m=>m==="nil"?"null":m);
    const [id,name,kind,slot,level,,,count]=JSON.parse("["+args+"]");
    loot.push({boss,id,name,kind,slot,level,count,sample});
}
const quantity=matches=>matches.length+(matches.length===1?" item":" items");
const firstBoss=quantity(loot.filter(item=>item.boss===1||item.boss===0));
const tokens=quantity(loot.filter(item=>item.kind==="Tier Token"));
const grasp=loot.find(item=>item.id===278209);

async function run(browser){
    const page=await browser.newPage({viewport:{width:1680,height:940}});
    const errors=[];
    page.setDefaultTimeout(12000);
    page.on("pageerror",e=>errors.push(e.message));
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url()))errors.push(r.url());});
    await page.context().setOffline(true);
    const file=process.env.EC_PREVIEW||path.resolve(__dirname,"../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    const find=async(name,id=1)=>{
        const r=await page.evaluate(([name,id])=>window.ecPreviewWidgets(id).find(w=>w.name===name),[name,id]);
        assert(r,"Missing "+name+" on client "+id);
        return [r.x+r.width/2,r.y+r.height/2];
    };
    const click=async(name,id)=>page.mouse.click(...await find(name,id));
    const text=(s,id=1)=>page.waitForFunction(([s,i])=>window.ecPreviewText(i).includes(s),[s,id]);
    const rate=(item,id=1)=>page.waitForFunction(([expected,i])=>{
        const displayed=window.ecPreviewText(i).filter(t=>/^\d+\.\d+%$/.test(t));
        return displayed.some(t=>Math.abs(parseFloat(t)-expected)<(expected<1 ? .00501 : .05001));
    },[100*item.count/item.sample,id]);
    const status=()=>page.evaluate(()=>window.ecPreviewStatus());
    const start=await status();
    await click("Loot");
    await text(firstBoss);
    const input=page.getByRole("textbox",{name:"Search loot"});
    assert.equal(await input.count(),1);
    // Reuse the same button for two different results. Its accessible name
    // must follow the current item even if the catalog order has changed.
    await input.fill("278513");
    await text("1 item");
    await find("Belt of Fallen Kingdoms");
    await input.fill("278209");
    await text("Bandalar's Grasp");
    await page.mouse.move(...await find("Bandalar's Grasp"));
    await text("Wowhead · "+grasp.count+" drops in "+grasp.sample+" records");
    await text("One-Hand fist weapon · ilvl 70 · Item 278209");
    await input.fill("");
    await text(firstBoss);
    // The pointer is still over the first row when the filter clears.
    await page.mouse.wheel(0,190);
    await page.waitForFunction(()=>window.ecPreviewText(1).some(t=>/^2 \/ \d+$/.test(t)));
    await click("Previous briefing page");
    await input.fill("plate waist");
    await text(quantity(loot.filter(i=>i.boss===1&&i.kind==="Plate"&&i.slot==="Waist")));
    await text("Belt of Fallen Kingdoms");
    await input.fill("mossmane");
    await text("No matching loot");
    await click("Loot for all bosses");
    await text("Mossmane Groverunner");
    await text("The Wild King · Mount");
    await rate(loot.find(item=>item.id===280603));
    await input.fill("ilvl 75");
    await text(quantity(loot.filter(i=>i.level===75)));
    await input.press("ArrowDown");
    await page.waitForFunction(()=>window.ecPreviewText(1).some(t=>/^2 \/ \d+$/.test(t)));
    await input.press("Escape");
    await text(quantity(loot));
    assert.equal(await input.inputValue(),"");
    assert.equal(await input.evaluate(el=>el===document.activeElement),false);
    await input.fill("token");
    await text(tokens);
    await text("Corrupted Chestguard of the Harbinger");
    await input.press("Enter");
    await page.mouse.move(12,12);
    if(process.argv[2])await page.locator("#leader .pad").screenshot({path:process.argv[2]});
    await click("Quick calls");
    assert.equal(await input.count(),0);
    await click("Loot");
    await text(tokens);
    await page.locator('button[data-view="viewer"]').click();
    await click("Loot",2);
    await text(firstBoss,2);
    await page.locator('#viewer input[aria-label="Search loot"]').fill("278209");
    await text("1 item",2);
    await rate(grasp,2);
    await click("Collapse briefing",2);
    await click("Briefing",2);
    await text("Bandalar's Grasp",2);
    await page.locator('button[data-view="leader"]').click();
    await text(tokens);
    assert.equal(await status(),start);
    assert.equal(await page.locator("#warning").textContent(),"");
    assert.deepEqual(errors,[]);
    console.log("PASS  search, raid and boss scope, hover, wheel, keyboard, and independent loot filters in a live session");
}

(async()=>{
    const browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||
        (process.platform==="win32"?"msedge":undefined)});
    try{await run(browser);}finally{await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
