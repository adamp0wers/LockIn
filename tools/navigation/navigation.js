"use strict";
(() => {
const $ = sel => document.querySelector(sel);
const $$ = sel => Array.from(document.querySelectorAll(sel));
const data = JSON.parse($("#resources").textContent);
$("#resources").remove();
const {bosses, plans, pins, spells, icons, arenas, floors, marks, ui, portraits} = data;
const layouts = [
    ["Pinned briefing", "Read the briefing beside the map. The floor toggle changes only the map."],
    ["Call strip", "Use the arrow keys to step through the briefing. Open the floor map beside the arena."],
    ["Map callouts", "Click a unit for its instructions. Drag it to move. Click a spell on the left for its callout."],
    ["Floating panels", "Open several panels at once. Drag a title bar to reposition a panel."],
    ["Command wheel", "Click the wheel or hold Space, point at a section and release. Escape closes the overlay."]
];
const fontTrial=document.body.dataset.preview==="fonts";
const trials=[
    ["Segoe UI","The default font for all five navigation layouts."],
    ["Bahnschrift","A narrower sans serif with squared forms."],
    ["Georgia","A serif for both headings and body text."],
    ["Verdana","Wide letters with generous spacing."],
    ["Friz Quadrata","This browser uses Georgia if Friz Quadrata isn’t installed."]
];
const choices=fontTrial?trials:layouts;
let choice=1;
const wings = ["The Rootspire","Verdant Labyrinth","Undergrove","Southern Peaks","Final ascent"];
const floorNames = ["Hyjal Summit","The Undergrove","Emerald Antechamber","Dreambound Pinnacle"];
const names = {pull:"Before pull",moves:"Abilities",roles:"Roles",calls:"Quick calls",notes:"Notes",floor:"Floor map"};
const pieces = {T:"Tank",H:"Healer",D:"DPS"};
const roleKeys=Object.keys(pieces),roleNames=Object.values(pieces),roleIcons=roleNames.map(name=>"Guide"+name);
const bossLabels={
    "Sylvestris Dusksong":"Sylvestris","Gharalis the Abyssal":"Gharalis",
    "Kathris the Haunted":"Kathris","Nythus the Dreambound":"Nythus",
    "Elder Minderel":"Minderel","Huntress Sylandris":"Sylandris","Huntress Aelandra":"Aelandra",
    "Mave Whisperwind":"Mave","Baelin Ashleaf":"Baelin","Elder Sendariel":"Sendariel","Lady Starsong":"Starsong"
};
const clamp = (n,a,b) => Math.max(a,Math.min(b,n));
const pad = n => String(n).padStart(2,"0");
const esc = s => String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const art = (src,cls="") => `<img draggable="false" class="${cls}" alt="" src="${src}">`;
const glyph = (key,size=20) => `<img draggable="false" class="glyph" width="${size}" height="${size}" alt="" src="${ui[key]}">`;
const vectors = {
    left:"M15 5l-7 7 7 7",right:"M9 5l7 7-7 7",down:"M5 9l7 7 7-7",
    floor:"M2 5l6-3 8 3 6-3v17l-6 3-8-3-6 3zM8 2v17M16 5v17",
    reset:"M3 4v6h6M3 10a9 9 0 1 1 2 8",
    pull:"M5 21V3m0 1c5-4 9 4 15 0v10c-6 4-10-4-15 0",
    moves:"M14 2l-10 12h7l-1 8 10-13h-7z",
    roles:"M12 3l8 3v6c0 4-3 7-8 10-5-3-8-6-8-10V6zM12 4v17",
    calls:"M3 9h4l11-5v16L7 15H3zM7 9v6m0 0 2 6h4l-2-4m10-8v6",
    notes:"M5 3h14v18H5zM9 8h6M9 12h6M9 16h4",
    grip:"M8 5v.1M8 12v.1M8 19v.1M15 5v.1M15 12v.1M15 19v.1",
    wheel:"M12 2a10 10 0 1 1 0 20 10 10 0 1 1 0-20M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8M12 2v6M12 16v6M3.3 7l5.2 3M15.5 14l5.2 3M3.3 17l5.2-3M15.5 10l5.2-3",
    eye:"M1 12q11-16 22 0-11 16-22 0M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8",
    pin:"M12 21c-3-4-8-9-8-12a8 8 0 1 1 16 0c0 3-5 8-8 12M12 6a3 3 0 1 0 0 6 3 3 0 1 0 0-6"
};
const svg = (key,size=18) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="${key==="grip"?3:1.75}" stroke-linecap="round" stroke-linejoin="round"><path d="${vectors[key]}"/></svg>`;
const btn = (action,body,label,cls="",active=null,disabled=false) =>
    `<button type="button" data-action="${esc(action)}" class="${cls}" ${label?`title="${esc(label)}" aria-label="${esc(label)}"`:""} ${active!==null?`aria-pressed="${!!active}"`:""} ${disabled?"disabled":""}>${body}</button>`;
const close = (action,name) => btn(action,glyph("Close",16),"Close "+name,"iconOnly");
const opt = (value,label,selected) => `<option value="${value}" ${selected?"selected":""}>${esc(label)}</option>`;
const boardKey = () => [s.boss,Number(s.small),s.phase].join("/");
const b = () => bosses[s.boss];
const detail = () => s.small && b().small || b();
const views = () => s.small && plans[s.boss].small || plans[s.boss].views;
const view = () => views()[s.phase];
function encounterFaces(){
    const ref=portraits[s.boss+1];
    return ref.faces.map((display,i)=>{
        const full=ref.names?.[i]||b().n;
        const form=ref.formNames?.[s.phase];
        return {
            id:i+1, display:ref.forms?.[s.phase]||display,
            name:form?full+" · "+form:full, label:bossLabels[full]||full
        };
    });
}
function portrait(face,cls=""){
    const title=esc(face.name);
    const initials=face.name.split(" ").map(w=>w[0]).slice(0,2).join("");
    const badge=cls==="mapPortrait" && portraits[s.boss+1].faces.length>1?
        `<b class="initials">${esc(initials)}</b>`:"";
    return `<span class="portrait ${cls}" role="img" title="${title}" aria-label="${title}" data-display="${face.display}">
        ${art(ui.Enemy,"faceFallback")}<canvas width="148" height="148" aria-hidden="true"></canvas>
        ${art(ui.PortraitRing,"faceRing")}${badge}</span>`;
}
// Keep one image per public display ID, including failed requests. The same
// loaded image paints the header, tool and map without another fetch on drag.
const portraitImages=new Map();
function paintPortrait(node,img){
    if(!img?.naturalWidth || !img.naturalHeight)return;
    const canvas=node.querySelector("canvas");
    const side=Math.min(img.naturalWidth,img.naturalHeight);
    canvas.getContext("2d").drawImage(img,(img.naturalWidth-side)/2,(img.naturalHeight-side)/2,
        side,side,0,0,canvas.width,canvas.height);
    node.classList.add("loaded");
}
function populatePortraits(){
    for(const node of $$(".portrait[data-display]")){
        const id=Number(node.dataset.display);
        if(portraitImages.has(id)){
            paintPortrait(node,portraitImages.get(id));
            continue;
        }
        const url=portraitURL(id);
        if(!url || !navigator.onLine)continue;
        const img=new Image();
        portraitImages.set(id,img);
        img.setAttribute("referrerpolicy","no-referrer");
        img.onload=()=>{
            for(const current of $$('.portrait[data-display="'+id+'"]'))paintPortrait(current,img);
        };
        img.onerror=()=>portraitImages.set(id,null);
        img.src=url;
    }
}
const spellList = () => {
    let group="";
    const arr=[];
    for(const [title,description] of b().moves){
        if(!description){group=title;continue}
        const {icon,display,short}=spells[b().slug][title];
        arr.push({title,description:detail().changes?.[title]||description,group,img:icons[icon],display,short});
    }
    return arr;
};
function spellArt(item,compact=false){
    if(item.img)return art(item.img,"spell");
    const label=compact?`<span class="textCue">${esc(item.short)}</span>`:"";
    if(!item.display)return label;
    return `<span class="portrait creatureCue" data-display="${item.display}" title="Kathris">
        <canvas width="88" height="88" aria-hidden="true"></canvas>${label}</span>`;
}
const menuKeys=["pull","moves","roles","calls","notes","floor"];
const firstLayout = clamp(Number(location.hash.slice(1))||1,1,5);
const s = {
    layout:Number.isInteger(firstLayout)?firstLayout:1,boss:0,phase:0,small:false,floor:0,onFloor:false,
    tool:"move",book:"moves",pinned:true,step:0,focus:"T1",callout:"role:0",open:["roles","calls"],
    geo:{},visible:true,disc:true,quick:null,activeWin:"calls",wheelPos:null
};
const boards=new Map(), notes=new Map(), lastPhases=new Map(), variants=new Map(), scrolls=new Map();
let actionDrag=null,opening=null,pointer=null,keyHover="",seq=0;

function initial(){
    const [left,top,span]=plans[s.boss].crop||[0,0,640];
    const locate=(x,y)=>({x:clamp((Number(x)-left)/span*100,3,97),y:clamp((Number(y)-top)/span*640/360*100,6,94)});
    // Marker keys are unique instances. Their encounter identity is independent
    // of slot reuse, editing order, the number of other enemies and map position.
    const order=portraits[s.boss+1].phases?.[s.phase] || [1];
    const tokens=view()[3].map(([x,y],i)=>({key:"B"+(i+1),kind:"B",enemy:order[i],...locate(x,y)}));
    const fields=view()[2].trim().split(/\s+/);
    const count={};
    for(let i=0;i<fields.length;i+=3){
        const cat=fields[i][0],n=fields[i].slice(1)||((count[cat]||0)+1);
        count[cat]=+n;
        tokens.push({key:cat+n,kind:cat,...locate(fields[i+1],fields[i+2])});
    }
    const arrows=s.boss===0?[
        {id:"demo-l",from:"T2",x2:27.5,y2:58},
        {id:"demo-r",from:"D1",x2:72.5,y2:58},
        {id:"demo-s",from:"D2",x2:56,y2:83}
    ]:[];
    return {tokens,arrows};
}
function board(){
    const key=boardKey();
    if(!boards.has(key))boards.set(key,{data:initial(),past:[],future:[]});
    return boards.get(key);
}
const snapshot=()=>JSON.stringify(board().data);
const piece=key=>board().data.tokens.find(t=>t.key===key);
const activeFloor=()=>s.onFloor && (s.layout===1||s.layout===5);
function commit(before) {
    if(before===snapshot())return;
    const state=board();
    state.past.push(before);
    if(state.past.length>40)state.past.shift();
    state.future=[];
}
function historyStep(redo){
    const old=board(), source=redo?old.future:old.past, target=redo?old.past:old.future;
    if(source.length){target.push(snapshot());old.data=JSON.parse(source.pop());}
}
function setBoss(i,small=variants.get(i)||false,phase) {
    if(!bosses[i])return;
    lastPhases.set(s.boss+"/"+s.small,s.phase);
    s.boss=i;
    s.small=Boolean(small && plans[i].small);
    variants.set(i,s.small);
    s.phase=clamp(phase??lastPhases.get(i+"/"+s.small)??0,0,views().length-1);
    s.floor=pins[i].f-1;s.onFloor=false;s.step=0;
    s.callout="role:0";s.focus="T1";s.quick=null;s.disc=false;s.tool="move";
    if(!piece(s.focus)){s.focus="B1";s.callout="moves";}
    $("#announce").textContent=b().n+" · "+view()[0];
}
function layout(n) {
    if(!Number.isInteger(n)||n<1||n>5)return;
    choice=n;
    document.body.dataset.font=fontTrial?n:1;
    s.layout=fontTrial?1:n;s.tool="move";s.disc=s.layout===5&&!s.onFloor;s.quick=null;s.wheelPos=null;
    if(n===3&&!s.callout){s.callout="role:0";s.focus=piece("T1")?"T1":null}
    if(n===4)s.visible=true;
    try{history.replaceState(null,"","#"+n)}catch{location.hash=String(n)}
    $("#announce").textContent=choices[n-1][0];
}
function top(){
    const where=b();
    $("#patterns").innerHTML=choices.map(([name],i)=>btn("layout:"+ (i+1),`<kbd>${i+1}</kbd><span>${name}</span>`,name,"pattern",choice===i+1)).join("");
    const opts=wings.map((wing,id)=>`<optgroup label="${wing}">${bosses.map((boss,i)=>boss.w===id?opt(i,pad(i+1)+" · "+boss.n,s.boss===i):"").join("")}</optgroup>`).join("");
    const count=s.boss===4?3:4;
    const tank=plans[s.boss].small?btn("variant",svg("roles",16)+(count-(s.small?1:0))+" tanks "+svg("down",13),"Switch tank setup","minor"):"";
    const phase=views().length>1?`<label class="selectWrap phase"><select title="Phase" aria-label="Phase" id="phase">${views().map((v,i)=>opt(i,v[0],i===s.phase)).join("")}</select>${svg("down",14)}</label>`:"";
    const panel=s.layout===1?btn("pin",glyph(s.pinned?"Collapse":"Expand",22),s.pinned?"Collapse briefing":"Show briefing","iconOnly"):
        s.layout===5?btn("wheel",svg("wheel",22),"Command wheel · Space","iconOnly wheelLauncher",s.disc):"";
    $("#head").innerHTML=`<div class="bossNav">
        ${btn("prev",glyph("Prev",19),"Previous boss","iconOnly",null,!s.boss)}
        ${portrait({name:where.n,display:portraits[s.boss+1].faces[0]},"bossPortrait")}
        <div class="bossTitle" title="Hyjal Summit · ${wings[where.w]}">
           <label id="bossName"><span>${pad(s.boss+1)}</span> ${esc(where.n)} ${svg("down",17)}
            <select id="boss" aria-label="Choose a boss">${opts}</select>
           </label>
        </div>
        ${btn("next",glyph("Next",19),"Next boss","iconOnly",null,s.boss===12)}
    </div>
    <div class="rightHead">
        ${tank}${phase}
        ${btn("floor",glyph("Map",24),s.onFloor?"Return to boss map · F":"Floor map · F","iconOnly floorToggle",s.onFloor)}
        ${panel}
    </div>`;
    updateTools();
}
function updateTools(){
    const locked=activeFloor();
    const tool=(key,label,icon,cls="")=>btn("tool:"+key,icon,label,cls,s.tool===key,locked);
    const controls=["Move","Arrow","Erase"].map(label=>{
        const key=label.toLowerCase();
        return tool(key,label,glyph(label+(s.tool===key?"Active":""),22),"iconOnly");
    });
    const roles=Object.entries(pieces).map(([k,label])=>tool(k,label,art(ui[label],"miniRole"),"addRole"));
    const faces=encounterFaces();
    const named=faces.map(face=>{
        const key="boss:"+face.id;
        return btn("tool:"+key,portrait(face)+`<span>${esc(face.label)}</span>`,face.name,"bossPick",s.tool===key,locked);
    });
    $("#deck").innerHTML=`<div class="tools">
        ${controls.join("")}
        </div>
        <div class="rolesTools">${roles.join("")}</div>
        <div class="bossTools" role="group" aria-label="Boss and add markers">
            ${named.join("")}
            ${tool("A","Adds","<span>Adds</span>","addPick")}
        </div>
        <div class="marks">
            <button class="markMenu" type="button" popovertarget="raidMarks" title="Raid markers" aria-label="Raid markers"
                aria-pressed="${!!marks[s.tool]}" ${locked?"disabled":""}>${art(marks[s.tool]||Object.values(marks)[0],"pickedMark")}${glyph("Down",12)}</button>
            <div id="raidMarks" popover="auto" role="group" aria-label="Choose a raid marker">
                ${Object.entries(marks).map(([name,src])=>btn("tool:"+name,art(src),"Place "+name,"markPick",s.tool===name,locked)).join("")}
            </div>
        </div>
        <div class="historyTools">
        ${btn("undo",glyph("UndoSmall"),"Undo","iconOnly",null,locked||!board().past.length)}
        ${btn("redo",glyph("RedoSmall"),"Redo","iconOnly",null,locked||!board().future.length)}
        ${btn("reset",svg("reset"),"Restore the example positions","iconOnly",null,locked)}
        </div>`;
    $("#deck").classList.toggle("multiple",faces.length>1);
    $("#raidMarks").onbeforetoggle=placeMarks;
    fitDeck();
    if($("#stage"))$("#stage").dataset.tool=s.tool;
}
function placeMarks(){
    const picker=$("#raidMarks");
    const rect=$(".markMenu").getBoundingClientRect();
    const width=Math.min(document.documentElement.clientWidth-12,300);
    picker.style.width=width+"px";
    picker.style.left=clamp(rect.left+(rect.width-width)/2,6,document.documentElement.clientWidth-width-6)+"px";
    picker.style.top=(rect.bottom+56>innerHeight?rect.top-54:rect.bottom+5)+"px";
}
function fitDeck(){
    const deck=$("#deck");
    deck.classList.remove("bossBand");
    if(deck.clientWidth>748 && deck.scrollWidth>deck.clientWidth+1){
        deck.classList.add("bossBand");
    }
}
function stepList(){
    return [
        {title:"Before pull",text:detail().prep,icon:"pull"},
        ...spellList().map(item=>({...item,text:item.description})),
        ...roleNames.map((title,i)=>({title,text:detail().roles[i].join(" "),role:ui[roleIcons[i]]})),
        ...detail().calls.map(([title,text])=>({title,text,icon:"calls",group:"Quick call"})),
        {title:"Notes",icon:"notes",note:true}
    ];
}
function noteBox(){
    return `<section class="positionNotes"><h4>${svg("pin",16)} Positioning</h4><p>${esc(view()[1])}</p></section>
        <label class="noteLabel">Private notes for ${esc(b().n)}<textarea id="notes" maxlength="512" spellcheck="false">${esc(notes.get(s.boss)||"")}</textarea></label>`;
}
function movesHTML() {
    let group="";
    return `<div class="moveList">${spellList().map((m,i)=>{
        const title=m.group && group!==m.group?`<h4>${esc(m.group)}</h4>`:"";group=m.group;
        return title+`<div class="spellRow">${spellArt(m)}<div><strong>${esc(m.title)}</strong><p>${esc(m.description)}</p></div></div>`;
    }).join("")}</div>`;
}
function roleHTML(i){
    return `<section class="roleDetail role${i}"><h4>${art(ui[roleIcons[i]])}${roleNames[i]}</h4><ul>${detail().roles[i].map(line=>`<li>${esc(line)}</li>`).join("")}</ul></section>`;
}
function topic(key) {
    if(key==="pull")return `<div class="prepText">${esc(detail().prep)}</div>`;
    if(key==="moves")return movesHTML();
    if(key==="roles")return roleNames.map((_,i)=>roleHTML(i)).join("");
    if(key==="notes")return noteBox();
    if(key==="calls")return `<div class="callList">${detail().calls.map(([title,call])=>`<div><strong>${esc(title)}</strong><p>${esc(call)}</p></div>`).join("")}<div><strong>Raid warning</strong><p>${esc(detail().rw)}</p></div></div>`;
    return "";
}
function book(){
    if(!s.pinned)return "";
    return `<aside class="briefing" aria-label="Briefing">
        <div class="bookTabs">${["moves","roles","calls","notes"].map(k=>btn("tab:"+k,names[k],names[k],"",s.book===k)).join("")}</div>
        <div class="bookScroll scroll" data-scroll="book-${s.book}">
        ${s.book==="moves"?`<div class="before"><h4>${svg("pull",16)} Before pull</h4><p>${esc(detail().prep)}</p></div>`:""}
        ${topic(s.book)}</div></aside>`;
}
function stepArt(cue){
    if(cue.icon)return svg(cue.icon,21);
    if(cue.role)return art(cue.role,"stepRole");
    return spellArt(cue,true);
}
function strip(rows){
    const now=rows[s.step];
    return `<section class="cueStrip">
        <div class="steps">${rows.map((t,i)=>btn("step:"+i,stepArt(t)+`<small>${pad(i+1)}</small>`,t.title,"step",i===s.step)).join("")}</div>
        ${now.note?"":`<div class="cueText">${btn("stepPrev",svg("left",23),"Previous briefing step","iconOnly",null,s.step===0)}
        <div class="stepTitle"><small>Briefing &nbsp; ${pad(s.step+1)} / ${rows.length}</small>
            <h3>${esc(now.title)}</h3></div>
        <div class="stepDetail"><p>${now.group?`<strong>${esc(now.group)} · </strong>`:""}${esc(now.text)}</p></div>
        ${btn("stepNext",svg("right",23),"Next briefing step","iconOnly",null,s.step===rows.length-1)}</div>`}
    </section>`;
}


function floorPanel(compact=false){
    const f=s.floor;
    const group=pins.map((p,i)=>({...p,i})).filter(p=>p.f===f+1);
    const select=`<label class="selectWrap"><select id="floorSelect" aria-label="Select floor">${floorNames.map((n,i)=>opt(i,n,f===i)).join("")}</select>${svg("down",15)}</label>`;
    const map=`<div class="floorArt">
        ${art(floors[f],"floorImg")}<img class="compass" draggable="false" src="${f===3?ui.CompassSouth:ui.Compass}" alt="${f===3?"South":"North"} up">
        ${group.map(p=>`<button data-action="boss:${p.i}" class="pin" style="left:${100*p.x/1024}%;top:${100*p.y/683}%" aria-label="${esc(p.n)}" aria-pressed="${p.i===s.boss}" title="${esc(p.n)}">${p.i+1}</button>`).join("")}
        </div>`;
    const listing=`<div class="floorList scroll">${group.map(p=>btn("boss:"+p.i,`<span>${pad(p.i+1)}</span>${esc(p.n)}`,p.n,"bossLink",s.boss===p.i)).join("")}</div>`;
    return `<section class="floorPanel ${compact?"compact":""}">
        <div class="floorTop">${svg("floor",19)}${select}${s.layout===4?"":close("floor","floor map")}</div>
        <div class="floorView">${map}</div>${listing}
    </section>`;
}
function hoverBar(){
    const sections=["pull","moves","roles","calls","notes"];
    return `<div class="popupTools">
        ${sections.map(key=>btn("window:"+key,svg(key,16)+names[key],names[key],"",s.open.includes(key)&&s.visible)).join("")}
        <div class="spacer"></div>
        ${btn("arrange",svg("reset",16)+"Reset panels","Reset panel positions","arrange")}
        ${btn("hide",svg("eye",17)+(s.visible?"Hide panels":"Show panels"),"Hide or show briefing panels")}
    </div>`;
}
function windowCard(key){
    const floor=key==="floor";
    const body=floor?floorPanel(true):`<div class="scroll popBody" data-scroll="float-${key}">${topic(key)}</div>`;
    return `<section class="floating popup ${floor?"floorPop":""} ${key===s.activeWin?"front":""}" data-float="${key}" aria-label="${names[key]}">
        <div class="floatHead"><div data-grip="${key}" role="button" tabindex="0" aria-label="Move ${names[key]} panel" title="Drag to move · Arrow keys to adjust">
        ${svg("grip",16)}${svg(key,16)}<h3>${names[key]}</h3></div>
        ${close(floor?"floor":"window:"+key,names[key])}</div>${body}
    </section>`;
}
function windows(){
    const open=s.visible?[...s.open]:[];
    if(s.onFloor)open.push("floor");
    return open.map(windowCard).join("");
}
function calloutBar(){
    const spells=spellList();
    return `<div class="calloutRail" data-scroll="rail">
        ${btn("focus:pull",svg("pull"),"Before pull","railButton",s.callout==="pull")}
        <i></i>
        ${spells.map((spell,i)=>btn("focus:spell:"+i,spellArt(spell,true),spell.title,"railButton",s.callout==="spell:"+i)).join("")}
        <i></i>
        ${btn("focus:calls",svg("calls"),"Quick calls","railButton",s.callout==="calls")}
        ${btn("focus:notes",svg("notes"),"Notes","railButton",s.callout==="notes")}
    </div>`;
}
function callout(){
    if(!s.callout || s.onFloor)return "";
    const [key,index]=s.callout.split(":");
    let title=names[key],body="",glyph=svg(key,17),sty="";
    if(key==="role"){
        title=(piece(s.focus)?s.focus+" · ":"")+roleNames[index];
        body=`<ul>${detail().roles[index].map(line=>`<li>${esc(line)}</li>`).join("")}</ul>`;
        glyph=art(ui[roleIcons[index]]);sty="role"+index;
    }else if(key==="spell"){
        const item=spellList()[index];
        title=item.title;glyph=spellArt(item);
        body=`<p>${esc(item.description)}</p>`;
    }else body=topic(key);
    return `<div class="leaderLine"><svg aria-hidden="true"><path/></svg></div>
        <section class="callout popup ${sty}" aria-label="Map callout">
        <div class="barTitle"><h3>${glyph}${esc(title)}</h3>${close("unfocus","callout")}</div>
        <div class="scroll" data-scroll="callout-${s.callout}">${body}</div>
        </section>`;
}
function focusStrip(){
    const keys=[["pull","Before pull"],["moves","Abilities"],...roleNames.map((name,i)=>["role:"+i,name]),["calls","Calls"],["notes","Notes"]];
    return `<div class="focusStrip"><span class="subtle">Callouts</span>${keys.map(([key,title])=>{
        const icon=key.startsWith("role:")?art(ui[roleIcons[Number(key.slice(5))]]):svg(key,16);
        return btn("focus:"+key,icon+title,title,"",s.callout===key&&!s.onFloor);
    }).join("")}</div>`;
}
function wheel(){
    const polar=(angle,r)=>[170+Math.sin(angle*Math.PI/180)*r,170-Math.cos(angle*Math.PI/180)*r];
    const pos=pair=>pair.map(v=>v.toFixed(2)).join(" ");
    const segments=menuKeys.map((key,i)=>{
        const a=i*60-29.55,b=i*60+29.55;
        const d=`M${pos(polar(a,63))}L${pos(polar(a,166))}A166 166 0 0 1 ${pos(polar(b,166))}L${pos(polar(b,63))}A63 63 0 0 0 ${pos(polar(a,63))}Z`;
        return `<path d="${d}" data-action="sector:${key}" data-key="${key}" tabindex="0" role="button" aria-label="${names[key]}"/>`;
    }).join("");
    const labels=menuKeys.map((key,i)=>{
        const [x,y]=polar(i*60,i===0||i===3?113:118);
        return `<div class="wheelChoice" style="left:${x/3.4}%;top:${y/3.4}%" data-key="${key}">${svg(key,22)}<span>${key==="pull"?"Pull":names[key]}</span></div>`;
    }).join("");
    return `<div id="wheel" class="wheel" role="group" aria-label="Command wheel">
        <svg viewBox="0 0 340 340" class="wheelShape">${segments}</svg>
        ${labels}
        ${btn("wheel",art(ui.Minimap)+"<span>Close</span>","Close wheel","hub")}
        </div>`;
}
function quick(){
    return s.quick?`<section class="popup quickPanel">
        <div class="barTitle"><h3>${svg(s.quick)}${names[s.quick]}</h3>${close("closeQuick",names[s.quick])}</div>
        <div class="scroll" data-scroll="wheel-${s.quick}">${topic(s.quick)}</div>
    </section>`:"";
}
function overlays() {
    if(s.layout===3)return calloutBar()+(s.onFloor?`<div class="inset">${floorPanel(true)}</div>`:callout());
    if(s.layout===4)return windows();
    if(s.layout===5)return s.disc?wheel():quick();
    return "";
}
function stage(){
    const [l,t,w]=plans[s.boss].crop||[0,0,640],zoom=640/w;
    return `<div id="stage" data-tool="${s.tool}" aria-label="Boss map" role="group" tabindex="0">
        <img class="terrain" alt="" draggable="false" src="${arenas[s.boss]}" style="left:${-100*l/w}%;top:${-100*t/360*zoom}%;width:${100*zoom}%;height:${100*zoom}%">
        ${art(ui.Compass,"compass")}
        <svg id="arrows" viewBox="0 0 720 400" preserveAspectRatio="none" aria-hidden="true"></svg>
        <div id="tokens"></div>
        <div id="overlays">${overlays()}</div>
    </div>`;
}
function render(restoreFocus=false){
    if(actionDrag?.before)board().data=JSON.parse(actionDrag.before);
    actionDrag=null;
    const old=restoreFocus?document.activeElement?.dataset.action:null;
    const oldKey=$("#content").dataset.owner;
    for(const node of $$("[data-scroll]"))scrolls.set(oldKey+node.dataset.scroll,node.scrollTop);
    document.body.dataset.layout=s.layout;
    const card=$("#content");
    card.dataset.owner=boardKey();
    card.className=`mode${s.layout} ${s.onFloor?"floorOn":""} ${s.layout===1&&!s.pinned?"unpinned":""}`;
    document.body.classList.toggle("collapsed",s.layout===1&&!s.pinned);
    top();
    const floor=activeFloor();
    const steps=s.layout===2?stepList():null;
    if(steps)s.step=clamp(s.step,0,steps.length-1);
    const left=`<section id="mainMap">
        ${s.layout===4?hoverBar():s.layout===3?focusStrip():""}
        <div class="visual ${s.layout===2&&s.onFloor?"dual":""}">
            ${stage()}
            ${floor?`<div id="fullFloor">${floorPanel()}</div>`:""}
            ${s.layout===2&&s.onFloor?`<div class="dock">${floorPanel(true)}</div>`:""}
            ${steps?.[s.step].note?`<aside class="popup cueNotes" aria-label="Notes"><div class="barTitle"><h3>Notes</h3>${close("stepPrev","Notes")}</div><div class="scroll" data-scroll="cueNotes">${noteBox()}</div></aside>`:""}
        </div>
        ${steps?strip(steps):""}
    </section>`;
    card.innerHTML=left+(s.layout===1?book():"");
    $("#stage").inert=floor;
    for(const node of $$("[data-scroll]"))node.scrollTop=scrolls.get(boardKey()+node.dataset.scroll)||0;
    draw();populatePortraits();arrange();
    if(s.layout===2){
        const current=$(".step[aria-pressed=true]"), bar=$(".steps");
        bar.scrollLeft=current.offsetLeft-bar.clientWidth/2+current.offsetWidth/2;
    }
    if(old)$$("[data-action]").find(n=>n.dataset.action===old)?.focus({preventScroll:true});
}
function arrowPath(a,draft){
    const anchor=a.from&&piece(a.from);
    const x=(anchor?anchor.x:a.x)*7.2,y=(anchor?anchor.y:a.y)*4;
    const tx=a.x2*7.2,ty=a.y2*4,dx=tx-x,dy=ty-y,len=Math.hypot(dx,dy);
    if(len<(anchor?24:6))return "";
    const ux=dx/len,uy=dy/len,gap=anchor?16:0;
    const tail=`M${x+ux*gap} ${y+uy*gap}L${tx-ux*10} ${ty-uy*10}`;
    const head=`M${tx} ${ty}L${tx-ux*14+uy*7} ${ty-uy*14-ux*7}L${tx-ux*14-uy*7} ${ty-uy*14+ux*7}Z`;
    return `<g class="path" data-line="${a.id}" opacity="${draft ? .78 : 1}">
        <path d="${tail}" stroke="#191713" stroke-width="5.6"/><path d="${head}" stroke="#191713" stroke-width="2.3"/>
        <path d="${tail}" stroke="#ffdf8a" stroke-width="3"/><path d="${head}" fill="#ffdf8a"/>
        <path d="M${x} ${y}L${tx} ${ty}" stroke="transparent" stroke-width="16" class="arrowHit"/>
    </g>`;
}
function draw(){
    const {tokens,arrows}=board().data;
    const preview=actionDrag?.type==="arrow"&&actionDrag.arrow;
    $("#arrows").innerHTML=arrows.map(a=>arrowPath(a)).join("")+(preview?arrowPath(preview,true):"");
    if(actionDrag?.type==="move"){
        const t=piece(actionDrag.key);
        const unit=$('[data-piece="'+t.key+'"]');
        unit.style.left=t.x+"%";unit.style.top=t.y+"%";
        unit.classList.add("moving");
    }else if(!actionDrag){
        const faces=encounterFaces();
        $("#tokens").innerHTML=tokens.map(t=>{
            const badge=pieces[t.kind],enemy=t.kind==="B",add=t.kind==="A",face=enemy&&faces[t.enemy-1];
            const sprite=enemy?portrait(face,"mapPortrait"):add?'<span class="mapAdd">Add</span>':art(badge?ui[badge]:marks[t.kind]);
            const focus=s.layout===3 && s.callout && !s.onFloor && s.focus===t.key;
            const tag=badge?`<b class="roleTag">${t.key}</b>`:"";
            const label=esc(enemy?face.name:add?"Add":badge?badge+" "+t.key:t.kind);
            return `<button class="unit ${focus?"linked":""}" style="left:${t.x}%;top:${t.y}%" data-piece="${t.key}" title="${label}" aria-label="${label}">${sprite}${tag}</button>`;
        }).join("");
    }
    placeCallout();
}
function placeCallout(){
    const parent=$("#stage"), frame=$(".callout"), line=$(".leaderLine");
    if(!frame)return;
    const w=parent.clientWidth,h=parent.clientHeight;
    const marker=piece(s.focus);
    const x=(marker?.x??3)*w/100,y=(marker?.y??12)*h/100;
    const bounds=frame.getBoundingClientRect();
    const width=bounds.width,height=bounds.height;
    const right=x+width+80<w || x<w/2;
    let left=clamp(right?x+68:x-68-width,Math.min(65,w*.17),w-width-12);
    let top=clamp(y-height*.33,14,h-height-12);
    if(!marker){left=Math.min(70,w-width-6);top=12;}
    if(w<610){left=w-width-8;top=y<h*.51?h-height-6:6;}
    frame.style.left=left+"px";frame.style.top=top+"px";
    const destX=right?left:left+width,destY=clamp(y,top+20,top+height-17);
    const path=line.querySelector("path");
    if(marker && w>=610){
        const dx=destX-x,dy=destY-y;
        const cut=clamp(w*.025,13,28)/Math.max(1,Math.hypot(dx,dy));
        path.setAttribute("d",`M${x+dx*cut} ${y+dy*cut}L${destX} ${destY}`);
    }else path.removeAttribute("d");
}
function arrange(){
    if(!$("#stage"))return;
    placeCallout();
    const W=$("#stage").clientWidth,H=$("#stage").clientHeight;
    const defaults={roles:[0,0],calls:[1,.88],pull:[1,.03],moves:[0,.7],notes:[.5,.96],floor:[.5,.5]};
    for(const win of $$(".floating")){
        const key=win.dataset.float;
        const [rx,ry]=s.geo[key]||defaults[key];
        win.style.left=10+rx*Math.max(0,W-win.offsetWidth-20)+"px";
        win.style.top=10+ry*Math.max(0,H-win.offsetHeight-20)+"px";
    }
    const wheel=$("#wheel");
    if(wheel){
        const rad=wheel.offsetWidth*.5;
        const px=clamp((s.wheelPos?.[0]??.215)*W,rad+8,W-rad-8);
        const py=clamp((s.wheelPos?.[1]??.49)*H,rad+8,H-rad-8);
        wheel.style.left=px+"px";wheel.style.top=py+"px";
    }
}


function showHelp(){
    $("#helpText").innerHTML=`<h3>Navigation preview</h3>
        <p>All five options share your local markers, arrows, notes and phase choices. Nothing is sent to a group. Reload to start over.</p>
        <dl><dt>1 – 5</dt><dd>Switch ${fontTrial?"fonts":"layouts"}. You can also click the names above the board.</dd>
        <dt>F</dt><dd>Toggle the floor. Pick a numbered pin to jump to that boss, or toggle back to your plan.</dd>
        <dt>Boss name</dt><dd>Choose any boss. The arrows beside it step through the raid.</dd>
        <dt>Move</dt><dd>Drag a marker. Choose a role, boss name, Adds or raid mark and click the map to place it. Hover over a portrait for the full name.</dd>
        <dt>Arrow</dt><dd>Drag from a unit or the terrain. Arrows started on a unit move with it.</dd>
        <dt>Erase</dt><dd>Click a unit or arrow to remove it. Right-click erases a target or cancels placing a new marker. Ctrl+Z undoes your last map edit.</dd>
        <dt>Escape</dt><dd>Dismiss the current overlay, cancel a drag or return to Move.</dd></dl>
        <h3>${fontTrial?"Font samples":"Layouts"}</h3>${choices.map(([name,tip])=>`<p><strong>${name}</strong> · ${tip}</p>`).join("")}
        <details><summary>Map and artwork credits</summary>
        <p>Portraits load from hyjal.cc and Method (www.method.gg) when available. Offline or missing portraits use the local enemy marker. Hover over a marker to see its name.</p>
        <pre>${esc(data.credits)}</pre></details>`;
    $("#dialog").showModal();
}
function focusTopic(name,key){
    s.onFloor=false;
    if(!key){
        const role=name.startsWith("role:")?roleKeys[Number(name.slice(5))]:"B";
        if(name==="moves"||name.startsWith("spell:")||name.startsWith("role:")){
            key=board().data.tokens.find(t=>t.kind===role)?.key;
        }
    }
    if(s.callout===name&&s.focus===key){s.callout=null;s.focus=null}
    else {s.callout=name;s.focus=key}
}
function toggleFloor(){
    s.onFloor=!s.onFloor;
    s.disc=false;
    if(s.onFloor) {
        s.floor=pins[s.boss].f-1;
        s.activeWin="floor";
    }
    opening=null;
}
function choose(action,keyboard=false){
    const [name,...args]=action.split(":");
    const val=args.join(":");
    if(actionDrag?.before){board().data=JSON.parse(actionDrag.before)}
    actionDrag=null;
    if(name==="layout")layout(+val);
    else if(name==="prev"||name==="next")setBoss(s.boss+(name==="next"?1:-1));
    else if(name==="boss")setBoss(+val);
    else if(name==="floor")toggleFloor();
    else if(name==="variant")setBoss(s.boss,!s.small,0);
    else if(name==="pin")s.pinned=!s.pinned;
    else if(name==="tab")s.book=val;
    else if(name==="step")s.step=+val;
    else if(name==="stepPrev")s.step--;
    else if(name==="stepNext")s.step++;
    else if(name==="focus")focusTopic(val);
    else if(name==="unfocus"){s.callout=null;s.focus=null}
    else if(name==="window"){
        if(!s.visible){s.visible=true;s.open=[]}
        if(s.open.includes(val))s.open=s.open.filter(k=>k!==val);
        else {s.open.push(val);s.activeWin=val}
    }
    else if(name==="hide"){s.visible=!s.visible;if(!s.visible)s.onFloor=false}
    else if(name==="arrange"){s.geo={};s.open=["roles","calls"];s.visible=true;s.activeWin="calls"}
    else if(name==="wheel"){
        s.disc=!s.disc;s.onFloor=false;s.wheelPos=null;opening=null;
    }else if(name==="sector"){
        s.disc=false;opening=null;
        if(val==="floor")toggleFloor();
        else s.quick=val;
    }
    else if(name==="closeQuick")s.quick=null;
    else if(name==="tool"){
        s.tool=val===s.tool?"move":val;
        if(s.layout===5)s.disc=false;
    }
    else if(name==="undo"||name==="redo")historyStep(name==="redo");
    else if(name==="reset"){const old=snapshot();board().data=initial();commit(old)}
    else if(name==="help"){showHelp();return}
    else if(name==="closeHelp"){$("#dialog").close();return}
    else return;
    render(keyboard);
}
document.addEventListener("click",e=>{
    const target=e.target.closest("[data-action]");
    if(target&&!target.disabled){choose(target.dataset.action,e.detail===0);return}
    const token=e.target.closest("[data-piece]");
    if(token&&e.detail===0)inspectPiece(token.dataset.piece);
});
document.addEventListener("change",event=>{
    const t=event.target;
    if(t.id==="boss")setBoss(+t.value);
    else if(t.id==="phase"){s.phase=+t.value;s.step=0;s.focus="T1";s.callout="role:0";s.tool="move";}
    else if(t.id==="floorSelect")s.floor=+t.value;
    else return;
    render();
});
document.addEventListener("input",e=>{
    if(e.target.id==="notes")notes.set(s.boss,e.target.value);
});
function erase(key,line){
    const d=board().data;
    if(key)d.tokens=d.tokens.filter(t=>t.key!==key);
    d.arrows=d.arrows.filter(a=>a.id!==line&&(!key||a.from!==key));
    if(key&&key===s.focus){s.focus=null;s.callout=null}
}
function inspectPiece(key){
    if(s.layout!==3)return;
    const type=piece(key)?.kind;
    const ref=type==="B"?"moves":pieces[type]?"role:"+roleKeys.indexOf(type):"notes";
    focusTopic(ref,key);
    render();
}
function point(e){
    const box=$("#stage").getBoundingClientRect();
    const x=(e.clientX-box.left)/box.width*100,y=(e.clientY-box.top)/box.height*100;
    return {x,y,inside:x>=0&&y>=0&&x<=100&&y<=100};
}
function posToken(t,x,y){t.x=clamp(x,2.8,97.2);t.y=clamp(y,5.2,94.8)}
function addToken(kind,x,y){
    const d=board().data;
    const enemy=kind.startsWith("boss:")?Number(kind.slice(5)):null;
    if(enemy)kind="B";
    if(marks[kind]&&piece(kind)){posToken(piece(kind),x,y);return}
    if(d.tokens.length>=56)return;
    let n=1;
    while(piece(kind+n))n++;
    const t={key:marks[kind]?kind:kind+n,kind};
    if(enemy)t.enemy=enemy;
    posToken(t,x,y);
    d.tokens.push(t);
}
function front(key){
    s.activeWin=key;
    for(const win of $$(".floating"))win.classList.toggle("front",key===win.dataset.float);
}
function movePanel(key,dx,dy){
    const win=$('.floating[data-float="'+key+'"]'),stage=$("#stage");
    const w=Math.max(1,stage.clientWidth-win.offsetWidth-20),h=Math.max(1,stage.clientHeight-win.offsetHeight-20);
    s.geo[key]=[clamp((win.offsetLeft+dx-10)/w,0,1),clamp((win.offsetTop+dy-10)/h,0,1)];
    arrange();
}
function cancelDrag(){
    if(actionDrag?.before)board().data=JSON.parse(actionDrag.before);
    if(opening)s.disc=false;
    actionDrag=null;opening=null;
    render();
}
// Secondary mouse buttons during a captured drag update the pointer's
// buttons mask without a second pointerdown. Drop the draft before release.
document.addEventListener("contextmenu",e=>{
    if(e.target.closest("#stage")&&!e.target.closest("#overlays")){
        e.preventDefault();
        if(actionDrag){s.tool="move";cancelDrag()}
    }
});
document.addEventListener("pointerdown",e=>{
    if(!e.isPrimary || actionDrag || $("#dialog").open)return;
    const grip=e.target.closest("[data-grip]"),win=e.target.closest(".floating");
    if(win)front(win.dataset.float);
    if(grip&&e.button===0){
        e.preventDefault();
        actionDrag={pointer:e.pointerId,type:"window",win:grip.dataset.grip,x:e.clientX,y:e.clientY};
        return;
    }
    if(!e.target.closest("#stage")||e.target.closest("#overlays")||activeFloor()||opening)return;
    if(![0,2].includes(e.button))return;
    e.preventDefault();
    const key=e.target.closest("[data-piece]")?.dataset.piece;
    const line=e.target.closest("[data-line]")?.dataset.line;
    const p=point(e),before=snapshot();
    const drag={key,before,pointer:e.pointerId,start:p,startX:e.clientX,startY:e.clientY,type:"",moved:false};
    if(e.button===2||s.tool==="erase"){
        if(e.button===2 && (pieces[s.tool] || marks[s.tool] || s.tool==="A" || s.tool.startsWith("boss:"))){s.tool="move";render();return}
        if(key||line){erase(key,line);commit(before);render()}
        else if(e.button===2&&s.tool!=="move"){s.tool="move";render()}
        return;
    }
    if(s.tool==="arrow"){
        drag.type="arrow";
        drag.arrow={id:"a"+(++seq),from:key,x:p.x,y:p.y,x2:p.x,y2:p.y};
    }else if(s.tool!=="move"){
        drag.type="add";
    }else if(key){
        drag.type="move";
        drag.dx=piece(key).x-p.x;drag.dy=piece(key).y-p.y;
    }else {
        if(s.layout===3&&s.callout){s.callout=null;s.focus=null;render()}
        if(s.layout===5&&s.disc){s.disc=false;render()}
        return;
    }
    actionDrag=drag;
    if($("#stage").setPointerCapture)$("#stage").setPointerCapture(e.pointerId);
});
function hotSector(x,y){
    const disc=$("#wheel");
    if(!disc)return "";
    const r=disc.getBoundingClientRect();
    const dx=x-r.left-r.width/2,dy=y-r.top-r.height/2;
    if(Math.hypot(dx,dy)<r.width*.18)return "";
    return menuKeys[Math.floor((Math.atan2(dx,-dy)*180/Math.PI+390)%360/60)];
}
function lightSector(key){
    keyHover=key;
    for(const child of $$("#wheel [data-key]"))child.classList.toggle("lit",key===child.dataset.key);
}
document.addEventListener("pointermove",e=>{
    pointer={x:e.clientX,y:e.clientY};
    if(s.layout===5&&s.disc)lightSector(opening?hotSector(e.clientX,e.clientY):e.target.closest("[data-key]")?.dataset.key||"");
    const drag=actionDrag;
    if(!drag||e.pointerId!==drag.pointer)return;
    if(e.buttons&2){s.tool="move";cancelDrag();return}
    if(drag.type==="window"){
        movePanel(drag.win,e.clientX-drag.x,e.clientY-drag.y);
        drag.x=e.clientX;drag.y=e.clientY;return;
    }
    if(Math.hypot(e.clientX-drag.startX,e.clientY-drag.startY)>4)drag.moved=true;
    if(!drag.moved)return;
    const p=point(e);
    if(drag.type==="move"){
        posToken(piece(drag.key),p.x+drag.dx,p.y+drag.dy);
        draw();
    }else if(drag.type==="arrow"){
        drag.arrow.x2=clamp(p.x,1,99);drag.arrow.y2=clamp(p.y,1,99);
        draw();
    }
});
document.addEventListener("pointerup",e=>{
    const drag=actionDrag;
    if(!drag||e.pointerId!==drag.pointer)return;
    actionDrag=null;
    if(drag.type==="window")return;
    const p=point(e);
    if(!p.inside)board().data=JSON.parse(drag.before);
    else if(drag.type==="move"&&!drag.moved){inspectPiece(drag.key);return}
    else if(drag.type==="add"){addToken(s.tool,p.x,p.y);s.tool="move"}
    else if(drag.type==="arrow"){
        const a=drag.arrow,src=a.from?piece(a.from):a;
        if(Math.hypot((a.x2-src.x)*7.2,(a.y2-src.y)*4)>(a.from?29:10)&&board().data.arrows.length<40)board().data.arrows.push(a);
    }
    commit(drag.before);render();
});
document.addEventListener("pointercancel",()=>{if(actionDrag)cancelDrag()});
window.addEventListener("blur",()=>{if(actionDrag||opening)cancelDrag()});
document.addEventListener("keydown",e=>{
    const node=e.target, code=e.key.toLowerCase();
    if($("#dialog").open)return;
    if($("#raidMarks").matches(":popover-open") && code==="escape")return;
    if(node.closest("input,textarea,select")){
        if(code==="escape")node.blur();
        return;
    }
    const grip=node.closest("[data-grip]");
    if(grip&&code.startsWith("arrow")){
        e.preventDefault();movePanel(grip.dataset.grip,(code==="arrowright"?1:code==="arrowleft"?-1:0)*14,(code==="arrowdown"?1:code==="arrowup"?-1:0)*14);return;
    }
    if(e.ctrlKey||e.metaKey){
        if(code==="z"&&!activeFloor()){e.preventDefault();choose(e.shiftKey?"redo":"undo",true)}
        return;
    }
    if(e.altKey)return;
    if(node.matches("path[data-action]")&&["enter"," "].includes(code)){
        e.preventDefault();choose(node.dataset.action,true);return;
    }
    if(code==="escape"){
        e.preventDefault();
        if(actionDrag||opening){cancelDrag();return}
        if(s.onFloor)toggleFloor();
        else if(s.tool!=="move")s.tool="move";
        else if(s.layout===5){if(s.disc)s.disc=false;else s.quick=null}
        else if(s.layout===4){if(s.open.includes(s.activeWin))s.open=s.open.filter(k=>k!==s.activeWin);else s.open.pop();s.activeWin=s.open.at(-1)}
        else if(s.layout===3)s.callout=null;
        else if(s.layout===2 && stepList()[s.step].note)s.step--;
        render();return;
    }
    if(actionDrag)return;
    if(e.repeat&&!["arrowleft","arrowright"].includes(code))return;
    if(/^[1-5]$/.test(code)){choose("layout:"+code,true);return}
    if(code==="f"){e.preventDefault();choose("floor",true);return}
    if(code==="arrowleft"||code==="arrowright"){
        e.preventDefault();
        choose(s.layout===2?(code==="arrowleft"?"stepPrev":"stepNext"):(code==="arrowleft"?"prev":"next"),true);
    }
    if(code===" "&&s.layout===5&&!s.onFloor&&!e.repeat){
        e.preventDefault();
        const rect=$("#stage").getBoundingClientRect();
        const cursor=pointer&&pointer.x>=rect.left&&pointer.x<=rect.right&&pointer.y>=rect.top&&pointer.y<=rect.bottom;
        s.wheelPos=cursor?[(pointer.x-rect.left)/rect.width,(pointer.y-rect.top)/rect.height]:[.5,.5];
        opening={when:performance.now(),wasOpen:s.disc};keyHover="";
        s.disc=true;
        render();
    }
});
document.addEventListener("keyup",e=>{
    if(e.key===" "&&opening){
        e.preventDefault();
        const began=opening;opening=null;
        if(keyHover)choose("sector:"+keyHover);
        else{s.disc=performance.now()-began.when<350&&!began.wasOpen;render()}
    }
});
window.addEventListener("resize",()=>{fitDeck();arrange();placeMarks()});
document.addEventListener("scroll",()=>{if($("#raidMarks").matches(":popover-open"))placeMarks()});
window.addEventListener("hashchange",()=>{const n=Number(location.hash.slice(1));if(n&&choice!==n){layout(n);render()}});
layout(s.layout);
render();
})();
