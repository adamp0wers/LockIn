// Exercise the game Lua on two offline canvases. No real chat or clipboard.
"use strict";
const {chromium}=require("playwright");
const assert=require("node:assert/strict");
const path=require("node:path");
const {pathToFileURL}=require("node:url");

async function check(browser){
    const page=await browser.newPage({viewport:{width:1680,height:940}});
    const errors=[];
    page.setDefaultTimeout(9000);
    page.on("pageerror",e=>errors.push(e.message));
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url()))errors.push(r.url());});
    await page.context().setOffline(true);
    const file=process.env.EC_PREVIEW||path.resolve(__dirname,"../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    const widgets=id=>page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const center=async(name,fx=.5,fy=.5)=>{
        const w=(await widgets(1)).find(b=>b.name===name);
        assert(w,"Missing "+name);
        return [w.x+w.width*fx,w.y+w.height*fy];
    };
    const click=async name=>page.mouse.click(...await center(name));
    const status=()=>page.evaluate(()=>window.ecPreviewStatus());
    const view=name=>page.locator('button[data-view="'+name+'"]').click();
    const before=await status();
    // A bright center dot and expanding ring must appear over the same
    // logical location at either player's display scale.
    const painted=([id,fx,fy])=>{
        const board=window.ecPreviewWidgets(id).find(w=>w.name==="Board");
        const canvas=document.querySelector((id===1?"#leader":"#viewer")+" canvas");
        const bounds=canvas.getBoundingClientRect();
        const x=(board.x+board.width*fx-bounds.x)*canvas.width/bounds.width;
        const y=(board.y+board.height*fy-bounds.y)*canvas.height/bounds.height;
        const data=canvas.getContext("2d").getImageData(x-9,y-9,18,18).data;
        let gold=0;
        for(let i=0;i<data.length;i+=4)if(data[i]>224&&data[i+1]>182&&data[i+2]<196)gold++;
        return gold>4;
    };
    await click("Quick calls");
    await click("Ping map");
    await page.keyboard.press("Escape");
    assert.equal(await status(),before);
    const spots=[[.64,.53],[.31,.62],[.43,.74],[.75,.36]];
    for(const p of spots)assert.equal(await page.evaluate(painted,[1,...p]),false);
    await click("Ping map");
    for(const p of spots)await page.mouse.click(...await center("Board",...p));
    await page.mouse.move(15,15);
    for(const p of spots)await page.waitForFunction(painted,[1,...p]);
    await page.keyboard.press("Escape");
    if(process.argv[2]){
        await page.waitForTimeout(260);
        await page.locator("#leader .pad").screenshot({path:process.argv[2]});
    }
    await view("both");
    assert(!(await widgets(2)).some(b=>b.name==="Ping map"));
    for(const p of spots)await page.waitForFunction(painted,[2,...p]);
    await page.waitForTimeout(3250);
    for(const id of [1,2])for(const p of spots)assert.equal(await page.evaluate(painted,[id,...p]),false);
    await page.keyboard.down("Alt");
    await page.mouse.click(...await center("Board",.31,.62));
    await page.keyboard.up("Alt");
    for(const id of [1,2])await page.waitForFunction(painted,[id,.31,.62]);
    assert.equal(await status(),before);
    console.log("PASS  four rapid pings, Escape, expiry and Alt-click on both live maps");
    await view("leader");
    const draft=page.locator("#leader textarea:visible");
    await click("Draft /rw · Force of Nature");
    assert.equal(await draft.inputValue(),"/rw Trees to boss. Wait for pickup, then cleave.");
    await draft.press("Escape");
    await click("Edit /rw");
    await draft.fill("Save defensives for the roots.");
    await click("Save");
    await click("Draft /rw · Raid warning");
    assert.equal(await draft.inputValue(),"/rw Save defensives for the roots.");
    await draft.press("Escape");
    await click("Loot");
    assert(!(await widgets(1)).some(w=>w.name.startsWith("Draft /rw")));
    assert.equal(await status(),before);
    assert.equal(await page.locator("#warning").textContent(),"");
    assert.deepEqual(errors,[]);
    console.log("PASS  per-call and customized warning drafts stay local and disappear off Quick calls");
}

(async()=>{
    const browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||
        (process.platform==="win32"?"msedge":undefined)});
    try{await check(browser);}finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
