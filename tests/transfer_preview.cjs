// Pointer and keyboard integration on two independent, offline Lua clients.
"use strict";
const assert = require("node:assert/strict");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { chromium } = require("playwright");

async function verify(browser) {
    const page = await browser.newPage({viewport:{width:1680,height:920}});
    const errors = [];
    page.setDefaultTimeout(11000);
    page.on("pageerror", e => errors.push(e.message));
    page.on("console", msg => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("request", req => { if (!/^(file|data|blob):/.test(req.url())) errors.push(req.url()); });
    await page.context().setOffline(true);
    const file = process.env.EC_PREVIEW || path.resolve(__dirname,"../dist/EncounterCoordinator-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    const mouse = page.mouse;
    const view = name => page.locator("button[data-view="+name+"]");
    const handoff = page.locator("#handoff"), assistant = page.locator("#assistant");
    const field = page.locator("#leader .pad input:visible");
    // IDs follow a player. The section IDs and the view tabs follow rank.
    let leader = 1;
    const info = (id=leader) => page.evaluate(i=>window.ecPreviewInfo(i),id);
    const tokens = (id=leader) => page.evaluate(i=>window.ecPreviewTokens(i),id);
    const widgets = (id=leader) => page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const status = () => page.evaluate(()=>window.ecPreviewStatus());
    async function widget(name,id=leader) {
        await page.waitForFunction(([i,name])=>window.ecPreviewWidgets(i).some(w=>w.name===name),[id,name]);
        return (await widgets(id)).find(w=>w.name===name);
    }
    const center = async (name,id=leader) => {
        const b = await widget(name,id);
        return [b.x+b.width/2,b.y+b.height/2];
    };
    const hit = async (name,id=leader) => mouse.click(...await center(name,id));
    const point = async (x,y,id=leader) => {
        const r = await widget("Board",id);
        return [r.x+r.width*x/720,r.y+r.height*y/400];
    };
    const begin = async (from,to) => {
        await mouse.move(...from);
        await mouse.down();
        await mouse.move(...to,{steps:4});
    };
    const drop = async (tool,x,y,id=leader) => {
        await hit(tool,id);
        await mouse.click(...await point(x,y,id));
    };
    async function synced(boss,phase,count) {
        try {
            await page.waitForFunction(([l,b,p,n])=>
                window.ecPreviewInfo(l).leader && window.ecPreviewInfo(l).live &&
                /^live,\d+,-,0,\d+,equal,open$/.test(window.ecPreviewStatus()) &&
                [1,2].every(i=>{
                    const s=window.ecPreviewInfo(i);
                    return s.boss===b && s.phase===p && window.ecPreviewTokens(i).length===n;
                }),[leader,boss,phase,count]);
        } catch (error) {
            console.error("Expected leader, boss, phase, token count",leader,boss,phase,count,
                await status(),await info(1),await info(2),errors);
            throw error;
        }
        assert.deepEqual(await tokens(1),await tokens(2));
    }
    const source = async (name,target) => {
        await hit(name);
        assert.equal(await field.inputValue(),"https://www.wowhead.com/forever/"+target);
        await field.press("Escape");
        await field.waitFor({state:"hidden"});
    };

    await view("both").click();
    await synced(1,1,1);
    const first = await status();
    // Compare the same map before and during reactions, without saving files.
    await page.evaluate(()=>{
        window.planCaptures=[];
        document.addEventListener("click",e=>{
            if (!e.target.matches("a[download]")) return;
            e.preventDefault();
            window.planCaptures.push(e.target.href);
        },true);
    });
    const options = ["Up Vote","Down Vote","Cry","Laugh","Love","Clap","Wow","Thinking","Angry","Celebrate"];
    const audienceOnly = async () => {
        await widget("Reactions",3-leader);
        assert.ok(!(await widgets()).some(w=>w.name==="Reactions"||options.includes(w.name)),
            "The presenter should receive reactions without a launcher or menu");
    };
    await audienceOnly();
    const capture = () => page.locator("#downloadMap").click();
    await capture();
    await mouse.click(...await point(520,285,2));
    await capture();
    await hit("Reactions",2);
    const choices = (await widgets(2)).filter(w=>options.includes(w.name)).sort((a,b)=>a.x-b.x);
    assert.deepEqual(choices.map(w=>w.name),options);
    assert.ok(choices.every((w,i)=>!i||w.x>=choices[i-1].x+choices[i-1].width));
    // Trigger export without moving the pointer. The tooltip is a sibling
    // of the palette and must also stay off the saved map.
    await mouse.move(...await center("Love",2));
    await page.waitForFunction(()=>window.ecPreviewText(2).includes("Love"));
    await page.locator("#downloadMap").evaluate(button=>button.click());
    await hit("Love",2);
    const reaction = name => page.waitForFunction(n=>[1,2].every(i=>
        window.ecPreviewReactions(i).some(r=>r.icon===n && r.opacity>0)),name);
    await reaction("ui/emote05");
    const initialY = await page.evaluate(()=>window.ecPreviewReactions(1)[0].y);
    await page.waitForFunction(y=>window.ecPreviewReactions(1).some(r=>r.y<y-3),initialY);
    assert.ok(!(await widgets(2)).some(w=>options.includes(w.name)));
    await capture();
    await view("both").click(); // Focus the leader for the second export.
    await capture();
    assert.ok(await page.evaluate(()=>{
        const p=window.planCaptures;
        return p.length===5&&p[0]===p[4]&&p[1]===p[2]&&p[1]===p[3];
    }),"Neither client's PNG should include a reaction, menu or tooltip");
    await page.waitForFunction(()=>[1,2].every(i=>window.ecPreviewReactions(i).length===0));
    assert.equal(await status(),first,"Reactions must not change a plan or its revision");
    console.log("PASS  audience-only launcher, ten choices, animation on both clients, clean PNGs and expiry");

    const icon="Wild Slash · Spell 1250494",row="Ability · Wild Slash";
    await source(icon,"spell=1250494");
    await begin(await center(row,2),await point(140,180,2));
    await mouse.up();
    assert.deepEqual(await tokens(2),await tokens(1));
    assert.equal(await status(),first);
    for (const [name,x,y,n] of [[row,140,180,2],[icon,225,215,3]]) {
        await begin(await center(name),await point(x,y));
        await page.waitForFunction(x=>{
            const s=window.ecPreviewStatus().split(",");
            return s[2]==="N"&&Math.abs(Number(s[3])-x)<=1;
        },x);
        await mouse.up();
        await synced(1,1,n);
        const t=(await tokens()).at(-1);
        assert.equal(t.kind,"s");
        assert.equal(t.spell,4);
        assert.ok(Math.abs(t.x-x)<=1&&Math.abs(t.y-y)<=1);
        assert.ok(await field.isHidden(),"A drag should not open a source dialog");
    }
    await source(icon,"spell=1250494");
    console.log("PASS  source links, ordinary reader permissions and two live copies from a row and its icon");

    const before = await tokens();
    await hit("Move");
    await begin(await point(110,150),await point(260,250));
    await mouse.up();
    await begin(await point(140,180),await point(190,210));
    await page.waitForFunction(()=>window.ecPreviewStatus().split(",")[2]==="G");
    assert.deepEqual(await tokens(2),before,"A preview must not commit early");
    await mouse.up();
    await page.waitForFunction(()=>window.ecPreviewTokens(2)[2].x>260);
    await synced(1,1,3);
    const moved=await tokens();
    assert.deepEqual(moved[0],before[0],"Unselected boss moved");
    for(const i of [1,2]){
        assert.ok(Math.abs(moved[i].x-before[i].x-50)<=1&&Math.abs(moved[i].y-before[i].y-30)<=1);
    }
    await page.keyboard.press("Escape");
    await hit("Undo");
    await page.waitForFunction(()=>window.ecPreviewTokens(2)[2].x<240);
    assert.deepEqual(await tokens(2),before);
    await hit("Redo");
    await page.waitForFunction(()=>window.ecPreviewTokens(2)[2].x>260);
    assert.deepEqual(await tokens(2),moved);
    console.log("PASS  marquee, shared group drag before release, Escape, single undo and redo");

    await hit("Raid markers");
    await drop("Star",moved[1].x,moved[1].y);
    await synced(1,1,4);
    const opening = await tokens();
    assert.equal(opening[3].anchor,2);
    await hit("Add phase");
    await field.fill("Spread");
    await field.press("Enter");
    await synced(1,2,1);
    await drop("Healer",390,275);
    await synced(1,2,2);
    const spread = await tokens();
    await hit("Choose a boss");
    await hit("07    Kathris the Haunted");
    await synced(7,1,1);
    const souls="Fragmented Souls · NPC 256819";
    if (!(await widgets()).some(w=>w.name===souls)) await hit("Next briefing page");
    await source(souls,"npc=256819");
    await begin(await center(souls),await point(370,225));
    await mouse.up();
    await synced(7,1,2);
    assert.equal((await tokens())[1].kind,"s");
    await hit("Raid markers");
    await drop("Circle",370,225);
    await synced(7,1,3);
    const kathris = await tokens();
    assert.equal(kathris[2].anchor,2);
    console.log("PASS  text-only source click and drag, attached marks and a second boss with a separate plan");

    async function checkRoles() {
        const member=3-leader;
        await page.waitForFunction(l=>window.ecPreviewInfo(l).editing&&
            !window.ecPreviewInfo(3-l).editing&&window.ecPreviewInfo().client===l,leader);
        assert.equal(await page.locator("#leader").getAttribute("data-client"),String(leader));
        assert.equal(await page.locator("#viewer").getAttribute("data-client"),String(member));
        assert.equal(await page.locator("#leader small").innerText(),(await info()).player);
        assert.equal(await page.locator("#viewer .role").innerText(),"Member");
        assert.equal(await page.locator("#viewer canvas").getAttribute("aria-label"),"Raid member board");
        assert.equal(await assistant.getAttribute("aria-pressed"),"false");
        assert.equal(await handoff.getAttribute("data-tip"),"Pass raid lead to "+(await info(member)).player);
        await widget("Stop live");
        await audienceOnly();
        assert.ok(!(await widgets(member)).some(w=>["Stop live","Arrow","Tank"].includes(w.name)));
    }
    await assistant.click();
    await page.waitForFunction(()=>window.ecPreviewInfo(2).editing);
    await handoff.click();
    leader=2;
    await synced(7,1,3);
    await checkRoles();
    assert.deepEqual(await tokens(),kathris);
    await view("viewer").click();
    assert.ok(await page.locator('[data-client="1"] canvas').isVisible());
    assert.ok(await page.locator('[data-client="2"] canvas').isHidden());
    await view("leader").click();
    assert.ok(await page.locator('[data-client="2"] canvas').isVisible());
    await view("both").click();
    await hit("Choose a boss");
    await hit("01    Bandalar");
    await synced(1,2,2);
    assert.equal((await info()).subtitle,"Spread");
    assert.deepEqual(await tokens(),spread);
    await hit("Phase 1");
    await synced(1,1,4);
    assert.deepEqual(await tokens(),opening);
    console.log("PASS  live leadership pass preserves both presented bosses, phases, spell positions and marks");

    await drop("Tank",505,145);
    await synced(1,1,5);
    await assistant.click();
    await page.waitForFunction(()=>window.ecPreviewInfo(1).editing&&window.ecPreviewInfo(1).assistant);
    assert.equal(await page.locator("#viewer .role").innerText(),"Assistant");
    await drop("DPS",520,245,1);
    await synced(1,1,6);
    const collaborative=await tokens();
    await handoff.press("Enter");
    leader=1;
    await synced(1,1,6);
    await checkRoles();
    assert.deepEqual(await tokens(),collaborative);
    console.log("PASS  new leader edits, prior leader promoted to assistant, keyboard handoff back and automatic demotion");

    await page.goto("about:blank");
    await page.goto(pathToFileURL(file).href+"#handoff");
    await page.evaluate(()=>window.ecPreviewReady);
    leader=2;
    await synced(1,1,1);
    await checkRoles();
    assert.equal(await view("both").getAttribute("aria-pressed"),"true");
    // Exercise reactions after promotion on a clean session. Deliberate
    // throttling gives board edits and their repairs priority over emotes.
    await hit("Reactions",1);
    await hit("Celebrate",1);
    await reaction("ui/emote10");
    await hit("Stop live");
    await hit("Start live");
    await page.locator('#readySim [data-reply="ready"]').waitFor();
    assert.match(await page.locator("#readySim span").innerText(),/Arden Ash/);
    await page.locator('#readySim [data-reply="ready"]').click();
    await widget("2 of 2 ready",1);
    await widget("2 of 2 ready",2);
    await synced(1,1,1);
    console.log("PASS  direct handoff link and ready check target the new member");

    // Pass immediately after the release handler saves the new icon. No
    // animation tick or simulated packet can intervene before the promotion.
    await hit("Adds");
    await page.evaluate(()=>{
        document.querySelector("#leader canvas").addEventListener("pointerup",()=>{
            window.atRelease=[1,2].map(id=>window.ecPreviewTokens(id).length);
            document.querySelector("#handoff").click();
        },{once:true});
    });
    await mouse.click(...await point(535,312));
    assert.deepEqual(await page.evaluate(()=>window.atRelease),[1,2],
        "The promoted client should still be missing the last change");
    leader=1;
    await synced(1,1,2);
    await checkRoles();
    const repaired=(await tokens())[1];
    assert.equal(repaired.kind,"a");
    assert.ok(Math.abs(repaired.x-535)<=1&&Math.abs(repaired.y-312)<=1);
    assert.deepEqual(errors,[]);
    assert.equal(await page.locator("#warning").innerText(),"");
    console.log("PASS  immediate transfer repairs a placement the new leader had not yet received");
}

(async()=>{
    const browser=await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)
    });
    try { await verify(browser); }
    finally { await browser.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
