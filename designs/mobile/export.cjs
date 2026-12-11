// From the repository root: node designs/mobile/export.cjs
// Requires Node, the playwright and marked packages, and a local Chrome installation.
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const {pathToFileURL, fileURLToPath} = require('node:url');
const {chromium} = require('playwright');

const root = __dirname;
const index = pathToFileURL(path.join(root, 'index.html')).href;
const platforms = {android: 'Android', iphone: 'iPhone', ipad: 'iPad'};
const variants = [
  ['android-home-dark', 'android/home?theme=dark', 'Home in dark mode'],
  ['android-compact-russian', 'android/recipient-missing?lang=ru&size=small', 'Selected device unavailable · compact Russian'],
  ['iphone-compose-landscape', 'iphone/compose?lang=sr&size=wide', 'Text composer · Serbian landscape'],
  ['iphone-wait-dark', 'iphone/waiting-device?theme=dark', 'Waiting for a device · dark'],
  ['ipad-transfer-wide', 'ipad/sending?size=wide', 'Transfer progress · wide iPad'],
  ['ipad-settings-serbian', 'ipad/settings?lang=sr&theme=dark', 'Settings · Serbian dark'],
  ['android-hidden-wait', 'android/waiting-device', 'Waiting on home', 'Tap Hide to see the wait on home.']
];

const esc = value => String(value).replace(/[&<>"']/g, key =>
  ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}[key]));
const output = (name, text) => fs.writeFile(path.join(root, name), text);
const imagePath = item => 'screens/' + item.id + '.png';

function reviewPage(title, className, body, link, linkName) {
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} · File Syncer</title><link rel="icon" href="assets/app-icon.svg"><link rel="stylesheet" href="reviewer.css"></head>
<body class="${className}"><nav class="top" aria-label="Design handoff"><a class="brand" href="index.html"><img src="assets/app-icon.svg" alt="">File Syncer</a><a href="../index.html">Handoff</a><a href="index.html">Interactive preview</a><a href="${link}">${linkName}</a></nav>
<main>${body}</main></body></html>\n`;
}

function atlas(items) {
  const names = {...platforms, variants: 'Appearance and layout'};
  const sections = Object.entries(names).map(([group, label]) => {
    const cards = items.filter(item => item.group === group).map(item => {
      const url = 'index.html#' + esc(item.route);
      const name = esc(item.title);
      return `<article><a class="thumb" href="${url}" aria-label="Open ${name}"><img loading="lazy" src="${imagePath(item)}" alt=""></a>
<div class="caption"><a class="route" href="${url}">${name}</a><a class="mark-screen" href="../review/index.html#${esc(item.id)}">Mark</a><a class="png" href="${imagePath(item)}" aria-label="Full-size PNG of ${name}">PNG</a>${item.note ? '<small>' + esc(item.note) + '</small>' : ''}</div></article>`;
    });
    return `<section id="${group}"><h2>${label}</h2><div class="gallery">${cards.join('\n')}</div></section>`;
  });
  const nav = Object.entries(names).map(([key, label]) => `<a href="#${key}">${label}</a>`).join('');
  const body = `<h1>Mobile screen atlas</h1><p class="atlas-intro">Choose a screen to open the interactive design. Each PNG captures the visible device screen at its displayed scroll position.</p><nav class="sections" aria-label="Platforms">${nav}</nav>${sections.join('\n')}`;
  return reviewPage('Mobile screen atlas', 'atlas', body, 'guide.html', 'Design guide');
}

async function guide() {
  const {marked} = await import(pathToFileURL(require.resolve('marked')).href);
  const source = await fs.readFile(path.join(root, 'GUIDE.md'), 'utf8');
  const html = marked.parse(source).replaceAll('<table>', '<div class="table-scroll"><table>').replaceAll('</table>', '</table></div>');
  return reviewPage('Mobile design guide', 'guide', html, 'atlas.html', 'Screen atlas');
}

async function openFixture(page, route) {
  // A fresh document owns its own sample selection, timer and job queue.
  await page.goto('about:blank');
  await page.goto(index + '#' + route);
  const [platform, screen] = route.split('?')[0].split('/');
  const frame = page.locator(`#device[data-platform="${platform}"][data-screen="${screen}"]`);
  await frame.locator('#product > :first-child').waitFor({state: 'visible', timeout: 6000});
  await page.evaluate(() => document.fonts.ready);
  return frame;
}

async function catalog(page) {
  const items = [];
  const screenIds = new Set();
  for (const platform of Object.keys(platforms)) {
    await openFixture(page, platform + '/home');
    const options = await page.locator('#jump option').evaluateAll(nodes =>
      nodes.map(option => [option.value, option.textContent.trim()]));
    assert.ok(options.length > 0, 'Platform has no screen options: ' + platform);
    for (const [screen, title] of options) {
      items.push({group:platform, id:platform + '-' + screen, route:platform + '/' + screen, title});
      screenIds.add(screen);
    }
  }
  const declared = await page.evaluate(() => [MobileSend, MobileTransfers, MobileSettings]
    .flatMap(mod => mod.screens.map(([screen]) => screen)));
  assert.deepEqual([...screenIds].sort(), [...new Set(declared)].sort(), 'A declared screen is missing from the reviewer');
  for (const [id, route, title, note] of variants) items.push({group:'variants', id, route, title, note});
  assert.equal(new Set(items.map(item => item.id)).size, items.length, 'Duplicate image name');
  return items;
}

async function capture(page, item) {
  let frame = await openFixture(page, item.route);
  if (item.route.split('?')[0].endsWith('/home')) {
    const devices = frame.getByRole('checkbox');
    assert.ok(await devices.count() > 1, 'Home must show the neighboring devices');
    assert.ok(await frame.getByRole('checkbox', {checked:true}).count(), 'Home sample must show a selected device');
    assert.ok(await frame.getByRole('checkbox', {checked:false}).count(), 'Home sample must show an available choice');
  }
  if (item.id === 'android-hidden-wait') {
    await frame.locator('[data-act="tx-hide"]').click();
    frame = page.locator('#device[data-screen="home"]');
    await frame.locator('[data-act="tx-stop-waiting"]').waitFor();
  }
  if (item.route.split('?')[0].endsWith('/compose')) {
    const text = item.route.includes('lang=sr') ? 'Nađimo se kod stanice u 10:30.' : 'Meet at the station entrance at 10:30.';
    await frame.locator('textarea').fill(text);
    await page.evaluate(() => document.activeElement.blur());
  }
  await frame.screenshot({path: path.join(root, imagePath(item)), animations:'disabled'});
}

async function overview(page) {
  await page.setViewportSize({width: 1200, height: 900});
  await page.goto(index);
  const panels = [
    ['Next send · 2 selected', 'android-home'],
    ['Active send · 3 recipients', 'android-sending'],
    ['Waiting · 1 device left', 'android-waiting-device']
  ];
  const images = panels.map(([title,id]) => `<figure><figcaption>${title}</figcaption><img src="screens/${id}.png" alt=""></figure>`).join('');
  await page.setContent(`<!doctype html><meta charset="utf-8"><style>
    *{box-sizing:border-box}body{margin:0;background:#f0f0ed;color:#22242f;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Arial,sans-serif}
    header{height:89px;display:flex;align-items:center;gap:13px;padding:0 54px;background:#fcfcfa;border-bottom:1px solid #d9dbdc}
    header img{width:42px;height:42px}header strong{font-size:26px;font-weight:680;letter-spacing:-1.1px}
    header h1{font-size:18px;font-weight:550;letter-spacing:-.35px;margin:0 0 0 auto;color:#4b4e5e}
    main{display:grid;grid-template-columns:repeat(3,1fr);gap:25px;margin:29px 45px 0}
    figure{margin:0;display:grid;justify-items:center}figcaption{font-size:19px;line-height:1.3;font-weight:630;letter-spacing:-.55px;margin:0 0 18px}
    figure img{display:block;width:321px;border-radius:23px;outline:3px solid #333541;box-shadow:0 11px 22px #25273224}
  </style><header><img src="assets/app-icon.svg" alt=""><strong>File Syncer</strong><h1>Mobile transfer design</h1></header><main>${images}</main>`);
  await page.evaluate(() => Promise.all([...document.images].map(img => img.decode())));
  await page.screenshot({path: path.join(root, 'overview.png'), scale:'css'});
}

async function verify(page, items) {
  const seen = new Set();
  for (const file of ['guide.html','atlas.html']) {
    const source = pathToFileURL(path.join(root, file)).href;
    await page.goto(source);
    const links = await page.locator('a[href], img[src], link[href]').evaluateAll(elements => elements.map(el => el.href || el.src));
    for (const link of links) {
      const url = new URL(link);
      if (url.protocol !== 'file:') continue;
      const target = fileURLToPath(url);
      if (seen.has(target)) continue;
      seen.add(target);
      await fs.access(target);
    }
    if (file === 'atlas.html') {
      const images = page.locator('a.thumb img');
      assert.equal(await images.count(), items.length);
      const invalid = await images.evaluateAll(async nodes => {
        const result = await Promise.all(nodes.map(async img => {
          img.loading = 'eager';
          await img.decode();
          return img.naturalWidth > 0 && img.naturalHeight > 0;
        }));
        return result.some(ok => !ok);
      });
      assert.equal(invalid, false, 'Invalid screen image in atlas');
    }
  }
}

async function main() {
  const browser = await chromium.launch(process.env.CHROME_EXECUTABLE
    ? {executablePath: process.env.CHROME_EXECUTABLE, headless:true}
    : {channel:'chrome', headless:true});
  const errors = [];
  try {
    const page = await browser.newPage({viewport:{width: 1500, height: 1100}, deviceScaleFactor:1.5, reducedMotion:'reduce'});
    page.on('pageerror', err => errors.push(err.message));
    page.on('requestfailed', req => errors.push(req.url() + ' ' + req.failure()?.errorText));
    const items = await catalog(page);
    await fs.mkdir(path.join(root, 'screens'), {recursive:true});
    for (const item of items) await capture(page, item);
    await output('screens.json', JSON.stringify(items,null,2)+'\n');
    await output('atlas.html', atlas(items));
    await output('guide.html', await guide());
    await overview(page);
    await verify(page, items);
    assert.deepEqual(errors, [], 'Browser errors during export');
    console.log(`Exported and verified ${items.length} screen PNGs, overview.png, atlas.html and guide.html.`);
  } finally {
    await browser.close();
  }
}

main().catch(error => {console.error(error); process.exitCode = 1;});
