// Each step has one steady layout. Orange marks the control to use next.
// Timing is in seconds from the first frame, including pauses before cuts.
import { c,W,H,ink,accent,violet,light,paper,butter,peach,green,ui,muted,edge,box,line,oval,dot,clip,path,group,
  gradient,alpha,shadow,sin,PI,lerp,ease,out,pop,text,title,copy,mark,sparkle,logoTag,wifi,pulse,pointer,check } from './draw.mjs';
import { intro,front,photo,cat } from './studio.mjs';
import { phone,laptop,icon } from './devices.mjs';
import { steps, chapters } from './chapters.mjs';
import {stepNumber,translate,english,paragraphs} from './locale.mjs';

const orange='#EF7940',softGreen='#E0F3EB',softInk='#59556C';
const boardX=658,top=112,center=1129;
const tasks=[
  [
    [13,'Run the EXE on Windows.','On GitHub, find Download in','the File Syncer README.'],
    [17.25,'Open the APK on Android.','Use the Android download link','on your phone.'],
    [20.55,'Open File Syncer.','On your Android phone.']
  ],
  [
    [25.5,'Choose one device.','You can start with your phone','or your computer.'],
    [31.8,'Open Settings.','Click the gear at the top right.'],
    [34.5,'Click “Add another device”.','Find it on the Devices tab.']
  ],
  [
    [39.5,'Join from your phone.',...paragraphs.joinPrompt],
    [42.5,'Enter the six digits.','Use the code shown on','your first device.'],
    [46.08,'Tap “Join devices”.','Keep the code window open.']
  ],
  [
    [51.5,'Select your PC.','Under “Send to”, tap your PC.','Look for the checkmark.'],
    [55,'Tap Media.','This opens your photos and videos.'],
    [57.6,'Choose your photo.','Tap the photo, then “Add (1)”.']
  ],
  [
    [61.5,'Review the photo.','File Syncer checks for duplicates','before sending.'],
    [64,'Tap “Send 1 new file”.','Look at the bottom of the screen.'],
    [68.25,'Open the photo on your PC.','The default folder is','Downloads  ›  File Syncer.']
  ]
];

function header(step){
  box(0,0,W,top,0,'#FFFFFE');logoTag(61,55,47);
  line(320,32,320,79,'#DDDCE6',2);
  const xs=english?[386,580,845,1116,1400]:[375,606,852,1116,1400];
  steps.forEach(({short},i)=>{
    const x=xs[i],done=i<step,now=i===step;
    const color=now?accent:done?green:'#77748A';
    dot(x,55,22,done?softGreen:now?accent:'#F0EFF5');
    if(done)check(x,55,21,green);
    else text(String(i+1),x,56,23,now?'white':color,700,'center');
    const width=text(short,x+37,57,26,now?ink:color,700,'left','Arial',english?204:[117,134,153,171,126][i],-.45);
    if(i<4)line(x+width+57,55,xs[i+1]-44,55,done?'#9BD6C0':'#DCD8E9',2.4);
    if(now)box(x-27,103,width+77,7,3.5,accent)
  });
  line(0,top-1,W,top-1,'#DDD9E8',2)
}

function stepBoard(t,step){
  box(0,0,W,H,0,paper);
  box(boardX,top,W-boardX,H-top,0,gradient(boardX,top,1510,H,'#F0EEFF','#E0DBFA'));
  const {start}=steps[step],name=translate(steps[step].name);
  const appear=out(t,start,start+.31);
  const y=211;
  group(66,y+10*(1-appear),1,0,()=>{
    text(stepNumber(step+1),0,0,28,accent,700,'left','Arial',english?260:196,2);
    line(210,0,261,0,'#D3CBE8',2.5);
    copy(step<3?'One-time setup':'Each transfer',283,1,27,softInk,'left',272);
    if(step===1||step===2){
      const split=name.lastIndexOf(' ',name.lastIndexOf(' ')-1);
      title(name.slice(0,split),-3,62,56,ink,'left',555);
      title(name.slice(split+1),-3,117,56,ink,'left',555)
    }else title(name,-4,79,66,ink,'left',558)
  });
  line(66,364,boardX-65,364,'#DFD9D0',2);
  const list=tasks[step];
  const active=list.findLastIndex(([a])=>t>=a);
  for(let i=0;i<list.length;i++){
    let [from,label,...hint]=list[i];
    const y=441+i*142;
    const isNow=i===active;
    const finished=i<active||(i===2&&t>=[25.28,37.78,51.24,61.22,70.98][step]);
    if(step===0&&i===0&&t>=15.44)hint=['Allow network access on your','home Wi-Fi if prompted.'];
    if(step===0&&i===2&&t>=21.85){label='Allow notifications.';hint=['If Android asks, tap “Allow”.']}
    if(step===1&&i===0&&t>=28.5)hint=['On this device only, choose','“Set up my first device”.'];
    if(step===1&&i===2&&t>=37.6)hint=['Leave the code window open.'];
    if(step===2&&i===2&&t>=48.67){label='Tap Done.';hint=['On both devices.']}
    if(step===4&&i===1&&t>=66){label='Sending over Wi-Fi…';hint=[]}
    if(step===4&&i===1&&t>=68.25)label='Photo sent.';
    if(i<2)line(90,y+31,90,y+111,finished?'#A2D3C2':'#DFDAD1',2.2);
    if(finished){
      dot(90,y,21,softGreen);check(90,y,21,green)
    }else if(isNow){
      dot(90,y,25,accent);icon('next',90,y,26,'white')
    }else dot(90,y,16,null,'#BAB6C4',2.6);
    const color=finished?green:isNow?ink:'#827F90';
    text(label,138,y+1,isNow?37:32,color,700,'left','Arial',468,-.75);
    if(isNow){
      alpha(out(t,from,from+.22),()=>{
        hint.forEach((str,j)=>copy(str,138,y+51+36*j,29,softInk,'left',463))
      })
    }
  }
}

// Show one Wi-Fi name in both system panels. No credentials are shown.
function connection(t,at,desktop){
  const joined=t>=at;
  const glow=out(t,at,at+.45),color=joined?green:accent;
  const w=desktop?446:215;
  wifi(0,-67,desktop?67:52,color);
  text('Home Wi-Fi',0,-2,desktop?40:30,ui,700,'center','Arial',w-10,-.8);
  copy(joined?'Connected':'Connecting…',0,45,desktop?30:24,color,'center',w-10);
  if(joined)group(0,desktop?106:100,.65+.35*glow,0,()=>{
    dot(0,0,22,green);check(0,0,23)
  })
}
function network(t){
  box(0,0,W,H,0,paper);
  text('BEFORE YOU START',800,89,27,accent,700,'center','Arial',560,3);
  title('Use the same Wi-Fi network.',800,181,74,ink,'center',1440);
  copy('Connect your Android phone and Windows PC to the same router.',800,265,35,softInk,'center',1410);
  const y=551;
  for(const [direction,at] of [[-1,9.04],[1,10.45]]){
    const start=direction===-1?630:841,end=direction===-1?436:975;
    const u=ease(t,at-1.18,at);
    c.save();c.setLineDash([6,14]);line(start,y,end,y,'#CDC7E7',6);
    if(u>0)line(start,y,lerp(start,end,u),y,green,6);
    c.restore();
    if(u>0&&u<1)dot(lerp(start,end,u),y,8,green)
  }
  // A pair of antennas and status lights make the shared router easy to pick out.
  group(736,y,1,0,()=>{
    wifi(0,-95,102,accent);
    for(const i of [-1,1])line(75*i,4,103*i,-101,'#312F4C',13);
    shadow(16,11,()=>box(-119,-25,238,81,19,'#24223F'));
    box(-119,-25,238,61,19,'#4D4694');
    for(let i=0;i<3;i++)dot(-80+24*i,6,6,t>=[6.8,9.04,10.45][i]?'#8FF1B8':'#9995C7');
    for(let i=0;i<4;i++)line(44+12*i,-2,44+12*i,14,'#B2AAEA',3);
    copy('Home router',0,106,27,muted,'center')
  });
  group(304,y,1,0,()=>{
    shadow(28,12,()=>box(-122,-209,244,418,32,'#1C1A2A'));
    box(-112,-199,224,398,24,'white');dot(0,-185,6,ink);
    line(-36,181,36,181,ink,4);connection(t,9.04,false)
  });
  group(1234,y,1,0,()=>{
    shadow(22,14,()=>box(-251,-168,502,330,17,'#232238'));
    box(-236,-154,472,300,7,'white');dot(0,-161,3,'#78748D');
    path('M-280 155 H280 Q277 183 238 183 H-238 Q-277 183 -280 155Z',gradient(0,156,0,183,'#D1D1E5','#64637F'));
    connection(t,10.45,true)
  });
  title('Android phone',304,817,35,ink,'center');title('Windows PC',1234,817,35,ink,'center');
  alpha(ease(t,10.55,10.96),()=>{
    box(589,737,294,64,32,softGreen);check(628,769,24,green);
    text('Both connected',756,771,26,green,700,'center','Arial',223)
  })
}

function downloads(t){
  const android=t>=17.25;
  group(center,500,1,0,()=>{
    shadow(32,17,()=>box(-421,-264,842,528,27,'white'));
    box(-421,-264,842,88,27,'#28273F');box(-421,-220,842,44,0,'#28273F');
    for(const [i,color] of [peach,butter,'#84D6B3'].entries())dot(-388+22*i,-220,7,color);
    box(-312,-245,706,50,13,'#FFFFFF1C');
    copy('github.com/Amsterdamys/file-syncer#download',43,-219,29,'white','center',664);
    title('Download',-368,-112,46);
    for(const [i,a] of [15.4,19.25].entries()){
      const y=1+i*133,active=Number(android)===i,done=t>=a;
      group(-372,y,1,0,()=>{
        box(0,-54,744,114,19,done?'#EFF9F3':active?'#F6F5FD':'#FAFAFC',
            done?'#98D4B6':active?orange:'#E1E0EA',active?4:1.8);
        box(18,-32,72,72,18,done?'#D9F1E6':light);
        icon(i?'phone':'pc',54,4,42,done?green:accent);
        text(i?'Android':'Windows',112,-16,23,muted);
        text(i?'FileSyncer-android.apk':'FileSyncer-windows-setup.exe',112,24,31,active?accent:muted,700,'left','Arial',529,-.6);
        if(done){dot(688,4,23,green);check(688,4,27)}else icon('save',688,4,33);
        pulse(688,4,t,a,40);
        if(done)box(16,55,712*out(t,a,a+.61),5,2.5,green)
      })
    }
    const u=ease(t,14.2,15.27);
    alpha(ease(t,14,14.32)*(1-ease(t,15.48,15.82)),()=>pointer(166+154*u,112-101*u,1.11))
  })
}


// Keep one clear device on screen and crop unused phone space. The review
// page moves down to the actual Send button after the details have been read.
function install(t){
  if(t<20.55){downloads(t);return}
  phone(center,702,1.17,t);
  group(center+30-1181,702-1.17*46-488,1,0,()=>hand(t))
}
// The two devices are alternatives. Move in on the PC only after
// showing that the phone could have created the same group.
function firstDevice(t){
  if(t>=28.5){laptop(center,499,.905,t);return}
  const pick=ease(t,26.68,26.96),zoom=ease(t,28.1,28.5);
  function wallpaper(x,y,w,h,r){
    clip(x,y,w,h,r,()=>{
      box(x,y,w,h,0,gradient(x,y,x+.4*w,y+h,'#382880','#8861D7','#FFD2AD'));
      dot(x+w*.83,y+h*.69,h*.21,'#FFD388');
      oval(x+w*.19,y+h*1.12,w*.97,h*.48,'#F89E7A',.11);
      oval(x+w*.89,y+h*1.12,w*.82,h*.4,'#5A46AE',-.19);
      oval(x+w*.18,y+h*1.12,w*.72,h*.3,'#392780',.19);
      mark(x+w/2,y+h*.44,w>300?183:86)
    })
  }
  alpha((1-zoom)*(1-.27*pick),()=>{
    group(838,464,1,0,()=>{
      shadow(21,14,()=>box(-113,-207,226,414,34,'#201D36','#514D6B',3));
      wallpaper(-103,-197,206,394,25);
      dot(0,-183,6,'#1C1833');line(-34,181,34,181,'white',4)
    });
    title('Phone',838,725,40,ink,'center');
    dot(1027,482,37,'#FFFEFF');
    text('or',1027,482,32,accent,700,'center')
  });
  const x=lerp(1330,center,zoom);
  group(x,lerp(503,499,zoom),lerp(.478,.905,zoom),0,()=>{
    shadow(30,18,()=>box(-456,-313,912,630,32,'#1C1B2D','#55556C',5));
    wallpaper(-430,-285,860,570,7);
    dot(0,-298,4,'#666280');
    path('M-517 308 H517 V315 Q507 342 459 342 H-459 Q-507 342 -517 315Z',gradient(0,308,0,342,'#E9ECF6','#9999B2','#514F65'));
    path('M-78 308 H78 Q76 322 62 322 H-62 Q-76 322 -78 308','#7E7E9C')
  });
  alpha(1-zoom,()=>title('PC',1330,725,40,ink,'center'));
  alpha(pick*(1-zoom),()=>{
    const y=274+11*(1-pick);
    box(1129,y-33,402,66,33,'#FFFFFF');
    dot(1171,y,19,green);check(1171,y,22);
    text('We’ll start on the PC',1355,y+1,28,ink,700,'center','Arial',316,-.4)
  });
  if(zoom>0)alpha(zoom,()=>laptop(x,lerp(503,499,zoom),lerp(.478,.905,zoom),t))
}
function pair(t){
  if(t<42.5){
    phone(center,702,1.17,t);
    return
  }
  // The six digits remain visible on the PC while they are typed on Android.
  const done=t>=48.67;
  const x=1337,phoneScale=.768;
  phone(x,507,phoneScale,t);
  group(892,495,1,0,()=>{
    icon('pc',-109,-147,40);
    text('Windows PC',-75,-145,26,ink);
    shadow(22,9,()=>box(-194,-99,388,198,21,'white'));
    if(!done){
      copy('Add another device',0,-51,27,muted,'center',356);
      text('483 920',0,20,66,accent,700,'center','Arial',333,4);
      const digits=Math.min(6,Math.floor((t-44)/.35)+1);
      if(digits>0&&digits<7)alpha(1-ease(t,45.96,46.39),()=>{
        const left=[-130,-89,-48,14,55,96][digits-1];
        box(left,62,34,5,2.5,orange)
      });
      copy('Example code',0,150,26,softInk,'center')
    }else{
      dot(-116,-37,16,green);check(-116,-37,19);
      text('Added: Pixel 8',-84,-36,28,green,700,'left','Arial',261);
      box(-66,9,132,62,12,accent);
      text('Done',0,41,26,'white',700,'center');
      const u=ease(t,50.1,51);
      pointer(118-80*u,118-68*u);
      pulse(38,50,t,51.1,42)
    }
  })
}
function choose(t){
  // Pull back from the chosen PC to show Media in the full four-card grid.
  // Keep the photo and the system picker's bottom confirmation in view.
  const reveal=ease(t,54.25,55.06);
  phone(center,lerp(673,507,reveal),lerp(1.109,.768,reveal),t)
}
function send(t){
  if(t<66){
    const reveal=ease(t,63.8,64.39);
    // Frame the complete file row above Send and leave the caption inset clear.
    phone(center,lerp(673,330,reveal),lerp(1.109,1.035,reveal),t)
  }else if(t<68.25){
    const u=ease(t,66,68.25);
    wifi(1129,178,52,accent);
    c.save();c.setLineDash([6,12]);c.lineDashOffset=-t*47;
    path('M845 417 Q1100 135 1342 419',null,accent,4);
    c.restore();
    phone(815,516,.525,t);
    laptop(1297,517,.546,t);
    const s=out(t,66,66.31)*(1-ease(t,67.95,68.25));
    if(s>0)group(lerp(845,1342,u),417-141*sin(PI*u),.263*s,-.09+.18*u,()=>{
      shadow(14,7,()=>box(-318,-244,636,488,13,'white'));photo(-300,-225,600,450)
    })
  }else{
    laptop(center,499,.905,t)
  }
}
function recap(t){
  box(0,0,W,H,0,gradient(60,786,1458,95,'#372A8C','#5441BB','#7756DB'));
  logoTag(98,114,66,'white');
  copy('Next time on the same Wi-Fi',98,296,49,'#F1EDFF','left',1195);
  title('Repeat steps 4 and 5.',91,411,105,'white','left',1175);
  copy('Select your PC, tap Media and send.',98,554,49,'#FFEBAB','left',1117);
  copy('github.com/Amsterdamys/file-syncer',99,750,34,'#EEE9FF');
  const k=pop(t,72,72.66);
  cat(1394,1295-340*k,.91,t,-.2);
  sparkle(1311,314,39+5*sin(4*t),butter,.13);sparkle(1370,256,23,peach)
}
const screens=[install,firstDevice,pair,choose,send];
export function frame(t){
  if(t<3.56)return intro(t);
  if(t<chapters[1].start)return front(t);
  if(t<steps[0].start)return network(t);
  if(t>=chapters.at(-1).start)return recap(t);

  const step=steps.findLastIndex(({start})=>t>=start);
  stepBoard(t,step);
  clip(boardX,top,W-boardX,H-top,0,()=>screens[step](t));
  header(step)
}

// The right hand reaches in from the lower right and taps the launcher.
function hand(t){
  const a=out(t,21.06,21.74)*(1-ease(t,21.79,22.27));
  if(!a)return;
  group(1181+508*(1-a),488+405*(1-a)+8*sin(PI*a),1.06-.06*a,.03+.18*(1-a),()=>{
    shadow(15,13,()=>{
      path('M332 393 Q284 334 220 294 C185 274 93 252 31 200 Q-4 171 11 151 Q24 130 68 149 L124 167 L-7 22 C-32 -13 0 -51 37 -18 L167 85 Q159 32 212 45 L247 64 Q254 34 298 58 L334 80 Q358 66 394 112 Q441 169 444 226 L553 298Z','#BA6445')
    });
    path('M343 380 Q270 301 222 284 Q82 242 29 194 C-6 166 11 134 52 150 L156 191 L-3 17 C-29 -10 3 -49 35 -17 L170 86 Q161 30 212 45 L247 64 Q253 36 298 58 L334 80 Q356 68 390 108 Q433 162 438 218 L553 298Z','#EE9663');
    path('M0 1 Q8 -19 27 -5 L43 8 Q52 19 39 33 Q29 42 16 27Z','#FFCC9C');
    path('M168 79 L233 139 M247 62 L297 119 M334 80 L365 112 M138 174 L172 207',null,'#BC6843',6);
    path('M339 386 L489 239 L686 433 L502 634Z','#5741BD');
    path('M311 388 L486 216 L534 263 L356 437Z','#9376ED');
  })
}
