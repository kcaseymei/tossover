// Shot coordinates are in stage pixels. Window interiors use local app pixels.
// Every move is seekable, including the typed text, the cursor and the three transfers.
const $ = selector => document.querySelector(selector);
const B = $("#root").classList.contains("anchor");
const C = $("#root").classList.contains("flight");
const extended = $("#root").classList.contains("extended");
const tl = gsap.timeline({paused:true});
// Preserve the original 30s shot timings. The long cut inserts scenes between them.
// Initial states always belong at frame zero, including for random-access captures.
let offset = 0;
// Each result beat adds one second to later starts. Keep all tween lengths intact.
const holds = JSON.parse('@holds');
const trial = holds.length > 0;
function pictureTime(at) {
  const t=at+offset;
  return t+holds.filter(beat=>t>=beat).length;
}
const show = (el,at,values) => tl.set(el,values,at===0?0:pictureTime(at));
function move(el, at, duration, values, ease="power2.inOut") {
  tl.to(el,{...values,duration,ease},pictureTime(at));
}
function arrive(el,at,duration=.36) {
  move(el,at,duration,{opacity:1,y:0,scale:1},"power3.out");
}
const fade = (el,at,duration=.22) => move(el,at,duration,{opacity:0},"power1.in");
const aim = (at,duration,x,y) => move("#pointer",at,duration,{x,y,opacity:1},"power2.inOut");
function press(at) {
  show("#pulse",at,{scale:.25,opacity:.94});
  move("#pulse",at,.35,{opacity:0,scale:1.3},"power2.out");
  move("#pointer",at,.085,{scale:.79},"power2.out");
  move("#pointer",at+.085,.19,{scale:1},"back.out(1.3)");
}
function chapter(id,at,end,keys=[]) {
  if(C) {
    show(id,0,{opacity:0,y:10});
    show(id,at,{opacity:1});
    move(id,at,.2,{y:0},"power2.out");
    const capColor=getComputedStyle($("#root")).getPropertyValue("--cap");
    for(const t of keys) {
      move(id+" kbd",t,.09,{y:4,scale:.95,backgroundColor:"#481c75",color:"#fff"},"power2.out");
      move(id+" kbd",t+.14,.22,{y:0,scale:1,backgroundColor:capColor,color:"#29144c"},"power2.out");
    }
    show(id,end,{opacity:0});
    return;
  }
  show(id,0,{y:36,opacity:0});
  arrive(id,at,.4);
  for (const t of keys) {
    move(id+" kbd",t,.09,{y:5,scale:.94,backgroundColor:"#c34813",color:"#fff"},"power3.out");
    move(id+" kbd",t+.15,.26,{y:0,scale:1,backgroundColor:"rgba(146,36,5,.333)",color:"#fff"},"power2.out");
  }
  move(id,end-.27,.27,{y:-32,opacity:0},"power2.in");
}
function panel(id, at, d, [x,y,scale,port,scroll],opacity=1,ease) {
  move(id,at,d,{x,y,scale,opacity},ease);
  if (port!=null) {
    move(id+" .port",at,d,{height:port},ease);
    move(id+" .paper",at,d,{y:-scroll},ease);
  }
}
const wide = C ? [[90,205,1.12,363,0],[979,205,1.12,363,0],[90,717,1]]
  : B ? [[99,210,1.355,228,0],[99,623,1.355,219,104],[1163,210,1.061]]
      : [[53,257,.82,700,0],[706,257,.82,700,0],[1359,257,.82]];
const first = [[174,218,1,700,0],[986,218,1,700,0]];
if(B) {
  show("#plot .plot svg",0,{transformOrigin:"100% 0%"});
  show("#plot .metric",0,{transformOrigin:"0 0",width:690});
}
function compactSources(at,compact) {
  if(B) {
    const d=.42;
    fade("#plot .metric",at,.09);
    move("#plot .metric",at+.32,.13,{opacity:1},"power1.out");
    move("#plot .metric",at,d,compact?{y:44,scale:.94}:{y:0,scale:1});
    move("#plot .plot svg",at,d,compact?{y:-66,scale:.675}:{y:0,scale:1});
    show("#plot .metric",at+(compact?.16:.2),{width:compact?220:690});
  }
  if(C) {
    move("#mail .reply",at,.36,{y:compact?75:0});
    move("#request",at,.36,{y:compact?21:0});
    move(".subject",at,.36,{y:compact?10:0});
  }
}
const trayPair = B ? wide[2] : [1042,210,1.04];
const trayClose = C ? [90,460,1] : [619,184,1.1];
const landing1 = C ? [646,745,1] : [trayPair[0]+28*trayPair[2],trayPair[1]+136*trayPair[2],trayPair[2]];
const landing2 = C ? [1238,745,1] : [landing1[0],trayPair[1]+368*trayPair[2],trayPair[2]];
function overview(at, d) {
  ["#report","#mail","#tray"].forEach((id,i)=>panel(id,at,d,wide[i]));
}
function closeup(id,at,d,scale,height,scroll,y) {
  const x=B?99:960-380*scale;
  panel(id,at,d,[x,y,scale,height,scroll]);
  return [x,y,scale,scroll];
}
function drag([x,y,s,scroll],[left,top,width,height],at,seconds) {
  const l=x+left*s,t=y+(60+top-scroll)*s;
  aim(at-.36,.36,l,t);
  show("#arrow",at-.32,{opacity:0});
  show("#cross",at-.32,{opacity:1});
  press(at);
  show("#box",at,{left:l,top:t,width:12,height:12,opacity:1});
  move("#box",at,seconds,{width:s*width,height:s*height},"power1.inOut");
  move("#pointer",at,seconds,{x:l+s*width,y:t+s*height},"power1.inOut");
  show("#cross",at+seconds,{opacity:0});
  show("#arrow",at+seconds,{opacity:1});
}
function typeText(target,at,seconds,words) {
  for (let i=1;i<=words.length;i++) {
    // Give GSAP the previous string, including the empty first state on a backward seek.
    show(target,at+seconds*i/words.length,{
      startAt:{textContent:words.slice(0,i-1)},textContent:words.slice(0,i)
    });
  }
}
function strip(at,y) {
  show("#strip",at,{top:y,scale:.93,opacity:0,y:-14});
  arrive("#strip",at,.24);
}
function transfer(number,at,target,start) {
  const el="#carry"+number, [x,y,scale]=target;
  const [sx,sy]=start;
  const d=.75;
  show(el,at,{x:sx,y:sy,opacity:0,scale:1.32,rotation:0});
  move(el,at,.14,{opacity:1},"power2.out");
  move(el,at,d,{x,scale},"power2.inOut");
  move(el,at,.28,{y:Math.min(sy,y)-(C?145:92),rotation:C?-4:-2.5},"sine.out");
  move(el,at+.28,d-.28,{y,rotation:0},"power2.in");
  show("#slot"+number+" .ticket",at+d,{opacity:1});
  show(el,at+d,{opacity:0});
  move("#slot"+number,at+d,.075,{y:4,scale:.992},"power1.out");
  move("#slot"+number,at+d+.075,.22,{y:0,scale:1},"back.out(1.4)");
}
show("#workspace,#menubar,#strip,#copied,#box,#carry1,#carry2,#bundle,#pointer,#agent,#end,#read",0,{opacity:0});
show("#report,#mail,#tray,#chat,#double,.slot .ticket,#paste,.attachment",0,{opacity:0});
show("#end",0,{scale:.82,y:112});
show("#agent",0,{y:80});
show("#pointer",0,{x:1380,y:802});
show("#composer",0,{height:235});
show("#strip",0,{top:820});
show("#tray",0,{x:wide[2][0],y:wide[2][1]+56,scale:wide[2][2]*.9});

// Keep one question in view while the front window switches four times.
show("#pain",0,{scale:.964,y:12});
move("#pain",0,extended?2.75:1.46,{scale:1.012,y:-9},"sine.out");
const windows = [...document.querySelectorAll(".peek")];
const sideOpacity=$("#root").classList.contains("billing") ? 1 : .48;
const switchAt=[0,.29,.665,.915,1.29];
windows.forEach((win,i)=>{
  const at=switchAt[i];
  show(win,0,{x:i?805:0,y:i?46:0,rotation:i?6:0,scale:i?.78:1.07,opacity:i?sideOpacity:1});
  if(i>1) {
    show(win,0,{x:1400,y:110,rotation:11,scale:.59,opacity:0});
    move(win,switchAt[i-1]-.15,.235,{x:805,y:46,rotation:6,scale:.78,opacity:sideOpacity});
  }
  if(i) move(win,at-.15,.235,{x:0,y:0,rotation:0,scale:1.07,opacity:1},"power2.inOut");
  move(win,at+.086,(switchAt[i+1]||1.6)-at-.236,{scale:1.08},"sine.inOut");
  if(i<4) {
    move(win,switchAt[i+1]-.15,.235,{x:-805,y:46,rotation:-6,scale:.78,opacity:sideOpacity},"power2.inOut");
    move(win,(switchAt[i+2]||1.64)-.15,.235,{x:-1400,y:110,rotation:-11,scale:.59,opacity:0},"power2.inOut");
  }
});
move("#pain",extended?2.76:1.45,.16,{y:-90,opacity:0},"power2.in");
move("#stack",1.45,.23,{scale:.7,y:-185,opacity:0},"power2.inOut");

if(extended) {
  everydayCopies();
  offset=10.5;
}

// The close-up is the actual Mail window. It stays in frame through the pullback.
show("#workspace",1.48,{opacity:1});
show("#mail",1.48,{x:824,y:1135,scale:.86,rotation:4,opacity:1});
show("#mail .port",1.48,{height:255});
show(".subject",1.48,{opacity:0});
show("#request",1.48,{y:-61});
show("#request .question",1.48,{fontWeight:680,fontSize:41,lineHeight:"52px"});
show("#request .question span",1.48,{fontWeight:480,fontSize:33,color:"#634193"});
move("#mail",1.49,.45,{x:304,y:268,scale:1.727,rotation:0,opacity:1},"power3.out");
move("#mail .avatar",1.57,.39,{keyframes:[{scale:1.12},{scale:1}]},"sine.inOut");
move("#mail",1.94,1.4,{x:257,y:248,scale:1.85},"sine.inOut");
show("#report",3.33,{x:-985,y:122,scale:1.24});
panel("#report",3.34,.61,first[0],1,"power2.inOut");
panel("#mail",3.34,.61,first[1].slice(0,3));
move("#mail .port",3.43,.52,{height:700});
move("#request",3.34,.61,{y:0});
move("#request .question",3.34,.61,{fontWeight:450,fontSize:34,lineHeight:"46px"});
move("#request .question span",3.34,.61,{fontWeight:450,fontSize:34,color:"#29144c"});
arrive(".subject",3.69,.25);
if(extended) show("#app",1.49,{textContent:"Mail"});
else arrive("#menubar",3.54,.37);
show("#app",3.84,{textContent:"Metabase"});
show("#app",5.88,{textContent:"Mail"});
show("#app",11.44,{textContent:"Metabase"});
show("#app",extended?16.5:15.4,{textContent:"Safari"});
show("#app",extended?22.5:C?20.2:21.24,{textContent:extended&&!trial?"Metabase":"TossOver"});

// Each Flight title lasts through the result. The chapter after chat uses the same tray.
const annotateAt=C?7.5:7.03, chatAt=C?15.5:15.28, newAt=C?20:21;
if(!extended) chapter("#keyC",3.9,annotateAt,[4.25]);
aim(3.85,.33,543,620);
panel("#mail",4.01,.5,B?[1163,238,.865,584,0]:[1970,350,.86,700,0]);
const table=closeup("#report",4.01,.5,B?1.355:1.68,351,348,B?238:201);
// The chart has scrolled out of the viewport. Leave only the table painted.
show("#plot",4.51,{visibility:"hidden"});
drag(table,[26,376,708,298],4.55,.45);
if(!trial) {
  show("#copied",5,{y:21,scale:.9});
  arrive("#copied",5,.22);
  fade("#copied",C?5.42:5.63,.16);
}
fade("#box",5.29,.21);
if(B) {
  panel("#report",5.55,.42,[-1060,238,1.31,351,348]);
  show("#report",5.97,{x:1930,y:230,scale:.82});
  show("#plot",5.97,{visibility:"visible"});
  panel("#report",5.97,.43,[1163,230,.865,680,0]);
} else {
  panel("#report",C?5.45:5.55,C?.53:.63,[-1190,218,1.34,428,275]);
  show("#report",6.19,{opacity:0});
  show("#plot",6.19,{visibility:"visible"});
}
const reply=closeup("#mail",C?5.45:5.55,C?.53:.63,B?1.355:1.71,400,300,B?230:203);
const pasteAt=C?6:6.25;
show(".reply",pasteAt,{borderColor:"#1685cd"});
show("#replyHint",pasteAt,{opacity:0});
show("#replyTable",pasteAt,{opacity:1});
if(C) {
  // Follow the last letter of the label, even when the invoice label is longer.
  const x=reply[0]+(44+$("#edit").offsetLeft)*reply[2];
  aim(5.45,.76,x,reply[1]+315*reply[2]);
  press(6.25);
  show("#caret",6.22,{opacity:1});
  fade("#pointer",6.26,.12);
  typeText("#edit",6.23,.27,"@edit");
  move("#caret",6.84,.14,{opacity:.18,repeat:1,yoyo:true},"sine.inOut");
  if(trial) move("#caret",7.04,.14,{opacity:.18,repeat:1,yoyo:true},"sine.inOut");
  show("#caret",annotateAt,{opacity:0});
} else {
  aim(5.55,.67,reply[0]+205*reply[2],reply[1]+191*reply[2]);
  press(6.25);
  show("#caret",6.25,{opacity:1});
  move("#caret",6.46,.26,{opacity:.16,repeat:2,yoyo:true},"sine.inOut");
  aim(6.32,.52,reply[0]+574*reply[2],reply[1]+286*reply[2]);
}

// Box the request, then show the first card landing with the words still attached.
chapter("#keyB",annotateAt,extended?16.5:C?chatAt:14.04,[7.55,11.5]);
if(!C) panel("#mail",7,.35,B?[99,232,1.22,569,112]:[431,188,1.39,560,121]);
const mail=closeup("#mail",C?annotateAt:7.35,C?.46:.33,B?1.355:1.67,315,0,B?220:188);
drag(mail,[26,179,708,116],8,.5);
strip(8.5,B?784:836);
aim(8.51,.28,B?956:1260,B?829:881);
fade("#pointer",8.81,.18);
typeText("#typed",8.57,.94,"@note");
fade("#strip,#box",10.16,.19);
panel("#mail",10.1,.63,C?wide[1]:B?wide[1]:[220,210,1.04,700,0]);
if(B) panel("#report",9.96,.31,[1940,230,.86,660,0],0);
if(B) show("#report",10.27,{x:-1010,y:210,scale:1.355});
if(B||C) {
  compactSources(10.09,true);
  panel("#report",B?10.27:10.08,B?.48:.67,wide[0]);
}
panel("#tray",10.13,.55,C?wide[2]:trayPair);
transfer(1,10.25,landing1,B?[204,571]:[578,529]);

// One more capture. Only the quick note changes this time.
if(!B) panel("#mail",11.12,.66,C?[1950,237,1,400,0]:[-1510,237,.98,700,0]);
if(!C&&!B) {
  show("#report",11.11,{x:1980,y:246,scale:1.04,opacity:1});
  show("#report .paper",11.11,{y:0});
  show("#report .port",11.11,{height:371});
}
if(B) panel("#mail",11.12,.64,[98,1030,1.355,219,104],0);
if(!B) panel("#tray",11.12,.66,C?[90,1120,1]:[-712,249,.96]);
compactSources(11.14,false);
const graph=closeup("#report",11.12,.66,B?1.355:1.48,371,0,B?203:180);
show("#pointer",11.21,{x:831,y:629});
drag(graph,[26,12,708,344],12,.5);
show("#typed",12.34,{display:"none"});
strip(12.5,B?809:841);
const chip=$("#explain"), bar=$("#strip");
const chipX=bar.offsetLeft+chip.offsetLeft+chip.offsetWidth*.67;
const chipY=(B?809:841)+chip.offsetTop+chip.offsetHeight*.66;
aim(12.51,.48,chipX,chipY);
press(13);
show("#explain",13,{backgroundColor:"#c64b14",color:"#fff"});
show("#quickTyped",13,{display:"inline"});
fade("#pointer",13.16,.21);
fade("#strip,#box",13.31,.19);
compactSources(13.4,true);
panel("#report",13.33,.64,C||B?wide[0]:[220,210,1.04,700,0]);
if(B||C) panel("#mail",13.32,.66,wide[1]);
if(!B&&!C) show("#tray",13.33,{x:1950});
if(!B) panel("#tray",13.34,.6,C?wide[2]:trayPair);
transfer(2,13.5,landing2,B?[214,531]:[601,517]);
show("#single",14.25,{opacity:0});
show("#double",14.25,{opacity:1});
if(!B&&!C) {
  show("#mail",14.24,{x:732,y:286,scale:.72,opacity:0});
  overview(14.26,.45);
}
if(!C) chapter("#summary",14.04,15.28);

// Transition to the destination, then show exactly what arrived in the draft.
if(extended) offset=11.5;
chapter("#keyV",chatAt,extended?21.5:C?newAt:18.86,[16.5]);
const chatStart=C?[246,207,1.32]:B?[99,448,.953]:[120,427,.967];
const trayChat=C?wide[2]:B?wide[2]:[1194,216,1];
const slideAt=C?chatAt:15, slideTime=C?.47:.65;
panel("#report",slideAt+.03,slideTime-.08,[-1710,225,.84,480,0]);
panel("#mail",slideAt+.03,slideTime-.08,[-801,B?507:225,.87,375,150]);
panel("#tray",slideAt+.03,slideTime-.08,trayChat);
show("#tray",slideAt,{zIndex:1});
show("#chat",slideAt,{x:1950,y:C?327:473,scale:chatStart[2]*.85,opacity:1});
show("#tray",16.4,{zIndex:0});
panel("#chat",slideAt,slideTime,chatStart);
show("#pointer",C?slideAt:15.22,{x:1375,y:664});
aim(C?slideAt:15.34,C?.49:.65,chatStart[0]+328*chatStart[2],chatStart[1]+159*chatStart[2]);
press(16);
show("#focus",16,{opacity:1});
fade("#pointer",16.2,.28);
const chatFinal=B?[99,235,.953]:[189,197,1.056];
const [cx,cy]=chatFinal;
function enlargeDraft(at,d) {
  move("#chat",at,d,{width:1460});
  move("#paste",at,d,{fontSize:36});
  move(".shotRef,.intro",at,d,{fontSize:27});
}
if(!B) enlargeDraft(16.5,.5);
const bundleStart=C?[776,755,.71]:[trayChat[0]+28*trayChat[2],trayChat[1]+231*trayChat[2],trayChat[2]];
show("#bundle",16.5,{x:bundleStart[0],y:bundleStart[1],scale:bundleStart[2],opacity:1});
move("#bundle",16.5,.52,{x:cx+230,scale:.48},"power2.inOut");
move("#bundle",16.5,.21,{y:231,rotation:-5},"sine.out");
move("#bundle",16.71,.31,{y:cy+122,rotation:0},"power2.in");
fade("#bundle",16.87,.13);
move("#composer",16.5,.5,{height:650});
panel("#chat",16.49,.52,chatFinal);
if(!B) panel("#tray",16.55,.57,C?[90,1160,1]:[1970,271,.87],0);
fade("#hint,#focus",16.89,.12);
show("#paste",16.99,{y:16});
arrive("#paste",17,.22);
function attachment(index,t) {
  const el="#image"+index;
  const x=30+(index-1)*358;
  const y=B?392:431;
  const ox=B?1160:C?x+65:1480,oy=C?760:338+index*34;
  show(el,t,{x:ox,y:oy,scale:.53,opacity:0});
  move(el,t,.13,{opacity:1},"power1.out");
  move(el,t,.5,{x,scale:1},"power2.inOut");
  move(el,t,.2,{y:Math.min(oy,y)-(trial?5:30),rotation:C?-3:1.2},"sine.out");
  move(el,t+.2,.3,{y,rotation:0},"power1.in");
}
attachment(1,17.5);
attachment(2,18.25);
// Keep both attachments readable as we gently push in on the unsent draft.
if(trial) panel("#chat",19.05,2.08,[152.5,184,1.106],1,"sine.inOut");
if(!C) chapter("#receipt",18.86,21);
if(B) {
  enlargeDraft(18.81,.56);
  move(".attachment",18.81,.56,{y:431});
  panel("#chat",18.81,.56,[189,197,1.056]);
  panel("#tray",18.81,.56,[1992,227,1],0);
}
if(!C) move("#chat",19.46,1.28,{scale:1.08,x:172,y:191},"sine.inOut");

offset=0;
if(extended) finishStory();
else finishShortCut();

function finishShortCut() {
  // Opening a tray leaves the old one in Recent trays.
  const createAt=C?21:22.5;
  chapter("#keyN",newAt,C?22.5:23.93,[createAt]);
  panel("#chat",newAt,.54,C?[-1570,197,.89]:[-1095,265,.87],0);
  if(C) {
    panel("#tray",newAt,.42,trayClose);
    const full="inset(0px 0px 0px 0px round 26px)";
    show("#tray",newAt,{clipPath:full});
    move("#tray",20.42,.46,{clipPath:"inset(0px 1184px 0px 0px round 26px)"});
    panel("#tray",20.42,.46,[365,271,2.14]);
    move("#tray",21.03,.63,{clipPath:full});
    panel("#tray",21.03,.63,trayClose);
  } else {
    panel("#tray",21,B?.46:.54,B?wide[2]:[725,264,.76]);
    panel("#tray",21.54,.72,trayClose);
  }
  show("#pointer",newAt+.26,{x:1374,y:876});
  aim(newAt+.37,createAt-newAt-.39,C?1131:1080,C?733:949);
  press(createAt);
  show("#newButton",createAt,{backgroundColor:"#ffe0cb",borderColor:"#bd470e"});
  move("#newButton",createAt,.1,{scale:.945},"power2.out");
  fade("#pointer",createAt+.09,.24);
  show("#fresh",createAt,{xPercent:-100,opacity:1});
  move("#fresh",createAt+.08,.55,{xPercent:0},"power3.inOut");
  move("#trayHead,#newButton",createAt+.08,.47,{xPercent:95,opacity:0},"power2.inOut");
  move("#slot1",createAt+.04,.48,{x:C?325:11,y:C?81:368,scale:.26,opacity:0});
  move("#slot2",createAt+.04,.48,{x:C?12:97,y:C?81:130,scale:.26,opacity:0});
  show("#history",createAt,{y:-58,opacity:0});
  move("#history",createAt+.38,.43,{y:0,opacity:1},"power3.out");

  if(C) {
    // Return to the two-item collection before demonstrating the path alternative.
    aim(22.04,.43,1556,637);
    press(22.5);
    fade("#pointer",22.58,.15);
    chapter("#keyPath",22.5,24.5);
    panel("#tray",22.5,.5,[90,288,1]);
    move("#fresh",22.56,.4,{xPercent:-100},"power2.inOut");
    move("#trayHead,#slot1,#slot2",22.57,.43,{xPercent:0,x:0,y:0,scale:1,opacity:1});
    show("#handoff",0,{opacity:0});
    arrive("#handoff",22.77,.2);
    show("#pointer",22.78,{x:575,y:553});
    aim(22.78,.23,505,498);
    press(23.03);
    show("#handoff",23.03,{backgroundColor:"#175ace",color:"#fff"});
    fade("#pointer",23.09,.16);
    // The menu selection transfers the path, ending on a read status only.
    show("#agent",23.03,{opacity:1,y:0});
    show("#route svg",23.03,{x:-84,y:-180,scale:.68,rotation:25});
    move("#route svg",23.03,.36,{x:160,scale:.86},"power2.inOut");
    move("#route svg",23.03,.13,{y:-185},"sine.out");
    move("#route svg",23.16,.23,{y:0,rotation:0},"sine.inOut");
    fade("#route svg",23.31,.1);
    show("#agent code",0,{opacity:0,y:24});
    arrive("#agent code",23.12,.22);
    arrive("#read",23.3,.14);
    move("#tray,#agent",24.32,.18,{y:"-=46",scale:.97,opacity:0},"power2.in");
    fade("#menubar",24.32,.18);

    // Eighth notes at 120 BPM. Let the complete set sit before the card arrives.
    show("#recap>div",0,{y:44,scale:.85,opacity:0});
    document.querySelectorAll("#recap>div").forEach((group,i)=>{
      const t=24.5+i*.25;
      show(group,t,{opacity:.62});
      move(group,t,.12,{opacity:1},"sine.out");
      move(group,t,.28,{scale:1,y:0},"back.out(1.6)");
    });
    move("#recap",26.38,.12,{opacity:.55,scale:.96,y:-28},"power2.in");
    show("#recap",26.5,{opacity:0});

    show("#end",26.5,{opacity:.65});
    move("#end",26.5,.12,{opacity:1},"sine.out");
    move("#end",26.5,.6,{scale:1,y:0},"back.out(1.55)");
    show("#end img",0,{scale:.8,y:28});
    move("#end img",26.54,.32,{scale:1.04,y:-13},"power2.out");
    move("#end img",26.86,.14,{scale:.98,y:3},"sine.in");
    move("#end img",27,.22,{scale:1,y:0},"back.out(1.5)");
    show("#corners",0,{opacity:0,scale:1.38});
    move("#corners",26.73,.27,{opacity:1,scale:1},"power2.out");
    show(".cta",0,{opacity:0,y:18});
    arrive(".cta",26.68,.32);
    for(const [i,btn] of [...document.querySelectorAll(".cta>div")].reverse().entries()) {
      move(btn,27.2+i*.25,.26,{y:-8,scale:1.022},"sine.inOut");
      if(i===0) move(btn,27.46,.28,{y:0,scale:1},"sine.inOut");
    }
    show("#ripple",28,{scale:.1,opacity:1});
    move("#ripple",28,.54,{scale:4.5,opacity:0},"power2.out");
    move("#download",28,.1,{y:0},"power2.out");
  } else {
    panel("#tray",23.47,.59,[703,90,.83]);
    arrive("#agent",23.85,.23);
    move("#route svg",23.93,.31,{x:154,y:-15,scale:.74},"power2.inOut");
    fade("#route svg",24.16,.10);
    arrive("#read",24.18,.13);
    move("#tray",24.7,.42,{scale:.67,x:752,y:-430,opacity:0},"power2.in");
    move("#agent",24.81,.19,{y:-78,scale:.92,opacity:0},"power2.in");
    fade("#menubar",24.75,.25);
    arrive("#end",25,.7);
    show("#end img",0,{scale:.72,y:34,opacity:0});
    move("#end img",25.1,.56,{scale:1,y:0,opacity:1},"back.out(1.24)");
    for(const [i,sel] of ["#end h1","#end p",".cta","#end small"].entries()) {
      show(sel,0,{opacity:0,y:22});
      arrive(sel,25.25+i*.125,.46);
    }
  }
  show("#pointer",C?26.96:26.48,{x:1574,y:1078});
  // Layout offsets ignore all entry transforms and preview scales.
  const button=$("#download");
  let dx=button.offsetWidth*.75,dy=button.offsetHeight*.68;
  for(let parent=button; parent && parent!==$("#scene"); parent=parent.offsetParent) {
    dx+=parent.offsetLeft;
    dy+=parent.offsetTop;
  }
  aim(C?27:26.53,C?.84:1.26,dx,dy);
  move("#download",27.7,.22,{backgroundColor:"#b74110",scale:1.025},"power1.out");
  press(28);
  move("#download",28,.1,{scale:.93,backgroundColor:"#923008"},"power2.out");
  move("#download",28.31,.33,{scale:1,backgroundColor:"#cb4e17"},"back.out(1.8)");
  aim(28.53,.82,dx+82,dy+122);
  move("#end",28.68,1.32,{scale:1.018},"sine.inOut");
}
window.__timelines=window.__timelines||{};
window.__timelines.main=tl;
// Apply the zero-time sets even when the first request is for frame zero.
tl.render(0,true,true);
