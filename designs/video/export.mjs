// node export.mjs <new-directory> [locale ...] or node export.mjs --check [directory]
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {accessSync, copyFileSync, mkdirSync, readFileSync, realpathSync, writeFileSync} from 'node:fs';
import {basename, dirname, join, resolve, sep} from 'node:path';
import {fileURLToPath} from 'node:url';
import {chapters, duration, fps} from './chapters.mjs';
import {appLocales} from './locale.mjs';

const source = realpathSync(fileURLToPath(new URL('.', import.meta.url)));
const projectAssets = resolve(source, '../../app/assets/tutorial');
const starts = chapters.map(c => c.start);
const keepAudio = process.env.VIDEO_KEEP_AUDIO === '1';
const ffmpeg = (...args) => execFileSync('ffmpeg', ['-nostdin','-v','error','-xerror','-n',...args],
  {encoding:'utf8', stdio:['ignore','pipe','inherit']});

function inspect(file) {
  const {streams, chapters:markers} = JSON.parse(execFileSync('ffprobe', [
    '-v','error','-threads','2','-count_frames','-show_streams','-show_chapters','-of','json',file
  ]));
  const v = streams.find(s => s.codec_type === 'video');
  const a = streams.find(s => s.codec_type === 'audio');
  assert.deepEqual([v.codec_name,v.pix_fmt,v.avg_frame_rate,+v.duration,+v.nb_read_frames],
    ['h264','yuv420p',fps+'/1',duration,Math.round(duration*fps)], file);
  assert.deepEqual([a.codec_name,a.profile,+a.sample_rate,a.channels,+a.duration],
    ['aac','LC',48000,2,duration], file);
  assert.deepEqual(markers.map(c=>+c.start_time), starts, file);
  assert.deepEqual(markers.map(c=>+c.end_time), [...starts.slice(1), duration], file);
  // Hash the compressed AAC packet payloads separately from the MP4 container.
  const music = ffmpeg('-i',file,'-map','0:a:0','-c:a','copy','-f','hash','-hash','sha256','-').trim();
  return {
    width:v.width, height:v.height, music,
    chapters:markers.map(c => ({startMs:Math.round(1000*c.start_time),
      endMs:Math.round(1000*c.end_time), title:c.tags.title}))
  };
}

function pack(target, check, selected = Object.values(appLocales)) {
  for (const locale of selected) assert(Object.values(appLocales).includes(locale), 'Unknown language '+locale);
  const folder = resolve(target);
  const root = join(realpathSync(dirname(folder)), basename(folder));
  assert(root !== source && !root.startsWith(source + sep), 'Choose a directory outside designs/video.');
  const inputs = Object.entries(appLocales).map(([key, locale]) => {
    const base = join(source, 'File-Syncer' + (key === 'en' ? '' : '.' + locale));
    const video = base + '.mp4', poster = base + '-poster.png';
    const captions = join(source, 'File-Syncer.' + locale + '.vtt');
    for (const file of [video,poster,captions]) accessSync(file);
    return {key, locale, video, poster, captions};
  });
  const manifest = {};
  // A partial refresh reuses verified files for the other languages, even across encoder versions.
  const existing = inputs.some(({locale}) => !selected.includes(locale))
    ? JSON.parse(readFileSync(join(projectAssets,'manifest.json'),'utf8')) : null;
  let music, small;
  if (!check) mkdirSync(root); // Deliberately fail if anything already exists here.
  for (const {key, locale, video, poster, captions} of inputs) {
    const dir = join(root, locale), movie = join(dir, 'tutorial.mp4');
    const encode = !check && selected.includes(locale);
    if (!check) {
      mkdirSync(dir);
      if (!encode) {
        for (const name of ['tutorial.mp4','poster.jpg','captions.vtt'])
          copyFileSync(join(projectAssets,locale,name),join(dir,name));
      }
    }
    const master = inspect(video);
    assert.deepEqual([master.width,master.height], [1920,1080], video);
    music ??= master.music;
    assert.equal(master.music, music, 'Different soundtrack in ' + locale);
    // Align keyframes to chapter boundaries for seeking in a native player.
    if (encode) ffmpeg('-threads','2','-i',video,
      ...(keepAudio ? ['-i',join(projectAssets,locale,'tutorial.mp4')] : []),
      '-map','0:v:0','-map',keepAudio?'1:a:0':'0:a:0','-map_chapters','0',
      '-filter_threads','2','-vf','scale=1280:720:flags=lanczos,format=yuv420p',
      '-c:v','libx264','-profile:v','high','-level:v','3.1','-threads:v','4',
      '-preset','slow','-crf','28','-g',String(2*fps),'-force_key_frames',starts.join(','),
      ...(keepAudio ? ['-c:a','copy'] : ['-c:a','aac','-b:a','96k']),'-movflags','+faststart',movie);
    const result = inspect(movie);
    // The playback copies carry the music at a lower rate than the masters:
    // it must be one soundtrack for all of them, not the masters' bytes.
    assert.deepEqual({...result,music:''}, {...master,width:1280,height:720,music:''}, movie);
    small ??= result.music;
    assert.equal(result.music, small, 'Different playback soundtrack in ' + locale);
    if (encode) {
      ffmpeg('-i',poster,'-vf','scale=1280:720:flags=lanczos','-q:v','2',
        '-frames:v','1','-update','1',join(dir, 'poster.jpg'));
      copyFileSync(captions, join(dir, 'captions.vtt'));
    }
    ffmpeg('-i',join(dir,'poster.jpg'),'-frames:v','1','-f','null','-');
    assert(readFileSync(captions).equals(readFileSync(join(dir,'captions.vtt'))), 'Stale captions in '+locale);
    const bytes = readFileSync(movie);
    assert(bytes.indexOf('moov')>0 && bytes.indexOf('moov')<bytes.indexOf('mdat'), 'Fast start missing in '+movie);
    const keyframes = JSON.parse(execFileSync('ffprobe', ['-v','error','-select_streams','v:0',
      '-skip_frame','nokey','-show_entries','frame=pts_time','-of','json', movie])).frames;
    for (const t of starts) assert(keyframes.some(f=>Math.abs(+f.pts_time-t)<.5/fps), 'Cannot seek to '+t+' in '+movie);
    manifest[key] = {
      locale, video:locale + '/tutorial.mp4', poster:locale + '/poster.jpg',
      captions:locale + '/captions.vtt', durationMs:Math.round(duration*1000), width:1280, height:720, fps,
      videoCodec:'H.264 High 3.1', audioCodec:'AAC-LC', sampleRateHz:48000, channels:2,
      bytes:bytes.length, sha256:createHash('sha256').update(bytes).digest('hex'),
      chapters:result.chapters
    };
    if (existing && !encode) assert.deepEqual(manifest[key],existing[key], 'Stale project export for '+locale);
    console.log(locale, bytes.length, 'bytes verified', encode ? '(encoded)' : '');
  }
  const path = join(root,'manifest.json');
  if (check) assert.deepEqual(JSON.parse(readFileSync(path,'utf8')),manifest,'Manifest is stale in '+root);
  else writeFileSync(path, JSON.stringify(manifest,null,2) + '\n', {flag:'wx'});
}

try {
  const [target,...args] = process.argv.slice(2);
  if (target==='--check' && args.length<=1) pack(args[0] || projectAssets,true);
  else if (target && !target.startsWith('-')) pack(target,false,args.length ? args : undefined);
  else throw Error('Usage: node export.mjs <new-directory> [locale ...] | --check [directory]');
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
