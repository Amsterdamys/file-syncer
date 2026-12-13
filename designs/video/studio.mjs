// The room, articulated photographer and cat are drawn in layers.
// Reuse the same camera framing for the viewfinder, thumbnail and PC photo.
import { c,W,H,ink,accent,violet,light,paper,butter,peach,box,line,oval,dot,clip,path,group,
  gradient,alpha,shadow,cos,sin,PI,phase,lerp,ease,out,pop,text,title,copy,mark,sparkle,logoTag } from './draw.mjs';

const fur='#F78B3F', stripe='#CC5230', cream='#FFF3D8', brown='#592E35';
function blink(t,at){return 1-.95*Math.max(0,1-Math.abs(t-at)/.108)}
export function cat(x,y,s,t,tilt=0){
  group(x,y,s,0,()=>{
    oval(20,-3,191,19,'#803C3433');
    // Tail flexes from the base down to its tip.
    const a=sin(t*2.6)*.34-.38;
    group(75,-40,1,a,()=>{
      path('M0 0 C132 65 230 -9 202 -117 C194 -149 168 -157 155 -131 C143 -107 179 -59 137 -31 C116 -17 69 -14 6 -50Z',fur);
      path('M206 -86 Q184 -89 159 -75 C162 -98 145 -119 155 -134 C171 -160 198 -149 206 -86',cream);
      path('M205 -65 Q178 -78 157 -56 L146 -41 Q183 -59 200 -44 Z M184 -18 Q175 -40 142 -37 L131 -28 Q156 -27 168 -2 Z',stripe)
    });
    // Seated body, bib and paws.
    path('M-90 -297 C-139 -247 -144 -151 -117 -116 C-153 -59 -129 -9 -82 -6 L101 -6 C174 -12 179 -112 125 -176 Q109 -275 67 -291Z',gradient(-118,-200,104,-28,'#FFB448',fur));
    path('M87 -236 Q113 -220 119 -196 L81 -183 L103 -174 Q81 -161 71 -160 Q83 -183 87 -236 M131 -167 Q140 -158 148 -139 Q113 -149 94 -130 Q95 -158 131 -167 M152 -117 Q160 -104 160 -88 Q140 -107 103 -96 Q112 -116 152 -117',stripe)
    path('M-106 -228 Q-86 -137 -42 -133 Q-50 -108 -35 -95 Q0 -106 45 -158 Q63 -179 73 -266Z',cream);
    path('M-112 -135 Q-99 -56 -109 -31 L-62 -22 L-58 -132 M-23 -134 L-14 -26 L43 -20 L52 -144',fur);
    path('M-110 -57 Q-101 -49 -65 -55 L-61 -9 L-124 -6 Q-148 -11 -139 -29 Q-135 -40 -111 -42Z M-13 -49 Q13 -42 43 -55 L46 -10 Q43 0 -41 -4 Q-57 -8 -47 -27 Q-40 -35 -16 -34Z',cream)
    path('M-111 -83 Q-97 -94 -69 -88 L-69 -76 Q-95 -75 -111 -83 M-17 -91 Q10 -100 45 -105 L44 -89 Q15 -84 -17 -91',stripe);
    path('M83 -30 Q155 -48 119 -122',null,'#C76535',5);
    oval(86,-18,43,17,cream);
    path('M-124 -10 Q-126 -22 -120 -24 M-105 -9 Q-107 -21 -101 -23 M-35 -7 Q-37 -20 -31 -21 M-18 -6 Q-20 -17 -13 -18',null,'#E9AB79',3.8);
    path('M-121 -254 Q-25 -189 104 -250 L97 -223 Q-25 -166 -114 -231Z','#18584F');
    dot(-19,-200,18,'#FFCE55',brown,3);dot(-23,-205,5,'#FFF4B4');
    // The head turns and the ears move independently.
    group(-9,-318+sin(t*2)*2,1,tilt+sin(t*2.4)*.035,()=>{
      for(const sign of [-1,1]) {
        group(90*sign,-44,1,sign*.055*sin(t*6+sign),()=>{
          c.scale(sign,1);
          path('M-57 -20 Q22 -125 39 -111 Q62 -95 48 43 L-36 32Z',fur);
          path('M-19 -30 Q25 -94 32 -83 Q43 -62 33 0Z','#F66D66');
          path('M-10 -22 L5 -46 L8 -26 L27 -38 L26 -10Z',cream);
        });
      }
      path('M-141 4 C-143 -121 100 -136 137 -23 Q143 6 135 22 L151 23 L132 43 L144 49 C103 133 -122 136 -149 56 L-136 51 L-154 32 L-140 31Z',gradient(-117,-86,60,102,'#FFAD45',fur));
      path('M-46 -81 Q-27 -89 -18 -88 L-17 -43 Q-34 -48 -46 -81 M-10 -90 L15 -90 Q5 -42 -4 -35Z M26 -88 L52 -81 Q44 -56 21 -43 Z M-137 -7 Q-113 -6 -95 6 L-141 12 M-137 21 L-95 25 L-129 41 M137 -7 L95 5 L138 12 M135 22 L94 27 L129 41',stripe);
      path('M-119 63 Q-103 29 -43 30 Q-20 28 -11 4 Q-1 -10 6 7 Q17 29 33 29 Q100 23 115 72 Q77 109 -6 111 Q-91 111 -119 63Z',cream);
      for(const sign of [-1,1]){
        const x=61*sign-7;
        oval(x,4,15,21*blink(t,1.34)*blink(t,46.75),ink);
        if(blink(t,1.34)>.43&&blink(t,46.75)>.43)dot(x-4,-3,4.2,'white');
        oval(89*sign,28,16,8,'#FA7054');
        path('M'+(x-13)+' -29 q11 -9 25 -4',null,brown,4);
        for(let n=0;n<3;n++)line(sign*82,47+n*8,sign*(168-n*7),32+n*25,brown,3.3)
      }
      path('M-20 34 Q-6 28 9 34 Q14 40 -5 50 Q-22 43 -20 34Z',brown);
      path('M-5 48 Q-10 70 -31 57 M-5 48 Q-3 69 17 57',null,brown,4.5);
      for(let i of [-1,1]){dot(i*46-6,45,2.5,brown);dot(i*55-6,52,2.5,brown)}
    })
  })
}

function plant(x,y,s,t,shade=false){
  group(x,y,s,0,()=>{
    oval(0,0,79,12,'#431B331A');
    for(let i=-3;i<=3;i++)group(i*6,-70,1,i*.38+.03*sin(i+t*1.6),()=>{
      const h=185-22*Math.abs(i)+(i%2)*16;
      const color=(shade?['#245156','#163942','#34695E']:['#247466','#369877','#154F54'])[Math.abs(i+2)%3];
      line(0,0,0,-h,color,5);
      path('M0 -30 Q-76 -88 0 -'+h+' Q69 -91 0 -30',color);
      path('M0 -31 Q-5 -72 0 -'+(h-30),null,'#D1E69560',2)
    });
    path('M-72 -96 L-57 -14 Q-55 -1 -40 0 H40 Q56 0 58 -14 L72 -96 Z',shade?'#8F4D49':'#C7563C');
    path('M2 -94 L-2 0 H40 Q56 0 58 -14 L72 -94Z',shade?'#B5644B':'#ED8252');
    box(-78,-110,156,23,7,shade?'#CA7151':'#FEA766');
    for(let i=-2;i<=2;i++)oval(i*22,-49,6,20,'#FFE3B670')
  })
}
function sky(t){
  box(-740,-1100,1480,1210,0,gradient(0,-920,0,-60,'#75C6CA','#B6E4D5','#FFF0BE'));
  dot(171,-524,140,'#FFF4B8');
  for(let i=-1;i<=1;i++) group(323*i+13*sin(t*.3+i),-601+i*77,1,0,()=>{
    path('M-137 0 Q-118 -28 -87 -24 Q-61 -84 -6 -47 Q23 -37 26 -22 Q106 -22 115 0Z','#FFFAE7AF')
  });
  for(let i=-6;i<7;i++) {
    let h=225+Math.round(82*sin(i*17.8))+((i+6)%3)*24;
    box(i*106,-h,114,h+21,0,['#95BBC3','#87ACBC','#8C9FB7'][(i+6)%3]);
    if(i%2)path('M'+i*106+' -'+h+' l56 -52 58 52Z','#6985A6');
    for(let j=0;j<3;j++)for(let k=0;k<3;k++)box(i*106+15+j*29,-h+22+43*k,13,23,2,'#FFE1A26B')
  }
  for(let i=-8;i<=8;i++){
    const x=i*71;let y=-98+28*cos(i*1.7);dot(x,y,99,i%2?'#548C84':'#67A897');
    dot(x+23,y+62,92,i%2?'#30736C':'#3F8376')
  }
  for(const xx of [-344,340]){box(xx,-1000,31,1020,0,'#FFF2D5');box(xx+31,-1000,9,1020,0,'#EFC795')}
  box(-710,-735,1450,30,0,'#FFF2D5');
}
function perch(t,photo=false){
  sky(t);box(-750,-46,1500,185,0,'#F9BD74');
  path('M-750 60 L-554 -46 H274 L143 60 Z','#FFDA93')
  box(-750,53,1500,36,0,'#BF6141');
  box(-750,88,1500,300,0,'#ED9361');
  plant(344,9,photo?1.29:1.15,t);
  plant(-320,10,.82,t);
  cat(0,6,1,t,photo?-.095:-.13+.13*ease(t,0,1.6))
}
export function photo(x,y,w,h,time=3.15){
  // The camera always records the same 4:3 composition. Other frames crop it.
  clip(x,y,w,h,0,()=>group(x+w/2,y+h/2,Math.max(w/800,h/600),0,()=>{c.translate(0,233);group(0,0,.9,0,()=>perch(time,true))}))
}
function room(t){
  box(-130,-120,1900,1200,0,gradient(300,830,1530,0,'#E08F69','#FFCE89','#FFE8AE'));
  path('M-200 615 L920 -95 H1590 L-160 1000Z','#FFE3A468');
  // Framed print and pendant.
  group(180,316,1,0,()=>{
    box(-193,-223,386,452,8,'#A7554780');box(-193,-235,386,452,6,'#743F3F');
    box(-182,-225,364,431,2,'#FFF4D6');box(-148,-187,296,353,0,'#EDAC69');
    dot(-49,-97,51,'#FFF2AE');path('M-148 57 Q-46 -165 148 37 V166 H-148Z','#7B729F');
    path('M-148 4 Q-12 38 148 140 V166 H-148Z','#484968')
  });
  line(675,-130,675,70,'#58353A',6);box(655,26,40,50,12,'#633B43');
  dot(675,124,37,'#FFF1AE');path('M563 129 Q600 49 674 49 Q751 49 787 129Z','#22736B');
  path('M677 49 Q745 49 787 129 H740 Q713 63 677 49','#32937B');
  box(558,124,234,10,5,'#163D45');
  box(835,-161,924,1020,19,'#D87750');box(852,-178,924,1020,19,'#FFF2CA');
  clip(897,-116,930,942,0,()=>group(1260,770,1.13,0,()=>perch(t)));
  box(828,817,940,41,6,'#C96D42');box(828,815,940,12,5,'#FFCC81');
  // A few highlights in the light coming through the glass.
  for(let i=0;i<26;i++){
    dot(826+640*cos(i*2.38)+14*sin(t+i),359+318*sin(i*4.68)+7*cos(1.8*t+i),1+i%3,'#FFFFDF9A')
  }
}
const skin='#B96141',warm='#E88F5C',sun='#FFB879',hair='#282039';
function head(t){
  path('M-112 49 L-114 224 L53 265 L66 102Z',warm);
  path('M-107 100 Q-61 199 53 217 L62 118Z',skin);
  path('M-129 -84 C-80 -187 105 -162 117 -66 Q120 -28 129 -7 L163 28 Q174 46 132 52 L126 110 Q124 163 76 177 Q-11 195 -90 109Z',warm);
  path('M94 -98 Q116 -90 119 -44 Q119 -4 163 28 Q174 46 132 52 L126 110 Q121 137 94 153 Q119 114 108 84 L110 41 L143 32 L105 -5Z',sun);
  // Hair and close-cropped beard, with separate highlights and ear.
  path('M-103 127 Q-146 129 -161 64 Q-236 24 -192 -67 Q-232 -100 -188 -143 Q-168 -168 -137 -166 Q-125 -221 -46 -200 Q8 -266 70 -208 Q167 -235 173 -174 Q215 -128 145 -89 Q58 -40 -31 -72 Q-12 -16 -52 12 L-56 69 L-99 63Z',hair);
  path('M-189 -80 Q-204 -137 -132 -143 Q-114 -193 -46 -182 Q-2 -227 59 -202 Q11 -203 -29 -159 Q-132 -164 -189 -80 M59 -83 Q142 -87 169 -143 Q151 -75 59 -83','#4C3750');
  path('M-96 79 Q-63 96 -40 71 L-42 36 Q-11 83 37 73 Q85 55 95 68 Q118 60 132 66 L127 115 Q121 174 76 181 Q14 196 -39 159 Q-94 124 -96 79Z',hair);
  path('M46 91 Q87 112 116 84 Q107 132 62 115Z','#FFF8DE');
  oval(-75,40,41,47,warm);path('M-96 37 Q-88 7 -65 32 Q-51 49 -73 56',null,skin,7);
  oval(39,38,24,14,'#E77652');
  path('M36 -46 Q65 -61 89 -43',null,hair,10);
  // Clear glasses and eyes.
  path('M-60 2 L26 -13 M121 -7 Q138 -17 150 -8',null,hair,7);
  oval(74,0,52,48,'#FFF6D320',ink,7);
  oval(80,0,8,15*blink(t,.64)*blink(t,2.04),ink);dot(84,-4,2,'white');
  path('M36 -12 Q41 -31 61 -35',null,'#FFF4E5B0',5);
  line(104,37,111,27,'#FFF1C785',4)
}
// The screen faces us. Draw the wrist from the elbow into the palm, then
// tuck all four fingers together behind the right edge of the phone.
function handBehindPhone(bend){
  const p=(x,y)=>[116+x*cos(bend)-y*sin(bend),130+x*sin(bend)+y*cos(bend)].join(' ');
  const underside=' C196 78 182 107 163 124 C149 138 '+p(47,20)+' '+p(48,62)+' Q'+p(69,213)+' '+p(66,343);
  path('M'+p(-67,343)+' Q'+p(-69,191)+' '+p(-48,64)+
    ' C'+p(-42,27)+' 80 107 66 63 L72 -47 Q93 -66 151 -56 Q176 -48 181 -12 Q192 14 192 40'+underside+'Z',warm);
  path('M192 40'+underside+' L'+p(36,343)+
    ' C'+p(54,163)+' '+p(17,38)+' 148 114 Q179 85 192 40Z',skin);
  // Only the curved sides of the bent fingers can be seen beyond the case.
  path('M67 -57 Q152 -77 166 -53 Q172 -45 169 -32 Q183 -25 181 -5 Q191 4 187 21 Q194 33 186 50 L113 58 Z',warm);
  path('M148 -32 Q163 -37 169 -32 M149 0 Q174 -10 181 -5 M151 30 Q169 18 185 21',null,'#CD714B',2.6)
}

// The pad stays on the glass. The thumb turns about its base and
// flexes at the distal joint as the shutter is pressed.
function shutterThumb(t){
  const settle=ease(t,1.06,1.85),press=ease(t,2.69,3.12);
  const x=132-6*settle-4*press,y=25-9*settle-14*press;
  const p=(dx,dy)=>[x+dx,y+dy].join(' ');
  // The light on the nail follows the pad. The ball of the thumb stays
  // anchored to the palm as the tip moves a few millimetres.
  path('M152 91 C152 70 '+p(-7,30)+' '+p(-19,7)+
       ' C'+p(-25,-14)+' '+p(7,-21)+' 175 57 L176 81Z','#22132D55');
  path('M144 115 C164 96 156 74 '+p(-12,15)+
       ' C'+p(-33,-6)+' '+p(-8,-32)+' '+p(13,-15)+
       ' C178 '+(y+15)+' 193 39 189 68 Q184 94 167 108 Q154 115 144 115Z',warm);
  path('M144 116 Q163 95 143 72 Q170 93 144 116',skin);
  group(x,y,1,-.10*(1-settle)+.14*press,()=>{
    path('M-12 -1 Q-18 -7 -12 -13 Q-7 -19 1 -15 L15 -5 Q15 3 5 9 Q-2 8 -12 -1Z','#FFC39A');
    path('M-9 -11 Q-4 -13 4 -7',null,'#FFDCB6',2.3);
    path('M17 20 Q24 19 26 13',null,'#CE714A',2.4)
  });
  path('M166 40 Q176 48 177 62',null,sun,3.6)
}

function viewfinder(t,lift){
  // The subject moves into frame as the camera tilts up.
  const aim=1-lift;
  group(800+150*aim,916-412*aim,1.8,0,()=>perch(Math.min(t,3.15),true));
  alpha(1-ease(t,3.12,3.24),()=>{
    for(let i=1;i<=2;i++){
      line(i*W/3,0,i*W/3,H,'#FFFFFF64',2);line(0,i*H/3,W,i*H/3,'#FFFFFF64',2)
    }
    box(1360,0,240,900,0,'#140E2075');
    dot(1481,450,78,null,'white',8);
    dot(1481,450,65-15*ease(t,2.93,3.12),'white');text('PHOTO',1481,309,27,'#FFED78',700,'center');
    dot(1286,450,38,'#17192B99');text('1×',1286,450,25,'white',700,'center');
    path('M109 55 L77 99 H100 L85 135 L130 85 H108 L126 55Z','white');
    alpha(ease(t,1.38,1.68),()=>{
      for(let i of [-1,1])for(let j of [-1,1]){
        const k=207+70*(1-out(t,1.44,2.60));
        group(792+i*k,361+j*(k*.91),1,0,()=>{c.scale(-i,-j);path('M0 54 V0 H54',null,'#FFE854',9)})
      }
    })
  })
}
function cameraPhone(t,lift,bend){
  handBehindPhone(bend);
  box(-66,-96,49,6,3,'#45445E');box(2,-96,32,6,3,'#45445E');
  box(-157,-89,314,186,26,'#201D35');
  box(-156,-93,312,186,25,'#19192D','#595876',3);
  clip(-144,-81,288,162,16*(1-ease(t,2.45,2.64)),()=>{
    group(-144,-81,.18,0,()=>viewfinder(t,lift))
  });
  shutterThumb(t)
}
function man(t,pose){
  const {lift,x,y,angle}=pose;
  const tilt=ease(t,.35,1.85);
  group(342,301+8*cos(t*3),1,-.14+.11*tilt,()=>head(t));
  path('M-130 1000 Q-61 540 223 465 Q260 553 405 529 Q593 600 613 967Z',gradient(-5,600,551,813,'#7362DF','#543DBC','#4735A4'));
  path('M155 488 L218 458 Q259 543 401 506 L447 543 Q216 627 155 488','#A291F2');
  path('M-38 768 Q122 623 258 695 M-47 820 Q110 681 261 750',null,'#9588F8',21);

  // The wrist is fixed to the grip. Solve the elbow for both arm lengths.
  const wx=x+116*cos(angle)-130*sin(angle),wy=y+116*sin(angle)+130*cos(angle);
  const sx=300,sy=656,a=338,b=338,l=Math.hypot(wx-sx,wy-sy);
  const theta=Math.atan2(wy-sy,wx-sx)+Math.acos((a*a+l*l-b*b)/(2*a*l));
  const ex=sx+a*cos(theta),ey=sy+a*sin(theta);
  const bend=Math.atan2(ey-wy,ex-wx)-PI/2-angle;
  group(x,y,1,angle,()=>cameraPhone(t,lift,bend));
  line(sx,sy,ex,ey,'#4936AC',182);line(sx-19,sy-5,ex-22,ey-4,'#7965E8',164);
  group(ex,ey,1,theta,()=>{
    box(-90,-95,81,190,25,'#34287B');box(-77,-94,12,189,4,'#AD9AF8')
  });
}

export function intro(t){
  if(t<3.15){
    const lift=ease(t,.18,1.63),push=ease(t,1.86,2.68);
    const x=677+56*lift,y=630-280*lift+sin(t*5)*3;
    const angle=.19-.23*lift;
    // Move straight through the screen so the small live image becomes
    // the full-frame viewfinder without switching hands or orientation.
    const zoom=lerp(1+.105*ease(t,0,2.5),1/.18,push**2);
    group(800,450,zoom,-angle*push,()=>{
      c.translate(-lerp(800,x,push),-lerp(450,y,push));
      room(t);man(t,{lift,x,y,angle});plant(23,982,1.34,t,true)
    })
  }else{
    photo(0,0,W,H);
    alpha(1-ease(t,3.15,3.47),()=>box(0,0,W,H,0,'#FFFCEF'))
  }
}
export function print(x,y,s,a=0){
  group(x,y,s,a,()=>{
    shadow(35,17,()=>box(-388,-302,776,619,4,'white'));
    photo(-361,-275,722,542);
    path('M-99 -331 L92 -331 L86 -321 L94 -310 L89 -299 L97 -286 L91 -276 L99 -265 L-100 -265 L-94 -275 L-102 -286 L-96 -296 L-105 -308 L-96 -317Z','#FFCF68DE')
  })
}
export function front(t){
  box(0,0,W,H,0,paper);
  dot(1309,421,595,light);
  group(0,30*(1-out(t,3.66,4.25)),1,0,()=>{
    logoTag(110,114,58);
    title('From phone',102,337,116,ink,'left',665);title('to PC',102,465,145,accent,'left',613);
    copy('Android to Windows in 5 steps.',112,621,41,'#4F4865','left',614);
    path('M114 546 Q278 522 498 542',null,peach,11)
  });
  const v=ease(t,3.56,4.26);
  print(lerp(800,1143,v),lerp(459,465,v),lerp(2.23,.933,v)-.023*ease(t,4.27,6.6),v*.097+.009*sin(t*2));
  alpha(ease(t,4.05,4.32),()=>{
    sparkle(788,172,47+6*sin(t*5),violet);sparkle(730,208,22,peach);sparkle(1507,728,50,peach,.18);
    path('M586 725 C656 809 744 777 745 739 C746 705 674 738 734 796 Q773 830 859 798 M821 784 L865 796 L838 830',null,accent,7)
  })
}
