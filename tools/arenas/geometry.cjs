// A small set of plan-view primitives. All dimensions are full-board units.
// No source map or rendered artwork is used as an input by the renderer.
"use strict";
const PI=Math.PI, TAU=2*PI;
const seq=(length,fn)=>Array.from({length},(_,i)=>fn(i)).join("");
const num=x=>Number(x.toFixed(2));
function tint(c,step){
    return "#"+[1,3,5].map(i=>Math.max(0,Math.min(255,parseInt(c.slice(i,i+2),16)+Math.round(step))).toString(16).padStart(2,"0")).join("");
}
const group=(body,opacity=1,transform="")=>'<g opacity="'+opacity+'" transform="'+transform+'">'+body+'</g>';
const attr=(fill,stroke,width)=>' fill="'+fill+'"'+(stroke?' stroke="'+stroke+'" stroke-width="'+width+'" stroke-linejoin="round"':'');
const path=(d,c,s,w=1)=>'<path d="'+d+'"'+attr(c,s,w)+'/>';
const line=(d,c,w=1)=>path(d,"none",c,w);
const polygon=(p,c,s,w=1)=>'<polygon points="'+p.map(v=>v.map(num).join(",")).join(" ")+'"'+attr(c,s,w)+'/>';
const base=c=>path("M0 0H640V360H0Z",c);
function ringPoints(x,y,r,n,rot=0,ry=r){
    return Array.from({length:n},(_,i)=>[x+Math.cos(TAU*i/n+rot)*r,y+Math.sin(TAU*i/n+rot)*ry]);
}
const disk=(x,y,r,c,n=32,rot=0)=>polygon(ringPoints(x,y,r,n,rot),c);
function edge(outline,inside,c,amount=15,seam=0){
    const n=outline.length;
    return seq(n,i=>{
        const j=(i+1)%n,a=outline[i],b=outline[j],dx=b[0]-a[0],dy=b[1]-a[1];
        const shade=amount*(.85*dx-.43*dy)/Math.max(.001,Math.hypot(dx,dy));
        const face=tint(c,shade+3*Math.sin(i*43));
        return polygon([a,b,inside[j],inside[i]],face,seam?tint(c,-22):face,seam||.32);
    });
}
// Outer sidewall, cut bevel and flush deck. Clockwise from the east.
function stage(x,y,r,c,cap,bevel=4,n=32,rot=0,depth=3){
    const a=ringPoints(x,y,r,n,rot), b=ringPoints(x,y,r-bevel,n,rot);
    return group(polygon(ringPoints(x+1.7,y+depth,r+1,n,rot),"#05090c"),.44)+
        polygon(a,cap,tint(c,-38),1.2)+edge(a,b,c,19)+polygon(b,cap,tint(c,-24),.8);
}
function band(x,y,r,inner,c,n=32,rot=0,contrast=7,seam=.48){
    return edge(ringPoints(x,y,r,n,rot),ringPoints(x,y,inner,n,rot),c,contrast,seam);
}
function box(x,y,w,h,c,rot=0,b=2){
    const p=[[0,0],[w,0],[w,h],[0,h]],q=[[b,b],[w-b,b],[w-b,h-b],[b,h-b]];
    return group(group(polygon(p,"#040809"),.45,"translate(1.4 2.5)")+
        polygon(p,c,tint(c,-35),1.4)+edge(p,q,c,22)+polygon(q,tint(c,3)),1,
        "translate("+x+" "+y+") rotate("+rot+") translate("+(-w/2)+" "+(-h/2)+")");
}
function rock(x,y,r,c="#766e62",sy=1,rot=0){
    const a=[[.98,.14],[.46,.91],[-.32,1],[-1,.36],[-.85,-.49],[-.24,-.94],[.66,-.79]];
    const b=a.map(([u,v])=>[u*.63-.08,v*.61-.16]);
    return group(group(polygon(a,"#040a0e"),.6,"translate(.15 .27)")+
        polygon(a,c,tint(c,-47),.105)+edge(a,b,c,29,.009)+polygon(b,tint(c,15))+
        polygon([b[1],b[2],b[4],b[5]],tint(c,6)),1,
        "translate("+x+" "+y+") rotate("+rot+") scale("+r+" "+num(sy*r)+")");
}
const rocks=(locations,c)=>locations.map(([x,y,r,sy,rot])=>rock(x,y,r,c,sy,rot)).join("");
function random(seed){return ()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}}
function facets(seed,size=47,strength=.055){
    const rand=random(seed);
    const nx=Math.ceil(640/size)+3,ny=Math.ceil(360/size)+3;
    const grid=Array.from({length:ny},(_,y)=>Array.from({length:nx},(_,x)=>
        [(x-1+(y%2)*.47+(rand()-.5)*.53)*size,(y-1+(rand()-.5)*.6)*size]));
    function tri(a,b,c){
        const z=rand()-.45;
        return group(polygon([a,b,c],z>0?"#ebefe6":"#050908"),Math.abs(z*strength*2).toFixed(3));
    }
    return seq(ny-1,y=>seq(nx-1,x=>{
        const a=grid[y][x],b=grid[y][x+1],c=grid[y+1][x+1],d=grid[y+1][x];
        return y%2?tri(a,b,c)+tri(a,c,d):tri(a,b,d)+tri(b,c,d);
    }));
}
function ridge(d,w,c){
    return group(line(d,"#05080c",w+4),.45,"translate(1,2)")+
        line(d,tint(c,-25),w+1)+line(d,c,w-1)+group(line(d,tint(c,23),w*.33),.6,"translate(-1,-1.5)");
}
// A canopy has a broken, pointed outline distinct from a shore rock.
function canopy(x,y,r,color="#214c35",turn=0){
    const crown=ringPoints(x,y,r,16,turn).map(([u,v],i)=>[x+(u-x)*(i%2?.66:1),y+(v-y)*(i%2?.66:1)]);
    const tip=crown.map(()=>[x-r*.08,y-r*.12]);
    return group(polygon(crown,"#080c11"),.52,"translate(2,3)")+
        polygon(crown,color,tint(color,-18),1.5)+edge(crown,tip,color,16);
}
const trees=points=>points.map(([x,y,r,c],i)=>canopy(x,y,r,c,i*.27)).join("");
module.exports={seq,num,group,base,path,polygon,line,edge,stage,disk,band,rock,rocks,box,facets,tint,ringPoints,ridge,trees};
