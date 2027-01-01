// Light Iris controls in File Syncer 2.10. Keep the framing and timings of the original film.
import { c,box,line,oval,dot,clip,path,group,
  gradient,alpha,shadow,PI,lerp,ease,out,pop,text,title,copy,mark,wifi,pulse,pointer,check } from './draw.mjs';
import { photo } from './studio.mjs';
import { translate,english,receivingTitle,paragraphs,local } from './locale.mjs';

// app/lib/src/design.dart, Palette.light
const accent='#5540C4', tint='#ECE9FF', soft='#EDEDF3', green='#087A55',
  bg='#F6F6F9', ui='#1A1929', muted='#52526A', edge='#E1E1EB';

// A single focus area per beat. Keep the control itself at full contrast.
function focus(t,start,end,x,y,w,h,r=12,areaW=460,areaH=920){
  const amount=ease(t,start,start+.24)*(1-ease(t,end-.11,end));
  alpha(amount,()=>{
    c.beginPath();c.rect(0,0,areaW,areaH);c.roundRect(x,y,w,h,r);
    c.fillStyle='#231B4133';c.fill('evenodd');
    box(x,y,w,h,r,null,'white',7);
    box(x,y,w,h,r,null,'#F17D43',4)
  })
}

const strokes={
  activity:'M-15 -1 A15 15 0 1 0 -11 -10 L-16 -6 M-16 -15 V-6 H-7 M0 -8 V0 L6 4',
  link:'M-3 -2 C0 -7 6 -7 9 -4 M3 2 C0 7 -6 7 -9 4 M-2 -7 L4 -13 A8 8 0 0 1 15 -2 L9 4 M2 7 L-4 13 A8 8 0 0 1 -15 2 L-9 -4',
  sync:'M13 -7 A15 15 0 1 0 14 6 M14 -16 V-6 H4',
  hide:'M-11 -5 L0 6 L11 -5',
  bell:'M-15 10 Q-10 3 -11 -4 Q-11 -14 0 -14 Q11 -14 11 -4 Q10 5 15 10Z M-4 15 Q0 20 4 15 M0 -17 V-14',
  folder:'M-17 -12 H-4 L1 -7 H17 V13 H-17 Z M-16 -4 H17',
  sheet:'M-12 -16 H3 L13 -6 V16 H-12 Z M3 -16 V-6 H12',
  picture:'M-16 -14 H16 V14 H-16Z M-15 9 L-5 -2 L0 4 L7 -4 L16 6 M-9 -7 h1',
  chat:'M-16 -14 H16 V9 H-7 L-15 16 Z M-8 -6 H8 M-8 1 H3',
  pc:'M-15 -13 H15 V9 H-15Z M-19 13 H19',
  phone:'M-9 -16 H9 V16 H-9 Z M-2 11 H2',
  next:'M-14 0 H14 M3 -11 L14 0 L3 11',
  back:'M14 0 H-14 M-3 -11 L-14 0 L-3 11',
  plus:'M-13 0 H13 M0 -13 V13',
  send:'M-16 -2 L17 -15 L5 17 L-1 4 Z M-1 4 L16 -14',
  save:'M0 -16 V6 M-10 -3 L0 7 L10 -3 M-16 7 V15 H16 V7',
  search:'M7 7 L16 16',
  gear:'M-5 -14 L-4 -17 H4 L6 -13 L10 -11 L14 -11 L18 -4 L14 0 L15 4 L17 7 L12 14 L8 13 L4 15 L3 18 H-4 L-6 14 L-9 12 L-14 13 L-18 6 L-15 2 L-15 -2 L-18 -5 L-14 -12 L-9 -11Z'
}
export function icon(name,x,y,s=28,col=accent){
  group(x,y,s/36,0,()=>{
    if(name==='gear')dot(0,0,6,null,col,2.8);
    if(name==='search')dot(-3,-3,11,null,col,3);
    path(strokes[name],null,col,name==='plus'?3.75:2.65)
  })
}
function card(x,y,w,h,r=19,fill='white',stroke=edge){
  shadow(7,3,()=>box(x,y,w,h,r,fill,stroke,1.5),'#24233E0C')
}
function button(x,y,w,h,label,filled=false,size=22,glyph=''){
  box(x,y,w,h,15,filled?(typeof filled==='string'?filled:accent):soft);
  const color=filled?'white':ui;
  const tw=text(label,x+w/2+(glyph?size*.66:0),y+h/2+1,size,color,700,'center','Arial',w-(glyph?size*2.3:16),-.4);
  if(glyph)icon(glyph,x+w/2-tw/2-size*.47,y+h/2,size*1.04,color)
}
function outcome(x,y,s){dot(x,y,11,null,green,2.4);check(x,y,13,green);text('Added: Pixel 8',x+22,y+1,s,green)}
function rows(lines,x,y,size,gap,w){
  // Helvetica Neue on the render host omits some navigation symbols.
  lines.forEach((l,i)=>copy(l.replaceAll('→','›'),x,y+i*gap,size,muted,'left',w))
}
function wrap(str,x,y,size,w,center=false){
  const words=translate(str).split(' ');
  c.save();c.font='400 '+size+'px "Helvetica Neue"';
  let best=words.join(' '),second='',widest=c.measureText(best).width;
  if(widest>w)for(let i=1;i<words.length;i++){
    if(words[i-1]==='File'&&words[i].startsWith('Syncer'))continue;
    const a=words.slice(0,i).join(' '),b=words.slice(i).join(' ');
    const score=Math.max(c.measureText(a).width,c.measureText(b).width);
    if(score<widest){best=a;second=b;widest=score}
  }
  c.restore();
  copy(best,x,second?y-size*.58:y,size,muted,center?'center':'left',w);
  if(second)copy(second,x,y+size*.63,size,muted,center?'center':'left',w)
}
function headerIcon(x,y,name){
  card(x-23,y-23,46,46,14);
  if(name==='help'){
    dot(x,y,11,null,accent,2.2);text('?',x,y+1,16,accent,700,'center')
  }else if(name==='moon'){
    group(x,y,1,0,()=>path('M-3 -11 A11.5 11.5 0 1 0 11 3 A10.5 10.5 0 0 1 -3 -11Z',null,accent,2.3))
  }else icon(name,x,y,23)
}
function bar(back=false,home=false){
  if(back)headerIcon(47,85,'back');else mark(43,85,36);
  text('File Syncer',back?83:72,86,23,ui,700,'left','Arial',140,-.7);
  if(home)['moon','activity','gear'].forEach((name,i)=>headerIcon(297+57*i,85,name))
}
function connectionSymbol(x,y,s=1){
  group(x,y,s,0,()=>{
    box(-36,-36,72,72,21,tint);
    box(-11,-18,31,28,4,null,accent,3);line(-4,16,17,16,accent,3);
    path('M2 -9 L7 -4 L2 1',null,accent,3);
    box(-23,-6,18,27,5,accent,tint,2);line(-15,16,-13,16,'white',2)
  })
}
function option(x,y,w,h,first,desktop=false){
  card(x,y,w,h,21);
  const a=x+40,b=y+h/2;
  box(a-24,b-24,48,48,14,tint);
  if(first)icon('plus',a,b,24);
  else for(let i=0;i<10;i++)dot(a+(i===9?0:(i%3-1)*6.4),b+Math.floor(i/3)*6.4-9,1.55,accent);
  const room=w-97;
  text(first?'Set up my first device':'Join my devices',x+78,b-18,desktop?22:21,ui,700,'left','Arial',room,-.35);
  wrap(first?'Choose this on one device only: your first.':'File Syncer is already on another device? Enter its code here.',x+78,b+15,desktop?17.5:17,room)
}
function watch(x,y){
  const w=text('Watch how it works',x+10,y,18,accent,700,'center','Arial',300);
  group(x-w/2-8,y,1,0,()=>path('M-5 -7 L6 0 L-5 7Z',null,accent,2))
}
// A diagram distinguishes the device displaying a code from the one entering it.
function codeDiagram(x,y,join=false,scale=1){
  group(x,y,scale,0,()=>{
    const filled=join?51:-51;
    box(filled-27,-22,54,39,7,accent);line(filled-28,23,filled+28,23,accent,4);
    box(-filled-16,-25,32,50,6,'white',accent,2.6);line(-filled-6,20,-filled+6,20,accent,2.4);
    for(let i=-1;i<=1;i++){
      dot(filled+i*8,-2,2,'white');line(-filled+i*8-1.6,-1,-filled+i*8+1.6,-1,accent,2.7)
    }
    icon(join?'back':'next',join?-3:3,0,19);
    text('Here',-51,45,17,accent,700,'center','Arial',83);
    text('Other',51,45,17,accent,700,'center','Arial',83)
  })
}
// LineArt in app/lib/src/line_art.dart uses the same 24-unit grid for every size.
// Leave a small gap wherever one outline sits in front of another.
function lineArt(kind,x,y,size,col=accent,surface='white'){
  group(x,y,size/24,0,()=>{
    c.translate(-12,-12);
    const sw=Math.min(2.25,Math.max(1.5,1.1+.02*size))*24/size;
    const draw=d=>path(d,null,col,sw);
    const front=d=>{path(d,surface,surface,sw*2.8);draw(d)};
    if(kind==='Files'){
      box(4,3.5,11,13.5,2.2,null,col,sw);
      front('M10.2 7h5.3l4 4v7.3a2.2 2.2 0 0 1-2.2 2.2h-7.1A2.2 2.2 0 0 1 8 18.3V9.2A2.2 2.2 0 0 1 10.2 7z');
      draw('M15.3 7.2v3.9h4M11.3 14.6h5M11.3 17.4h3')
    }else if(kind==='Text'){
      box(3.5,3.5,12.5,9,2.4,null,col,sw);
      front('M9.4 8.8h8.9a2.2 2.2 0 0 1 2.2 2.2v4.6a2.2 2.2 0 0 1-2.2 2.2h-4.9l-3.2 2.7v-2.7h-.8a2.2 2.2 0 0 1-2.2-2.2V11a2.2 2.2 0 0 1 2.2-2.2z');
      draw('M10.6 12.2h6.6M10.6 14.9h4')
    }else if(kind==='Media'){
      box(3.5,4.5,15,13,2.4,null,col,sw);
      dot(8,9.2,1.45,col);draw('M3.9 15.4l3.9-3.7 3.4 3.2');
      dot(17.3,16.7,4.5,surface,surface,sw*2.8);dot(17.3,16.7,4.5,null,col,sw);
      path('M16.05 14.6v4.2l3.4-2.1z',col)
    }else if(kind==='Folders'){
      draw('M3.5 7.2A2.2 2.2 0 0 1 5.7 5h3.4a2 2 0 0 1 1.6.8l1 1.4h6.6a2.2 2.2 0 0 1 2.2 2.2v8.4a2.2 2.2 0 0 1-2.2 2.2H5.7a2.2 2.2 0 0 1-2.2-2.2zM3.8 10.7h16.4')
    }else if(kind==='Recent'){
      draw('M6.2 3.5h6.3l4 4v10.8a2.2 2.2 0 0 1-2.2 2.2H6.2A2.2 2.2 0 0 1 4 18.3V5.7a2.2 2.2 0 0 1 2.2-2.2zM12.3 3.7v4h4M7 11.5h4M7 14.5h2.5');
      dot(16.8,16.8,4.6,surface,surface,sw*2.8);dot(16.8,16.8,4.6,null,col,sw);
      draw('M16.8 14.6v2.4l1.5 1')
    }else{
      box(4.5,5,15,10.5,2,null,col,sw);draw('M2.8 18.8h18.4')
    }
  })
}
function sendCard(x,y,w,h,kind){
  box(x,y,w,h,21,'white',edge,1.5);
  lineArt(kind,x+w/2,y+h*.375,h*.46);
  text(kind,x+w/2,y+h*.776,h>100?20:17,ui,700,'center','Arial',w-10,-.45)
}
function linkAction(x,y,width){
  const tw=text('By link',x,y,17,accent,700,'right','Arial',width,-.4);
  icon('link',x-tw-18,y,17)
}
function syncRow(x,y,w){
  box(x,y,w,50,14,'white',edge,1.5);
  icon('sync',x+27,y+25,18);
  text('Set up auto-sync',x+50,y+26,17,accent,700,'left','Arial',w-94,-.3);
  group(x+w-24,y+25,1,0,()=>path('M-3 -6 L3 0 L-3 6',null,muted,1.7))
}
function phoneSetup(t){
  bar();
  connectionSymbol(60,169,.97);
  title('Connect your devices',25,237,32,ui,'left',410);
  rows(paragraphs.phone,26,279,18.5,24,409);
  option(25,382,410,90,true);
  option(25,485,410,100,false);
  watch(230,609);
  if(t<25.5){
    // Android 13+ can offer notifications on first launch. The system controls the wording.
    const visible=1-ease(t,24.48,24.72);
    alpha(visible,()=>{
      box(0,0,460,920,0,'#15142270');
      shadow(20,6,()=>box(34,205,392,309,32,'#FAF8FF'));
      icon('bell',230,250,29,accent);
      paragraphs.permission.forEach((label,i)=>text(label,230,299+i*30,22,ui,700,'center','Arial',349,-.4));
      box(56,365,348,55,28,'#E7E2F6');
      text('Allow',230,393,20,ui,700,'center');
      text('Don’t allow',230,462,20,muted,700,'center');
      focus(t,22.04,24.52,51,360,358,65,33);pulse(366,392,t,24.25,42)
    });
    return
  }
  focus(t,39.66,42.5,19,479,422,112,25);pulse(55,535,t,42.32,42)
}
function phoneJoin(t){
  bar(true);
  title(t>=48.67?'Connected':'Join my devices',25,151,34,ui,'left',410);
  if(t>=48.67){
    rows(paragraphs.connected,25,204,20,29,410);
    outcome(38,281,21);
    button(25,319,410,62,'Done',true,23);
    focus(t,48.99,51.38,18,312,424,76,20);pulse(381,350,t,51.1);
    return
  }
  rows(paragraphs.enter,25,204,19,25,410);
  codeDiagram(230,309,true,.93);
  text('Enter that code here',25,382,18,ui,700,'left','Arial',407);
  const n=Math.min(6,Math.max(0,1+Math.floor((t-44)/.35+.00001)));
  const digits='483 920'.slice(0,n+(n>3?1:0));
  const looking=t>=48.24;
  box(25,404,410,73,15,'white',looking?edge:accent,2.2);
  const width=text(digits,230,442,40,ui,700,'center','Arial',360,5);
  if(t<48.12)line(230+width/2,419,230+width/2,464,accent,2.6);
  if(looking){
    group(38,508,1,t*4,()=>{dot(0,0,10,null,edge,3);path('M-10 0 A10 10 0 0 1 10 0',null,accent,3)});
    copy('Looking for your other device…',61,509,19,muted,'left',371);
    button(25,541,410,59,'Join devices')
  }else{
    button(25,496,410,59,'Join devices',n===6?accent:false,21);
    focus(t,46.1,48.24,18,489,424,73,20);pulse(384,526,t,48.12,43)
  }
  text('Cancel',230,looking?643:592,19,accent,700,'center');
  if(looking)return;
  box(0,628,460,304,0,'#F0EFF8');
  for(let i=0;i<10;i++){
    const v=(i+1)%10,x=(i===9?1:i%3)*114+59,y=667+Math.floor(i/3)*63;
    const k='483920'.indexOf(String(v)),pressed=k!==-1&&t-44-k*.35>=0&&t-44-k*.35<.17;
    box(x-54,y-29,108,58,29,pressed?accent:'white');
    text(String(v),x,y,28,pressed?'white':ui,400,'center')
  }
  for(let i=0;i<4;i++)box(347,638+i*63,108,58,29,i===3?'#B8CBFF':i===2?'#F5DCFC':'#DBDFF7');
  text('–',401,667,27,ui,400,'center');icon('back',401,730,26,ui);
  path('M386 793 L393 784 H414 V802 H393 Z M400 789 L408 797 M408 789 L400 797',null,ui,2);
  check(401,856,21,ui);
  text(',',59,856,25,ui,400,'center');text('.',287,856,25,ui,400,'center')
}
function homePhone(t){
  const chosen=t>=53.35;
  box(0,0,460,920,0,gradient(400,45,145,920,'#F9F9FC','#F5F5F9','#EDEDF6'));
  bar(false,true);
  const titleW=title('Send to',25,157,38,ui,'left',235);
  if(chosen){
    const x=42+titleW;
    box(x,139,128,35,18,tint);text('1 selected',x+64,158,17,accent,700,'center','Arial',111)
  }
  card(25,196,410,77,18,chosen?tint:'white');
  lineArt('laptop',65,234,35,chosen?accent:muted);
  text('Windows laptop',102,220,21,ui,700,'left','Arial',259,-.48);
  dot(108,249,5,'#0A9562');text('Online',122,249,17,'#096B4B',700,'left');
  if(chosen)group(407,234,pop(t,53.35,53.62),0,()=>{dot(0,0,14,accent);check(0,0,17)});
  else dot(407,234,13,null,'#87869C',2);
  text('1 online',27,302,17,'#096B4B',700,'left','Arial',173);
  text('Search again',432,302,17,accent,700,'right','Arial',199);
  title('What to send',25,491,31,ui,'left',255);linkAction(432,491,111);
  if(!chosen)copy('Select a device first.',25,528,17,muted,'left',410);
  alpha(chosen?1:.57,()=>{
    ['Files','Text','Media','Folders'].forEach((kind,i)=>sendCard(25+i%2*212,551+131*Math.floor(i/2),198,118,kind))
  });
  syncRow(25,815,410);
  focus(t,51.69,54.9,19,190,422,89,23);
  pulse(407,234,t,53.35,42);
  focus(t,55,57.6,19,676,210,130,26);
  pulse(188,768,t,57.45,46)
}
function photoPicker(t){
  const chosen=t>=59.4;
  box(0,0,460,920,0,'#FAF9FF');
  line(23,78,40,95,ui,2.8);line(40,78,23,95,ui,2.8);
  box(92,60,135,49,26,'#E2DEFA');
  text('Photos',159,85,19,ui,700,'center','Arial',116);
  copy('Albums',304,85,19,muted,'center',125);icon('search',417,85,24,ui);
  text('Today',19,146,21,ui);
  const palettes=[['#91CAD7','#F8C96C','#4D8F98','#2D5C6B'],['#FFB07C','#FFF5CF','#BA5670','#713E67'],['#BBCEDC','#FFF6AE','#7589A3','#585880'],['#DDD6FD','#EDAA74','#8C82C0','#554BA8'],['#ADE2CE','#FFF8D3','#408E7E','#23645E']];
  for(let i=0;i<9;i++){
    const x=10+i%3*148,y=172+148*Math.floor(i/3);
    clip(x,y,143,143,9,()=>{
      if(i===0)photo(x-24,y,191,143);
      else group(x,y,1,0,()=>{
        const [sky,sun,hill,front]=palettes[(i-1)%5];
        box(0,0,143,143,0,sky);dot(124-12*i,33+5*(i%4),17,sun);
        path('M-4 112 L55 36 L94 97 L132 66 L160 91 V151 H-4Z',hill);
        path('M-3 94 Q56 135 121 99 L160 62 V150 H-3Z',front)
      })
    });
    dot(x+120,y+23,13,chosen&&!i?accent:'#20223954','white',2.5);
    if(chosen&&!i){check(x+120,y+23,15);box(x+1,y+1,141,141,9,null,accent,3)}
  }
  focus(t,57.82,59.72,5,167,153,153,14);
  pulse(78,250,t,59.4,47);
  if(!chosen)return;
  box(0,758,460,175,0,'#F0EEFA');line(0,758,460,758,edge,2);
  text('1 selected',24,816,21,ui,700,'left','Arial',182);
  box(240,784,196,65,34,accent);
  text('Add (1)',338,817,22,'white',700,'center','Arial',170);
  focus(t,59.91,61.48,233,777,210,79,40);pulse(402,819,t,61.32,41)
}
function review(t){
  bar(true);
  title('Review before sending',25,154,33,ui,'left',410);
  box(25,194,225,38,11,tint);lineArt('laptop',46,213,22);
  text('To Windows laptop',64,214,17,accent,700,'left','Arial',177);
  text('Change devices',434,215,17,accent,700,'right','Arial',173,-.35);
  icon('sheet',37,273,21);
  text('IMG_718.jpg · 3.2 MB',59,274,18,ui,700,'left','Arial',219,-.2);
  text('Edit files',433,274,18,accent,700,'right','Arial',145);
  const checking=t<62.46;
  card(25,310,410,checking?87:84);
  if(checking){
    text('Checking IMG_718.jpg · 1 of 1',44,340,19,ui,700,'left','Arial',367);
    box(44,366,372,7,4,edge);
    box(44,366,372*ease(t,61.5,62.41),7,4,accent);
    wrap('Comparing file details and contents. No files have been sent.',26,441,17,403)
  }else{
    box(40,328,48,48,12,tint);icon('plus',64,352,21);
    text('1 new file',100,340,19,ui,700,'left','Arial',178);
    copy('IMG_718.jpg',100,366,17,muted);
    text('3.2 MB',396,352,18,ui,700,'right');
    path('M411 346 l6 6 -6 6',null,muted,2);
    icon('link',41,439,18);text('Share by link',61,440,17,accent)
  }
  box(0,774,460,105,0,'white',edge,1.5);
  if(!checking)text('3.2 MB to send',230,794,17,ui,700,'center');
  button(24,814,148,51,'Cancel',false,18);
  button(184,814,252,51,checking?'Checking…':'Send 1 new file',!checking,18,checking?'':'send');
  focus(t,61.67,63.98,17,183,426,checking?299:222,23);
  focus(t,64.2,66,178,808,264,63,20);pulse(410,840,t,65.85,33)
}
function progress(t,pc){
  const u=ease(t,66,68.25),percent=Math.floor(100*u)+'%',w=pc?388:410,signal=pc?'#372D8D':accent;
  if(pc){
    pcTitle();title(receivingTitle,34,114,35,ui,'left',359);
    copy('1 file',35,154,18,muted)
  }else{
    bar();title('Sending',25,155,37,ui);
    copy('IMG_718.jpg · 1 file · 1 device',26,196,18,muted,'left',405)
  }
  group(pc?34:25,pc?187:225,1,0,()=>{
    shadow(6,3,()=>box(0,0,w,164,23,tint),'#24233E0C');
    box(15,29,46,46,14,'white');
    group(38,52,1,pc?PI/2:-PI/2,()=>icon('next',0,0,22,signal));
    text(pc?'From Pixel 8':'To Windows laptop',75,31,21,ui,700,'left','Arial',w-166);
    const amount=(3.2*u).toFixed(1).replace('.',english?'.':',');
    copy(local(amount+' MB of 3.2 MB',amount+' МБ из 3,2 МБ',amount+' MB od 3,2 MB'),75,58,16,ui);
    copy(local('1.4 MB/s','1,4 МБ/с','1,4 MB/s'),75,81,16,ui);
    text(percent,w-17,51,29,signal,700,'right');
    box(19,106,w-38,10,5,'#CCC5F3');if(u>0)box(19,106,(w-38)*u,10,5,signal);
    text(pc?'0 of 1 saved':'0 of 1 sent',19,137,15,ui,700,'left','Arial',161);
    copy('Less than a minute left',w-19,137,15,ui,'right',w-206)
  });
  group(pc?449:25,pc?200:421,1,0,()=>{
    text(pc?'Receiving now · 1':'Sending now · 1',0,0,19,ui);
    const width=pc?377:w;
    box(0,25,width,68,15,'white',edge,1.5);
    clip(0,25,width,68,15,()=>{
      box(0,25,width*u,68,0,'#E9E6F8');
      line(width*u,25,width*u,93,signal,1.1)
    });
    clip(14,39,44,40,7,()=>photo(9,38,55,41));
    text('IMG_718.jpg',72,49,19,ui);copy('3.2 MB',72,73,16,muted);
    text(percent,width-15,60,19,signal,700,'right')
  });
  const y=pc?496:814,x=pc?365:25;
  box(0,y-15,pc?860:460,80,0,'white',edge,1.3);
  box(x,y,pc?253:210,52,14,'#FDEBEC');
  const str=pc?'Stop receiving':'Stop sending',mid=x+(pc?126:105);
  const tw=text(str,mid+14,y+27,17,'#BF3440',700,'center','Arial',pc?199:158);
  box(mid-tw/2-15,y+20,13,13,3,null,'#BF3440',1.7);
  button(pc?631:247,y,pc?195:188,52,'Hide',false,17,'hide')
}
// The phone has its own 460 × 920 coordinate space.
function phoneScreen(t){
  if(t<21.85){
    box(0,0,460,920,0,gradient(0,0,460,800,'#2C244E','#6C58B7','#FAB078'));
    dot(415,538,281,'#EEA477');dot(-121,890,464,'#372E69');
    dot(82,483,95,'#FBCE80');path('M-21 646 Q171 400 482 681 V950 H-21Z','#58429A');
    text('9:41',230,196,98,'white',400,'center','Helvetica Neue');
    mark(230,401,99);text('File Syncer',230,482,25,'white',700,'center');
    pulse(264,429,t,21.75,50)
  }else if(t<42.5){phoneSetup(t)}
  else if(t<51.5){phoneJoin(t)}
  else if(t<57.6){homePhone(t)}
  else if(t<61.5){photoPicker(t)}
  else if(t<66){review(t)}
  else{progress(t,false)}
}
export function phone(x,y,s,t,rot=0){
  group(x,y,s,rot,()=>{
    c.translate(-230,-460);
    box(461,180,21,86,7,'#302A42');box(461,299,21,125,7,'#302A42');
    shadow(36,18,()=>box(-17,-17,494,954,63,'#171529','#4F4866',4));
    clip(0,0,460,920,49,()=>{
      box(0,0,460,920,0,bg);
      phoneScreen(t);
      const col=t<21.85?'white':ui;
      text('9:41',36,28,18,col);dot(230,23,9,'#16141F');
      wifi(376,27,19,col);box(399,22,22,11,3,col);box(422,25,2,5,1,col);
      box(175,900,110,5,3,col)
    })
  })
}

function pcTitle(home=false,settings=false,help=false){
  box(0,0,860,69,0,bg);line(0,69,860,69,edge,1.5);
  if(settings)headerIcon(42,34,'back');else mark(40,34,35);
  text(settings?'Settings':'File Syncer',settings?86:71,35,23,ui,700,'left','Arial',224,-.6);
  if(help)headerIcon(651,34,'help');
  if(home){
    headerIcon(316,34,'moon');
    for(const [x,w,glyph,label] of [[352,158,'activity','Activity'],[522,151,'gear','Settings']]){
      card(x,12,w,44,13);
      const tw=text(label,x+w/2+14,35,17,accent,700,'center','Arial',w-50,-.3);
      icon(glyph,x+w/2-tw/2-11,34,20)
    }
  }
  line(710,34,725,34,muted,2);box(762,27,14,14,0,null,muted,2);
  line(817,27,831,41,muted,2);line(817,41,831,27,muted,2)
}
function settings(){
  pcTitle(false,true,true);
  box(77,89,706,57,16,edge);card(81,93,231,49,12);
  for(const [i,n] of ['Devices','Receiving','App'].entries()){
    text(n,196+i*233,119,19,i?muted:accent,700,'center','Arial',216)
  }
  title('Connect your devices',77,182,24,ui,'left',700);
  for(let i=0;i<2;i++){
    const x=77+i*359;
    box(x,210,347,182,20,tint,'#DAD5FF',1.4);
    codeDiagram(x+173,248,!!i,.79);
    text(i?'Join my devices':'Add another device',x+173,311,22,accent,700,'center','Arial',318,-.4);
    wrap(i?'Get a code from your other device. Enter it here.':'Show a code here. Type it on the new device.',x+173,352,17,309,true)
  }
  card(77,412,706,83,17);
  text('Missing a device?',99,439,18,ui,700,'left','Arial',373);
  copy('Check both devices on the same Wi-Fi.',99,467,16,muted,'left',394);
  box(512,428,248,51,15,tint);wifi(539,454,19,accent);
  text('Check connection',563,454,17,accent,700,'left','Arial',184);
  lineArt('laptop',113,544,45);
  copy('This PC',157,526,15,muted);title('Windows laptop',157,550,26,ui,'left',352);
  text('Rename',773,541,17,accent,700,'right','Arial',182)
}
function pcPair(t){
  pcTitle(false,true);
  title('Add another device',140,109,32,ui,'left',594);
  rows(paragraphs.code,140,155,20,25,580);
  codeDiagram(430,225,false,.9);
  box(140,287,580,109,22,tint);
  text('483 920',430,329,51,accent,700,'center','Arial',477,6);
  text('Expires in 4:'+String(59-Math.floor(t-37.6)),430,374,18,muted,700,'center');
  wrap('Keep this screen open and use the same Wi-Fi on both devices.',140,430,17,580);
  copy('Waiting for the new device…',140,473,18,muted);
  box(140,501,580,49,15,tint);
  text('Cancel',430,526,18,accent,700,'center')
}
function pcApp(t){
  if(t<31.8){
    pcTitle();
    connectionSymbol(73,211,1.06);
    title('Connect your devices',36,295,33,ui,'left',363);
    rows(paragraphs.pc,36,338,18,26,357);
    option(421,177,407,100,true,true);
    option(421,291,407,100,false,true);
    watch(624,431);
    focus(t,28.7,31.8,414,170,421,114,26,860,570)
  }else if(t<34.5){
    box(0,0,860,570,0,gradient(800,130,610,576,'#F9F9FC','#F5F5F9','#EDEDF6'));
    box(0,0,376,570,0,'#EDEDF6');
    pcTitle(true);
    title('Send to',34,128,32,ui,'left',318);
    title('What to send',402,128,30,ui,'left',274);
    linkAction(826,128,114);
    line(376,70,376,570,edge,1.5);
    if(t<33.4){
      const w=text('Searching',179,210,19,muted,700,'center','Arial',276);
      for(let i=0;i<3;i++)dot(187+w/2+i*7,211,2.3,muted)
    }else{
      text('No devices yet',188,200,20,ui,700,'center','Arial',304);
      box(34,231,308,52,14,'white',edge,1.4);icon('plus',61,257,19);
      text('Add another device',198,258,17,accent,700,'center','Arial',233)
    }
    syncRow(34,320,308);
    alpha(.57,()=>['Recent','Files','Text','Folders'].forEach((kind,i)=>sendCard(402+i*109,174,97,98,kind)));
    c.save();c.setLineDash([5,6]);box(402,296,424,237,21,'#FFFFFF80','#A394F8',1.7);c.restore();
    icon('save',614,391,33);
    wrap('Or drag files and folders into this window',614,441,18,398,true);
    focus(t,32,34.5,516,6,163,56,19,860,570)
  }else if(t<37.6){
    settings();focus(t,34.67,37.6,70,203,361,196,24,860,570)
  }else{pcPair(t);return}
  const u=ease(t,30.63,31.53),v=ease(t,33.27,34.21),w=ease(t,36.16,37.3);
  const x=lerp(lerp(lerp(352,784,u),625,v),378,w),y=lerp(lerp(lerp(542,251,u),43,v),274,w);
  const a=t<31.8?31.65:t<34.5?34.35:37.48;
  pulse(x,y,t,a,42);pointer(x,y,1.03-.18*Math.max(0,1-Math.abs(t-a)/.14))
}
function explorer(t){
  box(0,0,860,570,0,'#EDF0F5');
  box(11,12,305,56,13,'white');box(0,56,860,519,0,'white');
  icon('folder',46,37,28,'#CE8D11');text('File Syncer',74,39,22,ui);
  icon('back',40,102,25,muted);icon('next',98,102,25,muted);
  box(147,75,667,54,11,'#F1F3F7');
  text('Downloads',174,103,25,ui);text('›',335,100,35,muted);text('File Syncer',371,103,25,ui);
  line(0,154,860,154,edge,1.5);line(206,154,206,570,edge,1.5);
  for(const [i,n] of ['Desktop','Downloads','Pictures'].entries()){
    const y=215+i*56;icon(['pc','save','picture'][i],41,y,25,accent);copy(n,69,y,21,ui,'left',127)
  }
  box(254,195,329,303,10,'#E5F2FF','#A2CBED',2);
  photo(272,212,293,219);text('IMG_718.jpg',419,466,24,ui,400,'center');
  focus(t,68.42,70.79,148,75,595,54,12,860,570);
  const u=ease(t,69.36,70.64);
  if(t<70.89){pulse(530,396,t,70.75,48);pointer(703-173*u,507-111*u,1.1)}
  if(t>=70.86){
    const z=out(t,70.86,71.2);
    alpha(z,()=>box(0,0,860,570,0,'#18172B'));
    const w=lerp(293,760,z);
    photo(lerp(272,50,z),lerp(212,0,z),w,w*.75)
  }
}
export function laptop(x,y,s,t){
  group(x,y,s,0,()=>{
    oval(0,319,521,24,'#1C123426');
    box(-456,-313,912,630,32,'#1C1B2D','#55556C',5);dot(0,-298,4,'#555171');
    clip(-430,-285,860,570,7,()=>{
      c.translate(-430,-285);box(0,0,860,570,0,bg);
      if(t<66)pcApp(t);
      else if(t>=68.25)explorer(t);
      else progress(t,true)
    });
    path('M-517 308 H517 V315 Q507 342 459 342 H-459 Q-507 342 -517 315Z',gradient(0,308,0,342,'#E9ECF6','#9999B2','#514F65'));
    path('M-78 308 H78 Q76 322 62 322 H-62 Q-76 322 -78 308','#7E7E9C')
  })
}
