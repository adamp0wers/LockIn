// Exercise the actual Lua toolbar and map on the offline two-client preview.
"use strict";
const assert = require("node:assert/strict");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const {chromium} = require("playwright");

async function run(browser) {
    const page = await browser.newPage({viewport:{width:1660,height:964}});
    const errors=[];
    page.on("pageerror",e=>errors.push(e.message));
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url()))errors.push(r.url());});
    page.setDefaultTimeout(12000);
    await page.context().setOffline(true);
    const file=process.env.EC_PREVIEW || path.resolve(__dirname,"../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    const mouse=page.mouse;
    const widget=async (name,id=1)=>{
        await page.waitForFunction(([n,i])=>window.ecPreviewWidgets(i).some(w=>w.name===n),[name,id]);
        return page.evaluate(([n,i])=>window.ecPreviewWidgets(i).find(w=>w.name===n),[name,id]);
    };
    const click=async name=>{const b=await widget(name);await mouse.click(b.x+b.width/2,b.y+b.height/2);};
    const view=async target=>page.locator('button[data-view="'+target+'"]').click();
    const point=async (x,y,id=1)=>{const b=await widget("Board",id);return [b.x+x*b.width/720,b.y+y*b.height/400];};
    const tap=async (x,y,button="left")=>mouse.click(...await point(x,y),{button});
    const slide=async (x,y)=>mouse.move(...await point(x,y));
    const draw=async (...points)=>{
        await slide(...points[0]);await page.waitForTimeout(80);await mouse.down();
        for (const xy of points.slice(1)){await slide(...xy);await page.waitForTimeout(70);}
        await mouse.up();
    };
    const token=async kind=>page.evaluate(k=>window.ecPreviewTokens(1).find(t=>t.kind===k),kind);
    const sync=async ()=>page.waitForFunction(()=>window.ecPreviewStatus().includes(',-,0,1,equal,open'));
    const shade=async (x,y,id=1)=>page.evaluate(([x,y,id])=>{
        const c=document.querySelector(id===1?"#leader canvas":"#viewer canvas");
        const r=c.getBoundingClientRect(), b=window.ecPreviewWidgets(id).find(w=>w.name==="Board");
        const dx=(b.x-r.x+b.width*x/720)*c.width/r.width,dy=(b.y-r.y+b.height*y/400)*c.height/r.height;
        const rgb=c.getContext("2d").getImageData(Math.round(dx),Math.round(dy),1,1).data;
        return rgb[0]-rgb[1];
    },[x,y,id]);
    const shot=async name=>{
        const dir=process.env.EC_SHOTS;
        if(dir)await page.locator("#leader canvas").screenshot({path:path.join(dir,"board-"+name+".png")});
    };
    await view("leader");await sync();
    await click("Tank");await tap(276,177);
    await tap(276,177);
    await draw([291,162],[308,145]);
    let tank=await token("t");
    assert.equal(tank.x,276);assert.equal(tank.y,177);
    assert.equal(tank.iconScale,160);assert.equal(tank.textScale,undefined);
    await draw([293,193],[313,193]);
    tank=await token("t");
    assert.equal(tank.iconScale,160);assert.equal(tank.textScale,150);
    await click("Label");await tap(446,253);
    const input=page.locator('#leader .pad input:visible');
    await input.fill("Stack here");await input.press("Enter");
    await slide(446,253);await page.waitForTimeout(160);
    await draw([501,253],[525,253]);
    const text=await token("l");
    assert.equal(text.textScale,160);assert.equal(text.text,"Stack here");
    await click("Danger");
    const before=await shade(220,232);
    await draw([202,161],[209,191],[220,232],[249,265],[273,278],[304,287]);
    await click("Move");
    const red=await shade(220,232);
    assert.ok(red>before+48,"Expected translucent red paint on the field");
    await click("Undo");assert.ok(Math.abs(await shade(220,232)-before)<8);
    await click("Redo");assert.ok(Math.abs(await shade(220,232)-red)<8);
    await click("Danger");await tap(220,232,"right");await click("Move");
    assert.ok(Math.abs(await shade(220,232)-before)<8);
    await click("Undo");await click("Danger");
    await draw([399,121],[444,140],[471,162],[488,191]);
    await click("Move");await tap(276,177);await slide(52,44);await page.waitForTimeout(150);
    await shot("handles");
    await view("both");await sync();
    await page.waitForFunction(()=>window.ecPreviewTokens(2).some(t=>t.iconScale===160));
    assert.deepEqual(await page.evaluate(()=>window.ecPreviewTokens(2)),await page.evaluate(()=>window.ecPreviewTokens(1)));
    assert.ok(await shade(220,232,2)>before+40,"Recipient missed the painted hazard");
    assert.ok(!await page.evaluate(()=>window.ecPreviewWidgets(2).some(w=>w.name==="Danger")));
    assert.deepEqual(errors,[]);
    assert.equal(await page.locator("#warning").innerText(),"");
    console.log("PASS  responsive grips, painted danger, right-click removal, undo/redo and member view");
}
(async()=>{
    const browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)});
    try {await run(browser);}finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
