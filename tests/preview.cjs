// End-to-end tests for the standalone, packaged Lua preview.
// Run with Playwright and Microsoft Edge on Windows or a Chromium channel.
"use strict";
const { chromium } = require("playwright");
const fs = require("node:fs/promises");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const assert = require("node:assert/strict");

async function verify(browser) {
    const manifest = await fs.readFile(path.join(__dirname, "../LockIn/LockIn.toc"), "utf8");
    const version = manifest.match(/^## Version: (\d+\.\d+\.\d+)\r?$/m)[1];
    const page = await browser.newPage({ viewport: { width: 1580, height: 940 } });
    const errors = [];
    page.setDefaultTimeout(7000);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", msg => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("request", req => {
        if (!/^(file|data|blob):/.test(req.url())) errors.push(req.url());
    });
    // Exercise the export code without touching the real system clipboard.
    await page.addInitScript(() => {
        Object.defineProperty(navigator, "clipboard", { configurable: true, value: {
            async write(items) {
                const blob = await items[0].getType("image/png");
                const img = await createImageBitmap(blob);
                window.copiedImage = [img.width, img.height, blob.type];
                img.close();
            }
        }});
    });
    await page.context().setOffline(true);
    const file = process.env.EC_PREVIEW || path.resolve(__dirname, "../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(() => window.ecPreviewReady);
    assert.deepEqual(errors, []);
    const leader = page.locator("#leader canvas");
    const viewer = page.locator("#viewer canvas");
    const info = (id = 1) => page.evaluate(n => window.ecPreviewInfo(n), id);
    const status = () => page.evaluate(() => window.ecPreviewStatus());
    const expect = async pattern => {
        try {
            await page.waitForFunction(regex => new RegExp(regex).test(window.ecPreviewStatus()), pattern.source);
        } catch (e) {
            throw Error("Expected " + pattern + ", got " + await status() + ". " + errors.join(" "));
        }
    };
    const widgets = (id = 1) => page.evaluate(n => window.ecPreviewWidgets(n), id);
    const widget = async (name, id = 1) => {
        await page.waitForFunction(([name, id]) =>
            window.ecPreviewWidgets(id).some(w => w.name === name), [name, id]);
        const w = (await widgets(id)).find(n => n.name === name);
        assert.ok(w && w.width > 0 && w.height > 0, "Missing " + name);
        return w;
    };
    const hit = async (name, id = 1) => {
        const r = await widget(name, id);
        await page.mouse.click(r.x + r.width / 2, r.y + r.height / 2);
    };
    const point = async (x, y, id = 1) => {
        const r = await widget("Board", id);
        return [r.x + r.width * x / 720, r.y + r.height * y / 400];
    };
    const move = async (x, y, id = 1) => page.mouse.move(...await point(x, y, id));
    const put = async (x, y, id = 1) => page.mouse.click(...await point(x, y, id));
    const draw = async (x, y, u, v, id = 1) => {
        await move(x, y, id);
        await page.mouse.down();
        await move(u, v, id);
    };
    const both = page.locator('button[data-view="both"]');
    const full = page.locator('button[data-view="leader"]');
    const checkArrows = async (id = 1) => {
        const name = await widget("Choose a boss",id);
        const prev = await widget("Previous boss",id);
        const next = await widget("Next boss",id);
        assert.ok(name.x + name.width <= prev.x && prev.x + prev.width <= next.x,
            "Boss arrows need separate targets to the right of the title");
        for (const arrow of [prev,next]) {
            assert.ok(arrow.y >= name.y && arrow.y + arrow.height <= name.y + name.height);
        }
    };
    const settle = async (phase, subtitle, boss) => {
        await page.waitForFunction(([phase, subtitle, boss]) =>
            [1,2].every(id => {
                const current = window.ecPreviewInfo(id);
                return current.boss === boss && current.phase === phase && current.subtitle === subtitle;
            }) && window.ecPreviewStatus().endsWith(",equal,open"), [phase,subtitle,boss]);
    };
    const phaseInput = async (trigger, initial, text, id = 1) => {
        await hit(trigger,id);
        const input = page.locator((id===1?"#leader":"#viewer")+" .pad input:visible");
        assert.deepEqual(await input.evaluate(el=>[el.getAttribute("aria-label"),el.value,el.selectionStart,el.selectionEnd]),
            [trigger==="Add phase"?"Add phase":"Rename phase",initial,0,initial.length]);
        await input.fill(text);
        await input.press("Enter");
    };
    // Compare pixels inside the map only. Status and hover colors can change independently.
    await page.evaluate(() => {
        window.mapPixels = id => {
            const area = window.ecPreviewWidgets(id).find(n => n.name === "Board");
            const canvas = document.querySelector(id===2?"#viewer canvas":"#leader canvas");
            const rect = canvas.getBoundingClientRect();
            const sx = canvas.width / rect.width, sy = canvas.height / rect.height;
            const pixels = canvas.getContext("2d").getImageData(Math.ceil((area.x - rect.x) * sx) + 4,
                Math.ceil((area.y - rect.y) * sy) + 4, Math.floor(area.width * sx) - 8,
                Math.floor(area.height * sy) - 8).data;
            let sample = 0;
            for (let i = 0; i < pixels.length; i += 16) sample += pixels[i] * (1 + i % 11);
            return sample;
        };
    });
    const pixels = (id = 2) => page.evaluate(n => window.mapPixels(n),id);
    const changed = async (previous,id = 2) => page.waitForFunction(([old,n]) => window.mapPixels(n) !== old, [previous,id]);

    await expect(/^live,1,-,0,1,equal,open$/);
    assert.equal((await info()).name, "Bandalar");
    assert.equal((await info()).reminder,null);
    const checkRim=async (canvas,windowWidth)=>{
        // Read the packaged Lua textures, including flipped bottom/right edges.
        await page.waitForFunction(([selector,width])=>{
            const el=document.querySelector(selector),ctx=el.getContext("2d");
            const W=el.width,H=el.height,scale=W/width;
            const px=(x,y)=>ctx.getImageData(x,y,1,1).data;
            const line=Math.floor(4*scale);
            const nearBlack=([r,g,b])=>Math.max(r,g,b)<45;
            const gold=([r,g,b])=>r>175 && g>125 && r-b>54;
            for(const t of [.12,.5,.88]){
                const x=Math.floor(t*W),y=Math.floor(t*H);
                if(![px(x,line),px(x,H-1-line),px(line,y),px(W-1-line,y)].every(gold))return false;
                if(![px(x,0),px(x,H-1),px(0,y),px(W-1,y)].every(nearBlack))return false;
            }
            return true;
        },[canvas===leader?"#leader canvas":"#viewer canvas",windowWidth]);
    };
    const checkBanner=async canvas=>{
        const result=await canvas.evaluate(el=>{
            const ctx=el.getContext("2d"),scale=el.width/1508;
            const at=x=>Array.from(ctx.getImageData(Math.round(el.width*x),Math.round(12*scale),1,1).data);
            const title=ctx.getImageData(Math.floor(100*scale),Math.floor(17*scale),Math.ceil(140*scale),Math.ceil(42*scale)).data;
            let gold=0;
            for(let i=0;i<title.length;i+=4)if(title[i]>231&&title[i+1]>191&&title[i+2]<186)gold++;
            return [at(.06),at(.5),at(.95),gold/(scale*scale)];
        });
        const [left,mid,right,gold]=result;
        assert.ok(left[0]<mid[0]&&mid[0]<right[0]&&right[0]-left[0]>55,"expected dark left, bright right on Bandalar");
        assert.ok(gold>415,"expected a legible gold title");
    };
    await checkRim(leader,1508);
    await checkBanner(leader);
    await both.click();
    await widget("Board", 2);
    await checkRim(viewer,1508);
    await checkBanner(viewer);
    await checkArrows();
    await checkArrows(2);
    console.log("PASS  continuous dark and gold window edges on both clients");
    console.log("PASS  dark title end and gold boss name in the leader and member headers");
    const visibleText = (id = 1) => page.evaluate(n => window.ecPreviewText(n), id);
    await widget("2 of 2 ready", 1);
    const ready = await widget("2 of 2 ready", 2);
    await page.mouse.move(ready.x + ready.width/2, ready.y + ready.height/2);
    await page.waitForFunction(() => window.ecPreviewText(2).includes("WoW check"));
    assert.ok((await visibleText(2)).includes(version));
    await hit("2 of 2 ready",2);
    await page.mouse.move(2,2);
    await widget("Dismiss roster",2);
    const roster = await visibleText(2);
    for (const value of ["Player","Live map","WoW check","Version","Arden Ash","Arden Vale (you)"]) {
        assert.ok(roster.includes(value),"Missing viewer roster text "+value);
    }
    assert.equal(roster.filter(t=>t==="Ready").length,2);
    assert.equal(roster.filter(t=>t===version).length,2);
    await hit("Dismiss roster",2);
    await widget("Board",2);
    assert.ok(!(await visibleText(2)).includes("WoW check"));
    console.log("PASS  viewer pins and dismisses the two-player readiness roster with versions");
    assert.ok(!(await widgets()).some(w=>["Floor map","Raid map","Floor"].includes(w.name)));
    assert.equal(await page.locator("footer a").count(),0);
    await page.keyboard.press("f");
    assert.equal((await info()).mode,"map");
    await hit("Choose a boss", 2);
    await hit("02    Ancient of Decay",2);
    await widget("1 of 2 ready", 1);
    await widget("1 of 2 ready", 2);
    await hit("Return to live", 2);
    await widget("2 of 2 ready", 1);
    await hit("Collapse briefing");
    await checkRim(leader,1096);
    await hit("Briefing");
    const lootTab=await widget("Loot",1),notesTab=await widget("Private notes",1);
    assert.ok(lootTab.x+lootTab.width<=notesTab.x);
    await hit("Private notes");
    assert.ok((await visibleText()).includes("Positioning"));
    assert.ok((await visibleText()).includes("Only you can see these notes."));
    await hit("Abilities");
    const text=await visibleText();
    assert.ok(!text.some(s=>/Drag or tap|Copy to next|Positioning|Custom boards/.test(s)));
    console.log("PASS  shared ready count, version hover, pinned notes and quiet map");
    const before = await pixels();
    await draw(360, 135, 430, 166);
    await expect(/^live,1,M,4(29|30|31),1,equal,open$/);
    await changed(before);
    const halfway = await pixels();
    await move(505, 205);
    await expect(/^live,1,M,50[456],1,equal,open$/);
    await changed(halfway);
    await page.mouse.up();
    await expect(/^live,2,-,0,1,equal,open$/);
    await draw(505, 205, 300, 150, 2);
    await page.mouse.up();
    await expect(/^live,2,-,0,1,equal,open$/);
    assert.ok(!(await widgets(2)).some(w => ["Arrow", "Tank", "Start live"].includes(w.name)));
    console.log("PASS  two live positions before release, final drop and read-only viewer");

    await hit("Arrow");
    const preArrow = await pixels();
    await draw(210, 172, 272, 225);
    await expect(/^live,2,A,27[123],1,equal,open$/);
    await changed(preArrow);
    const shortArrow = await pixels();
    await move(360, 310);
    await expect(/^live,2,A,3(59|60|61),1,equal,open$/);
    await changed(shortArrow);
    await page.mouse.up();
    await expect(/^live,3,-,0,1,equal,open$/);
    console.log("PASS  unfinished arrow, length change and release");

    await hit("Tank");
    await put(345, 135);
    await expect(/^live,4,-,0,1,equal,open$/);
    assert.equal((await info(2)).tank, true);
    await hit("Raid markers");
    await hit("Star");
    await put(345, 135);
    await expect(/^live,5,-,0,1,equal,open$/);
    await hit("Players & groups");
    await hit("Arden Vale");
    await put(140, 280);
    await expect(/^live,6,-,0,1,equal,open$/);
    await hit("Label");
    await put(410, 245);
    const label = page.locator('#leader .pad input:visible');
    await label.fill("Stack here");
    assert.match(await status(), /^live,6,-,0,1,equal,open$/);
    await label.press("Enter");
    await expect(/^live,7,-,0,1,equal,open$/);
    await hit("Undo");
    await expect(/^live,8,-,0,1,equal,open$/);
    await hit("Redo");
    await expect(/^live,9,-,0,1,equal,open$/);
    console.log("PASS  numbered tank, attached star, named player, label, undo and redo");

    await full.click();
    await hit("Save layout");
    await widget("Load layout");
    await hit("Quick calls");
    await hit("Edit /rw");
    const note = page.locator("#leader textarea:visible");
    const defaultWarning = await note.inputValue();
    assert.ok(defaultWarning && !defaultWarning.startsWith("/rw "));
    await note.fill("Wait for tanks\nBreak roots");
    await hit("Save");
    assert.ok(await note.isVisible(),"Rejected multiline warning should remain editable");
    assert.ok((await visibleText()).some(t=>t.includes("one line of plain text")));
    await note.fill("/rw Break roots first");
    await hit("Save");
    assert.ok((await visibleText()).includes("Break roots first"));
    await hit("Abilities");
    await hit("More");
    assert.ok(!(await widgets()).some(w=>["Copy to next","Custom boards","Zoom in","Zoom out","Next boss"].includes(w.name)));
    assert.ok(!(await widgets()).some(w=>w.name==="Raid guide"));
    await page.keyboard.press("Escape");
    await hit("Private notes");
    await checkRim(leader,1508);
    await hit("Edit notes");
    assert.ok((await visibleText()).some(t=>t.includes("Only you can see these notes.")));
    await note.fill("Left group\nRight group");
    await hit("Save");
    await hit("Edit notes");
    assert.equal(await note.inputValue(), "Left group\nRight group");
    await note.press("Escape");
    await hit("Quick calls");
    await hit("Copy /rw");
    const warning = await page.evaluate(() => {
        const el = document.activeElement;
        return [el.value, el.selectionStart, el.selectionEnd];
    });
    assert.equal(warning[0], "/rw Break roots first");
    assert.deepEqual(warning.slice(1), [0, warning[0].length]);
    await note.fill("/rw Tanks face out");
    await hit("Save");
    await hit("Edit /rw");
    assert.equal(await note.inputValue(),"Tanks face out");
    await note.fill("Discard this edit");
    await note.press("Escape");
    assert.ok(!(await widgets()).some(w=>w.name==="Raid map"));
    await hit("Abilities");
    assert.equal((await info()).mode, "map");
    await hit("Quick calls");
    assert.ok((await visibleText()).includes("Tanks face out"));
    await hit("Edit /rw");
    await note.fill("");
    await hit("Save");
    await hit("Copy /rw");
    assert.equal(await note.inputValue(),"/rw "+defaultWarning);
    await note.press("Escape");
    await hit("Abilities");
    assert.match(await status(), /^live,9,-,0,1,equal,open$/);
    await hit("Choose a boss");
    await hit("02    Ancient of Decay");
    await expect(/^live,10,-,0,1,equal,open$/);
    assert.equal((await info(2)).name, "Ancient of Decay");
    console.log("PASS  private notes, warning edit, validation, selection, reset and direct boss selection");

    await settle(1,"Phase 1",2);
    assert.ok(!(await widgets()).some(w=>["Pull","Putrefaction","Phase 2","Load layout"].includes(w.name)));
    await phaseInput("Phase 1","Phase 1","Opening");
    await expect(/^live,11,-,0,1,equal,open$/);
    await hit("Healer");
    await put(155,240);
    await expect(/^live,12,-,0,1,equal,open$/);
    await hit("Save layout");
    await widget("Load layout");
    await page.mouse.click(...await point(155,240),{button:"right"});
    await expect(/^live,13,-,0,1,equal,open$/);
    assert.equal((await info(2)).healer,false);
    await hit("Load layout");
    await expect(/^live,14,-,0,1,equal,open$/);
    assert.equal((await info(2)).healer,true);
    await hit("Copy to next phase");
    await expect(/^live,15,-,0,2,equal,open$/);
    await settle(2,"Phase 2",2);
    assert.equal((await info(2)).healer,true);
    assert.ok(!(await widgets()).some(w=>w.name==="Load layout"),"Saved layout leaked into a second phase");
    await phaseInput("Phase 2","Phase 2","Spore split");
    await expect(/^live,16,-,0,2,equal,open$/);
    await page.mouse.click(...await point(155,240),{button:"right"});
    await expect(/^live,17,-,0,2,equal,open$/);
    assert.equal((await info(2)).healer,false);
    await hit("Opening");
    await expect(/^live,18,-,0,1,equal,open$/);
    await hit("Copy to next phase");
    await hit("Cancel");
    assert.match(await status(),/^live,18,-,0,1,equal,open$/);
    await hit("Copy to next phase");
    await hit("Replace Spore split");
    await expect(/^live,19,-,0,2,equal,open$/);
    assert.equal((await info(2)).healer,true);
    await hit("Opening");
    await expect(/^live,20,-,0,1,equal,open$/);
    await widget("Load layout");
    assert.ok(!(await widgets(2)).some(w=>w.name==="Spore split"));
    assert.ok((await visibleText(2)).includes("Spore split"));
    console.log("PASS  phase-local save and restore, copy into a new phase, cancel and confirm replacement");
    await page.locator("#lock").check();
    await hit("Spore split");
    await expect(/^live,20,-,0,1,different,locked$/);
    assert.equal((await info(2)).phase, 1);
    await page.locator("#lock").uncheck();
    await expect(/^live,21,-,0,2,equal,open$/);
    await settle(2,"Spore split",2);
    console.log("PASS  phase change, encounter pause and automatic resync");

    await page.locator("#copyMap").click();
    await page.waitForFunction(() => window.copiedImage);
    assert.deepEqual(await page.evaluate(() => window.copiedImage), [1600, 980, "image/png"]);
    const [download] = await Promise.all([page.waitForEvent("download"), page.locator("#downloadMap").click()]);
    assert.equal(download.suggestedFilename(), "ancient-of-decay-spore-split.png");
    const png = await fs.readFile(await download.path());
    assert.equal(png.readUInt32BE(0), 0x89504e47);
    assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20)], [1600, 980]);
    await download.delete();
    console.log("PASS  PNG download and simulated clipboard");

    await both.click();
    await hit("Close", 2);
    await viewer.waitFor({state:"hidden"});
    await hit("Opening");
    await expect(/^live,22,-,0,1,equal,open$/);
    assert.equal(await viewer.isVisible(), false);
    assert.equal((await info(2)).reminder,"closed");
    await page.locator('button[data-view="viewer"]').click();
    await page.locator("#minimap.invited").click();
    await viewer.waitFor({state:"visible"});
    assert.equal((await info(2)).reminder,null);
    assert.equal(await page.locator("#minimap.invited").count(),0);
    await full.click();
    const mini = page.locator("#minimap");
    await mini.click({button:"right"});
    await checkRim(leader,552);
    assert.ok(!(await widgets()).some(w=>w.name.startsWith("Minimap icon ")));
    await hit("Show minimap button");
    await mini.waitFor({state:"hidden"});
    assert.equal((await info()).live, true);
    await hit("Close");
    await page.locator("#settings").click();
    await hit("Reset minimap button");
    await mini.waitFor({state:"visible"});
    assert.equal((await info()).minimap,true);
    await hit("+");
    assert.equal((await info()).scale, 1.1);
    // Settings keeps a dedicated pair of zoom buttons.
    await page.keyboard.press("Escape");
    await widget("Board");
    assert.equal((await info()).settings, false);
    await checkRim(leader,1508);
    await expect(/^live,22,-,0,1,equal,open$/);
    console.log("PASS  right-click settings, hide, restore, zoom and Escape during live mode");
    await mini.click();
    await leader.waitFor({state:"hidden"});
    await expect(/^private,22,-,0,1,equal,open$/);
    await mini.click();
    await leader.waitFor({state:"visible"});
    await hit("Start live");
    await expect(/^live,1,-,0,1,equal,open$/);
    await widget("1 of 2 ready");
    await page.locator("#readySim [data-reply=ready]").click();
    await widget("2 of 2 ready");
    assert.ok(await page.locator("#readySim").isHidden());
    console.log("PASS  viewer close, reopen, minimap toggle, live restart and simulated member response");

    await hit("Choose a boss");
    await hit("11    Council of Thorns");
    await expect(/^live,2,-,0,1,equal,open$/);
    await hit("Mave");await put(85,125);
    await expect(/^live,3,-,0,1,equal,open$/);
    for (const x of [135,200]) { await hit("Adds");await put(x,258); }
    await expect(/^live,5,-,0,1,equal,open$/);
    await hit("DPS");await put(275,258);
    await expect(/^live,6,-,0,1,equal,open$/);
    assert.equal((await info(2)).dps,true);
    await page.mouse.click(...await point(200,258),{button:"right"});
    await expect(/^live,7,-,0,1,equal,open$/);
    await hit("More");await hit("Player positions");
    await page.waitForFunction(()=>window.ecPreviewInfo(1).positions===2);
    await page.locator("#lock").check();
    await page.waitForFunction(()=>window.ecPreviewInfo(1).positions===0);
    await page.locator("#lock").uncheck();
    await page.waitForFunction(()=>window.ecPreviewInfo(1).positions===2);
    await hit("More");await hit("Hide player positions");
    await page.waitForFunction(()=>window.ecPreviewInfo(1).positions===0);
    console.log("PASS  named council boss, two add clusters, DPS, erase and pre-pull position lifetime");

    await both.click();
    await widget("Board",2);
    const rename=async (x,y,expected)=>{
        await page.mouse.dblclick(...await point(x,y),{delay:32});
        await label.waitFor({state:"visible"});
        assert.deepEqual(await label.evaluate(el=>[el.getAttribute("aria-label"),el.value,el.selectionStart,el.selectionEnd]),
            ["Name icon",expected,0,expected.length]);
        assert.ok(await label.evaluate(el=>el.matches("input.inline")));
        const field=await label.boundingBox(), [cx,cy]=await point(x,y);
        const unit=(await widget("Board")).width/720;
        assert.ok(Math.abs(field.x+field.width/2-cx)<18*unit&&Math.abs(field.y+field.height/2-cy)<30*unit,
            "Rename field should sit on the marker caption");
        assert.ok(field.height<30&&!(await widgets()).some(w=>w.name==="Cancel"||w.name==="Save"),
            "Name editing should not open a dialog");
    };
    await rename(275,258,"D1");
    await label.fill("Élan");
    assert.ok(!(await visibleText(2)).includes("Élan"),"keystrokes leaked before saving");
    await label.press("Enter");
    await page.waitForFunction(()=>window.ecPreviewText(2).includes("Élan"));
    assert.ok(!(await visibleText(2)).includes("D1"),"old role number still shown");
    await page.mouse.dblclick(...await point(275,258,2));
    assert.ok(await page.locator("#viewer input:visible").count()===0);
    await rename(275,258,"Élan");
    await label.fill("Cancel");
    await label.press("Escape");
    await rename(275,258,"Élan");
    await label.fill("");
    await label.press("Enter");
    await page.waitForFunction(()=>window.ecPreviewText(2).includes("D1")&&!window.ecPreviewText(2).includes("Élan"));
    await hit("Undo");
    await page.waitForFunction(()=>window.ecPreviewText(2).includes("Élan"));
    await rename(275,258,"Élan");
    await label.fill("Click away");
    await put(570,280);
    await label.waitFor({state:"hidden"});
    await page.waitForFunction(()=>window.ecPreviewText(2).includes("Click away"));
    await rename(275,258,"Click away");
    await label.fill("Leave unsaved");
    await hit("Next boss");
    await settle(1,"Phase 1",12);
    await hit("Previous boss");
    await settle(1,"Phase 1",11);
    assert.ok((await visibleText(2)).includes("Click away"));
    console.log("PASS  inline alias, read-only member, Enter and click-away save, Escape and navigation cancel, reset and undo");

    await hit("Choose a boss");
    await hit("13    The Wild King");
    await settle(1,"Phase 1",13);
    await checkArrows();
    await checkArrows(2);
    await hit("Next boss");
    await settle(1,"Phase 1",1);
    await hit("Previous boss");
    await settle(1,"Phase 1",13);
    console.log("PASS  direct boss arrows on the right, wrapping 13 → 1 and 1 → 13");

    const tabs=["Opening","Crossing","Return","Final push"];
    assert.ok(!(await widgets()).some(w=>["Spider","Raven","Lizard","Wild Form"].includes(w.name)));
    await phaseInput("Phase 1","Phase 1",tabs[0]);
    await settle(1,tabs[0],13);
    await phaseInput("Add phase","Phase 2",tabs[0]);
    assert.ok(await label.isVisible(),"Duplicate phase name accepted");
    assert.ok((await visibleText()).some(t=>t.includes("unique name")));
    await label.press("Escape");
    for(let i=1;i<tabs.length;i++){
        await phaseInput("Add phase","Phase "+(i+1),tabs[i]);
        await settle(i+1,tabs[i],13);
    }
    for(const [i,name] of tabs.entries()){
        await hit(name);
        await settle(i+1,name,13);
    }
    await hit("Collapse briefing");
    for(const name of tabs)await widget(name);
    await checkArrows();
    await hit(tabs[1]);
    await settle(2,tabs[1],13);
    await hit("Briefing");
    await page.keyboard.press("f");
    assert.equal((await info()).mode,"map");
    await widget("2 of 2 ready",1);
    await widget("2 of 2 ready",2);
    assert.equal((await info()).phase,2);
    console.log("PASS  user-created phase buttons, duplicate-name protection, compact header and readiness");

    // The browser changes rank through World, never through addon state.
    // A proposed stroke must reach the leader before its final release.
    const assistant=page.locator("#assistant");
    assert.equal((await info(2)).assistant,false);
    await assistant.click();
    await widget("Editing live",2);
    assert.equal((await info(2)).editing,true);
    assert.ok(!(await widgets(2)).some(w=>["Start live","Stop live"].includes(w.name)));
    const prior=await status();
    const revision=Number(prior.split(",")[1]);
    await hit("Arrow",2);
    const leaderBefore=await pixels(1);
    await draw(90,265,188,125,2);
    await changed(leaderBefore,1);
    assert.equal(await status(),prior,"Assistant draft committed before pointer release");
    await page.mouse.up();
    await expect(new RegExp("^live,"+(revision+1)+",-,0,2,equal,open$"));
    await hit("Healer",2);
    await put(255,215,2);
    await expect(new RegExp("^live,"+(revision+2)+",-,0,2,equal,open$"));
    assert.equal((await info(1)).healer,true);
    await phaseInput("Add phase","Phase 5","Evacuate",2);
    await settle(5,"Evacuate",13);
    assert.equal((await info(1)).healer,false);
    await hit(tabs[1]);
    await settle(2,tabs[1],13);
    assert.equal((await info(2)).healer,true);
    await assistant.click();
    await widget("My spot",2);
    assert.equal((await info(2)).assistant,false);
    assert.equal((await info(2)).editing,false);
    assert.ok(!(await widgets(2)).some(w=>["Add phase","Arrow","Healer","Editing live"].includes(w.name)));
    const after=await status();
    await page.mouse.click(...await point(255,215,2),{button:"right"});
    assert.equal((await info(2)).healer,true);
    assert.equal(await status(),after);
    console.log("PASS  real assistant stroke preview, marker, phase sharing, leader edits and demotion");

    for (const width of [1220, 768, 390]) {
        await page.setViewportSize({ width, height: 850 });
        await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
        const fits = await page.evaluate(() =>
            document.documentElement.scrollWidth <= window.innerWidth &&
            [...document.querySelectorAll(".stage")].every(el => el.scrollWidth <= el.clientWidth + 1));
        assert.ok(fits, "Board is clipped at " + width);
    }
    await page.locator("#leader .focus").click();
    await page.locator("#leader .pan").press("End");
    await page.waitForFunction(() => document.querySelector("#leader .stage").scrollLeft > 0);
    await both.click();
    assert.equal(await viewer.isVisible(), true);
    assert.deepEqual(errors, []);
    assert.equal(await page.locator("#warning").textContent(), "");
    console.log("PASS  compact and enlarged layouts with network disabled");
}

(async () => {
    const browser = await chromium.launch({
        headless: true,
        channel: process.env.EC_BROWSER || (process.platform === "win32" ? "msedge" : undefined),
    });
    try { await verify(browser); }
    finally { await browser.close(); }
})().catch(err => { console.error(err); process.exitCode = 1; });
