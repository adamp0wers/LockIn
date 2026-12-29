"use strict";
const {chromium}=require("playwright");
const assert=require("node:assert/strict");
const path=require("node:path"),{pathToFileURL}=require("node:url");
(async()=>{
    const browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)});
    const errors=[];
    try{
        const page=await browser.newPage({viewport:{width:1320,height:820}});
        page.on("pageerror",e=>errors.push(e.message));
        page.setDefaultTimeout(7500);
        await page.context().setOffline(true);
        const root=path.resolve(__dirname,"../dist");
        await page.goto(pathToFileURL(path.join(root,"LockIn-icons.html")).href);
        const icons=page.locator("#choices button");
        assert.equal(await icons.count(),20);
        assert.equal(await icons.evaluateAll(nodes=>new Set(nodes.map(b=>b.querySelector("img").src)).size),20);
        assert.equal(await page.locator("header [aria-pressed=true]").innerText(),"16 px");
        const ring=page.locator(".ring button");
        assert.equal(await ring.count(),20);
        for(let i=0;i<20;i++){
            await ring.nth(i).click();
            assert.equal(await icons.nth(i).getAttribute("aria-pressed"),"true");
            assert.equal(await page.locator(".ring [aria-pressed=true]").count(),1);
            assert.equal(await ring.nth(i).getAttribute("title"),(await page.locator("#number").innerText()).slice(-2)+" "+await page.locator("h2").innerText());
        }
        await page.locator("#one").click();
        assert.ok(await page.locator(".solo").isVisible()&&!await ring.first().isVisible());
        await page.locator("#all").click();
        for(const number of [16,20,24,28,34,48]){
            await page.getByRole("button",{name:number+" px",exact:true}).click();
            assert.equal(await ring.first().isVisible(),number<=24);
            assert.equal(await page.locator(".solo").isVisible(),number>24);
            assert.ok(await page.evaluate(n=>{
                const nodes=[...document.querySelectorAll("#choices img,.circle img")].filter(i=>i.getClientRects().length);
                const points=[...document.querySelectorAll(".circle button,.circle b")].filter(b=>b.getClientRects().length).map(el=>el.getBoundingClientRect());
                for(const a of points)for(const b of points)if(a!==b){
                    const d=Math.hypot(a.x+a.width/2-b.x-b.width/2,a.y+a.height/2-b.y-b.height/2);
                    if(d<(a.width+b.width)/2+2)return false;
                }
                return nodes.length===(n<=24?40:21)&&nodes.every(i=>i.width===n&&i.height===n&&i.complete&&i.naturalWidth===64&&i.naturalHeight===64);
            },number));
        }
        await page.locator("#all").click();
        assert.equal(await page.locator("header [aria-pressed=true]").innerText(),"16 px");
        console.log("PASS  20 clickable positions around the minimap with no overlap and a single-icon view");
        for(let i=0;i<20;i++){
            await icons.nth(i).click();
            assert.equal(await icons.nth(i).getAttribute("aria-pressed"),"true");
            assert.equal(await page.locator("#choices [aria-pressed=true]").count(),1);
            assert.ok(await page.evaluate(()=>[...document.querySelectorAll(".chosen img,.sample img,.solo,.ring [aria-pressed=true] img")].every(e=>
                e.src===document.querySelector("#choices [aria-pressed=true] img").src)));
            assert.ok((await page.locator("#open").getAttribute("href")).endsWith("#icon="+String(i+1).padStart(2,"0")));
        }
        console.log("PASS  twenty distinct minimap textures and all six display sizes");
        await icons.nth(4).click();
        await page.keyboard.press("ArrowRight");
        assert.equal(await page.locator("h2").innerText(),"Moon Owl");
        for(const width of [1440,1050,921,900,750,681,640,412,390,320]){
            await page.setViewportSize({width,height:820});
            assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&
                [...document.querySelectorAll("button")].every(b=>b.scrollWidth<=b.clientWidth+1)),"overflow at "+width);
        }
        console.log("PASS  picker arrow keys and small-screen sizing");
        await page.getByRole("link",{name:"Arrows"}).click();
        assert.equal(await icons.count(),11);
        assert.equal(await icons.first().getAttribute("value"),"15");
        assert.equal(await page.locator("#choices [aria-pressed=true]").getAttribute("value"),"23");
        assert.equal(await page.locator("h2").innerText(),"Star arrow");
        assert.ok((await page.locator("#open").getAttribute("href")).endsWith("#icon=23"));
        for(const width of [1440,1050,921,900,750,681,640,412,390,320]){
            await page.setViewportSize({width,height:820});
            assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&
                [...document.querySelectorAll("button")].every(b=>b.scrollWidth<=b.clientWidth+1)),"arrow overflow at "+width);
        }
        for(const size of [16,20,24,28,34,48]){
            await page.getByRole("button",{name:size+" px",exact:true}).click();
            assert.equal(await ring.first().isVisible(),size<=34);
            assert.equal(await page.locator(".solo").isVisible(),size>34);
            assert.ok(await page.evaluate(s=>{
                const nodes=[...document.querySelectorAll(".circle img")].filter(i=>i.getClientRects().length);
                return nodes.length===(s<=34?11:1)&&nodes.every(i=>i.width===s&&i.height===s);
            },size));
        }
        await page.locator("#all").click();
        for(let i=0;i<11;i++){
            await ring.nth(i).click();
            const id=i===0?15:i+20;
            assert.equal(await page.locator("#choices [aria-pressed=true]").getAttribute("value"),String(id));
            assert.ok((await page.locator("#open").getAttribute("href")).endsWith("#icon="+id));
            assert.ok(await page.evaluate(()=>[...document.querySelectorAll("#choices [aria-pressed=true] img")].every((img,j)=>
                img.src===document.querySelector(".chosen img").src&&img.width===[16,24,34,48][j]&&img.height===img.width)));
        }
        await icons.first().click();await page.keyboard.press("ArrowDown");
        assert.equal(await page.locator("#choices [aria-pressed=true]").getAttribute("value"),"21");
        await page.keyboard.press("ArrowUp");
        assert.equal(await page.locator("#choices [aria-pressed=true]").getAttribute("value"),"15");
        await page.locator("#choices button[value='23']").click();
        console.log("PASS  Pathfinder reference, ten arrow variants, four side-by-side sizes, six map sizes");
        await page.getByRole("link",{name:"Lock In!",exact:true}).click();
        assert.equal(await icons.count(),6);
        assert.equal(await ring.count(),6);
        assert.equal(await page.locator("h2").innerText(),"Lock In!");
        assert.equal(await page.locator("header [aria-pressed=true]").innerText(),"34 px");
        for(const width of [1440,921,750,681,412,320]){
            await page.setViewportSize({width,height:820});
            assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&
                [...document.querySelectorAll("button")].every(b=>b.scrollWidth<=b.clientWidth+1)),"focus overflow at "+width);
        }
        for(let i=5;i>=0;i--){
            await ring.nth(i).click();
            assert.equal(await page.locator("#choices [aria-pressed=true]").getAttribute("value"),String(31+i));
            assert.ok((await page.locator("#open").getAttribute("href")).endsWith("#icon="+(31+i)));
        }
        console.log("PASS  Lock In! default, six small icons and preview links");
        await page.setViewportSize({width:1580,height:920});
        await page.locator("#open").click();
        await page.waitForURL(/-preview\.html#icon=31$/);
        await page.waitForFunction(()=>window.ecPreviewReady!==undefined);
        await page.evaluate(()=>window.ecPreviewReady);
        assert.equal(await page.locator("#warning").textContent(),"");
        assert.equal(await page.evaluate(()=>window.ecPreviewInfo(1).minimapChoice),31);
        assert.match(await page.title(),/^Lock In!/);
        const miniature=async()=>page.evaluate(()=>document.querySelector("#minimap canvas").toDataURL());
        const initialIcon=await miniature();
        await page.evaluate(()=>{location.hash="icon=06"});
        await page.waitForFunction(()=>window.ecPreviewInfo(1).minimapChoice===6);
        const owl=await miniature();
        assert.notEqual(owl,initialIcon);
        await page.locator("#minimap").click({button:"right"});
        const textures=new Set();
        for(let i=1;i<=36;i++){
            const name="Minimap icon "+String(i).padStart(2,"0");
            const hit=await page.evaluate(n=>window.ecPreviewWidgets(1).find(w=>w.name===n),name);
            assert.ok(hit,name);
            await page.mouse.click(hit.x+hit.width/2,hit.y+hit.height/2);
            assert.equal(await page.evaluate(()=>window.ecPreviewInfo(1).minimapChoice),i);
            const src=await miniature();
            textures.add(src);
            if(i===6)assert.equal(src,owl);
            if(i===31)assert.equal(src,initialIcon);
        }
        assert.equal(textures.size,36);
        assert.deepEqual(errors,[]);
        console.log("PASS  Lock In! title, three icon sets and 36 distinct textures in the offline addon");
    }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
