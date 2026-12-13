// Production shortcuts. Run through package.json from designs/video.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {copyFileSync, existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {appLocales} from './locale.mjs';
import {chapters,duration} from './chapters.mjs';

const source=fileURLToPath(new URL('.',import.meta.url));
const assets=resolve(source,'../../app/assets/tutorial');
const locales=Object.values(appLocales);
const [command,...args]=process.argv.slice(2);
const read=name=>readFileSync(join(source,name),'utf8');
const run=(script,params,lang='en')=>execFileSync(process.execPath,[script,...params],{
  cwd:source,stdio:'inherit',env:{...process.env,VIDEO_LANG:lang}
});
const stage=()=>{
  const path=mkdtempSync(join(tmpdir(),'file-syncer-video-'));
  console.log('Staging directory',path);
  return path
};
const stem=lang=>'File-Syncer'+(lang==='en'?'':'.'+lang);

// Captions are also embedded in the player because browsers can block local VTT files.
function captions(sync){
  const html=read('index.html');
  let updated=html, reference;
  const starts=[...html.matchAll(/data-start="([.\d]+)"/g)].map(m=>+m[1]);
  assert.deepEqual(starts,chapters.map(c=>c.start),'Check the chapter buttons in index.html');
  const seconds=s=>s.split(':').reduce((n,x)=>60*n+Number(x),0);
  for(const lang of locales){
    const name='File-Syncer.'+lang+'.vtt', vtt=read(name);
    assert(vtt.startsWith('WEBVTT')&&!/<\/script/i.test(vtt),'Invalid '+name);
    const times=vtt.split('\n').filter(l=>l.includes(' --> '));
    reference ??= times;
    assert.deepEqual(times,reference,'Check timestamps and positions in '+name);
    let end=0;
    for(const line of times){
      const [a,b]=line.split(' --> ');
      assert.equal(seconds(a),end,'Gap or overlap in '+name+' at '+line);
      const next=seconds(b.split(' ')[0]);
      assert(next>end,'Invalid cue in '+name+' at '+line);
      end=next
    }
    assert.equal(end,duration,name+' ends at the wrong time');
    const id='offline-captions'+(lang==='en'?'':'-'+lang);
    const tag='<script type="text/vtt" id="'+id+'">';
    const pos=updated.indexOf(tag), close=updated.indexOf('</script>',pos+tag.length);
    assert(pos>=0 && close>pos,'Missing caption block '+id);
    updated=updated.slice(0,pos+tag.length)+vtt+updated.slice(close)
  }
  if(updated!==html){
    assert(sync,'Player captions are stale. Run npm run captions.');
    writeFileSync(join(source,'index.html'),updated)
  }
  console.log(locales.join(', '),reference.length,'synchronized caption cues')
}

// Publish only named outputs after the entire batch completes. Keep unrelated files.
function publish(dir,target,files){
  for(const file of files){
    const dest=join(target,file);
    assert(lstatSync(join(dir,file)).isFile());
    const stat=lstatSync(dest,{throwIfNoEntry:false});
    assert(!stat||stat.isFile(),'Expected a regular file at '+dest)
  }
  for(const file of files){
    const from=join(dir,file),dest=join(target,file);
    if(!existsSync(dest)||!readFileSync(from).equals(readFileSync(dest)))copyFileSync(from,dest)
  }
}

function main(){
  if(command==='preview'){
    const t=Number(args[0]);
    assert(args.length===1 && t>=0 && t<duration,'Supply a time in seconds within the movie.');
    const dir=stage();
    for(const lang of locales)run('render.mjs',['--still',String(t),join(dir,lang+'.png'),'1280'],lang);
    return
  }
  assert(['rebuild','assets'].includes(command)||(!args.length && ['captions','check'].includes(command)),
    'Use preview, rebuild, captions, assets or check.');
  const selected=args.length?[...new Set(args)]:locales;
  for(const lang of selected)assert(locales.includes(lang),'Unknown language '+lang);
  captions(command==='captions');
  if(command==='rebuild'){
    const dir=stage(),files=[];
    for(const lang of selected){
      const video=stem(lang)+'.mp4',poster=stem(lang)+'-poster.png';
      run('render.mjs',['--still','5.1',join(dir,poster),'1280'],lang);
      run('render.mjs',[join(dir,video)],lang);
      files.push(video,poster)
    }
    publish(dir,source,files);
    return
  }
  if(command==='check')run('export.mjs',['--check']);
  if(command==='assets'){
    const dir=join(stage(),'tutorial');
    run('export.mjs',[dir,...selected]);
    const files=[];
    for(const lang of selected){
      const path=join(assets,lang);
      mkdirSync(path,{recursive:true});
      assert(lstatSync(assets).isDirectory()&&lstatSync(path).isDirectory(),'Unexpected tutorial path');
      for(const file of ['tutorial.mp4','poster.jpg','captions.vtt'])files.push(join(lang,file))
    }
    publish(dir,assets,[...files,'manifest.json']);
    console.log('Updated',assets)
  }
}

main();
