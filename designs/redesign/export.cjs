// Optional publishing step. Opening the design itself requires only a browser.
// On macOS install playwright and marked for Node, and Google Chrome, then run: node export.cjs
const { chromium } = require('playwright');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs/promises');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const root = __dirname;
const base = pathToFileURL(path.join(root,'index.html')).href;
const escape = s => String(s).replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]));

// The order and filenames of the original brief are preserved here so that a
// designer can trace a replacement back to its original screenshot.
const originals = [
  ['phone-00-first-launch','phone/access','File access'],
  ['phone-11-first-launch-code','phone/setup','Connect devices'],
  ['phone-12-code-created','phone/created','New code'],
  ['phone-13-enter-code','phone/change-code','Code entry from Settings'],
  ['phone-01-home','phone/home','Home'],
  ['phone-02-choose-device','phone/device','Choose a device'],
  ['phone-03-send-text','phone/compose','Send text'],
  ['phone-04-after-sending','phone/sent','After sending'],
  ['phone-07-received-text','phone/received-text','Read an incoming text'],
  ['phone-08-ask','phone/ask','Approve incoming files'],
  ['phone-09-after-receiving','phone/received','After receiving'],
  ['phone-05-settings','phone/settings','Settings'],
  ['phone-06-settings-russian','phone/settings?lang=ru','Settings · Russian'],
  ['phone-10-notifications','phone/notifications','Android notifications'],
  ['mac-07-first-launch','mac/setup','Connect devices'],
  ['mac-01-window','mac/home','Main window'],
  ['mac-02-received-text','mac/received-text','Read an incoming text'],
  ['mac-03-ask','mac/ask','Approve incoming files'],
  ['mac-04-window-russian','mac/home?lang=ru','Main window · Russian'],
  ['mac-05-received-text-russian','mac/received-text?lang=ru','Incoming text · Russian'],
  ['mac-06-ask-russian','mac/ask?lang=ru','Incoming files · Russian'],
  ['icon','icon/app-icon','Launcher and status icons']
];
const variants = [
  ['phone-home-dark','phone/home?theme=dark','Home · dark'],
  ['mac-home-dark','mac/home?theme=dark','Main window · dark'],
  ['phone-home-landscape','phone/home?size=wide','Home · landscape'],
  ['phone-compose-landscape','phone/compose?size=wide&lang=sr','Compose · Serbian landscape'],
  ['phone-unavailable-narrow','phone/not-found?size=small&lang=ru','Recovery · narrow Russian'],
  ['phone-settings-serbian-dark','phone/settings?theme=dark&lang=sr','Settings · Serbian dark'],
  ['mac-warning-minimum','mac/warning?lang=sr&theme=dark&size=small','Warnings · minimum window']
];
function writeAtlas(items) {
  const section = (id,title,list) => '<section id="'+id+'"><header><h2>'+title+'</h2><span>'+list.length+' views</span></header><div class="grid">'+list.map(([file,route,name])=>{
    const picture='screens/'+file+'.png';
    return '<article><a href="index.html#'+escape(route)+'" class="thumbnail"><img src="'+picture+'" loading="lazy" alt="'+escape(name)+'"></a><div><a class="caption" href="index.html#'+escape(route)+'">'+escape(name)+'</a><a class="png" href="'+picture+'" aria-label="Full size '+escape(name)+'">PNG</a></div></article>';
  }).join('')+'</div></section>';
  const os = route => route.split('/')[0];
  const groups = [
    ['android','Android',originals.filter(([,route])=>os(route)==='phone')],
    ['mac','Mac',originals.filter(([,route])=>os(route)==='mac')],
    ['icon','Icon',originals.filter(([,route])=>os(route)==='icon')],
    ['variants','Appearance, language and size',variants],
    ['phone-states','More Android states',items.filter(item=>!originals.includes(item)&&!variants.includes(item)&&os(item[1])==='phone')],
    ['mac-states','More Mac states',items.filter(item=>!originals.includes(item)&&!variants.includes(item)&&os(item[1])==='mac')]
  ];
  return '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>File Syncer · Screen atlas</title><link rel="icon" href="assets/app-icon.svg"><link rel="stylesheet" href="resources.css"></head><body class="atlas"><nav class="top"><a class="wordmark" href="index.html"><img src="assets/app-icon.svg" alt="">File Syncer</a><a href="index.html">Interactive preview</a><a href="guide.html">Guide</a></nav><main><h1>Screen atlas</h1><p class="lede">Select a screen to try it, or open its full-size PNG.</p><nav class="anchors" aria-label="Sections">'+groups.map(([id,title])=>'<a href="#'+id+'">'+title+'</a>').join('')+'</nav>'+groups.map(g=>section(...g)).join('')+'</main></body></html>\n';
}
async function writeGuide() {
  const { marked } = await import(pathToFileURL(require.resolve('marked')).href);
  const source = await fs.readFile(path.join(root,'GUIDE.md'),'utf8');
  const body = marked.parse(source).replaceAll('<table>','<div class="table-scroll"><table>').replaceAll('</table>','</table></div>');
  const page = '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>File Syncer · Design guide</title><link rel="icon" href="assets/app-icon.svg"><link rel="stylesheet" href="resources.css"></head><body class="guide"><nav class="top"><a class="wordmark" href="index.html"><img src="assets/app-icon.svg" alt="">File Syncer</a><a href="index.html">Interactive preview</a><a href="atlas.html">All screens</a></nav><main>'+body+'</main></body></html>';
  await fs.writeFile(path.join(root,'guide.html'),page);
}
async function writeHandoff(items) {
  const designs = path.dirname(root);
  const files = [
    'GUIDE.md', 'guide.html', 'index.html', 'atlas.html', 'preview.png', 'export.cjs',
    'icons.js', 'studio.js', 'studio.css', 'resources.css', 'phone.js', 'phone.css', 'mac.js', 'mac.css',
    'assets/app-icon.svg', 'assets/app-icon-1024.png', 'assets/status-symbol.svg', 'assets/route.webp',
    ...items.map(([file]) => 'screens/' + file + '.png')
  ];
  const members = ['designs/README.md', ...files.map(file => 'designs/redesign/' + file)];
  // Build from this export's list in a fresh archive so retired screens drop out.
  // Publish only after zip checks the finished file.
  const staging = await fs.mkdtemp(path.join(designs, '.handoff-'));
  const archive = path.join(staging, 'file-syncer-design-handoff.zip');
  try {
    execFileSync('zip', ['-q', '-X', '-T', archive, ...members], {cwd:path.dirname(designs)});
    await fs.rename(archive, path.join(designs, path.basename(archive)));
  } finally {
    await fs.rm(archive, {force:true});
    await fs.rmdir(staging);
  }
}
async function cover(page) {
  await page.setViewportSize({width:1100,height:1010});
  await page.goto(base);
  await page.setContent(`<!doctype html><style>
    *{box-sizing:border-box}html,body{margin:0}body{width:1100px;height:1010px;background:#efeee7;color:#182739;font:16px -apple-system,BlinkMacSystemFont,Arial,sans-serif}
    header{height:79px;display:flex;align-items:center;gap:12px;padding:0 53px;border-bottom:1px solid #c9ccc5;background:#f8f7f2}header img{width:39px;height:39px}h1{font-size:27px;letter-spacing:-1.2px;margin:0}header span{margin-left:auto;font-size:15px;color:#4c5b63}
    main{height:931px;display:flex;gap:80px;align-items:flex-start;justify-content:center;padding-top:34px;background:radial-gradient(#c9ccc4 .8px,transparent .9px) 0 0/10px 10px}
    figure{margin:0}figcaption{font-size:14px;font-weight:600;margin-bottom:15px;letter-spacing:.02em}
    figure img{display:block;border:1px solid #b5bdba;box-shadow:0 15px 32px #22333d20}figure:first-child img{width:368px;border:4px solid #26343e;border-radius:25px}figure:last-child img{width:448px;border-radius:12px}
    </style><header><img src="assets/app-icon.svg" alt=""><h1>File Syncer</h1><span>Interface redesign</span></header><main><figure><figcaption>Android</figcaption><img src="screens/phone-01-home.png"></figure><figure><figcaption>macOS</figcaption><img src="screens/mac-01-window.png"></figure></main>`);
  await page.evaluate(async()=>Promise.all([...document.images].map(i=>i.decode())));
  await page.screenshot({path:path.join(root,'preview.png'),scale:'css'});
}
(async()=>{
  const b=await chromium.launch({channel:'chrome',headless:true});
  try {
    const page=await b.newPage({viewport:{width:1000,height:1000},deviceScaleFactor:1.5});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    page.on('requestfailed',r=>errors.push(r.url()+' '+r.failure()?.errorText));
    await page.goto(base);
    const modules=await page.evaluate(()=>({phone:window.Phone.screens,mac:window.Mac.screens}));
    const items=[...originals,...variants];
    for (const [platform,screens] of Object.entries(modules)) {
      for (const [id,title] of screens) {
        const route=platform+'/'+id;
        if(!items.some(item=>item[1]===route)) items.push([platform+'-state-'+id,route,title]);
      }
    }
    await fs.mkdir(path.join(root,'screens'),{recursive:true});
    for (const [file,route] of items) {
      // Reload the document for each still so earlier selections and text
      // cannot affect another specimen.
      await page.goto('about:blank');
      await page.goto(base+'?export=1#'+route);
      const frame=page.locator('#device');
      await frame.locator(':scope > :first-child').waitFor();
      if(file==='phone-13-enter-code') await frame.locator('[data-act="code-input"]').fill('483920');
      if(file==='phone-03-send-text') await frame.locator('textarea').fill('Meet by the station entrance at 10:30. I’ll bring the map.');
      await page.evaluate(()=>document.activeElement.blur());
      await frame.screenshot({path:path.join(root,'screens',file+'.png'),animations:'disabled'});
    }
    await fs.writeFile(path.join(root,'atlas.html'),writeAtlas(items));
    await writeGuide();
    await cover(page);
    await page.setViewportSize({width:1024,height:1024});
    await page.setContent('<style>*{margin:0}img{display:block;width:1024px;height:1024px}</style><img src="assets/app-icon.svg" alt="">');
    await page.locator('img').evaluate(img=>img.decode());
    await page.screenshot({path:path.join(root,'assets','app-icon-1024.png'),omitBackground:true,scale:'css'});
    if(errors.length) throw new Error([...new Set(errors)].join('\n'));
    await writeHandoff(items);
    console.log('Exported '+items.length+' screen PNGs, atlas, guide, overview and design handoff ZIP.');
  } finally {await b.close();}
})().catch(error=>{console.error(error);process.exitCode=1});
