// UI effects only. build.py synchronizes the selected recording.
import { readFileSync, writeFileSync } from "node:fs";
const duration=Number(process.argv[2] || 30);
const trial=duration===56;
const holds=trial?JSON.parse(readFileSync(new URL("./story/holds.json",import.meta.url),"utf8")):[];
const pictureTime=t=>t+holds.filter(beat=>t>=beat).length;
const rate=48000, n=rate*duration, tau=2*Math.PI;
const bus=()=>[new Float64Array(n),new Float64Array(n)];
const effects=bus();
let seed=471242;
function noise() {
  seed=(Math.imul(1664525,seed)+1013904223)>>>0;
  return seed/2147483648-1;
}
const sin=t=>Math.sin(tau*t);
function note(track,start,length,pan,gain,synth) {
  const k=Math.round(start*rate);
  const l=gain*Math.sqrt((1-pan)*.5), r=gain*Math.sqrt((1+pan)*.5);
  for(let i=0;i<length*rate && i+k<n;i++){
    const t=i/rate;
    const s=synth(t,i)*Math.min(1,(length-t)*80);
    track[0][k+i]+=l*s;
    track[1][k+i]+=r*s;
  }
}
// Two quiet switch transients per click and filtered air on each flight.
const clicks=trial
  ? [3.75,4,5.5,7.5,8,8.25,9.5,14.75,15.05,16.5,16.75,18.05,18.5,22,22.5,23.5,27.5,28,34,36.75,39,40,46]
  : duration===48
  ? [3.25,3.75,4,5.5,7.5,8.25,9.5,14.75,15.05,16.75,18.05,18.5,22,22.5,23.5,27.5,28,33.59,34.5,36.25,38.5,39.5,46]
  : [4.25,4.55,6.25,7.55,8,11.5,12,13,16,16.5,22.5,28];
for(const at of clicks.map(pictureTime)){
  for(const d of [0,.068]){
    note(effects,at+d,.068,.01,d?.077:.153,t=>
      (sin((d?1080:830)*t)+.35*sin(1920*t)+.71*noise())*Math.exp(-125*t));
  }
}
const flights=trial
  ? [[4.67,.83,1],[8.83,.67,1],[15.89,.61,-1],[20.75,.75,1],[24,.75,1],[28,.53,-1],[29,.5,-1],[29.75,.5,-1],[34.12,.58,-1],[38,.57,-1],[39.1,.9,-1],[43.68,.82,-1],[44.78,.93,-1]]
  : duration===48
  ? [[4.75,.65,1],[8.9,.55,1],[20.75,.75,1],[24,.75,1],[28,.5,-1],[29,.5,-1],[29.75,.5,-1],[37.5,.5,-1],[38.6,.65,1],[44.8,.95,-1]]
  : [[10.25,.75,1],[13.5,.75,1],[16.5,.5,-1],[17.5,.5,-1],[18.25,.5,-1],[23.93,.31,1]];
for(const [at,d,dir] of flights){
  let old=0,low=0;
  note(effects,pictureTime(at),d,dir*.26,.135,t=>{
    const u=t/d;
    old+=(noise()-old)*(.028+.1*u*u);
    low+=(old-low)*.012;
    return (old-low)*Math.sin(Math.PI*u)**2;
  });
}
function save(track,name){
  const data=Buffer.alloc(n*4+44);
  data.write("RIFF"); data.writeUInt32LE(data.length-8,4);data.write("WAVEfmt ",8);
  data.writeUInt32LE(16,16);data.writeUInt16LE(1,20);data.writeUInt16LE(2,22);
  data.writeUInt32LE(rate,24);data.writeUInt32LE(rate*4,28);data.writeUInt16LE(4,32);
  data.writeUInt16LE(16,34);data.write("data",36);data.writeUInt32LE(n*4,40);
  for(let i=0;i<n;i++){
    const out=Math.min(1,(n-1-i)/(rate*.56));
    for(let j=0;j<2;j++){
      const sample=.46*Math.tanh(track[j][i])*out;
      data.writeInt16LE(Math.round(32767*sample),44+i*4+j*2);
    }
  }
  writeFileSync("assets/"+name+".wav",data);
}
save(effects,duration===30?"actions":"actions-"+duration);
