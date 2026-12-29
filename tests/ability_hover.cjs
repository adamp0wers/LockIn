// Verify the real packaged Lua through pointer input in the offline preview.
"use strict";
const {chromium} = require("playwright");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const assert = require("node:assert/strict");

async function verify(browser) {
    const page = await browser.newPage({viewport: {width: 1740, height: 850}});
    page.setDefaultTimeout(9000);
    const errors = [];
    page.on("pageerror", err => errors.push(err.message));
    page.on("request", req => {
        if (!/^(file|data|blob):/.test(req.url())) errors.push(req.url());
    });
    await page.context().setOffline(true);
    const file = process.env.EC_PREVIEW || path.resolve(__dirname, "../dist/EncounterCoordinator-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(() => window.ecPreviewReady);
    await page.locator('[data-view="both"]').click();

    const area = async (name,id=1) => {
        await page.waitForFunction(([s,i])=>window.ecPreviewWidgets(i).some(x=>x.name===s),[name,id]);
        return page.evaluate(([s,i])=>window.ecPreviewWidgets(i).find(x=>x.name===s),[name,id]);
    };
    const hit = async (name,id=1) => {
        const r = await area(name,id);
        await page.mouse.click(r.x+r.width/2,r.y+r.height/2);
    };
    const hover = async (name,id=1) => {
        const r = await area(name,id);
        await page.mouse.move(r.x+r.width/2,r.y+r.height/2);
    };
    const cue = async (word,id=1,on=true) => page.waitForFunction(
        ([s,i,show])=>window.ecPreviewText(i).some(x=>x.includes(s))===show,[word,id,on]);
    const snapshot = async (id=1) => page.evaluate(i => {
        const c = document.querySelector(i===1?"#leader canvas":"#viewer canvas");
        const r = c.getBoundingClientRect();
        const p = window.ecPreviewWidgets(i).find(x=>x.name==="Board");
        const sx=c.width/r.width,sy=c.height/r.height;
        const x=Math.round((p.x-r.x)*sx),y=Math.round((p.y-r.y)*sy);
        const a=c.getContext("2d").getImageData(x+5,y+5,Math.floor(p.width*sx)-10,Math.floor(p.height*sy)-10).data;
        let sum=0, red=0;
        for(let i=0;i<a.length;i+=4) {
            sum+=a[i]*3+a[i+1]*5+a[i+2];
            if(a[i]>=230 && a[i+1]<165 && a[i+2]<145) red++;
        }
        return {sum,red};
    },id);

    await area("2 of 2 ready",2);
    const first = [await snapshot(1),await snapshot(2)];
    await hover("Ability · Wild Slash",2);
    await cue("15 yd · 60° cone",2);
    assert.ok((await snapshot(2)).red>first[1].red+100,"the edge of the cone is too faint");
    assert.deepEqual(await snapshot(1),first[0],"another viewer received a private hover");
    await hover("Wild Slash · Spell 1250494",2);
    await cue("Example facing north",2);
    await page.mouse.move(1,1);
    await cue("15 yd · 60° cone",2,false);
    assert.deepEqual(await snapshot(2),first[1],"the old cone is still on the map");
    await hover("Ability · Heaven’s Wrath");
    await cue("10 yd");
    assert.notEqual((await snapshot()).sum,first[0].sum);
    await hover("Ability · Entangling Roots");
    await cue("Target only");
    await hit("Roles");
    await cue("Target only",1,false);
    assert.deepEqual(await snapshot(),first[0]);
    console.log("PASS  member and leader hover locally, change targets and clear the overlay");

    await hit("Abilities");
    await hit("Choose a boss");
    await hit("09    Elder Minderel");
    await hover("Ability · Lunar Rage");
    await cue("Lunar Rage   ·   12 yd");
    await cue("Ala'ro");
    await hit("Next briefing page");
    await cue("Lunar Rage   ·   12 yd",1,false);
    if(!await page.evaluate(()=>window.ecPreviewWidgets(1).some(x=>x.name==="Ability · Crystallize"))) {
        await hit("Next briefing page");
    }
    await hover("Ability · Crystallize");
    await cue("Friendly cast   ·   Ala'ro");
    await hit("Previous boss");
    await cue("Friendly cast",1,false);
    await hover("Ability · Lunar Fire");
    await cue("20 yd pulses · 10 yd burst");
    await hit("Collapse briefing");
    await cue("20 yd pulses",1,false);
    await hit("Briefing");
    console.log("PASS  Huntress range, friendly bear, nested tank bursts and cleanup on navigation");

    await hit("Stop live");
    await hit("Start live");
    await page.locator('[data-reply="notready"]').click();
    // The native reply can beat the opening map. Wait for both clients to
    // finish the encounter switch before measuring or pinning the roster.
    await page.waitForFunction(()=>window.ecPreviewStatus().endsWith(",equal,open")&&
        [1,2].every(i=>window.ecPreviewInfo(i).boss===8&&
            window.ecPreviewWidgets(i).some(w=>w.name==="1 of 2 ready")));
    for (const id of [1,2]) await hit("1 of 2 ready",id);
    await page.mouse.move(1,1);
    for (const id of [1,2]) {
        await cue("1 of 2 ready    ·    2 viewing the live map",id);
        const words=await page.evaluate(i=>window.ecPreviewText(i),id);
        for(const status of ["Not ready","Ready","WoW check","Live map","Version"]) assert.ok(words.includes(status),status);
        assert.equal(words.filter(s=>s==="Viewing").length,2);
        assert.equal(words.filter(s=>s.includes("Arden Vale")).length,1);
        assert.equal(words.filter(s=>s.includes("Arden Ash")).length,1);
        await hit("1 of 2 ready",id);
        await page.mouse.move(1,1);
        await cue("WoW check",id,false);
    }
    assert.equal(await page.locator("#warning").textContent(),"");
    assert.deepEqual(errors,[]);
    console.log("PASS  a pinned leader and member roster distinguish a decline from a closed map");

    // A fresh page must arrive pinned on both sides with different native replies.
    await page.goto("about:blank");
    await page.goto(pathToFileURL(file).href+"#roster");
    await page.evaluate(()=>window.ecPreviewReady);
    assert.equal(await page.locator('[data-view="both"][aria-pressed="true"]').count(),1);
    for(const id of [1,2]){
        await cue("1 of 2 ready    ·    2 viewing the live map",id);
        await cue("Not ready",id);
        await hit("1 of 2 ready",id);
        await page.mouse.move(1,1);
        await cue("WoW check",id,false);
    }
    assert.deepEqual(errors,[]);
    console.log("PASS  direct roster preview opens with both pinned rosters and supports dismissal");
}

(async()=>{
    const browser=await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)
    });
    try {await verify(browser);}
    finally {await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
