// Illustrations of the released File Syncer 2.0 controls, with simplified system chrome.
import { c,W,H,ink,accent,violet,light,paper,butter,peach,green,bg,ui,muted,edge,box,line,oval,dot,clip,path,group,
  gradient,alpha,shadow,cos,sin,PI,phase,lerp,ease,out,pop,text,title,copy,mark,sparkle,logoTag,wifi,pulse,pointer,check } from './draw.mjs';
import { photo } from './studio.mjs';
import { local,english,permissionTitle,paragraphs } from './locale.mjs';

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
function button(x,y,w,h,label,filled=false,size=22,glyph=''){
  box(x,y,w,h,12,filled?(typeof filled==='string'?filled:accent):'white',filled?null:edge,1.7);
  const color=filled?'white':ui;
  const tw=text(label,x+w/2+(glyph?size*.72:0),y+h/2+1,size,color,700,'center','Arial',w-(glyph?size*2.3:16),-.45);
  if(glyph)icon(glyph,x+w/2-tw/2-size*.41,y+h/2,size*1.04,color)
}
function outcome(x,y,s){dot(x,y,13,green);check(x,y,15);text('Added: Pixel 8',x+24,y+1,s,green)}
function spinner(x,y,t){
  group(x,y,1,t*5,()=>{dot(0,0,10,null,edge,3);path('M-10 0 A10 10 0 0 1 10 0',null,accent,3)})
}
function rows(lines,x,y,size,gap,w){lines.forEach((l,i)=>copy(l,x,y+i*gap,size,muted,'left',w))}
function bar(back=false,home=false){
  if(back)icon('back',41,87,24,ui);
  if(home)mark(42,87,31);
  text('File Syncer',back||home?67:28,88,home?25:22,ui);
  if(home){box(379,60,51,51,13,'white',edge,1.5);icon('gear',404,85,24,ui)}
  line(0,128,460,128,edge,1.7)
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
  }else if(t<25.5){
    bar();title(permissionTitle,27,190,40,ui,'left',406);
    box(27,235,85,85,21,light);icon('folder',69,277,38);
    rows(paragraphs.permission,27,english?360:345,english?21:19,english?32:26,404);
    button(27,434,406,68,'Allow file access',true,23,'folder');focus(t,22.04,24.52,21,428,418,80,16);pulse(390,470,t,24.25,44)
  }else if(t<42.5){
    bar();title('Connect your devices',26,196,39,ui,'left',408);
    rows(paragraphs.phone,27,259,english?22:19.5,33,404);
    button(27,375,406,70,'This is my first device',true,23,'plus');
    button(27,462,406,70,'Add to my devices',false,23);
    focus(t,39.66,42.5,20,455,420,84,17);pulse(384,496,t,42.35,47)
  }else if(t<51.5){
    bar(true);title('Add to my devices',26,190,39,ui,'left',410);
    if(t>=48.67){
      outcome(42,260,25);button(27,307,406,70,'Done',true,24);focus(t,48.99,51.38,20,300,420,84,16);pulse(379,343,t,51.1);
      return
    }
    copy('Six-digit code',27,248,20,muted);
    const n=Math.min(6,Math.max(0,1+Math.floor((t-44)/.35 + .00001)));
    const digits='483 920'.slice(0,n+(n>3?1:0));
    box(27,276,406,84,12,'white',accent,3);
    const width=text(digits||'••• •••',47,318,45,digits?ui:muted,700,'left','Arial',360,5);
    if(t<48.12)line(digits?50+width:45,295,digits?50+width:45,339,accent,3);
    rows(paragraphs.enter,27,local(401,385,401),local(21,19,21),local(32,26,32),405);
    if(t<48.24){button(27,473,406,68,'Join',n===6?accent:'#AAA4D5',23);focus(t,46.1,48.24,20,466,420,82,16);pulse(368,508,t,48.12,53)}
    else{spinner(42,488,t);copy('Looking for your other device…',70,488,21,muted)}
    if(t<48.24){
      box(0,603,460,320,0,'#E5E3EF');
      for(let i=0;i<10;i++){
        const v=(i+1)%10,x=(i===9?1:i%3)*149+81,y=654+Math.floor(i/3)*69;
        const k='483920'.indexOf(String(v)),pressed=k!==-1&&t-44-k*.35>=0&&t-44-k*.35<.17;
        box(x-69,y-30,138,60,14,pressed?accent:'white');
        text(String(v),x,y,28,pressed?'white':ui,400,'center')
      }
      icon('back',80,861,28,muted);box(310,831,138,60,32,'#C8BFFF');check(379,861,25,ink)
    }
  }else if(t<57.6){
    bar(false,true);title('Send to',26,188,42,ui);
    copy('1 selected',28,232,21,muted);
    box(26,267,408,94,19,'white',edge,1.6);box(44,288,52,52,13,light);icon('pc',70,314,29);
    text('Windows laptop',111,316,24,ui,700,'left','Arial',250);box(379,298,32,32,9,accent);check(395,314,20);
    for(let i=0;i<2;i++){
      let x=26+212*i;
      box(x,390,196,146,18,'white','#BDB8EA',1.6);
      box(x+17,406,50,50,13,light);icon(i?'chat':'sheet',x+42,431,26);
      icon('next',x+160,426,21,muted);text(i?'Send text':'Send file',x+17,498,25,ui,700,'left','Arial',166,english?0:-.4)
    }
    line(27,819,433,819,edge,1.5);wifi(42,852,22,green);copy('Ready to send and receive.',70,854,19,muted);
    focus(t,51.69,55,20,261,420,106,22);
    focus(t,55,57.6,20,384,208,158,22);
    pulse(176,481,t,57.45)
  }else if(t<61.5){
    // Android's document picker.
    box(0,0,460,920,0,'#F9F8FF');
    for(let i=0;i<3;i++)line(29,74+8*i,52,74+8*i,ui,2.6);
    text('Recent',83,84,29,ui,400);icon('search',405,82,28,ui);
    for(let i=0;i<3;i++){
      let x=25+i*142;
      box(x,136,129,48,24,'#E6E4F6');
      copy(['Images','Videos','Audio'][i],x+64,160,20,ink,'center',115)
    }
    text('Recent files',26,238,23,ui);
    for(let i=0;i<6;i++){
      let x=24+(i%2)*213,y=279+Math.floor(i/2)*194;
      box(x,y,199,177,16,'#EFEDF7');
      clip(x,y,199,131,14,()=>{
        if(i===0)photo(x,y,199,131);
        else group(x,y,1,0,()=>{
          let palettes=[['#91CAD7','#F8C96C','#4D8F98','#2D5C6B'],['#FFB07C','#FFF5CF','#BA5670','#713E67'],['#BBCEDC','#FFF6AE','#7589A3','#585880'],['#DDD6FD','#EDAA74','#8C82C0','#554BA8'],['#ADE2CE','#FFF8D3','#408E7E','#23645E']];
          const [sky,sun,hill,front]=palettes[i-1];
          box(0,0,199,131,0,sky);dot(160-19*i,40+2*i,23,sun);
          path('M-4 112 L66 36 L119 97 L162 66 L209 91 V151 H-4Z',hill);
          path('M-3 94 Q67 135 143 99 L210 62 V141 H-3Z',front)
        })
      });
      copy('IMG_'+(718-i)+'.jpg',x+13,y+154,19,ui)
    }
    focus(t,57.82,61.5,18,273,211,189,19);
    pulse(125,353,t,61.1,58);
    if(t>=61.1){dot(191,307,17,green);check(191,307,20)}
  }else{
    const sent=t>=68.25,review=t<66;
    title(review?'Review files':sent?'Files sent':'Sending files',23,108,43,ui,'left',417);
    copy('1 file · 3.2 MB',25,155,22,muted);
    text('Recipient',25,228,25,ui);
    box(24,262,412,review?69:105,15,'white',edge,1.6);icon('pc',58,296,27,muted);
    text('Windows laptop',88,296,22,ui,700,'left','Arial',review?315:240);
    if(!review){
      let u=ease(t,66,68.25);
      text(sent?'Delivered':Math.floor(u*100)+'%',416,296,19,sent?green:accent,700,'right');
      box(44,335,370,7,3.5,edge);
      if(u>0)box(44,335,370*u,7,3.5,sent?green:accent)
    }
    text('Files',25,418,25,ui);box(24,454,412,96,16,'white',edge,1.6);
    box(41,477,51,51,13,'#E1F0E9');icon('picture',67,502,26,green);
    text('IMG_718.jpg',112,488,23,ui);copy('3.2 MB',112,521,19,muted);
    if(review)line(387,503,406,503,muted,3);
    if(sent){check(347,503,18,green);text('Sent',413,503,20,green,700,'right')}
    box(0,777,460,145,0,'white',edge,1.4);
    if(sent)button(24,799,412,70,'Close');
    else{
      button(24,799,198,70,review?'Cancel':'Stop sending',false,21);
      button(238,799,198,70,review?'Send':'Hide',review,24,review?'send':'');
      if(review){
        focus(t,61.67,63.98,16,195,428,372,18);
        focus(t,64.2,66,231,792,212,84,15);pulse(405,841,t,65.85,39)
      }
    }
  }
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

function pcTitle(home=false){
  box(0,0,860,62,0,'white');line(0,62,860,62,edge,1.5);
  mark(38,31,28);text('File Syncer',65,33,22,ui);
  if(home){icon('gear',552,32,23,muted);text('Settings',575,34,21,muted,700,'left','Arial',103)}
  line(701,32,716,32,muted,2);box(759,25,14,14,0,null,muted,2);
  line(816,25,830,39,muted,2);line(816,39,830,25,muted,2)
}
function settings(){
  pcTitle();icon('back',46,103,24);text('Back to home',71,104,19,accent);
  title('Settings',33,164,45,ui);
  for(const [i,label] of ['This PC','Receiving','General'].entries()){
    const y=240+i*63;
    if(!i)box(33,y-26,199,52,10,light);
    icon(['pc','save','gear'][i],63,y,23,i?muted:accent);text(label,92,y+1,20,i?muted:accent,700,'left','Arial',133)
  }
  text('This PC',264,237,26,ui);box(264,268,559,270,16,'white',edge,1.6);
  for(const [i,label] of ['Device name','Your devices','Other devices','Key'].entries()){
    const y=306+i*66;
    if(i)line(289,y-33,798,y-33,edge,1.6);
    text(label,286,y-(i?0:13),i?21:16,i?ui:muted);
    if(!i)text('Windows laptop',286,y+11,20,ui);
    const w=local([126,199,96,138],[126,199,184,171],[126,199,136,184])[i];
    button(803-w,y-23,w,46,['Change','Add a device','Join','Start over'][i],false,20,i===1?'plus':'')
  }
}
function pcPair(t){
  settings();
  const s=out(t,37.6,37.88);
  alpha(s,()=>{
    box(0,0,860,570,0,'#11132562');
    group(430,285,.91+.09*s,0,()=>{
      const done=t>=48.67;
      const h=done?279:448;
      c.translate(-326,-h/2);
      shadow(23,7,()=>box(0,0,652,h,25,'white'));
      title('Add a device',40,58,37,ui);
      if(done){
        outcome(54,136,26);button(462,188,148,60,'Done',true,24);
        const p=ease(t,49.97,50.97);pulse(580,227,t,51.1,44);pointer(660-80*p,342-115*p);return
      }
      rows(paragraphs.code,40,117,23,32,572);
      text('483 920',39,220,70,accent,700,'left','Arial',537,6);
      text('Open for 4:'+String(59-Math.floor(t-37.6)),42,286,22,muted);
      spinner(54,341,t);copy('Waiting for the new device…',81,342,23,muted);
      button(477,360,135,56,'Cancel',false,22)
    })
  })
}
function pcApp(t){
  if(t<31.8){
    pcTitle();
    box(65,119,730,385,26,'white',edge,2);box(103,155,74,74,17,light);
    icon('pc',143,187,39);box(112,183,26,33,4,light);icon('phone',125,199,29);
    title('Connect your devices',102,278,43,ui);
    rows(paragraphs.pc,102,334,english?25:22,34,646);
    button(127,406,277,64,'Add to my devices',false,23);
    button(419,406,339,64,'This is my first device',true,23,'plus');
    focus(t,28.7,31.8,411,398,355,80,18,860,570)
  }else if(t<34.5){
    pcTitle(true);
    title('Send to',37,134,38,ui);title('Activity',461,134,38,ui);line(429,105,429,523,edge,2);
    box(36,184,360,136,19,'white',edge,1.8);
    spinner(85,250,t);copy('Searching your Wi-Fi…',113,251,22,muted,'left',265);
    button(36,341,171,75,'Send file',false,21,'sheet');button(221,341,175,75,'Send text',false,21,'chat');
    copy('No transfers yet',465,213,24,muted);
    focus(t,32,34.5,523,7,158,49,11,860,570)
  }else if(t<37.6){
    settings();focus(t,34.67,37.6,597,342,213,60,15,860,570)
  }else {pcPair(t);return}
  const u=ease(t,30.63,31.53),v=ease(t,33.27,34.21),w=ease(t,36.16,37.3);
  const x=lerp(lerp(lerp(352,715,u),653,v),775,w),y=lerp(lerp(lerp(542,453,u),45,v),383,w);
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
      else{
        pcTitle();title('Receiving files',53,147,44,ui);copy('From Pixel 8',55,207,28,muted);
        box(50,264,760,176,19,'white',edge,1.5);icon('picture',105,325,35,green);
        text('IMG_718.jpg',151,326,29,ui);text('3.2 MB',763,326,25,muted,400,'right');
        box(87,384,676,12,6,edge);const u=ease(t,66,68.25);if(u>0)box(87,384,676*u,12,6,accent)
      }
    });
    path('M-517 308 H517 V315 Q507 342 459 342 H-459 Q-507 342 -517 315Z',gradient(0,308,0,342,'#E9ECF6','#9999B2','#514F65'));
    path('M-78 308 H78 Q76 322 62 322 H-62 Q-76 322 -78 308','#7E7E9C')
  })
}
