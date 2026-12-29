// Test the Lua picker through the real search field, canvas and live transport.
"use strict";
const assert=require("node:assert/strict");
const path=require("node:path");
const {pathToFileURL}=require("node:url");
const {chromium}=require("playwright");

const titles=[
    "Bandalar","Ancient of Decay","Time-Lost Battalion","Sylvestris Dusksong",
    "Old Gloomlurker","Gharalis the Abyssal","Kathris the Haunted","Anara Chillwind",
    "Elder Minderel","Tracker Stillwind","Council of Thorns","Nythus the Dreambound","The Wild King"
];
const label=i=>String(i).padStart(2,"0")+"    "+titles[i-1];
const all=titles.map((_,i)=>i+1);

async function verify(browser){
    const page=await browser.newPage({viewport:{width:1720,height:990}});
    page.setDefaultTimeout(10000);
    const errors=[];
    page.on("pageerror",e=>errors.push(e.message));
    page.on("console",m=>{if(["warning","error"].includes(m.type()))errors.push(m.text());});
    page.on("request",r=>{if(!/^(file|data|blob|about):/.test(r.url()))errors.push(r.url());});
    await page.context().setOffline(true);
    const file=process.env.EC_PREVIEW||path.resolve(__dirname,"../dist/EncounterCoordinator-preview.html");
    const mouse=page.mouse;
    const field=(id=1)=>page.locator((id===1?"#leader":"#viewer")+' input[aria-label="Search encounters"]');
    const widgets=(id=1)=>page.evaluate(i=>window.ecPreviewWidgets(i),id);
    const words=(id=1)=>page.evaluate(i=>window.ecPreviewText(i),id);
    const info=(id=1)=>page.evaluate(i=>window.ecPreviewInfo(i),id);
    const status=()=>page.evaluate(()=>window.ecPreviewStatus());
    const widget=async(name,id=1)=>{
        await page.waitForFunction(([i,n])=>window.ecPreviewWidgets(i).some(w=>w.name===n),[id,name]);
        return (await widgets(id)).find(w=>w.name===name);
    };
    const center=async(name,id=1)=>{
        const b=await widget(name,id);
        return [b.x+b.width/2,b.y+b.height/2];
    };
    const hit=async(name,id=1)=>mouse.click(...await center(name,id));
    const press=key=>page.keyboard.press(key);
    async function focused(id=1){
        await field(id).waitFor();
        assert.ok(await field(id).evaluate(el=>el===document.activeElement),"Search lost keyboard focus");
    }
    async function rows(expected,id=1){
        const result=(await widgets(id)).filter(w=>/^\d\d    /.test(w.name));
        assert.deepEqual(result.map(w=>w.name),expected.map(label),"Unexpected encounter results");
        return result;
    }
    async function search(text,expected,id=1){
        await focused(id);
        await field(id).fill(text);
        // Filtering must be complete on input, without pressing Enter.
        await rows(expected,id);
        await focused(id);
    }
    async function layout(mode,id=1){
        await focused(id);
        const list=await widgets(id);
        const options=await rows(all,id);
        const controls=["Close picker","Gallery","List","Spotlight","Choose raid","Search encounters"];
        for(const name of controls)assert.equal(list.filter(w=>w.name===name).length,1,name);
        assert.ok(!list.some(w=>["Board","Arrow","Tank"].includes(w.name)),"Picker did not cover the canvas");
        const open=list.find(w=>w.name==="Open map");
        const levels=new Set(options.map(w=>Math.round(w.y)));
        if(mode==="Gallery"){
            assert.equal(levels.size,3);
            assert.ok(options[0].width>options[1].width*1.8&&options[12].width>options[11].width*1.8);
            assert.ok(!open);
        }else{
            assert.equal(levels.size,13);
            assert.ok(options.every(w=>w.x===options[0].x&&w.width===options[0].width));
            if(mode==="Spotlight")assert.ok(open&&open.x+open.width<options[0].x,"Missing featured map panel");
            else assert.ok(!open);
        }
        const r=await page.locator(id===1?"#leader canvas":"#viewer canvas").boundingBox();
        const items=list.filter(w=>w.name!=="Dismiss menu");
        for(const [i,a] of items.entries()){
            assert.ok(a.x>=r.x-.25&&a.y>=r.y-.25&&a.x+a.width<=r.x+r.width+.25&&a.y+a.height<=r.y+r.height+.25,
                a.name+" lies outside the "+mode+" picker");
            for(const b of items.slice(i+1)){
                assert.ok(a.x+a.width<=b.x+.1||b.x+b.width<=a.x+.1||a.y+a.height<=b.y+.1||b.y+b.height<=a.y+.1,
                    a.name+" overlaps "+b.name+" in "+mode);
            }
        }
        assert.equal((await info(id)).covered,true);
    }
    async function raids(mode){
        await search("wild",[13,1]);
        await hit("Choose raid");
        await widget("Close raid list");
        await focused();
        await press("ArrowDown");
        await press("Escape");
        await focused();
        assert.ok(!(await widgets()).some(w=>w.name==="Close raid list"),mode+" did not dismiss its raid list");
        assert.equal(await field().inputValue(),"wild");
        await rows([13,1]);
        if(mode==="Spotlight")await featured(13);
        for(const name of ["All raids","Hyjal Summit"]){
            await hit("Choose raid");
            assert.deepEqual((await widgets()).filter(w=>w.name!=="Close raid list").map(w=>w.name),
                ["All raids","Hyjal Summit"]);
            const target=await center(name);
            assert.equal(await page.evaluate(([x,y])=>document.elementFromPoint(x,y).tagName,target),"CANVAS",
                name+" is obscured by the search field");
            await mouse.click(...target);
            await focused();
            assert.ok((await words()).includes(name));
            assert.ok(!(await widgets()).some(w=>w.name==="Close raid list"));
            assert.equal(await field().inputValue(),"wild");
            await rows([13,1]);
        }
        await hit("Clear search");
        await rows(all);
        await focused();
    }
    const clean=async()=>{
        assert.deepEqual(errors,[]);
        assert.equal(await page.locator("#warning").innerText(),"");
    };
    async function direct(mode){
        await page.goto("about:blank");
        await page.goto(pathToFileURL(file).href+"#picker="+mode.toLowerCase());
        await page.evaluate(()=>window.ecPreviewReady);
        await clean();
        await layout(mode);
        assert.equal(await field().inputValue(),"");
        await raids(mode);
        assert.equal(await status(),"live,1,-,0,1,equal,open");
    }
    async function live(boss,revision){
        await page.waitForFunction(([boss,rev])=>window.ecPreviewStatus()==="live,"+rev+",-,0,1,equal,open"&&
            [1,2].every(i=>window.ecPreviewInfo(i).boss===boss&&!window.ecPreviewInfo(i).covered),[boss,revision]);
        assert.equal((await info(1)).live,true);
        assert.equal((await info(2)).live,false);
    }
    const featured=async i=>{
        const text=await words();
        assert.ok(text.includes("Hyjal Summit   /   "+String(i).padStart(2,"0")),"Incorrect featured index "+i);
        assert.ok(text.filter(s=>s===titles[i-1]).length>=2,"Featured name does not match the highlighted row");
    };

    // Without a deep link the first click opens Gallery. Each choice after
    // that stays local to this player, including across a picker dismissal.
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(()=>window.ecPreviewReady);
    await clean();
    await live(1,1);
    assert.ok(await field().isHidden());
    await hit("Choose a boss");
    await layout("Gallery");
    for(const mode of ["List","Spotlight","Gallery"]){
        await hit(mode);
        await search("#7",[7]);
        await press("Escape");
        await live(1,1);
        await hit("Choose a boss");
        await layout(mode);
        assert.equal(await field().inputValue(),"");
    }
    await hit("Close picker");
    await live(1,1);
    await clean();
    console.log("PASS  ordinary preview opens Gallery first and remembers each subsequent style");

    // Validate the actual name strikes on the rendered canvas, independently
    // of both Lua's kill data and the gold check beside the current encounter.
    async function strikes(expected,id=1) {
        const area=await widgets(id);
        const ids=await page.locator(id===1?"#leader canvas":"#viewer canvas").evaluate((canvas,area)=>{
            const r=canvas.getBoundingClientRect(),sx=canvas.width/r.width,sy=canvas.height/r.height;
            const probe=document.createElement("canvas"),result=[];
            probe.width=canvas.width;
            probe.height=canvas.height;
            const ctx=probe.getContext("2d",{willReadFrequently:true});
            ctx.drawImage(canvas,0,0);
            for(const row of area.filter(o=>/^\d\d    /.test(o.name))){
                const w=Math.floor(row.width*sx),h=Math.floor(row.height*sy);
                const bytes=ctx.getImageData(Math.floor((row.x-r.x)*sx),Math.floor((row.y-r.y)*sy),w,h).data;
                let longest=0;
                for(let y=0;y<h;y++){
                    let run=0;
                    for(let x=0;x<w;x++){
                        const i=(w*y+x)*4;
                        const line=Math.abs(bytes[i]-156)<7&&Math.abs(bytes[i+1]-222)<7&&Math.abs(bytes[i+2]-201)<7;
                        run=line?run+1:0;
                        longest=Math.max(longest,run);
                    }
                }
                if(longest>30)result.push(Number(row.name.slice(0,2)));
            }
            return result;
        },area);
        assert.deepEqual(ids,expected,"Wrong crossed-out boss names");
    }
    const sample=[1,3,5,8,12];
    await page.evaluate(()=>{location.hash="picker=gallery&cleared=1,3,5,8,12";});
    await page.waitForFunction(()=>ecPreviewText(1).includes("5 of 13 defeated"));
    for(const mode of ["Gallery","List","Spotlight"]){
        await hit(mode);
        await layout(mode);
        await strikes(sample);
        await search("Priestess of the Eclipse",[8]);
        await strikes([8]);
        assert.ok((await words()).includes("5 of 13 defeated"));
        await search("restoration of ala'ro",[9]);
        await strikes([]);
        await hit("Clear search");
    }
    await hit("Close picker");
    await page.locator("button[data-view=both]").click();
    await hit("Choose a boss",2);
    await layout("Gallery",2);
    await strikes(sample,2);
    await page.evaluate(()=>{location.hash="cleared=2,10";});
    await page.waitForFunction(()=>ecPreviewText(2).includes("2 of 13 defeated"));
    await strikes([2,10],2);
    await page.evaluate(()=>{location.hash="";});
    await page.waitForFunction(()=>!ecPreviewText(2).some(s=>s.includes("defeated")));
    await strikes([],2);
    await hit("Close picker",2);
    await live(1,1);
    await clean();
    console.log("PASS  name strikes in all styles, both clients, alternate names, live refresh and instance exit");

    await direct("Gallery");
    await page.keyboard.type("Wild");
    await rows([13,1]);
    await page.keyboard.type(" Slash");
    await rows([1]);
    await search("HEAVEN’S WRATH",[1]);
    await search("#1",[1]);
    await search("#012",[12]);
    await search("13",[13]);
    await search("TimeLost",[3]);
    await search("Ala'ro",[9]);
    await search("alaro",[9]);
    await search("Sendariel",[11]);
    await search("thunder lizard",[13]);
    await search("hyjal summit",all);
    for(const text of ["#99","%[(.*]+","|cFFFF0000Bogus|r",'<em id="picker-query">Bogus</em>',"x".repeat(80)]){
        await search(text,[]);
        assert.equal(await field().inputValue(),text.slice(0,64));
        assert.ok((await words()).includes("No matching encounters"));
        assert.equal(await page.locator("#picker-query").count(),0);
        await press("Enter");
        await focused();
        await rows([]);
    }
    await hit("Reset search");
    await rows(all);
    assert.equal(await field().inputValue(),"");
    assert.ok((await words()).includes("All raids"));
    await search("Force of Nature",[1,11]);
    for(const mode of ["List","Spotlight","Gallery","List","Spotlight"]){
        await hit(mode);
        await focused();
        assert.equal(await field().inputValue(),"Force of Nature");
        await rows([1,11]);
        assert.equal(!!(await widgets()).find(w=>w.name==="Open map"),mode==="Spotlight");
    }
    await featured(1);
    await press("ArrowUp");
    await featured(11);
    await press("ArrowDown");
    await featured(1);
    await press("Escape");
    await field().waitFor({state:"hidden"});
    await live(1,1);
    await hit("Choose a boss");
    await layout("Spotlight");
    assert.equal(await field().inputValue(),"");
    await hit("Close picker");
    await live(1,1);
    await clean();
    console.log("PASS  Gallery, immediate spell, number and alias search, safe no-match reset and retained query");

    await direct("List");
    await press("ArrowUp"); // Wrap from Bandalar to the last encounter.
    await press("Enter");
    await live(13,2);
    await hit("Choose a boss");
    await layout("List");
    await press("ArrowDown");
    await press("Enter");
    await live(1,3);
    await hit("Choose a boss");
    await search("wild",[13,1]);
    await hit(label(13));
    await live(13,4);
    await clean();
    console.log("PASS  List, both raid filters, arrow key wrap, Enter and direct row selection");

    await direct("Spotlight");
    await mouse.move(...await center(label(5)));
    await featured(5);
    await hit("Open map");
    await live(5,2);
    await hit("Collapse briefing");
    await hit("Choose a boss");
    await layout("Spotlight");
    await page.locator("button[data-view=both]").click();
    for(const mode of ["Gallery","List","Spotlight"]){
        await hit(mode);
        await layout(mode);
    }
    await search("Time-Lost",[3]);
    await press("Enter");
    await live(3,3);
    await widget("Briefing");
    await widget("2 of 2 ready",2);
    console.log("PASS  Spotlight, hover details and Open map, collapsed briefing in all three picker styles");

    // A member inspects a different encounter privately. Neither typing
    // nor selecting a result should publish a new leader revision.
    await hit("Choose a boss",2);
    await layout("Gallery",2);
    await search("alaro",[9],2);
    await hit("List",2);
    await focused(2);
    assert.equal(await field(2).inputValue(),"alaro");
    await press("Enter");
    await widget("Return to live",2);
    assert.equal((await info(2)).boss,9);
    assert.equal((await info(1)).boss,3);
    assert.ok(!(await widgets(2)).some(w=>["Tank","Arrow","Stop live"].includes(w.name)));
    await widget("1 of 2 ready",1);
    assert.equal(await status(),"live,3,-,0,1,equal,open");
    await hit("Return to live",2);
    await live(3,3);
    await widget("2 of 2 ready",1);
    await page.locator("#assistant").click();
    await widget("Editing live",2);
    await hit("Choose a boss",2);
    await layout("List",2);
    await search("Sendariel",[11],2);
    assert.equal(await status(),"live,3,-,0,1,equal,open");
    await press("Enter");
    await live(11,4);
    await widget("Stop live",1);
    await widget("Editing live",2);
    assert.ok(!(await widgets(2)).some(w=>w.name==="Stop live"));
    await page.locator("#assistant").click();
    await widget("My spot",2);
    await hit("Choose a boss");
    await layout("Spotlight"); // Member's List setting is local to that client.
    await press("Escape");
    await live(11,4);
    await clean();
    console.log("PASS  member inspection and return, assistant selection, demotion, independent preferences and no network");

    // These two encounters used to have a tank-count switch in both views.
    async function noTankSwitch() {
        const visible=[...(await widgets()).map(w=>w.name),...await words()];
        assert.deepEqual(visible.filter(s=>/^(tank setup|\d+ tanks?)$/i.test(s.trim())),[]);
    }
    for(const boss of [5,11]){
        await page.goto("about:blank");
        await page.goto(pathToFileURL(file).href+"#boss="+boss);
        await page.evaluate(()=>window.ecPreviewReady);
        await page.waitForFunction(b=>[1,2].every(i=>window.ecPreviewInfo(i).boss===b),boss);
        await widget("Tank");
        await widget("Add phase");
        await noTankSwitch();
        await hit("Collapse briefing");
        await widget("Briefing");
        await noTankSwitch();
        await hit("Briefing");
        await hit("More");
        await hit("Raid guide");
        await widget("Boss map");
        assert.ok((await words()).includes(titles[boss-1]));
        await noTankSwitch();
        await hit("Boss map");
        await widget("Tank");
        assert.equal((await info()).boss,boss);
        await clean();
    }
    console.log("PASS  Old Gloomlurker and Council keep Tank markers without a tank-count switch on either map or guide");
}

(async()=>{
    const browser=await chromium.launch({
        headless:true,channel:process.env.EC_BROWSER||(process.platform==="win32"?"msedge":undefined)
    });
    try {await verify(browser);}
    finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
