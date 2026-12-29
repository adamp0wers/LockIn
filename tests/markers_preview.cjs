// Drive the real raid marker rack, shortcut and board through browser pointers.
"use strict";
const assert = require("node:assert/strict");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { chromium } = require("playwright");

async function verify(browser) {
    const page = await browser.newPage({viewport:{width:1680,height:920}});
    const errors=[];
    page.setDefaultTimeout(12000);
    page.on("pageerror",e=>errors.push(e.message));
    page.on("console",m=>{if(m.type()==="error") errors.push(m.text());});
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url())) errors.push(r.url());});
    await page.context().setOffline(true);
    const file = process.env.EC_PREVIEW || path.resolve(__dirname,"../dist/EncounterCoordinator-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    await page.locator("button[data-view=both]").click();
    const names=["Star","Circle","Diamond","Triangle","Moon","Square","Cross","Skull"];
    const code = name => String.fromCharCode(65+names.indexOf(name));
    const mouse=page.mouse;
    const widgets=(id=1)=>page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const tokens=(id=1)=>page.evaluate(i=>window.ecPreviewTokens(i),id);
    const status=()=>page.evaluate(()=>window.ecPreviewStatus());
    const widget=async(name,id=1)=>{
        await page.waitForFunction(([n,i])=>window.ecPreviewWidgets(i).some(w=>w.name===n),[name,id]);
        return (await widgets(id)).find(w=>w.name===name);
    };
    const center=async (name,id=1)=>{
        const r=await widget(name,id);
        return [r.x+r.width/2,r.y+r.height/2];
    };
    const click=async (name,id=1)=>mouse.click(...await center(name,id));
    const point=async (x,y,id=1)=>{
        const r=await widget("Board",id);
        return [r.x+r.width*x/720,r.y+r.height*y/400];
    };
    let revision=1;
    const synced=async()=>{
        const want="live,"+revision+",-,0,1,equal,open";
        try {
            // The assistant can still be rebasing its optimistic local copy
            // when the receiver has the new revision. Wait for both displays.
            await page.waitForFunction(s=>window.ecPreviewStatus()===s&&
                JSON.stringify(window.ecPreviewTokens(1))===JSON.stringify(window.ecPreviewTokens(2)),want);
        } catch (error) {
            console.error("Expected",want,"saw",await status(),await tokens(),await tokens(2),errors);
            throw error;
        }
        const board=await tokens();
        assert.deepEqual(await tokens(2),board);
        return board;
    };
    const afterEdit=()=>{revision++;return synced();};
    const put=async(x,y,id=1)=>{
        await mouse.click(...await point(x,y,id));
        return afterEdit();
    };
    const check=(board,name,x,y,owner)=>{
        const found=board.filter(t=>t.kind===code(name));
        assert.equal(found.length,1,"Expected one "+name);
        const m=found[0];
        if(!owner){
            assert.equal(m.anchor,undefined);
            assert.ok(Math.abs(m.x-x)<=1&&Math.abs(m.y-y)<=1,name+" is at the wrong point");
            return;
        }
        const host=board[m.anchor-1];
        assert.equal(host?.kind,owner,"Wrong owner for "+name);
        if(owner==="p")assert.equal(host.name,"Arden Vale");
        assert.ok(Math.abs(host.x-x)<=1&&Math.abs(host.y-y)<=1,"The owner moved while marking");
        const distance=Math.hypot(m.x-host.x,m.y-host.y);
        assert.ok(distance>18&&distance<=32,name+" should sit beside its owner");
    };
    const choose=async(name,id=1)=>{
        await click("Raid markers",id);
        const rack=(await widgets(id)).filter(w=>names.includes(w.name)).sort((a,b)=>a.x-b.x);
        assert.deepEqual(rack.map(w=>w.name),names);
        assert.ok(rack.every((w,i)=>w.action==="pick"&&(!i||w.x>=rack[i-1].x+rack[i-1].width)));
        await click(name,id);
        assert.ok(!(await widgets(id)).some(w=>names.includes(w.name)||w.name==="Dismiss markers"));
    };
    const tip=async(name,id=1)=>{
        await mouse.move(...await center("Raid markers",id));
        await page.waitForFunction(([n,i])=>window.ecPreviewText(i).some(s=>s.includes("Drag "+n+" ")),[name,id]);
    };
    const start=async(from,to)=>{
        await mouse.move(...from);
        await mouse.down();
        await mouse.move(...to,{steps:4});
    };
    const shortcut=async (x,y,id=1,preview)=>{
        const before=await tokens();
        await start(await center("Raid markers",id),await point(x,y,id));
        if(preview){
            await page.waitForFunction(([op,x])=>{
                const state=window.ecPreviewStatus().split(",");
                return state[2]===op&&Math.abs(Number(state[3])-x)<=1;
            },[preview,x]);
        }
        assert.deepEqual(await tokens(3-id),before,"Holding a shortcut should not commit a placement");
        await mouse.up();
        assert.ok(!(await widgets(id)).some(w=>w.name==="Dismiss markers"),"A drag opened the rack");
        return afterEdit();
    };

    await synced();
    assert.ok(!(await widgets(2)).some(w=>w.name==="Raid markers"));
    await tip("Star");
    check(await shortcut(106,95,1,"N"),"Star",106,95);
    await click("Raid markers");
    await click("Dismiss markers");
    assert.equal((await synced()).length,2);
    console.log("PASS  direct Star drag previews before release, rack dismissal and read-only member");

    for(const [i,name] of names.entries()){
        await choose(name);
        const x=64+i*84,y=312;
        const board=await put(x,y);
        check(board,name,x,y);
        assert.equal(board.length,2+i,"A duplicate raid mark was created");
    }
    await tip("Skull");
    check(await shortcut(615,230),"Skull",615,230);
    await choose("Diamond");
    check(await put(195,210),"Diamond",195,210);
    await tip("Diamond");
    check(await shortcut(245,214,1,"M"),"Diamond",245,214);
    console.log("PASS  all eight symbols, remembered Skull and Diamond, unique moves and shared preview");

    await click("Players & groups");
    await click("Arden Vale");
    await put(172,110);
    await click("Tank");
    await put(486,130);
    await tip("Diamond");
    check(await shortcut(181,116),"Diamond",172,110,"p");
    await start(await point(172,110),await point(201,157));
    await mouse.up();
    check(await afterEdit(),"Diamond",201,157,"p");
    check(await shortcut(491,138),"Diamond",486,130,"t");
    await start(await point(486,130),await point(523,177));
    await mouse.up();
    check(await afterEdit(),"Diamond",523,177,"t");
    console.log("PASS  Diamond snaps to a named player and a role, then follows each move");

    await page.locator("#assistant").click();
    await widget("Editing live",2);
    await tip("Star",2);
    check(await shortcut(128,225,2),"Star",128,225);
    await choose("Diamond",2);
    check(await put(410,241,2),"Diamond",410,241);
    await tip("Diamond",2);
    check(await shortcut(206,161,2),"Diamond",201,157,"p");
    await choose("Moon",2);
    check(await put(522,182,2),"Moon",523,177,"t");
    await tip("Moon",2);
    await tip("Diamond");
    const replaced=await shortcut(520,170);
    check(replaced,"Diamond",523,177,"t");
    assert.ok(!replaced.some(t=>t.kind===code("Moon")),"A role should carry one mark");
    await page.locator("#assistant").click();
    await widget("My spot",2);
    assert.ok(!(await widgets(2)).some(w=>w.name==="Raid markers"));
    assert.deepEqual(await synced(),replaced);
    assert.deepEqual(errors,[]);
    assert.equal(await page.locator("#warning").innerText(),"");
    console.log("PASS  assistant shortcut and rack, independent choices, one mark per owner and demotion");
}

(async()=>{
    const browser=await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)
    });
    try {await verify(browser);}
    finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
