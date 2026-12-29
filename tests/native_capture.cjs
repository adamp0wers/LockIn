"use strict";
// Supply an in-memory Screenshot() to the Lua client. Render exactly the
// card built by MapCopy.lua, including its UI scale and registration marks.
// No desktop screenshot or clipboard API is used.
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const {pathToFileURL} = require("node:url");
const assert = require("node:assert/strict");
const {chromium} = require("playwright");
const sharp = require("sharp");

function fixture(input) {
    const lua="c.EC.MapCopy.preview=function() js.global:ecCopyBoard(client) end";
    const end="window.ecPreviewReady=initialize().catch(report);";
    assert(input.includes(lua)&&input.includes(end)&&input.includes("w:add(1,nil,{1760,1300})"));
    return input.replace(lua,"c.env.Screenshot=function() js.global:ecNativeShot(client,c.app.window.captureView.frame.order) end")
        .replace("w:add(1,nil,{1760,1300})","w:add(1,nil,{1920,1080})")
        .replace(end,String.raw`
        window.ecNativeShot=(id,frame)=>{
            const view=panels[id],prev=view.frame;
            view.frame=frame;
            view.epoch++;
            const root=bounds(view.nodes.get(frame),view);
            const drawing=[...view.nodes.values()].filter(n=>{
                bounds(n,view);
                return n.layer&&n.visible&&n.inWindow;
            }).sort(compare);
            const canvas=document.createElement("canvas");
            canvas.width=root.width;canvas.height=root.height;
            paintLayers({...view,drawing,localOnly:true},canvas.getContext("2d"),root,root.width,root.height);
            window.nativeShot={image:canvas.toDataURL(),items:drawing.map(n=>n.text||n.key).filter(Boolean)};
            view.frame=prev;view.dirty=true;
        };
        `+end);
}
async function run(){
    const file=process.env.EC_PREVIEW||path.resolve(__dirname,"../dist/EncounterCoordinator-preview.html");
    const out=process.argv[2];
    const html=fixture(fs.readFileSync(file,"utf8"));
    const scratch=fs.mkdtempSync(path.join(os.tmpdir(),"ec-card-"));
    const sample=path.join(scratch,"local.html");
    fs.writeFileSync(sample,html);
    let browser;
    try{
        browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)});
        const page=await browser.newPage({viewport:{width:1520,height:880}});
        const errors=[];
        page.on("pageerror",e=>errors.push(e.message));
        await page.context().setOffline(true);
        await page.goto(pathToFileURL(sample).href);
        await page.evaluate(()=>window.ecPreviewReady);
        const button=async name=>{
            const r=await page.evaluate(key=>window.ecPreviewWidgets(1).find(w=>w.name===key),name);
            assert(r,"Missing "+name);
            return [r.x+r.width/2,r.y+r.height/2];
        };
        const field=await page.evaluate(()=>window.ecPreviewWidgets(1).find(w=>w.name==="Board"));
        const where=(x,y)=>[field.x+field.width*x/720,field.y+field.height*y/400];
        const click=async name=>page.mouse.click(...await button(name));
        const drag=async(from,to)=>{
            await page.mouse.move(...from);await page.mouse.down();
            await page.mouse.move(...to,{steps:5});await page.waitForTimeout(130);await page.mouse.up();
        };
        await drag(await button("Tank"),where(357,77));
        await drag(await button("Healer"),where(263,171));
        await drag(await button("DPS"),where(434,168));
        await click("Raid markers");
        await drag(await button("Diamond"),where(357,77));
        await drag(await button("Ability · Heaven’s Wrath"),where(301,230));
        await drag(await button("Ability · Heaven’s Wrath"),where(445,268));
        await click("Arrow");await drag(where(434,168),where(493,118));await click("Move");
        await page.waitForFunction(()=>/equal,open/.test(window.ecPreviewStatus()));
        await click("Copy map");
        await page.waitForFunction(()=>window.nativeShot||document.querySelector("#warning").textContent,null,{timeout:7000});
        assert.deepEqual(errors,[]);
        assert.equal(await page.locator("#warning").textContent(),"");
        const {items,image}=await page.evaluate(()=>window.nativeShot);
        for(const name of ["Bandalar","Phase 1","T1","H1","D1","marks/3","ui/head","ui/rangezone"])
            assert(items.includes(name),"Missing "+name+" in "+items.join(", "));
        assert(!items.some(key=>/emote|briefing|viewing|ready|my spot|copy|guide|selection/i.test(key)));
        const png=Buffer.from(image.split(",")[1],"base64");
        const meta=await sharp(png).metadata();
        assert.deepEqual([meta.width,meta.height],[1920,1080]);
        if(out)fs.writeFileSync(out,png);
        console.log("PASS  native 1920 x 1080 map card, role labels, attached Diamond, arrow and two spell zones");
    }finally{
        await browser?.close();
        fs.unlinkSync(sample);
        fs.rmdirSync(scratch);
    }
}
run().catch(e=>{console.error(e);process.exitCode=1;});
