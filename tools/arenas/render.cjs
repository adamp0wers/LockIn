// Build original overhead boards on the same 640 x 360 plan coordinate system.
// Independent vector scenes are rasterized at build time into 1024 x 1024
// native textures with the existing normalized UVs, never baked-in tokens.
"use strict";
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict"),sharp=require("sharp");
const ROOT=path.resolve(__dirname,"../.."),OUT=path.join(__dirname,"compiled");
const pad=n=>String(n).padStart(2,"0");
const checking=process.argv.includes("--check");
function output(dest,buf){
    if(checking) {assert(fs.readFileSync(dest).equals(buf),"Rebuild "+dest);return;}
    if(!fs.existsSync(dest)||!fs.readFileSync(dest).equals(buf))fs.writeFileSync(dest,buf);
}
const boards=require("./plans.cjs");
const definitions='<defs><radialGradient id="edge" r=".68"><stop offset=".31" stop-color="#05090b" stop-opacity="0"/><stop offset="1" stop-color="#05070c" stop-opacity=".38"/></radialGradient></defs>';
async function compile(n,scene){
    const layers=scene();
    const src=Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 640 360" width="2048" height="1152">'+
        definitions+'<rect width="640" height="360" fill="#080b12"/>'+layers+
        '<rect width="640" height="360" fill="url(#edge)"/></svg>');
    const rendered=await sharp(src).removeAlpha().raw().toBuffer({resolveWithObject:true});
    const pack=await sharp(rendered.data,{raw:rendered.info}).resize(1024,1024,{fit:"fill",kernel:"lanczos3"})
        .webp({lossless:true,effort:4}).toBuffer();
    output(path.join(OUT,pad(n)+".webp"),pack);
    console.log(pad(n),scene.name,pack.length);
}
async function main(){
    if(!checking)fs.mkdirSync(OUT,{recursive:true});
    const ids=process.argv.slice(2).filter(a=>/^\d+$/.test(a));
    for(const id of ids.length?ids:Object.keys(boards))await compile(+id,boards[+id]);
}
module.exports={boards,OUT,ROOT,pad};
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1});
