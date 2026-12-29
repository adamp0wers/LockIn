// Launcher symbols authored on their smallest 16-unit grid. At that size
// the existing brass rim covers the outer 1.3 units. Keep negative space
// between each arrowhead and its target when the game scales the texture.
"use strict";
const path=(d,fill)=>'<path d="'+d+'" fill="'+fill+'"/>';
const dot=(x,y,r,fill)=>'<circle cx="'+x+'" cy="'+y+'" r="'+r+'" fill="'+fill+'"/>';
const facet=(d)=>'<path opacity=".46" fill="white" d="'+d+'"/>';
const backgrounds={
    ink:["#141655","#03042b"], dusk:["#31154e","#100822"],
    sea:["#053856","#020d25"], cinder:["#471425","#180619"],
    forest:["#083e3f","#02161c"],
};
const colors={
    pearl:["#ffffff","#edf7ff","#a5c8ff"], fire:["#ffb127","#ff6231","#ff158c"],
    flame:["#ffbf62","#ff5a38","#ff285e"], gold:["#fff997","#ffcf20","#ff841d"],
    mint:["#b5fffc","#31ffcf","#00c5bc"], ice:["#c7fcff","#54ebff","#259dff"],
};
function texture(bg,body){
    const shades=backgrounds[bg];
    const gradients=Object.entries(colors).map(([key,c])=>
        '<linearGradient id="'+key+'" x1="0" y1="0" x2=".18" y2="1"><stop stop-color="'+c[0]+'"/>'+
        '<stop offset=".5" stop-color="'+c[1]+'"/><stop offset="1" stop-color="'+c[2]+'"/></linearGradient>').join("");
    return Buffer.from('<svg width="256" height="256" viewBox="0 0 16 16" xmlns="http://www.w3.org/2000/svg"><defs>'+
        '<radialGradient id="bg" cx=".48" cy=".36" r=".58"><stop stop-color="'+shades[0]+'"/>'+
        '<stop offset="1" stop-color="'+shades[1]+'"/></radialGradient>'+gradients+
        '</defs><rect width="16" height="16" fill="url(#bg)"/>'+body+'</svg>');
}
const pearl="url(#pearl)",fire="url(#fire)",flame="url(#flame)",gold="url(#gold)",mint="url(#mint)",ice="url(#ice)";
const diamond=(x,y,r,fill)=>path('M'+x+' '+(y-r)+'l'+r+' '+r+' -'+r+' '+r+' -'+r+' -'+r+'Z',fill);
const gem=(x,y,r,fill)=>dot(x,y,r,fill)+dot(x-r*.28,y-r*.38,r*.25,"#fff6c5");
const arrowChoices=[
    // 21–22. Pathfinder's paired chevrons and a bolder, single-lead version.
    ["Trailhead","ink",
        path("M2.4 5.86 3.72 4.57 6.97 8 3.72 11.43 2.4 10.14 4.45 8Z",fire)+
        path("M5.02 4.64 6.46 3.23 10.68 8 6.46 12.77 5.02 11.36 8.11 8Z",pearl)+
        gem(12.82,8,1.43,gold)],
    ["On Point","ink",
        path("M2.93 5.12 4.83 3.25 9.14 8 4.83 12.75 2.93 10.88 5.68 8Z",pearl)+
        gem(11.95,8,2.05,fire)],
    // 23–24. A raid destination and an aim point.
    ["Star arrow","ink",
        path("M3.41 11.15 6.66 7.94 4.62 6.65 9.21 6.72 9.28 11.36 8.02 9.42 4.81 12.58Z",pearl)+
        path("M10.93 2.41 11.77 4.28 13.61 5.07 11.77 5.87 10.93 7.74 10.14 5.87 8.27 5.07 10.14 4.28Z",gold)+
        facet("M10.93 2.41V5.07H8.27L10.14 4.28Z")],
    ["Bullseye","cinder",
        path("M2.02 6.88H4.87V4.52L8.28 8 4.87 11.48V9.12H2.02Z",pearl)+
        dot(11.54,8,2.78,flame)+dot(11.54,8,1.31,"#19041a")],
    // 25–26. A ground marker and a turn towards a diamond.
    ["Stack Here","ink",
        path("M6.6 2.6H9.4V6.21H12.23L8 10.45 3.77 6.21H6.6Z",pearl)+
        path("M4.85 9.55 6.1 10.8Q3.08 12.08 8 12.13Q12.92 12.08 9.9 10.8L11.15 9.55C15.83 11.65 12.3 13.91 8 13.91S.17 11.65 4.85 9.55Z",fire)],
    ["Left Turn","sea",
        path("M9.88 13.09V8.42Q9.88 6.92 9.54 6.92V8.95L6.96 5.99 9.68 2.97V4.88Q12.2 5.1 12.2 8.46V11.62Z",pearl)+
        diamond(4.28,5.99,2.02,ice)+facet("M4.28 3.97V5.99H2.26Z")],
    // 27–28. A navigation wedge and a rally flag.
    ["North Star","sea",
        path("M2.74 8.76 9.51 6.47 7.25 13.33 6.09 10Z",gold)+
        path("M6.09 10 9.51 6.47 7.25 13.33Z","#ff8120")+
        diamond(11.22,4.86,2.25,mint)+facet("M11.22 2.61V4.86H8.97Z")],
    ["Rally Flag","ink",
        path("M2.22 7.39H4.81V5.45L8.03 8.43 4.81 11.51V9.53H2.22Z",pearl)+
        path("M8.85 3.34H10.32V12.93H8.85Z",gold)+
        path("M10.04 3.46 13.94 4.96 13.09 6.01 14.18 7.76 10.04 6.87Z",flame)],
    // 29–30. Two flanks converging and a curved approach.
    ["Converge","dusk",
        path("M2 7.01H3.27V4.86L5.85 8 3.27 11.14V8.99H2Z",pearl)+
        path("M14 7.01H12.73V4.86L10.15 8 12.73 11.14V8.99H14Z",pearl)+
        diamond(8,8,1.66,gold)],
    ["Sweep","forest",
        path("M3.34 11.86C1.41 3.48 10.03 .13 11.51 5.95L13.68 5.21 11.09 9.53 7.1 6.34 9.3 6.19C8.01 2.33 3.88 6.24 4.58 12.65Z",pearl)+
        gem(11.14,11.88,1.72,mint)],
];
module.exports=arrowChoices.map(([name,bg,body])=>({name,svg:texture(bg,body)}));
