// WoW itself calls SetPortraitTextureFromCreatureDisplayID. The browser
// cannot access game textures. Link only to matching public guide images,
// without sending referrers or any player information. No images are bundled.
function portraitURL(display) {
    const known=[136071,137771,140306,140148,138177,136184,136065,138023,136167,137726,139553];
    if(known.includes(display))return "https://hyjal.cc/images/raid-bosses/"+display+".webp";
    const mechanic={
        136168:"elder-sendariel",136169:"lady-starsong",136170:"mave-whisperwind",
        136171:"baelin-ashleaf",138056:"huntress-sylandris",138055:"huntress-aelandra"
    }[display];
    if(mechanic)return "https://www.method.gg/images/icons/mechanics/forever-"+mechanic+".jpg";
    const boss={136165:"time-lost-battalion",136172:"the-wild-king"}[display];
    if(boss)return "https://www.method.gg/images/guides/raids/hyjal-summit/"+boss+".png";
    return null;
}
