// Exercise the actual shipped Lua through two isolated offline clients.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const {chromium} = require("playwright");

async function run(browser) {
    const page=await browser.newPage({viewport:{width:1660,height:970}});
    const errors=[];
    page.on("pageerror",err=>errors.push(err.message));
    page.on("request",r=>{if(!/^(file|data|blob):/.test(r.url()))errors.push(r.url());});
    await page.context().setOffline(true);
    page.setDefaultTimeout(10000);
    const input=process.env.EC_PREVIEW||path.resolve(__dirname,"../dist/LockIn-preview.html");
    await page.goto(pathToFileURL(input).href+"#setup");
    await page.evaluate(()=>window.ecPreviewReady);
    const widgets=id=>page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const widget=async(name,id=1)=>{
        try{
            await page.waitForFunction(([n,i])=>window.ecPreviewWidgets(i).some(w=>w.name===n),[name,id]);
        }catch(e){
            console.error("Missing",name,id,(await widgets(id)).map(w=>w.name).filter(Boolean),errors);
            throw e;
        }
        return (await widgets(id)).find(w=>w.name===name);
    };
    const click=async(name,id=1)=>{const b=await widget(name,id);await page.mouse.click(b.x+b.width/2,b.y+b.height/2);};
    const more=async(name,id=1)=>{await click("More",id);await click(name,id);};
    const view=async which=>page.locator('button[data-view="'+which+'"]').click();
    const tokens=id=>page.evaluate(i=>window.ecPreviewTokens(i),id);
    const draw=async(x,y)=>{
        const b=await widget("Board");
        await page.mouse.click(b.x+x*b.width/720,b.y+y*b.height/400);
    };
    const snap=async(name,id=1)=>{
        if(!process.env.EC_SHOTS)return;
        await page.mouse.move(2,2);
        await page.waitForTimeout(140);
        await page.locator(id===1?"#leader":"#viewer").screenshot({path:path.join(process.env.EC_SHOTS,"setup-"+name+".png")});
    };
    try{
        await view("leader");
        await widget("Start live");
        const mini=page.locator("#minimap");
        const iconSize=await mini.locator("canvas").boundingBox();
        assert.equal(iconSize.width,25);
        assert.equal(iconSize.height,25);
        await mini.hover();
        const effects=async()=>mini.locator("canvas").evaluate(el=>getComputedStyle(el).animationName);
        assert.match(await effects(),/miniSwell/);
        assert.match(await effects(),/miniGlint/);
        assert(!(await mini.evaluate(el=>el.classList.contains("invited"))));
        await page.emulateMedia({reducedMotion:"reduce"});
        assert.equal(await effects(),"none");
        await page.emulateMedia({reducedMotion:"no-preference"});
        await page.mouse.move(4,4);
        assert.equal(await effects(),"none");
        assert.match(await page.evaluate(()=>window.ecPreviewStatus()),/^private,/);
        const danger=await widget("Danger"),tank=await widget("Tank");
        const pingX=(danger.x+danger.width+tank.x)/2,pingY=danger.y+danger.height/2;
        await page.mouse.move(pingX,pingY);
        await page.waitForFunction(()=>window.ecPreviewText(1).includes("Start live to ping the map."));
        await page.mouse.click(pingX,pingY);
        await snap("ping-off");
        await click("Tank");await draw(182,136);
        assert((await tokens(1)).some(t=>t.kind==="t"));
        assert(!(await tokens(2)).some(t=>t.kind==="t"));
        await click("Save layout");
        await page.waitForFunction(()=>window.ecPreviewTokens(2).some(t=>t.kind==="t"));
        await click("Label");await draw(318,259);
        const edit=page.locator("#leader .pad input:visible");
        await edit.fill("Unfinished on purpose");await edit.press("Enter");
        assert((await tokens(1)).some(t=>t.kind==="l"));
        await view("viewer");
        await widget("Leader’s saved map",2);
        assert(!(await tokens(2)).some(t=>t.kind==="l"));
        await snap("member",2);
        await view("leader");
        await click("More");await widget("Export raid setup");
        await snap("menu");
        await click("Export raid setup");
        const area=page.locator("#leader .pad textarea:visible");
        const code=await area.inputValue();
        assert.match(code,/^LOCKIN1-[a-f0-9]{8}-[a-z0-9_-]+$/i);
        const selected=await area.evaluate(t=>t.value.slice(t.selectionStart,t.selectionEnd));
        assert.equal(selected,code);
        if(process.env.EC_SHOTS)fs.writeFileSync(path.join(process.env.EC_SHOTS,"setup-browser-export.txt"),code,"utf8");
        await snap("export");
        await click("Close");
        await more("Clear map");
        assert.equal((await tokens(1)).length,0);
        await more("Import raid setup");
        await area.fill(code.slice(0,-4));
        await click("Review");
        await widget("Review");
        assert.equal((await tokens(1)).length,0);
        await area.fill(code);await click("Review");
        await widget("Import");
        assert(!await area.isVisible());
        assert(await page.evaluate(()=>window.ecPreviewText(1).includes("1 / 15")));
        await snap("review");
        await click("Import");
        await widget("More");
        assert((await tokens(1)).some(t=>t.text==="Unfinished on purpose"));
        assert(!(await tokens(2)).some(t=>t.kind==="l"));
        await more("Restore previous setup");await click("Restore");
        assert.equal((await tokens(1)).length,0);
        await more("Restore previous setup");await click("Restore");
        if(process.env.EC_SAMPLE_SETUP){
            const sample=fs.readFileSync(process.env.EC_SAMPLE_SETUP,"utf8").trim();
            await more("Import raid setup");
            await area.fill(sample);await click("Review");await widget("Import");
            await click("Import");
            await more("Export raid setup");
            assert.equal(await area.inputValue(),sample);
            await click("Close");
            await more("Restore previous setup");await click("Restore");
        }
        await click("Start live");
        await page.waitForFunction(()=>window.ecPreviewTokens(2).some(t=>t.text==="Unfinished on purpose"));
        const ping=await widget("Ping map");
        assert.equal((await widget("Tank")).x,tank.x);
        assert.equal((await widget("Danger")).x,danger.x);
        assert(Math.abs(ping.x+ping.width/2-pingX)<3);
        await snap("ping-on");
        assert.deepEqual(errors,[]);
        assert.equal(await page.locator("#warning").innerText(),"");
        console.log("PASS  minimap hover and reduced motion, saved raid layout, private draft, selected export, invalid paste, review, import, restore, live");
    }catch(e){
        if(process.env.EC_SHOTS)await page.screenshot({path:path.join(process.env.EC_SHOTS,"setup-error.png")});
        console.error("UI errors",errors);
        throw e;
    }
}
(async()=>{
    const browser=await chromium.launch({headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)});
    try {await run(browser);}finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
