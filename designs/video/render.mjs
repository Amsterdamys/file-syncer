// npm run render -- [movie.mp4]   or   node render.mjs --still time frame.png [width]
import {createCanvas} from '@napi-rs/canvas';
import {spawn,execFileSync} from 'node:child_process';
import {writeFileSync,mkdtempSync,unlinkSync,rmdirSync} from 'node:fs';
import {once} from 'node:events';
import {join,resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {setContext,paintTexture,alpha,W,H} from './draw.mjs';
import {frame} from './film.mjs';
import {duration,chapterMetadata,fps} from './chapters.mjs';
import {basename,movieTitle} from './locale.mjs';

const still=process.argv[2]==='--still';
const width=still?Number(process.argv[5]||1920):1920,height=width*9/16;
const stage=createCanvas(width,height),ctx=stage.getContext('2d');
setContext(ctx);ctx.scale(width/W,height/H);
const grain=paintTexture();
function draw(time){
  ctx.save();frame(time);ctx.restore();
  alpha(.29,()=>ctx.drawImage(grain,0,0,W,H))
}
if(still){
  draw(Number(process.argv[3]));
  writeFileSync(process.argv[4],stage.toBuffer('image/png'));
}else{
  const dir=mkdtempSync(join(tmpdir(),'file-syncer-movie-')),wav=join(dir,'music.wav');
  const chapters=join(dir,'chapters.ffmeta');
  writeFileSync(chapters,chapterMetadata());
  const output=resolve(process.argv[2]||basename+'.mp4');
  // For a visual revision, retain every AAC packet from the approved master.
  const keepAudio=process.env.VIDEO_KEEP_AUDIO==='1';
  const original=fileURLToPath(new URL('./'+basename+'.mp4',import.meta.url));
  if(keepAudio && output===original)throw Error('Use npm run rebuild to stage the video before replacing its audio source.');
  if(!keepAudio)execFileSync(process.execPath,[fileURLToPath(new URL('./sound.mjs',import.meta.url)),wav],{stdio:'inherit'});
  const ff=spawn('ffmpeg',['-hide_banner','-loglevel','error','-y',
    '-f','rawvideo','-pix_fmt','rgba','-s',width+'x'+height,'-framerate',String(fps),'-i','pipe:0',
    '-i',keepAudio?original:wav,'-f','ffmetadata','-i',chapters,'-map','0:v','-map','1:a:0','-map_chapters','2',
    '-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
    '-c:v','libx264','-preset','fast','-crf','16',...(keepAudio?['-c:a','copy']:['-c:a','aac','-b:a','192k']),
    '-metadata','title=File Syncer | '+movieTitle,'-movflags','+faststart',output],
    {stdio:['pipe','inherit','inherit']});
  const closed=once(ff,'close');
  for(let i=0;i<fps*duration;i++){
    draw(i/fps);
    if(!ff.stdin.write(stage.data()))await once(ff.stdin,'drain');
    if(i%150===0)console.log(i/fps+' s of '+duration+' s')
  }
  ff.stdin.end();
  const [code]=await closed;
  if(code!==0)throw new Error('ffmpeg exited with status '+code);
  if(!keepAudio)unlinkSync(wav);
  unlinkSync(chapters);rmdirSync(dir);
  console.log(output)
}
