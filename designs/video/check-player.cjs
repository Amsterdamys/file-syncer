// Optional offline check. Supply playwright-core via NODE_PATH and Chrome via CHROME_PATH.
const assert = require('node:assert/strict');
const {readFileSync} = require('node:fs');
const {join} = require('node:path');
const {pathToFileURL} = require('node:url');
const {chromium} = require('playwright-core');

async function check(page) {
  const {chapters, steps, duration} = await import('./chapters.mjs');
  const player = pathToFileURL(join(__dirname, 'index.html')).href;
  const errors = [];
  page.setDefaultTimeout(8000);
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });

  async function ready(lang) {
    const vtt = readFileSync(join(__dirname, `File-Syncer.${lang}.vtt`), 'utf8');
    const count = vtt.match(/ --> /g)?.length;
    assert(count > 0, `Missing cues for ${lang}`);
    const suffix = lang === 'en' ? '' : '-' + lang;
    assert.equal(await page.textContent('#offline-captions' + suffix), vtt);
    await page.waitForFunction(({count, lang}) => {
      const v = document.querySelector('video');
      return v.readyState >= 2 && !v.seeking && v.textTracks[0]?.language === lang &&
        v.textTracks[0]?.cues?.length === count;
    }, {count, lang});
    const file = lang === 'en' ? 'File-Syncer' : 'File-Syncer.' + lang;
    const media = await page.locator('video').evaluate(v => [
      document.documentElement.lang, v.currentSrc.split('/').pop(), v.poster.split('/').pop(), v.duration
    ]);
    assert.deepEqual(media, [lang, file + '.mp4', file + '-poster.png', duration]);
  }
  async function load(query, lang) {
    await page.goto(player + query);
    await page.locator('video').evaluate(v => { v.muted = true; v.textTracks[0].mode = 'hidden'; });
    await ready(lang);
  }
  const at = () => page.locator('video').evaluate(v => v.currentTime);
  const seek = time => page.locator('video').evaluate((v, t) => {
    v.currentTime = t;
    return v.play();
  }, time);
  const playing = time => page.waitForFunction(t => {
    const v = document.querySelector('video');
    return !v.paused && !v.seeking && v.currentTime >= t && v.currentTime < t + 1;
  }, time);
  const held = time => page.waitForFunction(t => {
    const v = document.querySelector('video');
    return v.paused && !v.seeking && v.currentTime >= t - .12 && v.currentTime < t &&
      !!document.querySelector('#status').textContent;
  }, time);

  await load('', 'en');
  const starts = await page.locator('nav button').evaluateAll(list => list.map(b => +b.dataset.start));
  assert.deepEqual(starts, chapters.map(c => c.start));
  const languages = await page.locator('#language option').evaluateAll(list => list.map(o => o.value));
  for (const [i, {start}] of steps.entries()) {
    await seek(start - .55);
    await held(start);
    const before = await at();
    const lang = languages[(i + 1) % languages.length];
    await page.selectOption('#language', lang);
    await ready(lang);
    await held(start);
    assert(Math.abs(await at() - before) < .02, `Switch moved pause at ${start}`);
    await page.click('#next');
    await playing(start);
  }

  // The already-paired shortcut opens the first of the two transfer steps.
  const photo = steps.at(-2).start, send = steps.at(-1).start;
  await page.click('#skip');
  await playing(photo);
  await seek((photo + send) / 2);
  await page.click('#replay');
  await playing(photo);
  await page.uncheck('#pause');
  await seek(send - .35);
  await playing(send + .2);
  await page.locator('nav button').last().click();
  await playing(chapters.at(-1).start);
  await seek(duration - .5);
  await page.waitForFunction(() => document.querySelector('video').ended);

  await page.setViewportSize({width:390, height:844});
  for (const lang of [...languages, 'sr', 'unknown']) {
    await load('?lang=' + lang, lang === 'sr' ? 'sr-Latn' : lang === 'unknown' ? 'en' : lang);
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), lang);
  }
  assert.deepEqual(errors, []);
  console.log(`Player passed offline in ${languages.join(', ')} with ${steps.length} step pauses.`);
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: true, args: ['--disable-background-networking', '--disable-extensions', '--mute-audio']
  });
  try {
    await check(await browser.newPage({offline:true}));
  } finally {
    await browser.close();
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
