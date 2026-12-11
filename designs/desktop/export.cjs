// Run from the project root with playwright, marked and a local Chrome installation.
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const {fileURLToPath, pathToFileURL} = require('node:url');
const {chromium} = require('playwright');

const root = __dirname;
const source = pathToFileURL(path.join(root, 'index.html')).href;
const platforms = {mac:'macOS', windows:'Windows'};
const sizes = [
  ['mac-compact', 'mac/home?size=compact', 'Compact Mac window'],
  ['mac-wide', 'mac/home?size=wide', 'Wide Mac window'],
  ['mac-maximized', 'mac/home?size=maximized', 'Maximized Mac window'],
  ['windows-compact', 'windows/home?size=compact', 'Compact Windows window'],
  ['windows-wide', 'windows/home?size=wide', 'Wide Windows window'],
  ['windows-maximized', 'windows/home?size=maximized', 'Maximized Windows window'],
  ['mac-compact-russian', 'mac/home?size=compact&lang=ru', 'Compact Mac window in Russian'],
  ['windows-dark-serbian', 'windows/home?size=wide&theme=dark&lang=sr', 'Wide Windows window in Serbian · dark']
];
const esc = text => String(text).replace(/[&<>"']/g, ch => ({
  '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'
})[ch]);
const screenshotPath = id => 'screens/' + id + '.png';

function documentFor(title, layout, content) {
  const other = layout === 'atlas' ? '<a href="guide.html">Design guide</a>' : '<a href="atlas.html">Screen atlas</a>';
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} · File Syncer</title><link rel="stylesheet" href="atlas.css"></head>
<body class="${layout}"><nav class="top" aria-label="Design handoff"><a class="brand" href="index.html">File Syncer</a>
<a href="../index.html">Handoff</a><a href="index.html">Interactive preview</a>${other}</nav><main>${content}</main></body></html>\n`;
}

function buildAtlas(items) {
  const groups = {size:'Window sizes and appearance', ...platforms};
  const links = Object.entries(groups).map(([id,title]) => `<a href="#${id}">${title}</a>`).join('');
  const sections = Object.entries(groups).map(([group, label]) => {
    const cards = items.filter(item => item.group === group).map(item => {
      const url = 'index.html#' + esc(item.route);
      const title = esc(item.title);
      const png = screenshotPath(item.id);
      return `<figure><a class="thumbnail" href="${url}" aria-label="Open ${title}"><img src="${png}" loading="lazy" alt=""></a>
<figcaption><a class="title" href="${url}">${title}</a><a class="mark-screen" href="../review/index.html#${esc(item.id)}">Mark</a><a class="image-link" href="${png}" aria-label="Full-size PNG of ${title}">PNG</a></figcaption></figure>`;
    });
    return `<section id="${group}"><h2>${label}</h2><div class="gallery">${cards.join('\n')}</div></section>`;
  });
  return documentFor('Desktop screen atlas', 'atlas',
    `<h1>Desktop screen atlas</h1><p>Choose a window to open the interactive design, or open its PNG at full size.</p>
<nav class="sections" aria-label="Jump to screens">${links}</nav>${sections.join('\n')}`);
}

async function buildGuide() {
  const {marked} = await import(pathToFileURL(require.resolve('marked')).href);
  const guide = await fs.readFile(path.join(root, 'GUIDE.md'), 'utf8');
  const html = marked.parse(guide).replaceAll('<table>', '<div class="table-scroll"><table>').replaceAll('</table>', '</table></div>');
  return documentFor('Desktop design guide', 'guide', html);
}

async function openScene(page, route) {
  const [platform, scene] = route.split('?')[0].split('/');
  await page.goto('about:blank');
  await page.goto(source + '#' + route);
  const frame = page.locator(`#device[data-platform="${platform}"][data-screen="${scene}"]`);
  await frame.waitFor({state:'visible'});
  await page.evaluate(() => document.fonts.ready);
  return frame;
}

async function catalog(page) {
  const items = [];
  for (const platform of Object.keys(platforms)) {
    await openScene(page, platform + '/home');
    const options = await page.locator('#jump option').evaluateAll(list => list.map(option => [option.value, option.textContent.trim()]));
    assert.ok(options.length, 'No scenes declared for ' + platform);
    for (const [id, title] of options) items.push({group:platform, id:platform + '-' + id, route:platform + '/' + id, title});
  }
  for (const [id, route, title] of sizes) items.push({group:'size', id, route, title});
  assert.equal(new Set(items.map(item => item.id)).size, items.length, 'Duplicate export name');
  return items;
}

async function buildOverview(page) {
  await page.setViewportSize({width: 1600, height: 820});
  await page.goto(source);
  const views = [
    ['Compact · macOS', 'mac-compact'],
    ['Maximized · Windows', 'windows-maximized']
  ].map(([caption,id]) => `<figure><figcaption>${caption}</figcaption><div><img src="${screenshotPath(id)}" alt=""></div></figure>`).join('');
  await page.setContent(`<!doctype html><meta charset="utf-8"><style>
    * {box-sizing:border-box}
    body {margin:0;background:#edf0ec;color:#232832;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Arial,sans-serif}
    header {height:78px;display:flex;align-items:center;justify-content:space-between;padding:0 42px;background:#fafbf8;border-bottom:1px solid #d8dcd7}
    header strong {font-size:27px;letter-spacing:-1.2px} h1,figcaption {font-size:18px;letter-spacing:-.4px;font-weight:600;margin:0}
    main {display:grid;grid-template-columns:420px minmax(0,1fr);gap:24px;padding:28px 32px 36px}
    figure {margin:0;min-width:0} figcaption {margin:0 0 14px}
    figure div {height:635px;display:flex;justify-content:center;align-items:center}
    figure img {display:block;width:auto;max-width:100%;max-height:100%;object-fit:contain;border-radius:9px;box-shadow:0 0 0 1px #2c334323,0 10px 28px #2c334321}
  </style><header><strong>File Syncer</strong><h1>Desktop transfer design</h1></header><main>${views}</main>`);
  await page.locator('img').evaluateAll(images => Promise.all(images.map(image => image.decode())));
  await page.screenshot({path:path.join(root, 'overview.png'), scale:'css'});
}

async function verify(page, items) {
  const paths = new Set();
  for (const name of ['guide.html', 'atlas.html']) {
    await page.goto(pathToFileURL(path.join(root, name)).href);
    const links = await page.locator('a[href], link[href], img[src]').evaluateAll(elements => elements.map(el => el.href || el.src));
    for (const link of links) {
      const url = new URL(link);
      if (url.protocol !== 'file:') continue;
      paths.add(fileURLToPath(url));
    }
    if (name === 'atlas.html') {
      const images = page.locator('.thumbnail img');
      assert.equal(await images.count(), items.length);
      await images.evaluateAll(nodes => Promise.all(nodes.map(img => {img.loading='eager';return img.decode();})));
    }
  }
  await Promise.all([...paths].map(file => fs.access(file)));
}

async function main() {
  const browser = await chromium.launch(process.env.CHROME_EXECUTABLE ?
    {executablePath:process.env.CHROME_EXECUTABLE, headless:true} : {channel:'chrome', headless:true});
  try {
    const page = await browser.newPage({viewport:{width:1536,height:976}, deviceScaleFactor:1.5,reducedMotion:'reduce'});
    page.setDefaultTimeout(6000);
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('requestfailed', req => errors.push(req.url() + ' ' + req.failure()?.errorText));
    const items = await catalog(page);
    await fs.mkdir(path.join(root,'screens'), {recursive:true});
    const widths = {};
    for (const item of items) {
      const frame = await openScene(page,item.route);
      if (item.group === 'size') {
        assert.ok(await frame.getByRole('checkbox').count(), 'Recipient checkboxes missing on ' + item.route);
        widths[item.id] = (await frame.boundingBox()).width;
      }
      await frame.screenshot({path:path.join(root,screenshotPath(item.id)), animations:'disabled'});
    }
    for (const platform of Object.keys(platforms)) {
      assert.ok(widths[platform+'-compact'] < widths[platform+'-wide'], 'Wide window fixture too small');
      assert.ok(widths[platform+'-wide'] < widths[platform+'-maximized'], 'Maximized window fixture too small');
    }
    await fs.writeFile(path.join(root, 'screens.json'),JSON.stringify(items,null,2)+'\n');
    await fs.writeFile(path.join(root, 'atlas.html'), buildAtlas(items));
    await fs.writeFile(path.join(root, 'guide.html'), await buildGuide());
    await buildOverview(page);
    await verify(page, items);
    assert.deepEqual(errors, [], 'Browser errors during export');
    console.log(`Verified ${items.length} desktop screen PNGs, the atlas, guide and overview.`);
  } finally {
    await browser.close();
  }
}

main().catch(error => {console.error(error); process.exitCode = 1;});
