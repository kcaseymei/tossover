
// Each plane travels along the same curve as its trail. Bake the tangents into
// the timeline so a seek, an export worker and normal playback agree.
function paperFlight(at, seconds, curve, size=1, dock=false) {
  const path=$("#trail");
  const guide=path.cloneNode(false);
  guide.setAttribute("d",curve);
  const length=guide.getTotalLength(), tail=Math.min(210,length*.28);
  show(path,at,{attr:{d:curve},strokeDasharray:tail+" "+(length+tail),strokeDashoffset:tail,opacity:0});
  move(path,at,seconds,{strokeDashoffset:tail-length},"sine.inOut");
  move(path,at,seconds*.2,{opacity:.75},"sine.out");
  fade(path,at+seconds*.66,seconds*.33);
  const mark=$("#flyingMark");
  const frames=Math.ceil(seconds*48);
  let prev=0;
  for(let i=0;i<=frames;i++) {
    const t=i/frames, s=(.5-.5*Math.cos(Math.PI*t))*length;
    const p=guide.getPointAtLength(s);
    const a=guide.getPointAtLength(Math.max(s-1,0)), b=guide.getPointAtLength(Math.min(s+1,length));
    let angle=Math.atan2(b.y-a.y,b.x-a.x)*180/Math.PI+33;
    if(i) angle+=360*Math.round((prev-angle)/360);
    prev=angle;
    const scale=size*(.65+.5*Math.sin(t*Math.PI));
    if(i===0) show(mark,at,{x:p.x,y:p.y,rotation:angle,scale,opacity:0});
    else move(mark,at+seconds*(i-1)/frames,seconds/frames,{x:p.x,y:p.y,rotation:angle,scale},"none");
  }
  move(mark,at,.065,{opacity:1},"sine.out");
  fade(mark,at+seconds-(dock?.08:.12),dock?.08:.12);
}

function pasteCue(at) {
  show("#pasteKeys",at-.16,{opacity:0,y:12,scale:.93});
  arrive("#pasteKeys",at-.16,.16);
  move("#pasteKeys",at,.09,{scale:.92,y:5},"power2.out");
  move("#pasteKeys",at+.09,.17,{scale:1,y:0},"back.out(1.5)");
  fade("#pasteKeys",at+.44,.18);
}

function everydayCopies() {
  show("#messages,#maps,#lesson,#notes,#pasteKeys,#mapPin,#streetText,#noteLines,#play",0,{opacity:0});
  show("#exportApp,#bugNote,#issueTray,#codeWindow,#pathLine,#handoff",0,{opacity:0});
  show("#flyingMark,#trail",0,{opacity:0});
  show("#app",0,{textContent:"Messages"});
  // The invite replaces the stack of apps under the opening question.
  show("#messages",1.48,{x:550,y:990,scale:.78,rotation:4,opacity:1});
  move("#messages",1.48,.49,{x:520,y:175,scale:.85,rotation:0},"power3.out");
  move("#messages",1.97,.76,{x:503,y:154,scale:.89},"sine.inOut");
  move("#messages",2.73,.53,{x:0,y:0,scale:1});
  show("#maps",2.8,{x:1050,y:62,scale:.86,opacity:1});
  move("#maps",2.8,.54,{x:0,y:0,scale:1});
  arrive("#menubar",2.87,.26);
  chapter("#keyC",3,18,[3.75,8,14.75]);
  // The trial goes straight to the address, skipping the failed poster drag.
  show("#pointer",2.9,{x:800,y:927});
  if(!trial) {
    aim(2.9,.35,396,835);
    press(3.25);
    move("#poster",3.25,.19,{x:33,y:-17,rotation:1.2},"power1.out");
    move("#pointer",3.25,.19,{x:429,y:818},"power1.out");
    move("#poster",3.44,.26,{x:0,y:0,rotation:0},"back.out(1.65)");
  }
  drag([0,-60,1,0],[164,777,385,111],4,.48);
  fade("#pointer",4.5,.16);
  fade("#box",4.71,.24);
  paperFlight(4.67,.83,"M550 821 C935 799 752 354 1129 387",1.1);
  show("#app",5.14,{textContent:"Maps"});
  show("#searchBox",5.35,{borderColor:"#277be7"});
  show("#searchHint",5.5,{opacity:0});
  show("#streetText",5.5,{opacity:1});
  pasteCue(5.5);
  show("#mapPin",5.58,{scale:.5,y:-84,opacity:1});
  move("#mapPin",5.58,.38,{scale:1,y:0},"back.out(1.8)");
  move("#streets",5.5,.68,{scale:1.14,x:2,y:-13},"sine.inOut");
  move("#streetText i",5.98,.18,{opacity:.12,repeat:1,yoyo:true},"sine.inOut");

  // Second pass. Pause the lesson and carry the two lines to Notes.
  move("#messages,#maps",6.78,.47,{x:"-=1970",scale:.91},"power2.inOut");
  show("#app",7,{textContent:"Video"});
  show("#lesson,#notes",6.78,{x:1920,scale:.96,opacity:1});
  move("#lesson,#notes",6.78,.47,{x:0,scale:1});
  show("#slideArt",6.8,{x:65,y:-33});
  move("#slideArt",6.8,.7,{x:0,y:0},"sine.out");
  show("#videoTrack i",6.8,{scaleX:.91});
  move("#videoTrack i",6.8,.7,{scaleX:1},"none");
  show("#pointer",7,{x:442,y:774});
  aim(7.08,.42,143,908);
  press(7.5);
  show("#pause",7.5,{opacity:0});
  show("#play",7.5,{opacity:1});
  drag([0,-60,1,0],[126,500,442,197],8.25,.5);
  fade("#pointer",8.78,.17);
  fade("#box",8.95,.21);
  paperFlight(8.83,.67,"M565 648 C765 791 854 529 1067 545",1.08);
  show("#app",9.26,{textContent:"Notes"});
  show("#noteHint",9.5,{opacity:0});
  show("#noteLines",9.5,{opacity:1});
  pasteCue(9.5);
  if(!trial) typeText("#deadline",9.94,.86,"by Friday");
  else move("#noteLines i",10,.19,{opacity:.12,repeat:1,yoyo:true},"sine.inOut");
  move("#noteLines i",11,.19,{opacity:.12,repeat:1,yoyo:true},"sine.inOut");
  if(trial) move("#noteLines i",11.62,.19,{opacity:.12,repeat:1,yoyo:true},"sine.inOut");
  move("#lesson,#notes",11.84,.39,{scale:.84,y:-123,opacity:0},"power2.in");

  // One recurring mark connects every delivery. Keep it outside the reading area.
  paperFlight(15.89,.61,"M1485 802 C1371 942 941 927 584 774",.97);
  paperFlight(20.75,.75,"M1292 558 C1426 333 1361 782 1189 816",.91);
  paperFlight(24,.75,"M1306 545 C1399 374 1708 571 1736 746",.91);
  paperFlight(28,.53,"M1070 776 C1144 581 866 255 566 318",.92);
}

function finishStory() {
  const newAt=trial?34:34.5;
  chapter("#keyN",33,36,[newAt]);
  panel("#chat",trial?32.7:33,.5,[-1630,203,.92],0);
  if(trial) {
    // Give the previous tray the stage. The unrelated order export appears later.
    panel("#tray",33.04,.48,[90,410,1]);
    show("#pointer",33.42,{x:835,y:802});
    aim(33.44,.56,450,609);
  } else {
    show("#exportApp",33,{x:1750,scale:.95,opacity:1});
    move("#exportApp",33,.5,{x:0,scale:1});
    panel("#tray",33.14,.47,wide[2]);
    show("#exportError",33,{opacity:0,y:-16,scale:.97});
    show("#pointer",33.15,{x:1512,y:542});
    aim(33.15,.44,1491,424);
    press(33.59);
    arrive("#exportError",33.64,.26);
    show("#app",34.08,{textContent:"TossOver"});
    aim(33.94,.56,450,916);
  }
  openFreshTray(newAt);
  if(trial) {
    panel("#tray",35.58,.42,[177,640,.9],0,"power2.in");
    show("#exportApp",36,{y:-53,scale:.98,opacity:0});
    arrive("#exportApp",36,.41);
  }
  chapter("#keyPath",36,41);
  show("#app",36,{textContent:trial?"Store admin":"Metabase"});
  // Spend one beat on the new app before aiming for its error.
  if(trial) offset=.5;
  captureError();
  offset=0;
  move("#pathLine i",trial?40.52:40.05,.19,{opacity:.12,repeat:1,yoyo:true},"sine.inOut");
  move("#codeWindow,#issueTray",40.77,.23,{y:-38,scale:.97,opacity:0},"power2.in");
  fade("#menubar",40.81,.19);

  show("#recap>div",0,{y:42,scale:.84,opacity:0});
  document.querySelectorAll("#recap>div").forEach((group,i)=>{
    const t=41+i*.5;
    show(group,t,{opacity:.66});
    move(group,t,.12,{opacity:1},"sine.out");
    move(group,t,.31,{scale:1,y:0},"back.out(1.6)");
  });
  move("#recap",43.79,.21,{opacity:0,scale:.92,y:-52},"power2.in");
  storyCard();
}

function openFreshTray(at) {
  press(at);
  show("#newButton",at,{backgroundColor:"#ffe0cb",borderColor:"#bd470e"});
  move("#newButton",at,.12,{scale:.94},"power2.out");
  fade("#pointer",at+.07,.16);
  show("#fresh",at,{xPercent:-100,opacity:1});
  move("#fresh",at+.04,.52,{xPercent:0},"power3.inOut");
  move("#trayHead,#newButton",at+.05,.49,{xPercent:65,opacity:0});
  move("#slot1",at+.04,.45,{x:325,y:81,scale:.26,opacity:0});
  move("#slot2",at+.04,.45,{x:12,y:81,scale:.26,opacity:0});
  show("#history",at+.02,{y:-45,opacity:0});
  arrive("#history",at+.35,.37);
  paperFlight(at+.12,.58,trial?"M1455 502 C1430 408 1202 413 1024 532":"M1455 809 C1430 715 1202 720 1024 839",.86);
}

function captureError() {
  // Box the actual error node. Its offsets include all bar and field padding.
  const error=$("#exportError"), app=$("#exportApp");
  const x=app.offsetLeft+error.offsetLeft, y=app.offsetTop+error.offsetTop;
  show("#pointer",35.87,{x:1568,y:760});
  drag([0,-60,1,0],[x-9,y-9,error.offsetWidth+18,error.offsetHeight+18],36.25,.42);
  fade("#pointer",36.68,.18);
  show("#bugNote",36.48,{scale:.94,y:-14});
  arrive("#bugNote",36.58,.22);
  typeText("#fixNote",36.74,.64,"Find the cause");
  if(!trial) move("#tray",36.37,.33,{opacity:0,y:842});
  fade("#box,#bugNote",37.56,.17);
  show("#issueTray",37.56,{opacity:1,y:384});
  move("#issueTray",37.56,.44,{y:0},"power3.out");
  show("#bugTicket",37.56,{scale:.82,y:-500,x:281,opacity:0});
  move("#bugTicket",37.59,.51,{opacity:1,scale:1,y:0,x:0},"power2.inOut");
  paperFlight(37.5,.57,"M1516 593 C1642 774 1431 777 1236 821",.92);
  show("#app",38.09,{textContent:"TossOver"});
  show("#pointer",38.06,{x:1747,y:979});
  aim(38.06,.44,1580,869);
  press(38.5);
  show("#pathChoice",38.5,{backgroundColor:"#175ace",color:"#fff"});
  fade("#pointer",38.56,.19);
  panel("#exportApp",38.55,.44,[-1800,0,.89],0);
  show("#codeWindow",38.55,{x:1780,opacity:1});
  move("#codeWindow",38.55,.44,{x:0});
  show("#app",38.87,{textContent:"Codex"});
  paperFlight(38.6,.9,"M1510 833 C1400 691 901 359 293 435",1.08);
  show("#codeHint",39.5,{opacity:0});
  show("#pathLine",39.5,{opacity:1});
  pasteCue(39.5);
}

function storyCard() {
  // Catch the returning plane inside the mark as the lockup settles.
  const mark="#endMark svg > g";
  show(mark,0,{opacity:0});
  paperFlight(43.68,.82,"M1611 428 C1200 34 122 85 323 297",1,true);
  show("#heroPlane",44,{scale:.6,x:-60,y:72,rotation:-11,transformOrigin:"50% 50%",opacity:0});
  move("#heroPlane",44.1,.65,{scale:1,x:0,y:0,rotation:0,opacity:1},"back.out(1.52)");
  move("#heroPlane",44.75,.32,{x:14,y:-12,rotation:-3},"sine.inOut");
  move("#heroPlane",45.07,.78,{x:-4,y:5,rotation:2},"sine.inOut");
  move("#heroPlane",45.85,.45,{x:16,y:-12,rotation:-4},"sine.inOut");
  move("#heroPlane",46.3,1.35,{x:0,y:0,rotation:0},"sine.inOut");
  move("#stubRoute",44,4,{strokeDashoffset:78},"none");
  show("#end",44,{opacity:.74,scale:.84,y:85});
  move("#end",44,.13,{opacity:1},"sine.out");
  move("#end",44,.62,{scale:1,y:0},"back.out(1.55)");
  show("#endMark",44,{scale:.79,y:23,rotation:-6});
  move("#endMark",44,.36,{scale:1.06,y:-12,rotation:2.3},"power2.out");
  move("#endMark",44.36,.15,{scale:.97,y:3,rotation:-1},"sine.inOut");
  move("#endMark",44.51,.18,{scale:1,y:0,rotation:0},"back.out(1.45)");
  move(mark,44.42,.08,{opacity:1},"sine.out");
  show("#corners",0,{opacity:0,scale:1.4});
  move("#corners",44.28,.22,{opacity:1,scale:1},"power2.out");
  show(".cta",0,{opacity:0,y:28});
  arrive(".cta",44.17,.34);
  const button=$("#download");
  let left=0,top=0;
  for(let parent=button; parent && parent!==$("#scene"); parent=parent.offsetParent) {
    left+=parent.offsetLeft;
    top+=parent.offsetTop;
  }
  const x=left+button.offsetWidth*.75, y=top+button.offsetHeight*.87;
  // The little plane exits the perforated edge and sweeps below the tagline.
  paperFlight(44.78,.93,"M1245 707 C1040 684 445 600 "+(left+54)+" "+(top+55),1.04,true);
  show("#pointer",44.95,{x:1230,y:1057,rotation:10});
  move("#pointer",45.02,.44,{x:892,y:y+100,rotation:7,opacity:1},"sine.in");
  move("#pointer",45.46,.46,{x:x+3,y:y-8,rotation:0},"power2.out");
  move("#download",45.39,.29,{x:6,y:-7,scale:1.035,rotation:-.9,backgroundColor:"#d44d11",
    boxShadow:"0 7px 0 #9a3309,0 16px 30px #b13a1554"},"sine.inOut");
  move("#download",45.68,.27,{x:3,y:-9,scale:1.04,rotation:.35},"sine.inOut");
  move(".cta>div:last-child",45.44,.28,{x:7,y:-3},"sine.inOut");
  move("#glint",45.53,.51,{backgroundPosition:"0% 0%"},"sine.inOut");
  move("#downArrow",45.61,.22,{y:-3},"sine.out");
  // The arrow loads into the tray on the downbeat and rebounds on release.
  press(46);
  move("#download",46,.11,{x:1,y:3,scale:.965,rotation:0,backgroundColor:"#9f320b",
    boxShadow:"0 1px 0 #8a2406,0 3px 6px #b13a1526"},"power2.out");
  show("#ripple",46,{opacity:1,scale:.08});
  move("#ripple",46,.55,{opacity:0,scale:4.5},"power2.out");
  move("#downArrow",46,.14,{y:3,scaleY:.82,transformOrigin:"50% 100%"},"power2.in");
  move("#downArrow",46.14,.42,{y:0,scaleY:1},"back.out(2.6)");
  move("#download",46.17,.47,{x:0,y:0,scale:1,backgroundColor:"#bf420d",
    boxShadow:"0 6px 0 #902c09,0 12px 22px #932d0e33"},"back.out(2)");
  move(".cta>div:last-child",46.17,.36,{x:0,y:0},"sine.inOut");
  aim(46.47,.77,x+52,y+129);
  move("#end",46.62,1.38,{scale:1.018},"sine.inOut");
}
