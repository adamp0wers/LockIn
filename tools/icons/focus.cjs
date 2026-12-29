// Draw on the smallest 16 px grid. Each new button is a complete, flat disc.
"use strict";
const ink="#101827", gold="#ffcb48", white="#fff9eb", mint="#62e5c6";
const black="#120e0d", red="#ec3226", bone="#fff4da";
const path=(d,fill)=>`<path d="${d}" fill="${fill}"/>`;
const dot=(r,fill,y=8)=>`<circle cx="8" cy="${y}" r="${r}" fill="${fill}"/>`;
const bang=fill=>path("M6.5 3H9.5L9 9H7Z",fill)+dot(1.43,fill,11.65);
const chevrons=path("M2 6.1L3.2 4.9 6 8 3.2 11.1 2 9.9 3.75 8ZM14 6.1L12.8 4.9 10 8 12.8 11.1 14 9.9 12.25 8Z",red);
const disc=(body,bg=ink,edge=gold,outline=ink)=>Buffer.from(
    '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 16 16">'+
    dot(7.95,outline)+dot(7.55,edge)+dot(6.78,bg)+body+'</svg>');
module.exports=[
    {name:"Lock In!",svg:disc(chevrons+bang(bone),black,red,black)},
    {name:"Callout",svg:disc(bang(ink),gold)},
    {name:"Eyes up",svg:disc(path("M1.9 8Q8 -.2 14.1 8Q8 16.2 1.9 8Z",white)+dot(3.12,ink)+dot(1.92,gold))},
    {name:"Focus",svg:disc(path("M3 7V3.5H6.5V5H4.5V7ZM13 7V3.5H9.5V5H11.5V7ZM3 9V12.5H6.5V11H4.5V9ZM13 9V12.5H9.5V11H11.5V9Z",white)+dot(2.12,gold))},
    {name:"Ready",svg:disc(path("M2.6 8.3L4.2 6.7 6.6 9.1 11.8 3.9 13.4 5.5 6.6 12.3Z",mint),ink,mint)},
    {name:"Alert",svg:disc(bang(white),"#cf3635",white)},
];
