// Seconds from frame zero. The MP4, side panel and renderer share these cuts.
import {translate,chapterPrefix} from './locale.mjs';
export const duration = 75;
export const fps = 30;
export const chapters = [
  {start: 0, name: 'From phone to PC'},
  {start: 6.5, name: 'Before you start • Same Wi-Fi'},
  {start: 13, name: 'Install File Syncer', short: 'Install'},
  {start: 25.5, name: 'Set up your first device', short: 'First device'},
  {start: 39.5, name: 'Pair the other device', short: 'Pair devices'},
  {start: 51.5, name: 'Choose a photo', short: 'Choose photo'},
  {start: 61.5, name: 'Send the photo', short: 'Send'},
  {start: 72, name: 'Next time'}
];
export const steps=chapters.filter(ch=>ch.short);
export function chapterMetadata(){
  const lines=[';FFMETADATA1'];
  chapters.forEach(({start,name,short},i)=>{
    const end=chapters[i+1]?.start ?? duration;
    const prefix=short?chapterPrefix+' '+(i-1)+' • ':'';
    lines.push('[CHAPTER]','TIMEBASE=1/1000','START='+Math.round(1000*start),
               'END='+Math.round(1000*end),'title='+prefix+translate(name))
  });
  return lines.join('\n')+'\n'
}
