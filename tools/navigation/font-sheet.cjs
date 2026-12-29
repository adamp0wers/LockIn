// Render the comparison image from the built font page using its actual labels,
// font stacks and first ability. Run with Playwright after build.cjs.
"use strict";
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const {chromium} = require("playwright");
const base=path.resolve(__dirname,"../../dist/EncounterCoordinator-fonts");

async function main(){
    const browser=await chromium.launch({
        channel:process.env.EC_BROWSER || (process.platform==="win32"?"msedge":undefined)
    });
    try{
        const page=await browser.newPage({viewport:{width:1170,height:748}});
        await page.context().setOffline(true);
        await page.goto(pathToFileURL(base+".html").href);
        await page.evaluate(async()=>{
            const sheet=document.createElement("main");
            sheet.id="samples";
            const text=(tag,label)=>{
                const el=document.createElement(tag);
                el.textContent=label;
                return el;
            };
            const row=(tag,entries)=>{
                const line=document.createElement(tag);
                line.append(...entries);
                sheet.append(line);
            };
            row("header",["Pinned briefing","Boss heading","Ability and instructions"].map(label=>text("span",label)));
            const fonts=document.querySelectorAll(".pattern").length;
            for(let n=1;n<=fonts;n++){
                const button=document.querySelector('[data-action="layout:'+n+'"]');
                button.click();
                const label=document.createElement("div");
                const desc=text("div",button.title);
                if(n===1)desc.append(text("small","Default"));
                const family=getComputedStyle(document.querySelector(".briefing")).fontFamily;
                if(family.includes("Friz Quadrata")){
                    const ctx=document.createElement("canvas").getContext("2d");
                    const width=font=>{
                        ctx.font="22px "+font;
                        return ctx.measureText("Bandalar 0123456789").width;
                    };
                    if(width(family)===width("Georgia"))desc.append(text("small","Georgia fallback"));
                }
                label.append(text("kbd",n),desc);
                const heading=text("h2",document.querySelector("#bossName").childNodes[1].textContent.trim());
                heading.style.font=getComputedStyle(document.querySelector("#bossName")).font;
                const spell=document.querySelector(".spellRow").cloneNode(true);
                spell.style.fontFamily=family;
                row("section",[label,heading,spell]);
            }
            document.body.replaceChildren(sheet);
            const style=document.createElement("style");
            style.textContent=`
            #samples{padding:28px;display:grid;grid-template-rows:42px repeat(5,122px);gap:8px}
            #samples>header,#samples>section{display:grid;grid-template-columns:225px 250px 1fr;align-items:center;padding:0 22px}
            #samples>section{background:var(--base);border:1px solid var(--rule)}
            #samples>section:first-of-type{border-color:#90713d;background:#12100d}
            #samples>section>div:first-child{display:flex;align-items:center;gap:15px;font-size:16px}
            #samples header{color:var(--link)}
            #samples header span:first-child{color:var(--gold)}
            #samples kbd{width:30px;height:32px;background:#2d2418;border-color:#815f30;color:var(--bright);font-size:15px}
            #samples small{display:block;color:var(--muted);margin-top:3px;font-size:13px}
            #samples>section:first-of-type small{color:var(--gold)}
            #samples .spellRow{gap:14px}`;
            document.head.append(style);
            await Promise.all([...document.images].map(img=>img.decode()));
            await document.fonts.ready;
        });
        await page.screenshot({path:base+".png"});
        console.log("Rendered "+base+".png");
    } finally {await browser.close();}
}
main().catch(e=>{console.error(e);process.exitCode=1});
