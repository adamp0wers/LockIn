// Test the standalone navigation comparison and pinned font samples, offline.
// Run after node tools/navigation/build.cjs with Playwright on NODE_PATH.
"use strict";
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const {readFileSync} = require("node:fs");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const examples = require(path.resolve(__dirname,"../tools/hyjal/source/roomPlans.json"));

function verifySpellArt(){
    const source=path.resolve(__dirname,"../tools/hyjal/source");
    const originalIndex=require(path.join(source,"spellIndex.json"));
    const imageFiles=require(path.join(source,"asset-index.json")).spellImages;
    for(const name of ["navigation","fonts"]){
        const file=path.resolve(__dirname,"../dist/EncounterCoordinator-"+name+".html");
        const html=readFileSync(file,"utf8");
        const assets=JSON.parse(html.match(/<script type="application\/json" id="resources">(.*?)<\/script>/s)[1]);
        assert.ok(assets.ui.CompassSouth && assets.ui.CompassSouth!==assets.ui.Compass);
        assert.doesNotMatch(html,/Copy to next|Custom boards|Drag or tap two points|<footer\b|id="hint"/i);
        const used=new Set();
        for(const boss of assets.bosses){
            for(const [key,detail] of boss.moves){
                if(!detail)continue;
                const item=assets.spells[boss.slug][key];
                if(key==="Kathris emerges"){
                    assert.equal(item.display,136184);
                    assert.equal(item.icon,undefined);
                    continue;
                }
                if(key==="Fragmented Souls"){
                    assert.deepEqual(item,{short:"Souls"});
                    continue;
                }
                assert.deepEqual(item,originalIndex[boss.slug][key]);
                assert.equal(item.label,key+" · Spell "+item.target.slice(6));
                used.add(item.icon);
            }
        }
        assert.deepEqual(new Set(Object.keys(assets.icons)),used);
        for(const key of used){
            const image=readFileSync(path.join(source,imageFiles[key]));
            assert.equal(assets.icons[key].split(",")[1],image.toString("base64"),key);
        }
    }
    console.log("PASS  every embedded spell image in both comparisons matches its supplied source bytes");
}

async function verify(browser) {
    const page = await browser.newPage({ viewport: {width: 1440, height: 960} });
    const errors = [];
    page.setDefaultTimeout(3000);
    page.on("pageerror", e => errors.push(e.message));
    page.on("console", msg => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("request", req => {
        if (!/^(file|data|blob):/.test(req.url())) errors.push(req.url());
    });
    await page.context().setOffline(true);
    const item = sel => page.locator(sel);
    const control = action => item('[data-action="' + action + '"]');
    const hit = action => control(action).first().click();
    const press = key => page.keyboard.press(key);
    const open = async (name, n) => {
        const file = path.resolve(__dirname, "../dist/EncounterCoordinator-" + name + ".html");
        await page.goto(pathToFileURL(file).href + (n ? "#" + n : ""));
        await item("#stage").waitFor();
        assert.equal(await item(".pattern").count(), 5);
    };
    const bounds = async sel => {
        const r = await item(sel).first().boundingBox();
        assert.ok(r && r.width > 0 && r.height > 0, "Missing " + sel);
        return r;
    };
    const center = async sel => {
        const r = await bounds(sel);
        return [r.x+r.width/2,r.y+r.height/2];
    };
    const drag = async (from, to) => {
        await page.mouse.move(...from);
        await page.mouse.down();
        await page.mouse.move(...to, {steps: 5});
        await page.mouse.up();
    };
    const overlaysFit = async () => {
        const clipped = await page.evaluate(() => {
            const stage = document.querySelector("#stage").getBoundingClientRect();
            return Array.from(document.querySelectorAll("#overlays > :is(.popup,.calloutRail,.inset,.wheel)"))
                .filter(el => {
                    const r = el.getBoundingClientRect();
                    return r.top < stage.top-1 || r.left < stage.left-1 || r.bottom > stage.bottom+1 || r.right > stage.right+1;
                }).map(el => el.className);
        });
        assert.deepEqual(clipped, []);
    };

    await open("navigation", 1);
    const note = "Dispel order\nGroup 2 first";
    const tank = '[data-piece="T1"]';
    assert.equal(await item(".bossPortrait").getAttribute("data-display"), "136071");
    assert.equal(await item(".portrait.loaded").count(),0);
    assert.ok(await item(".bossPortrait .faceFallback").isVisible());
    assert.equal(await item(".roleTag").first().innerText(),"T1");
    assert.deepEqual(await item(".rolesTools button").evaluateAll(buttons=>buttons.map(b=>b.title)),["Tank","Healer","DPS"]);
    assert.equal(await item("#deck .tools .glyph").count(),3);
    assert.equal(await item("#deck .tools").innerText(),"");
    assert.equal(await item(".positionNotes,.positionRow,#hint").count(),0);
    const menu=item(".markMenu");
    assert.equal(await item(".markPick:visible").count(),0);
    await menu.click();
    assert.equal(await item(".markPick:visible").count(),8);
    const pick=item(".markPick").first();
    const tag=(await pick.getAttribute("data-action")).slice(5);
    await pick.click();
    assert.equal(await item(".markPick:visible").count(),0);
    assert.equal(await menu.getAttribute("aria-pressed"),"true");
    const firstMap=await bounds("#stage");
    await page.mouse.click(firstMap.x+.12*firstMap.width,firstMap.y+.18*firstMap.height);
    assert.equal(await item('[data-piece="'+tag+'"]').count(),1);
    await hit("undo");
    await menu.press("Enter");
    assert.equal(await item(".markPick:visible").count(),8);
    await press("Escape");
    await item("#raidMarks").waitFor({state:"hidden"});
    console.log("PASS  single raid-marker control, eight choices, placement, undo and keyboard dismissal");
    assert.deepEqual(await item(".roleTag").allInnerTexts(),["T1","T2","D1","H1","D2"]);
    assert.equal(await item("#arrows .path").count(),3);
    for(const [id,arrow] of [["D1","demo-r"],["D2","demo-s"]]){
        const line=item('[data-line="'+arrow+'"] .arrowHit');
        const original=await line.getAttribute("d");
        const start=await center('[data-piece="'+id+'"]');
        await drag(start,[start[0]+75,start[1]+6]);
        assert.notEqual(await line.getAttribute("d"),original);
        await hit("undo");
        assert.equal(await line.getAttribute("d"),original);
    }
    await hit("tool:D");
    const map=await bounds("#stage");
    await page.mouse.click(map.x+map.width*.2,map.y+map.height*.3);
    assert.equal(await item('[data-piece="D3"]').getAttribute("title"),"DPS D3");
    await hit("undo");
    console.log("PASS  Tank, Healer and DPS tools with independent numbering and linked movement arrows");
    assert.equal(await control("tool:boss:1").innerText(),"Bandalar");
    assert.equal(await control("tool:A").innerText(),"Adds");
    assert.equal(await control("tool:A").locator("img,svg,canvas").count(),0);
    await hit("tab:notes");
    assert.equal(await item(".briefing .positionNotes p").innerText(),examples[0].views[0][1]);
    await item("#notes").fill(note);
    await hit("pin");
    assert.equal(await item(".briefing").count(), 0);
    await hit("pin");
    await hit("tab:moves");
    assert.ok(await item(".spellRow").count() > 2);
    await press("f");
    await bounds("#fullFloor .floorArt");
    assert.ok(await control("tool:arrow").isDisabled());
    const north=await item("#stage .compass").evaluate(img=>img.src);
    for (let floor=0;floor<4;floor++) {
        await item("#floorSelect").selectOption(String(floor));
        const compass=item("#fullFloor .compass");
        assert.equal(await compass.getAttribute("alt"),floor===3?"South up":"North up");
        assert.equal(await compass.evaluate((img,src)=>img.src!==src,north),floor===3);
    }
    console.log("PASS  compact toolbar, positioning in Notes and south-up compass on floor four only");
    await press("Escape");
    const stage = await bounds("#stage");
    await drag(await center(tank), [stage.x+stage.width*.63, stage.y+stage.height*.26]);
    const placed = await item(tank).getAttribute("style");
    assert.ok(!await control("undo").isDisabled());
    const before = await item("#arrows .path").count();
    await hit("tool:arrow");
    await drag(await center(tank), [stage.x+stage.width*.76, stage.y+stage.height*.4]);
    assert.equal(await item("#arrows .path").count(), before+1);
    await press("Control+z");
    assert.equal(await item("#arrows .path").count(), before);
    await hit("redo");
    console.log("PASS  pinned briefing, notes, floor switch and linked map edits");

    // Check real SVG hit areas, independent of the current tool. Keep the
    // previous map in place for the cross-layout persistence checks below.
    const arrowPoint = await item(".arrowHit").last().evaluate(el=>{
        const p=el.getPointAtLength(el.getTotalLength()*.6).matrixTransform(el.getScreenCTM());
        return [p.x,p.y];
    });
    await page.mouse.click(...arrowPoint,{button:"right"});
    assert.equal(await item("#arrows .path").count(), before);
    await hit("undo");
    await item(tank).click({button:"right"});
    assert.equal(await item(tank).count(),0);
    await hit("undo");
    await hit("tool:H");
    await item(tank).click({button:"right"});
    assert.equal(await item("#stage").getAttribute("data-tool"),"move");
    assert.equal(await item(tank).count(),1);
    await hit("tool:arrow");
    await page.mouse.move(...await center(tank));
    await page.mouse.down();
    await page.mouse.move(stage.x+stage.width*.28, stage.y+stage.height*.34,{steps:3});
    assert.equal(await item("#arrows .path").count(), before+2);
    await page.mouse.down({button:"right"});
    await page.mouse.up({button:"right"});
    await page.mouse.up();
    assert.equal(await item("#arrows .path").count(),before+1);
    console.log("PASS  right-click erases arrows and units, cancels new markers and rolls back a held draft");

    await press("2");
    assert.equal(await item(tank).getAttribute("style"), placed);
    assert.equal(await item("#arrows .path").count(), before+1);
    await press("ArrowRight");
    assert.equal(await item(".stepTitle h3").innerText(),await control("step:1").getAttribute("title"));
    await hit("stepNext");
    assert.equal(await control("step:2").getAttribute("aria-pressed"), "true");
    await item(".step").last().click();
    assert.equal(await item("#notes").inputValue(), note);
    assert.equal(await item(".cueStrip .positionNotes").count(),0);
    assert.equal(await item(".cueNotes .positionNotes p").innerText(),examples[0].views[0][1]);
    await hit("floor");
    const arena = await bounds("#stage"), dock = await bounds(".dock");
    assert.ok(arena.x+arena.width <= dock.x+1);
    await item(".pin[data-action='boss:1']").click();
    assert.equal(await item("#boss").inputValue(), "1");
    await item("#phase").selectOption("1");
    await hit("prev");
    assert.equal(await item("#boss").inputValue(), "0");
    console.log("PASS  briefing sequence, shared notes, docked floor and numbered boss pin");

    await hit("layout:3");
    await hit("focus:role:2");
    assert.match(await item(".callout h3").innerText(),/D1 .* DPS/);
    await hit("unfocus");
    await item('[data-piece="D2"]').click();
    assert.match(await item(".callout h3").innerText(),/D2 .* DPS/);
    await hit("unfocus");
    await item('[data-piece="H1"]').click();
    await bounds(".callout.role1");
    assert.match(await item(".leaderLine path").getAttribute("d"), /^M.+L/);
    await hit("focus:spell:0");
    assert.equal(await item(".callout h3").innerText(), await control("focus:spell:0").getAttribute("title"));
    await hit("unfocus");
    const healer = await center('[data-piece="H1"]');
    await drag(healer, [healer[0]-75,healer[1]+14]);
    assert.equal(await item(".callout").count(), 0, "Drag should not reopen a callout");
    await hit("floor");
    await bounds(".inset .floorArt");
    await item("#floorSelect").selectOption("1");
    await bounds(".inset .pin");
    await hit("floor");
    console.log("PASS  unit and spell callouts, drag versus click, inset floor selection");

    await hit("layout:4");
    const grip = '[data-grip="roles"]';
    const [x,y] = await center(grip);
    await drag([x,y],[x+89,y+35]);
    const moved = await center(grip);
    assert.ok(Math.abs(moved[0]-x-89)<2 && Math.abs(moved[1]-y-35)<2);
    await item(grip).press("ArrowRight");
    assert.ok((await center(grip))[0]>moved[0]+12);
    await hit("window:notes");
    assert.equal(await item("#notes").inputValue(), note);
    await hit("hide");
    assert.equal(await item(".floating").count(), 0);
    await hit("hide");
    assert.equal(await item(".floating").count(), 3);
    await hit("arrange");
    assert.ok(Math.abs((await center(grip))[0]-x)<2);
    await hit("floor");
    await bounds(".floorPop .floorArt");
    await overlaysFit();
    await press("Escape");
    console.log("PASS  floating panels, title drag, keyboard nudge, reset and floor overlay");

    await hit("layout:5");
    assert.equal(await item(".wheelShape path").count(), 6);
    // Aim through the label to exercise the real underlying SVG target.
    await page.mouse.click(...await center('.wheelChoice[data-key="moves"]'));
    await bounds(".quickPanel .spellRow");
    await press("Escape");
    await page.mouse.move(...await center("#stage"));
    await page.keyboard.down("Space");
    await page.mouse.move(...await center('.wheelChoice[data-key="roles"]'));
    await page.keyboard.up("Space");
    await bounds(".quickPanel .roleDetail");
    await page.keyboard.down("Space");
    await press("Escape");
    await page.keyboard.up("Space");
    assert.equal(await item("#wheel").count(),0);
    await hit("wheel");
    await control("sector:floor").press("Enter");
    await bounds("#fullFloor .pin");
    await hit("floor");
    await hit("next");
    assert.equal(await item("#phase").inputValue(), "1", "Phase should survive switching layouts");
    assert.equal(await control("tool:boss:1").innerText(),"Ancient of Decay");
    await item("#boss").selectOption("10");
    assert.deepEqual(await item(".bossPick").allInnerTexts(),["Mave","Baelin","Sendariel","Starsong"]);
    assert.equal(await control("tool:boss:3").getAttribute("title"),"Elder Sendariel");
    assert.deepEqual(await item(".mapPortrait").evaluateAll(nodes=>nodes.map(n=>n.title)),
        ["Mave Whisperwind","Baelin Ashleaf","Elder Sendariel","Lady Starsong"]);
    const tanks = await control("variant").innerText();
    await hit("variant");
    assert.notEqual(await control("variant").innerText(), tanks);
    console.log("PASS  radial clicks, Space selection, keyboard sectors, remembered phases and tank variants");

    await hit("layout:1");
    const place=async (action,x,y)=>{
        await hit(action);
        assert.equal(await control(action).getAttribute("aria-pressed"),"true");
        const rect=await bounds("#stage");
        await page.mouse.click(rect.x+x*rect.width,rect.y+y*rect.height);
    };
    await item("#boss").selectOption("2");
    assert.deepEqual(await item(".bossPick").allInnerTexts(),["Vaelorian","Basaltus","Astraea"]);
    assert.equal(await item('[data-piece="B1"]').getAttribute("title"),"Vaelorian");
    assert.equal(await item('[data-piece="B2"]').getAttribute("title"),"Basaltus");
    await item('[data-piece="B1"]').click({button:"right"});
    await place("tool:boss:3",.19,.21);
    const astraea='[data-piece="B1"]';
    assert.equal(await item(astraea).getAttribute("title"),"Astraea");
    assert.equal(await item('[data-piece="B2"]').getAttribute("title"),"Basaltus");
    const from=await center(astraea);
    await drag(from,[from[0]+75,from[1]+75]);
    assert.equal(await item(astraea).getAttribute("title"),"Astraea");
    await item('[data-piece="B2"]').click({button:"right"});
    await hit("undo");
    assert.equal(await item(astraea).getAttribute("title"),"Astraea");
    await item("#phase").selectOption("1");
    assert.equal(await item(".mapPortrait").getAttribute("title"),"Basaltus");
    await item("#phase").selectOption("0");
    assert.equal(await item(astraea).getAttribute("title"),"Astraea");
    await place("tool:A",.20,.73);
    await place("tool:A",.76,.72);
    const adds=item('.unit[title="Add"]');
    assert.equal(await adds.count(),2);
    assert.equal(await adds.locator("b,.portrait").count(),0);
    assert.equal(await item(".mapPortrait").count(),2);
    await adds.first().click({button:"right"});
    assert.equal(await adds.count(),1);
    await hit("undo");
    assert.equal(await adds.count(),2);
    assert.equal(await item(astraea).getAttribute("title"),"Astraea");
    console.log("PASS  independent named placements, stable boss identities, repeated Adds and undo");

    await item("#boss").selectOption("8");
    assert.deepEqual(await item(".mapPortrait").evaluateAll(nodes=>nodes.map(n=>n.title)),
        ["Huntress Sylandris","Huntress Aelandra"]);
    await item("#phase").selectOption("1");
    assert.equal(await item(".mapPortrait").getAttribute("title"),"Elder Minderel");
    await item("#boss").selectOption("12");
    await item("#phase").selectOption("1");
    assert.equal(await item(".bossPortrait").getAttribute("data-display"),"136172");
    assert.equal(await item(".mapPortrait").getAttribute("data-display"),"139553");
    assert.equal(await item(".bossPick .portrait").getAttribute("data-display"),"139553");
    assert.equal(await item(".bossPick").innerText(),"The Wild King");
    assert.match(await item(".bossPick").getAttribute("title"),/Raven/);
    console.log("PASS  named multi-enemy encounters and phase-specific Wild King portraits");
    // Verify the example geometry separately for every phase and tank setup.
    await page.reload();
    await item("#stage").waitFor();
    for(const [index,room] of examples.entries()){
        await item("#boss").selectOption(String(index));
        for(const group of [room.views,room.small].filter(Boolean)){
            if(group===room.small)await hit("variant");
            for(const [phase,row] of group.entries()){
                if(group.length>1)await item("#phase").selectOption(String(phase));
                const actual=await item(".roleTag").evaluateAll(nodes=>nodes.map(el=>[
                    el.textContent,parseFloat(el.parentElement.style.left),parseFloat(el.parentElement.style.top)
                ]));
                const [left,top,span]=room.crop||[0,0,640];
                const counts={T:0,H:0,D:0}, fields=row[2].trim().split(/\s+/);
                assert.equal(actual.length,fields.length/3);
                for(let at=0;at<fields.length;at+=3){
                    const original=fields[at],kind=/^[TH]/.test(original)?original[0]:"D";
                    const number=kind==="D"?++counts.D:Number(original.slice(1))||++counts[kind];
                    const x=Math.min(97,Math.max(3,(Number(fields[at+1])-left)*100/span));
                    const y=Math.min(94,Math.max(6,(Number(fields[at+2])-top)*100/span*640/360));
                    const [key,ax,ay]=actual[at/3];
                    assert.equal(key,kind+number);
                    assert.ok(Math.abs(ax-x)<.001 && Math.abs(ay-y)<.001,
                        "Changed position "+key+" in encounter "+(index+1)+", phase "+(phase+1)+": "+[ax,ay]+" versus "+[x,y]);
                }
            }
        }
    }
    console.log("PASS  all original role positions preserved in every phase and tank setup");
    await item("#boss").selectOption("5");
    const npc=item(".spellRow").filter({hasText:"Kathris emerges"});
    assert.equal(await npc.locator(".creatureCue").getAttribute("data-display"),"136184");
    assert.equal(await npc.locator("img").count(),0);
    assert.ok(await npc.locator(".creatureCue").isHidden());
    await item("#boss").selectOption("6");
    const souls=item(".spellRow").filter({hasText:"Fragmented Souls"});
    assert.ok(await souls.isVisible());
    assert.equal(await souls.locator("img,canvas,svg").count(),0);
    await hit("layout:2");
    await item('.step[title="Fragmented Souls"]').click();
    assert.equal(await item(".stepTitle h3").innerText(),"Fragmented Souls");
    await hit("layout:3");
    await item('.railButton[title="Fragmented Souls"]').click();
    assert.equal(await item(".callout h3").innerText(),"Fragmented Souls");
    assert.equal(await item(".callout img:not(.glyph),.callout canvas,.callout h3 svg").count(),0);
    await item("#boss").selectOption("12");
    console.log("PASS  NPC transition and Fragmented Souls stay readable with no substitute spell graphics");
    for (const width of [1280,768,390]) {
        await page.setViewportSize({width,height:850});
        for (let n=1;n<=5;n++) {
            await hit("layout:"+n);
            assert.match(await item("#bossName").evaluate(el=>getComputedStyle(el).fontFamily),/^"Segoe UI"/);
            assert.match(await item("#workspace").evaluate(el=>getComputedStyle(el).fontFamily),/^"Segoe UI"/);
            assert.ok(await control("tool:A").isVisible());
            await overlaysFit();
            await hit("floor");
            const art = await bounds(".floorArt");
            assert.ok(Math.abs(art.width/art.height-1024/683)<.01, "Floor pin coordinates must fit the cropped map");
            await overlaysFit();
            assert.ok(await page.evaluate(() => document.documentElement.scrollWidth<=innerWidth+1),
                "Horizontal page overflow on layout "+n+" at "+width+"px");
            await hit("floor");
        }
    }
    console.log("PASS  all five overlays and floor presentations at desktop, tablet and phone widths");

    await page.setViewportSize({width:1440,height:960});
    await open("fonts");
    assert.equal(await item("body").getAttribute("data-font"), "1");
    assert.equal(await control("layout:1").getAttribute("title"),"Segoe UI");
    assert.equal(await control("layout:1").getAttribute("aria-pressed"),"true");
    assert.equal(await control("layout:5").getAttribute("title"),"Friz Quadrata");
    await item("#boss").selectOption("10");
    await hit("tab:notes");
    assert.equal(await item(".briefing .positionNotes p").innerText(),examples[10].views[0][1]);
    await item("#notes").fill(note);
    const faces = new Set();
    for (let n=1;n<=5;n++) {
        await hit("layout:"+n);
        assert.equal(await item("body").getAttribute("data-font"), String(n));
        await bounds(".mode1 .briefing");
        assert.equal(await item("#notes").inputValue(), note);
        faces.add(await item(".briefing").evaluate(el=>getComputedStyle(el).fontFamily));
        if(n===1)assert.match([...faces][0],/^"Segoe UI"/);
        if(n===5)assert.match([...faces][4],/Friz Quadrata.*Georgia/);
        for(const width of [1440,1100,780,390,320]){
            await page.setViewportSize({width,height:960});
            await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
            const overflow=await page.evaluate(()=>["#head","#deck",".bookTabs",".patterns"].filter(sel=>{
                const node=document.querySelector(sel);
                return node.scrollWidth>node.clientWidth+1;
            }));
            assert.deepEqual(overflow,[],"Unexpected overflow at "+width+"px in font "+n);
            if(width===320){
                await menu.click();
                const popup=await bounds("#raidMarks");
                assert.ok(popup.x>=0 && popup.x+popup.width<=320);
                await press("Escape");
            }
        }
    }
    assert.equal(faces.size,5);
    await hit("help");
    await bounds("dialog[open]");
    await hit("closeHelp");
    assert.deepEqual(errors, []);
    console.log("PASS  five pinned fonts, narrow controls, preserved notes and offline fallback");

    // A simulated unavailable portrait must not generate repeated attempts.
    // Intercept it locally to keep the test independent of public hosts.
    const client=await browser.newPage();
    client.setDefaultTimeout(3000);
    const requests=[];
    await client.route(/^https:/,async route=>{
        requests.push(route.request());
        await route.fulfill({status:204});
    });
    await client.goto(page.url().replace(/#\d+$/,"#1"));
    await client.waitForSelector(".faceFallback");
    await client.keyboard.press("2");
    await client.keyboard.press("1");
    const marker=await client.locator(tank).boundingBox();
    await client.mouse.move(marker.x+8,marker.y+8);
    await client.mouse.down();
    await client.mouse.move(marker.x+60,marker.y+60,{steps:6});
    await client.mouse.up();
    assert.equal(requests.length,1);
    assert.match(requests[0].url(),/^https:\/\/hyjal\.cc\/images\/raid-bosses\/136071\.webp$/);
    assert.equal(requests[0].headers().referer,undefined);
    assert.ok(await client.locator(".bossPortrait .faceFallback").isVisible());
    await client.close();
    console.log("PASS  optional portrait request has no referrer and never repeats on drag or layout change");
}

(async () => {
    verifySpellArt();
    const browser = await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER || (process.platform==="win32"?"msedge":undefined)
    });
    try {await verify(browser);}
    finally {await browser.close();}
})().catch(error=>{console.error(error); process.exitCode=1;});
