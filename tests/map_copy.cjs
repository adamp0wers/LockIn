// End-to-end image copying in the offline two-client preview. Intercept the
// clipboard and download link before the page loads. No OS clipboard access.
"use strict";
const assert = require("node:assert/strict");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const { chromium } = require("playwright");

async function verify(browser) {
    const page=await browser.newPage({viewport:{width:1720,height:940}});
    const errors=[];
    page.setDefaultTimeout(11000);
    page.on("pageerror",e=>errors.push(e.message));
    page.on("console",m=>{if(m.type()==="error")errors.push(m.text());});
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url()))errors.push(r.url());});
    await page.context().setOffline(true);
    await page.addInitScript(()=>{
        const p=window.mapProbe={mode:"accept",writes:[],frames:[],downloads:[]};
        p.decode=async source=>{
            const image=await createImageBitmap(source);
            const c=document.createElement("canvas");
            c.width=image.width;c.height=image.height;
            const ctx=c.getContext("2d",{willReadFrequently:true});
            ctx.drawImage(image,0,0);
            image.close();
            return p.frames.push(ctx)-1;
        };
        p.diff=(a,b,x=0,y=0,w=1600,h=980)=>{
            const data=i=>p.frames[i].getImageData(x,y,w,h).data;
            const left=data(a),right=data(b);
            let changed=0;
            for(let i=0;i<left.length;i+=4){
                if(left[i]!==right[i]||left[i+1]!==right[i+1]||left[i+2]!==right[i+2]||left[i+3]!==right[i+3])changed++;
            }
            return changed;
        };
        const clipboard={
            async write(items){
                const record={count:items.length,types:items[0]?.types};
                p.writes.push(record);
                if(p.mode==="reject")throw new DOMException("Access denied","NotAllowedError");
                const blob=await items[0].getType("image/png");
                record.mime=blob.type;
                record.signature=Array.from(new Uint8Array(await blob.slice(0,8).arrayBuffer()));
                const index=await p.decode(blob);
                const c=p.frames[index].canvas;
                record.size=[c.width,c.height];
                record.frame=index;
            }
        };
        Object.defineProperty(navigator,"clipboard",{get:()=>p.mode==="missing"?undefined:clipboard});
        document.addEventListener("click",e=>{
            if(!e.target.matches("a[download]"))return;
            e.preventDefault();
            p.downloads.push({name:e.target.download,png:e.target.href.startsWith("data:image/png;base64,")});
        },true);
    });
    const file = process.env.EC_PREVIEW || path.resolve(__dirname,"../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    assert.deepEqual(errors,[]);
    const mouse=page.mouse;
    const copy=page.locator("#copyMap"),save=page.locator("#downloadMap");
    const dialog=page.locator("#saveMapDialog");
    let leader=1;
    const widgets=(id=leader)=>page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const widget=async(name,id=leader)=>{
        await page.waitForFunction(([n,i])=>window.ecPreviewWidgets(i).some(w=>w.name===n),[name,id]);
        return (await widgets(id)).find(w=>w.name===name);
    };
    const center=async(name,id=leader)=>{
        const b=await widget(name,id);
        return [b.x+b.width/2,b.y+b.height/2];
    };
    const hit=async(name,id=leader)=>mouse.click(...await center(name,id));
    const point=async(x,y,id=leader)=>{
        const r=await widget("Board",id);
        return [r.x+r.width*x/720,r.y+r.height*y/400];
    };
    async function count(text){
        for(const i of [1,2])await widget(text,i);
    }
    const snapshot=()=>page.evaluate(()=>({
        session:window.ecPreviewStatus(),
        check:!document.querySelector("#readySim").hidden,
        clients:[1,2].map(i=>{
            const {boss,phase,subtitle,leader,editing}=window.ecPreviewInfo(i);
            return {boss,phase,subtitle,leader,editing,tokens:window.ecPreviewTokens(i),
                readiness:window.ecPreviewWidgets(i).map(w=>w.name).filter(n=>/ of \d+ (ready|viewing)/.test(n))};
        })
    }));
    const assertToolbar=async portraits=>{
        const list=await widgets();
        const button=await widget("Copy map");
        assert.equal(button.action,"button");
        assert.equal(list.filter(w=>w.name==="Copy map").length,1);
        assert.ok(!(await widgets(3-leader)).some(w=>w.name==="Copy map"),"Copy map exposed to a nonleader");
        const row=list.filter(w=>w.y+1<button.y+button.height&&w.y+w.height-1>button.y).sort((a,b)=>a.x-b.x);
        const index=name=>row.findIndex(w=>w.name===name);
        for(const name of [...portraits,"Adds","Raid markers","Players & groups","Label","Save layout","Copy to next phase"]){
            assert.ok(index(name)>=0,"Missing "+name+" on the editor strip");
        }
        assert.equal(Math.abs(index("Copy map")-index("Save layout")),1,"Keep Copy map next to Save layout");
        for(let i=1;i<row.length;i++)assert.ok(row[i-1].x+row[i-1].width<=row[i].x+.05,
            row[i-1].name+" overlaps "+row[i].name);
        assert.ok(button.width>=button.height*.8&&button.width<=button.height*1.3,"Expected an icon-sized control");
        await mouse.move(1,1);
        assert.ok(!await page.evaluate(i=>window.ecPreviewText(i).includes("Copy map"),leader),
            "Copy map should have an icon with a hover label");
        const ink=await page.locator("#leader canvas").evaluate((c,w)=>{
            const r=c.getBoundingClientRect(),sx=c.width/r.width,sy=c.height/r.height;
            const p=c.getContext("2d").getImageData((w.x-r.x+w.width*.16)*sx,(w.y-r.y+w.height*.16)*sy,
                w.width*.68*sx,w.height*.68*sy).data;
            let bright=0;
            for(let i=0;i<p.length;i+=4)if(Math.max(p[i],p[i+1],p[i+2])>110)bright++;
            return bright;
        },button);
        assert.ok(ink>30,"Copy map icon is blank");
        assert.ok(await copy.isVisible()&&await save.isVisible(),"Browser exports should remain available");
    };
    const hoverCopy=async()=>{
        await mouse.move(...await center("Copy map"));
        await page.waitForFunction(i=>{
            const text=window.ecPreviewText(i);
            return text.includes("Copy map")&&text.some(s=>/Discord/i.test(s));
        },leader);
    };
    const writes=()=>page.evaluate(()=>window.mapProbe.writes.length);
    const diff=(...args)=>page.evaluate(a=>window.mapProbe.diff(...a),args);
    async function capture(trigger) {
        const before=await snapshot(),n=await writes();
        await trigger();
        await page.waitForFunction(n=>window.mapProbe.writes[n]?.frame!==undefined,n);
        const record=await page.evaluate(n=>window.mapProbe.writes[n],n);
        assert.equal(await writes(),n+1);
        assert.equal(record.count,1);
        assert.deepEqual(record.types,["image/png"]);
        assert.equal(record.mime,"image/png");
        assert.deepEqual(record.signature,[137,80,78,71,13,10,26,10]);
        assert.deepEqual(record.size,[1600,980]);
        assert.ok(await dialog.isHidden());
        assert.deepEqual(await snapshot(),before,"Copying changed the plan, session or readiness");
        return record.frame;
    }
    async function fallback(mode,expected){
        const before=await snapshot(),n=await writes();
        await page.evaluate(m=>{window.mapProbe.mode=m;},mode);
        await hit("Copy map");
        await dialog.waitFor();
        assert.equal(await writes(),n+(mode==="reject"?1:0));
        const png=await dialog.locator("#mapPreview").evaluate(async img=>{
            await img.decode();
            return {url:img.src.startsWith("data:image/png;base64,"),size:[img.naturalWidth,img.naturalHeight],
                frame:await window.mapProbe.decode(img)};
        });
        assert.ok(png.url);
        assert.deepEqual(png.size,[1600,980]);
        assert.equal(await diff(expected,png.frame),0,"Fallback did not display the same marked map");
        await dialog.locator("#closeImage").click();
        await dialog.waitFor({state:"hidden"});
        assert.deepEqual(await snapshot(),before);
    }

    await page.locator("button[data-view=both]").click();
    await count("2 of 2 ready");
    await assertToolbar(["Bandalar"]);
    const clean=await capture(()=>copy.click());
    await hit("Private notes");
    await hit("Edit notes");
    const privateText="Personal reminder for the leader";
    await page.locator("#leader textarea:visible").fill(privateText);
    await hit("Save");
    assert.ok(await page.evaluate(s=>window.ecPreviewText(1).includes(s),privateText));
    await hit("Private notes",2);
    assert.ok(!await page.evaluate(s=>window.ecPreviewText(2).includes(s),privateText));
    await hit("Ping map");
    for(const x of [160,240,320])await mouse.click(...await point(x,235));
    const personal=await capture(()=>hit("Copy map"));
    assert.equal(await diff(clean,personal),0,"Private notes or transient pings appeared in the export");
    await page.keyboard.press("Escape");
    await hit("Abilities");
    await hit("Abilities",2);
    console.log("PASS  private notes stay on the author and rapid pings leave the exported map unchanged");
    await hit("Tank");
    await mouse.click(...await point(170,180));
    await hit("Raid markers");
    await hit("Star");
    await mouse.click(...await point(170,180));
    await hit("Arrow");
    await mouse.move(...await point(300,265));
    await mouse.down();
    await mouse.move(...await point(535,265),{steps:4});
    await mouse.up();
    await hit("Move");
    await page.waitForFunction(()=>window.ecPreviewStatus()==="live,4,-,0,1,equal,open");
    await count("2 of 2 ready");
    // Let the map process the pointer leaving the arrowhead. The pointer
    // starts over an endpoint and its temporary handles are not plan content.
    await mouse.move(...await point(595,311));
    await hoverCopy();
    const marked=await capture(()=>copy.click());
    // The map fills the lower 1600 by 900 pixels. Compare the tank and
    // attached star, then the middle of the arrow, independently of the title.
    assert.ok(await diff(clean,marked,318,410,155,137)>1200,"The tank and star are absent");
    assert.ok(await diff(clean,marked,770,654,325,46)>200,"The movement arrow is absent");
    console.log("PASS  browser export contains a single marked 1600×980 PNG and preserves readiness");

    await mouse.move(...await point(110,125));
    await mouse.down();
    await mouse.move(...await point(580,304),{steps:7});
    await mouse.up();
    const selected=await capture(()=>hit("Copy map"));
    assert.equal(await diff(marked,selected),0,"Selection handles appeared in the export");
    await mouse.click(...await point(620,341));
    console.log("PASS  selected tokens and arrows export without selection outlines or drag handles");

    await hit("Choose a boss",2);
    await hit("11    Council of Thorns",2);
    await count("1 of 2 ready");
    const inspected=await capture(()=>copy.click());
    assert.ok(await diff(marked,inspected)>100000,"The member must be looking at a different encounter");
    await hoverCopy();
    const pasted=await capture(()=>hit("Copy map"));
    assert.equal(await diff(marked,pasted),0,"The toolbar copied the wrong board or included its tooltip");
    await save.click();
    const downloads=await page.evaluate(()=>window.mapProbe.downloads);
    assert.equal(downloads.length,1);
    assert.ok(downloads[0].png&&/^bandalar-.*\.png$/.test(downloads[0].name));
    console.log("PASS  icon and Discord tooltip, leader copy with another board focused, existing Save PNG");

    await hit("Return to live",2);
    await count("2 of 2 ready");
    await page.locator("#assistant").click();
    await widget("Editing live",2);
    await assertToolbar(["Bandalar"]);
    await hit("Move",2);
    const leaderTank=await point(170,180,1);
    // Check the local browser export while the live assistant has an
    // unfinished drag. The preview moves, but the plan is still unchanged.
    await mouse.move(...await point(170,180,2));
    await mouse.down();
    await mouse.move(...await point(295,321,2),{steps:7});
    await page.waitForFunction(([x,y])=>{
        const c=document.querySelector("#leader canvas"),r=c.getBoundingClientRect();
        const off=document.createElement("canvas");
        off.width=40;off.height=40;
        const ctx=off.getContext("2d",{willReadFrequently:true});
        ctx.drawImage(c,(x-r.x)*c.width/r.width-20,(y-r.y)*c.height/r.height-20,40,40,0,0,40,40);
        const a=ctx.getImageData(0,0,40,40).data;
        for(let i=0;i<a.length;i+=4)if(a[i+2]>a[i]+80&&a[i+2]>130)return false;
        return true;
    },leaderTank);
    const during=await capture(()=>copy.evaluate(b=>b.click()));
    assert.equal(await diff(marked,during),0,"An unfinished drag appeared in the exported PNG");
    await page.keyboard.press("Escape");
    await mouse.up();
    await page.waitForFunction(()=>[1,2].every(i=>window.ecPreviewTokens(i)[1].x===170));
    console.log("PASS  assistant drag is visible live while the export retains the committed placement");
    await page.locator("#handoff").click();
    leader=2;
    await page.waitForFunction(()=>window.ecPreviewInfo(2).leader&&window.ecPreviewInfo(2).live&&
        window.ecPreviewStatus().endsWith(",equal,open"));
    await count("2 of 2 viewing");
    await assertToolbar(["Bandalar"]);
    const transferred=await capture(()=>hit("Copy map"));
    assert.equal(await diff(marked,transferred),0,"The handoff lost markup");
    console.log("PASS  member and live assistant lack the button, new leader copies the same marked board");

    await fallback("reject",transferred);
    await fallback("missing",transferred);
    console.log("PASS  rejected and missing Clipboard API each show the same PNG without changing live state");
    await page.evaluate(()=>{window.mapProbe.mode="accept";});
    const council=["Mave","Baelin","Sendariel","Starsong"];
    for(const [boss,title,names] of [
        [4,"Sylvestris Dusksong",["Sylvestris","Stormwraith"]],
        [3,"Time-Lost Battalion",["Vaelorian","Basaltus","Astraea"]],
        [9,"Elder Minderel",["Minderel","Sylandris","Aelandra","Ala'ro"]],
        [11,"Council of Thorns",council]
    ]){
        await hit("Choose a boss");
        await hit(String(boss).padStart(2,"0")+"    "+title);
        await page.waitForFunction(b=>[1,2].every(i=>window.ecPreviewInfo(i).boss===b)&&
            window.ecPreviewStatus().endsWith(",equal,open"),boss);
        await assertToolbar(names);
    }
    await count("2 of 2 viewing");
    await hit("Save layout");
    await widget("Load layout");
    await assertToolbar(council);
    await hit("Collapse briefing");
    await assertToolbar(council);
    await hoverCopy();
    const four=await capture(()=>hit("Copy map"));
    assert.ok(await diff(marked,four)>100000);
    assert.deepEqual(errors,[]);
    assert.equal(await page.locator("#warning").innerText(),"");
    console.log("PASS  one to four portraits, Copy map next to Save layout, briefing open and collapsed");
}

(async()=>{
    const browser=await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)
    });
    try {await verify(browser);}
    finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
