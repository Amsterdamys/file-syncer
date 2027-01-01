// The stage is 1600 by 900. Coordinates and type sizes scale together on export.
import { createCanvas, Path2D, loadImage } from '@napi-rs/canvas';
import { fileURLToPath } from 'node:url';
import { translate,english } from './locale.mjs';
export const W=1600,H=900;
// Preserve the film's paper, accent and gestures. Iris belongs to the app screens.
export const ink='#201C3A', accent='#5B3BB3', violet='#6654DA', paper='#FFFAEF',
  light='#F3EFFF', butter='#FFCE62', peach='#FF8C60', green='#007A58',
  bg='#FAF9FD', ui='#2A224F', muted='#54506B', edge='#E8E4F4';
export const logo=await loadImage(fileURLToPath(new URL('../redesign/assets/app-icon.svg',import.meta.url)));
export const clamp=x=>Math.max(0,Math.min(1,x)), lerp=(a,b,t)=>a+(b-a)*t;
export const phase=(t,a,b)=>clamp((t-a)/(b-a));
export function ease(t,a,b){const u=phase(t,a,b);return u*u*(3-2*u)}
export function out(t,a,b){return 1-(1-phase(t,a,b))**3}
export function pop(t,a,b){const u=phase(t,a,b)-1;return 1+2.2*u**3+1.2*u*u}
export const {PI,cos,sin}=Math;
export let c;
export function setContext(context){c=context;c.lineCap='round';c.lineJoin='round';c.imageSmoothingEnabled=true;c.imageSmoothingQuality='high'}
export function group(x,y,s,rot,paint){
  c.save();c.translate(x,y);if(rot)c.rotate(rot);if(s!==1)c.scale(s,s);paint();c.restore()
}
export function alpha(a,paint){if(a<=0)return;c.save();c.globalAlpha*=clamp(a);paint();c.restore()}
export function clip(x,y,w,h,r,paint){
  c.save();c.beginPath();c.roundRect(x,y,w,h,r);c.clip();paint();c.restore()
}
function fillStroke(fill,stroke,width,p){
  if(fill){c.fillStyle=fill;if(p)c.fill(p);else c.fill()}
  if(stroke){c.lineWidth=width;c.strokeStyle=stroke;if(p)c.stroke(p);else c.stroke()}
}
export function box(x,y,w,h,r,fill,stroke,width=1){c.beginPath();c.roundRect(x,y,w,h,r);fillStroke(fill,stroke,width)}
export function oval(x,y,a,b,fill,stroke,width=1,angle=0){c.beginPath();c.ellipse(x,y,a,b,angle,0,2*PI);fillStroke(fill,stroke,width)}
export function dot(x,y,r,fill,stroke,width=1){oval(x,y,r,r,fill,stroke,width)}
export function path(d,fill,stroke,width=1){fillStroke(fill,stroke,width,new Path2D(d))}
export function line(x1,y1,x2,y2,color,width=2){c.beginPath();c.moveTo(x1,y1);c.lineTo(x2,y2);fillStroke(null,color,width)}
export function gradient(x,y,x1,y1,...colors){let g=c.createLinearGradient(x,y,x1,y1);colors.forEach((col,i)=>g.addColorStop(i/(colors.length-1),col));return g}
export function shadow(blur,dy,fn,color='#26184429',dx=0){c.save();c.shadowColor=color;c.shadowBlur=blur;c.shadowOffsetY=dy;c.shadowOffsetX=dx;fn();c.restore()}
export function text(str,x,y,size,color=ink,weight=700,align='left',font='Arial',max=2000,tracking=0){
  str=translate(str);
  c.save(); c.font=weight+' '+size+'px "'+font+'"';c.textAlign=align;c.textBaseline='middle';
  c.fillStyle=color;
  if(tracking)c.letterSpacing=tracking+'px';
  let width=c.measureText(str).width;
  if(!english && width>max*1.04){
    const fit=Math.max(.73,Math.min(1,1.03*max/width));
    c.font=weight+' '+(fit*size)+'px "'+font+'"';
    width=c.measureText(str).width;
  }
  c.translate(x,y);
  if(width>max)c.scale(max/width,1);
  c.fillText(str,0,0);c.restore();return Math.min(width,max)
}
export function title(str,x,y,size,color=ink,align='left',max=1400){return text(str,x,y,size,color,700,align,'Avenir Next',max,-size*.047)}
export function copy(str,x,y,size,color=ink,align='left',max=1400){return text(str,x,y,size,color,400,align,'Helvetica Neue',max,-size*.012)}
export function mark(x,y,s){c.drawImage(logo,x-s*.55,y-s*.55,s*1.1,s*1.1)}
export function sparkle(x,y,s,color,angle=0){
  group(x,y,s/40,angle,()=>path('M0 -40 Q4 -3 33 0 Q4 4 0 40 Q-4 4 -33 0 Q-4 -3 0 -40',color))
}
export function check(x,y,s,col='white'){group(x,y,s/24,0,()=>path('M-10 0 L-3 7 L11 -8',null,col,3.5))}
export function paintTexture(seed=99){
  const layer=createCanvas(1920,1080),g=layer.getContext('2d'),noise=g.createImageData(1920,1080);
  for(let i=0;i<noise.data.length;i+=4){
    seed=(Math.imul(1664525,seed)+1013904223)>>>0;
    const v=seed&65536?255:0;
    noise.data[i]=noise.data[i+1]=noise.data[i+2]=v;noise.data[i+3]=(seed>>>28)
  }
  g.putImageData(noise,0,0);
  return layer;
}
export function logoTag(x,y,size=43,color=ink){
  mark(x+size/2,y,size);title('File Syncer',x+size*1.28,y+1,size*.76,color)
}
export function wifi(x,y,s,col){
  group(x,y,s/44,0,()=>{path('M-21 -7 Q0 -25 21 -7 M-14 0 Q0 -12 14 0 M-7 7 Q0 1 7 7',null,col,3.6);dot(0,14,2.3,col)})
}
export function pulse(x,y,t,at,r=48,col=peach){
  if(t<at-.55||t>at+.52)return;
  let u=phase(t,at-.55,at);
  alpha(.65*ease(u,0,.32)*(1-ease(u,.78,1)),()=>dot(x,y,lerp(r*.7,r*.4,u),col,'white',3));
  if(t>=at)alpha(1-ease(t,at,at+.52),()=>{
    dot(x,y,r*(.35+out(t,at,at+.52)),null,col,5);dot(x,y,r*.33,col,'white',3)
  })
}
export function pointer(x,y,s=1){
  group(x,y,s,-.15,()=>path('M0 0 L2 38 L12 29 L19 44 L27 40 L20 25 L33 24 Z','#242139','white',2.6))
}
