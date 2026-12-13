// "Sunny Side" – 35 bars for sampled grand piano, double bass and strings.
// Run node sound.mjs soundtrack.wav to render the score on its own.
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { duration } from './chapters.mjs';

const rate=48000, frames=duration*rate, beat=60/112;
const L=new Float32Array(frames), R=new Float32Array(frames);
const {abs,cos,sin,PI,exp,round,min,max,sqrt}=Math;
let seed=495;
const rand=()=> (seed=Math.imul(1664525,seed)+1013904223>>>0)/2**32;
const vary=x=>x*(rand()*2-1);

// Each four-second slot is one stereo recording, with silence after the
// natural tail for shorter notes. MIDI root and fine tuning in cents.
const registers = {
  p: [[42,-1],[45,-5],[48,-3],[52,-6],[56,-6],[60,-4],[62,-8],[64,-8],
      [66,-8],[68,-4],[70,-7],[72,-4],[74,-1],[76,-2],[78,-1]],
  bass: [[34,4],[36,8],[38,4],[44,4],[45,25]],
  cello: [[47,0],[50,3],[53,-1],[57,-2],[60,-1],[64,-2]],
  violin: [[62,-1],[66,-1],[69,0],[72,0]],
  pop: [[60,2],[62,-1],[64,-2],[66,-1],[68,1],[70,2],[72,-1],
        [74,2],[76,3],[78,2],[80,4],[82,1],[83,2],[84,1]]
};
const filename=fileURLToPath(new URL('acoustic.flac',import.meta.url));
const decoded=execFileSync('ffmpeg',['-v','error','-i',filename,'-f','f32le','-'],
  {maxBuffer:48e6});
const source=new Float32Array(decoded.buffer,decoded.byteOffset,decoded.length/4);
const sr=32000, slot=4*sr;
let offset=0;
for(const rows of Object.values(registers)){
  for(const row of rows){row.push(offset);offset+=2*slot}
}
if(offset!==source.length)throw Error('Instrument bank length mismatch');

function note(part,start,pitch,len,gain,pan=0){
  const strings=part==='violin'||part==='cello';
  const bass=part==='bass';
  const [root,cents,base]=registers[part].reduce((a,b)=>abs(a[0]-pitch)<=abs(b[0]-pitch)?a:b);
  const step=sr/rate*2**((pitch-root+(vary(1.2)-cents)/100)/12);
  const release=strings?.44:bass?.102:.167;
  const attack=strings?.22:bass?.004:.002;
  const at=round(start*rate), hold=max(0,len);
  const count=min(frames-at,Math.floor((slot-2)/step),round((hold+release)*rate));
  const width=bass?.12:strings?.86:.74;
  const left=gain*sqrt(1-pan),right=gain*sqrt(1+pan);
  for(let i=max(-at,0);i<count;i++){
    const t=i/rate;
    const pos=step*i, j=Math.floor(pos), a=pos-j, off=base+2*j;
    const l=source[off]*(1-a)+source[off+2]*a;
    const r=source[off+1]*(1-a)+source[off+3]*a;
    const body=(l+r)/2, side=width*(l-r)/2;
    const end=min(1,(count-i)/(release*rate));
    let env=min(1,t/attack)*end*end*(3-2*end);
    if(strings)env*=.73+.27*sin(PI*min(t/hold,1));
    if(bass)env*=exp(-1.3*t);
    L[at+i]+=(body+side)*left*env;
    R[at+i]+=(body-side)*right*env
  }
}

// D major. Low root, an open fifth or inversion, inner piano notes,
// and a separate cello / violin pair. Middle C is 60.
const chords={
  D:  [38,45,[57,62,66],[54,69]],
  D6: [38,45,[54,57,62],[57,66]],
  DF: [42,50,[57,62,64],[54,69]],
  AC: [37,45,[57,61,64],[52,69]],
  G:  [43,50,[55,59,62],[55,69]],
  G6: [43,50,[55,59,64],[50,71]],
  A:  [33,52,[57,61,64],[52,69]],
  AS: [33,52,[55,59,62],[55,62]],
  Bm: [35,42,[54,57,62],[54,69]],
  Fm: [42,49,[52,57,61],[52,69]],
  Em: [40,47,[55,59,62],[52,67]],
  end:[38,45,[54,57,62,64],[54,69]]
};
const chart=[
  'D6','AC','G','AS',                          // opening
  'D','DF','G6','A', 'Bm','Fm','G','AS',        // Wi-Fi and install
  'D6','AC','G','A','Bm','AC',                  // first device
  'G6','DF','Em','AS','G','A',                  // pair the other device
  'D6','AC','Bm','G', 'DF','G6','Bm','AS',      // choose and send
  'G','A','end'
];
if(Math.abs(4*beat*chart.length-duration)>1e-6)throw Error('Score and picture differ in length');

// A repeating upward gesture with a different answer in each section.
// Beat within the bar, note, hold in beats, optional dynamic.
const lift=[[0,66,.82],[1,69,.36,.72],[1.5,71,1.25],[3,69,.74,.83]];
const echo=[[.5,64,.68,.76],[1.5,69,1.3],[3,64,.62,.79]];
const rise=[[0,67,1.2],[1.5,69,.73,.75],[2.5,71,.68],[3.5,74,.65,.81]];
const turn=[[.5,71,.59],[1.5,69,.82],[2.5,64,1.1,.84]];
const melody=[
  lift,echo,rise,turn,
  [[0,66,1.6],[2.5,64,.7,.72],[3.5,62,.54,.6]],
  [[.5,69,1.71,.83],[3.5,66,.35,.6]],
  [[0,67,.98],[1.5,71,1.62,.93],[3.5,69,.4,.69]],
  [[.5,64,1.5],[2.5,69,1,.9]],
  [[0,71,1.26],[1.5,69,.6,.82],[2.5,66,.87],[3.5,64,.45,.74]],
  [[0,61,1.55,.77],[2,64,.78,.7],[3,66,.6,.76]],
  [[.5,67,.86],[1.5,71,.62],[2.5,69,1.31,.89]],
  [[0,67,.79,.78],[1,64,1.11,.76],[2.5,61,1,.77]],
  lift,echo,rise,[[.5,73,.71],[1.5,69,1.64],[3.5,64,.4,.63]],
  [[0,66,.85],[1,69,.35,.82],[1.5,74,1.53],[3.5,71,.4,.7]],
  [[0,69,1.71],[2.5,64,1.29,.86]],
  [[0,67,1.6],[2.5,64,.97,.76]],
  [[.5,62,1.2,.92],[2,66,1.75,.78]],
  [[0,64,2.11,.74],[3,62,.54,.68]],
  [[.5,64,1.74,.82],[2.5,69,1.24,.91]],
  [[0,71,1.4],[1.5,67,.86,.77],[2.5,62,.97,.7]],
  [[0,61,.69,.72],[1,64,.42,.76],[1.5,69,1.42],[3.5,64,.38,.62]],
  lift,echo,[[0,66,1.11],[1.5,69,.6,.81],[2.5,74,1.37]],
  [[0,71,1.1],[1.5,69,.63,.78],[2.5,67,1.25]],
  [[0,66,.84],[1,69,.36,.81],[1.5,74,1.27],[3,69,.71,.87]],
  [[.5,67,.73,.76],[1.5,71,1.26],[3,69,.57,.82]],
  [[0,66,.83],[1,69,.37,.8],[1.5,71,.77],[2.5,74,1.28]],
  turn,rise,[[.5,73,.82],[1.5,69,.74],[2.5,76,1.27,.96]],
  [[0,74,3.54,.97]]
];

// Four different accompaniments share the pickup into the next downbeat.
// Chord spacing and release carry the pulse without a drum or effects track.
const rhythms=[
  [[0,1.15,.95],[1.5,.67,.86],[2.5,.78,.91],[3.5,.36,.66]],
  [[0,.75,.95],[1,.49,.78],[1.75,.96,.87],[3,.55,.8]],
  [[0,.93,1],[1,.42,.65],[2,.65,.89],[3,.5,.77]],
  [[0,.84,.97],[1.5,.52,.85],[2.5,.73,.89],[3.5,.32,.67]],
  [[0,2.21,.98],[2.5,.92,.76]],
  [[0,3.73,1]]
];
const shapes=[0,2,0,3, 1,2,0,1, 0,2,1,4, 0,2,0,3, 1,0, 4,2,4,4,0,3, 0,2,0,1, 0,3,1,0, 0,4,5];
const low=[
  [[0,1.41,0],[1.5,.6,12],[2.5,1.31,0]],
  [[0,1.69,0],[2,.68,12],[3,.76,0]],
  [[0,1.07,0],[1.5,1.16,0],[3,.52,12],[3.5,.44,null]],
  [[0,1.34,0],[1.5,.67,12],[2.5,.89,0],[3.5,.48,null]],
  [[0,1.98,0],[2.5,1.2,0]],
  [[0,2.76,0]]
];
for(const [bar,key] of chart.entries()){
  const [root,fifth,chord,bowed]=chords[key];
  const shape=shapes[bar],last=key==='end',breath=bar>=18&&bar<22;
  const now=n=>(4*bar+n)*beat+(n%1===.5?.014:n%1?.01:0);
  const touch=breath?.86:bar>=24?1.03:1;
  function piano(n,pitch,d,v,delay=0,part='p'){
    const t=now(n)+delay+.009+vary(.006);
    note(part,t,pitch,max(.11,d*beat+vary(.018)),v*touch*(1+vary(.06)),(pitch-60)*.009)
  }
  for(const [n,d,v] of rhythms[shape]){
    const tones=key==='AS'&&n>=2?chords.A[2]:chord;
    const up=n%1===0 || rand()<.61;
    const spread=last?.024:.007+rand()*.008;
    tones.forEach((p,i)=>{
      if(melody[bar].some(([a,q,l])=>q===p&&n>=a-.07&&n<a+l))return;
      piano(n,p,d*(breath||last?1:.75),.158*v,(up?i:tones.length-1-i)*spread,
        p>=60 && n>0 && !breath ? 'pop':'p')
    })
  }
  // The left hand alternates an octave anchor and a quiet inner response.
  piano(0,root+12,last?3.5:.88,.23);
  if(last)piano(0,38,3.5,.268);
  else{
    if(!breath){
      piano(.5,fifth,.71,.161);
      piano(2,root+12,.77,.197);
      piano(3,fifth,.81,.164);
      if(shape===2 || shape===1)piano(2.5,fifth+12,.5,.134)
    }else piano(2,fifth+12,1.23,.145);
    if([1,2,4,6,8,13,16,23,25,28,30].includes(bar))piano(3.5,chord[1],.32,.135)
  }
  for(const [n,p,d,v=1] of melody[bar]){
    piano(n,p,d,.304*v,n===0?.019:.004,breath || v<.74?'p':'pop')
    if(!breath && p<=72 && v>.83 && (bar<4 || bar>=24 || (bar>=12 && bar<16))){
      piano(n,p+12,.81*d,.106*v,.028,'pop')
    }
  }
  for(const [n,d,interval] of low[shape]){
    const pitch=interval===null?chords[chart[bar+1]][0]+(chords[chart[bar+1]][0]>root?-1:1):root+interval;
    const g=interval===12?.237:interval===null?.215:n===0?.47:.402;
    note('bass',now(n)-.008+vary(.006),pitch,d*beat,g*touch)
  }
  const swell=[.24,.2,.52,.51, .27,.3,.54,.4, .39,.31,.51,.62,
    .48,.32,.58,.54,.56,.43, .38,.28,.26,.34,.48,.59,
    .64,.55,.64,.57,.55,.63,.72,.66, .75,.78,.63][bar];
  const [c,v]=bowed;
  const hold=last?1.73:1.86;
  note('cello',now(0)-.089,c,hold,.096*swell,.17);
  if(swell>.38){
    note('violin',now(0)-.074,v,hold,.059*swell,-.28)
  }
}

// Early reflections followed by a short diffuse stereo tail.
for(const [side,other,delays] of [[L,R,[.023,.031,.047,.053,.071,.079]],
                                 [R,L,[.021,.037,.043,.059,.067,.083]]]){
  const wet=new Float32Array(frames);
  for(const d of delays){
    const n=round(rate*d),buffer=new Float32Array(n),fb=exp(-6.91*d/.93);
    let a=0;
    for(let i=0,j=0;i<frames;i++,j=(j+1)%n){
      a+=.34*(buffer[j]-a);
      buffer[j]=.7*side[i]+.3*other[i]+a*fb;
      wet[i]+=a
    }
  }
  for(const ms of [3.87,2.72,1.97]){
    const delay=round(ms*.001*rate),memory=new Float32Array(delay);
    for(let i=0,j=0;i<frames;i++,j=(j+1)%delay){
      const x=wet[i],y=memory[j]-.56*x;
      memory[j]=x+.56*y;
      wet[i]=y
    }
  }
  for(let i=0;i<frames;i++)side[i]+=.076*wet[i]
}

// Gentle stereo-linked compression. The ending is a sustained resolution.
const wav=Buffer.alloc(44+4*frames);
wav.write('RIFF');wav.writeUInt32LE(wav.length-8,4);wav.write('WAVEfmt ',8);
wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(2,22);
wav.writeUInt32LE(rate,24);wav.writeUInt32LE(rate*4,28);
wav.writeUInt16LE(4,32);wav.writeUInt16LE(16,34);
wav.write('data',36);wav.writeUInt32LE(frames*4,40);
let envelope=0;
for(let i=0;i<frames;i++){
  const peak=max(abs(L[i]),abs(R[i]));
  envelope+=(peak-envelope)*(peak>envelope?.0021:.00016);
  const control=Math.pow(1+(envelope/.091)**2,-.18);
  const fade=sin(.5*PI*min(1,i/(rate*.009),(frames-i)/(rate*.63)));
  const pcm=x=>round(30000*Math.tanh(x*3.22*control)*fade);
  wav.writeInt16LE(pcm(L[i]),44+4*i);
  wav.writeInt16LE(pcm(R[i]),46+4*i)
}
writeFileSync(process.argv[2]??'soundtrack.wav',wav);
