#!/usr/bin/env node
// Checks the page behind a shared link (app/assets/link/page.html) in a real
// Chrome: no test of the app can run it. It shares files of its own with
// app/tool/link_page.dart, opens the link in a Chrome without a window and
// with an empty profile, and uses the page as a person would: a wrong code,
// the right one, the downloads, a network that goes away in the middle.
//
//   node tool/check_link_page.mjs [folder for the pictures]
//   node tool/check_link_page.mjs --link http://…#… --code '418 205' [folder]
//
// With --link it opens a link that a real device made and downloads all of
// its files, and compares them with those of the same names in [folder].
//
// Every line it prints is something it saw; the first wrong one ends it
// with an error. With a folder it also leaves a picture of each state
// there, light and dark, to look at.
//
// Needs node 22 or newer, Chrome in /Applications, and dart.
import { spawn } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { connect, createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const given = {};
const rest = [];
for (let i = 2; i < process.argv.length; i++) {
  const named = /^--(link|code)$/.exec(process.argv[i]);
  if (named) given[named[1]] = process.argv[++i];
  else rest.push(process.argv[i]);
}
const pictures = !given.link && rest[0] && resolve(rest[0]);
if (pictures) mkdirSync(pictures, { recursive: true });
const work = mkdtempSync(join(tmpdir(), 'link-page-'));
const started = [];
const wait = (ms) => new Promise((go) => setTimeout(go, ms));
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');

async function until(what, look, seconds = 15) {
  const end = Date.now() + seconds * 1000;
  for (;;) {
    const seen = await look();
    if (seen) return seen;
    if (Date.now() > end) throw new Error(`never seen: ${what}`);
    await wait(50);
  }
}
const ok = (what) => console.log(`  ok  ${what}`);
function must(what, is) {
  if (!is) throw new Error(`wrong: ${what}`);
  ok(what);
}

// What is shared. One name is written as markup on purpose.
const files = join(work, 'files');
mkdirSync(files);
copyFileSync(join(root, 'designs/screenshots/desktop/mac-compact.png'), join(files, 'Пляж & море.png'));
writeFileSync(join(files, 'Report.pdf'), randomBytes(700_123));
writeFileSync(join(files, 'Film.mp4'), randomBytes(60 * 262_144));
writeFileSync(join(files, 'empty.txt'), '');
writeFileSync(join(files, '<img src=x onerror=boom()>.txt'), 'only a name');
// And a folder: its file is named with where it lies, and saved without.
const trip = join(work, 'Trip');
mkdirSync(join(trip, 'day 1'), { recursive: true });
writeFileSync(join(trip, 'day 1', 'b.bin'), randomBytes(5000));
// More than a browser fetches from one device at the same time.
const crowd = Array.from({ length: 9 }, (_, i) => `Photo ${i + 1}.mp4`);
for (const name of crowd) writeFileSync(join(work, name), randomBytes(2_000_000));

/** Shares [names] with the app's own server; its link, its code, and what it says. */
async function share(names) {
  const dart = spawn('dart', ['run', 'tool/link_page.dart', ...names.map((name) => resolve(files, name))], { cwd: join(root, 'app') });
  started.push(dart);
  let said = '';
  dart.stdout.on('data', (data) => { said += data; });
  dart.stderr.on('data', (data) => { said += data; });
  const [, link, code] = await until('the link', () => /(http:\S+#\S+)\n(\d{3} \d{3})/.exec(said), 60);
  return { link, code, said: () => said, stop: () => dart.kill('SIGINT') };
}

/** A line to [link]'s server that can be cut, or held so that nothing moves. */
async function line(link) {
  const to = new URL(link);
  const server = Number(to.port);
  const open = new Set();
  let up = true;
  const door = createServer((near) => {
    if (!up) return near.destroy();
    const far = connect(server, to.hostname);
    open.add(near).add(far);
    for (const [one, other] of [[near, far], [far, near]]) {
      one.pipe(other);
      one.on('error', () => other.destroy());
      one.on('close', () => { other.destroy(); open.delete(one); });
    }
  });
  await new Promise((go) => door.listen(0, '127.0.0.1', go));
  to.port = door.address().port;
  started.push({ kill: () => { door.close(); open.forEach((one) => one.destroy()); } });
  return {
    link: to.href,
    cut: () => { up = false; open.forEach((one) => one.destroy()); },
    hold: () => open.forEach((one) => { one.unpipe(); one.pause(); }),
    mend: () => { up = true; },
  };
}

/** A tab of the browser, over its debugging port. */
class Tab {
  static async open(port) {
    const made = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' })).json();
    const tab = new Tab();
    tab.socket = new WebSocket(made.webSocketDebuggerUrl);
    tab.waiting = new Map();
    tab.asked = [];
    tab.trouble = [];
    tab.next = 1;
    tab.socket.onmessage = ({ data }) => {
      const { id, result, error, method, params } = JSON.parse(data);
      if (id) {
        const [good, bad] = tab.waiting.get(id);
        tab.waiting.delete(id);
        return error ? bad(new Error(error.message)) : good(result);
      }
      if (method === 'Network.requestWillBeSent') tab.asked.push(params.request);
      if (method === 'Runtime.exceptionThrown') tab.trouble.push(params.exceptionDetails.exception?.description ?? params.exceptionDetails.text);
      if (method === 'Log.entryAdded' && params.entry.source === 'security') tab.trouble.push(params.entry.text);
    };
    await new Promise((go) => { tab.socket.onopen = go; });
    for (const part of ['Page', 'Runtime', 'Network', 'Log']) await tab.send(`${part}.enable`);
    return tab;
  }

  send(method, params = {}) {
    const id = this.next++;
    this.socket.send(JSON.stringify({ id, method, params }));
    return new Promise((good, bad) => this.waiting.set(id, [good, bad]));
  }

  async run(expression) {
    const { result, exceptionDetails } = await this.send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true, userGesture: true });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  }

  text() { return this.run('document.querySelector("main").innerText'); }
  sees(words, seconds) { return until(`"${words}"`, async () => (await this.text()).includes(words), seconds); }

  async look(language, { dark = false, width = 390, height = 780 } = {}) {
    const agent = (await this.send('Browser.getVersion')).userAgent.replace('HeadlessChrome', 'Chrome');
    await this.send('Network.setUserAgentOverride', { userAgent: agent, acceptLanguage: language });
    await this.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: dark ? 'dark' : 'light' }] });
    await this.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 2, mobile: width < 600 });
  }

  async go(link) {
    await this.run('window.old = true');
    await this.send('Page.navigate', { url: 'about:blank' });
    await this.send('Page.navigate', { url: link });
    await until('the page', () => this.run('!window.old && document.readyState === "complete" && !!document.querySelector("h1")').catch(() => false));
  }

  async give(code) {
    await this.run('document.querySelector("#code").focus()');
    await this.send('Input.insertText', { text: code });
    await this.run('document.querySelector("form button").click()');
  }

  /** A click of the mouse on the button of the file [name], as a person makes it. */
  async press(name) {
    const at = await this.run(`(() => {
      const button = [...document.querySelectorAll('.file')].find((f) => f.querySelector('b').textContent === ${JSON.stringify(name)}).querySelector('button');
      button.scrollIntoView({ block: 'center', behavior: 'instant' });
      const { x, y, width, height } = button.getBoundingClientRect();
      return { x: x + width / 2, y: y + height / 2 };
    })()`);
    for (const type of ['mousePressed', 'mouseReleased']) await this.send('Input.dispatchMouseEvent', { type, ...at, button: 'left', clickCount: 1 });
  }

  async picture(name) {
    if (!pictures) return;
    const { data } = await this.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true });
    writeFileSync(join(pictures, `${name}.png`), Buffer.from(data, 'base64'));
  }
}

const profile = join(work, 'profile');
const saved = join(work, 'saved');
mkdirSync(saved);

/** A tab of a Chrome without a window, which saves into [saved]. */
async function browser() {
  const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
    '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check', 'about:blank',
  ], { stdio: 'ignore' });
  started.push(chrome);
  const active = join(profile, 'DevToolsActivePort');
  const port = await until('Chrome', () => existsSync(active) && readFileSync(active, 'utf8').split('\n')[0], 30);
  const tab = await Tab.open(port);
  await tab.send('Page.setDownloadBehavior', { behavior: 'allow', downloadPath: saved });
  await tab.look('en-US');
  return tab;
}

/** Downloads all that a real device shares, and compares it with [originals]. */
async function device(link, code, originals) {
  const tab = await browser();
  await tab.go(link);
  await tab.sees('Someone shares a file with you');
  await tab.give(code);
  await tab.sees('Download');
  const names = await tab.run('[...document.querySelectorAll(".file b")].map((b) => b.textContent)');
  console.log(`  ${names.length} files`);
  for (const name of names) {
    const own = name.split('/').pop();
    const at = join(saved, own);
    const began = Date.now();
    await tab.press(name);
    await until(`${name} on the disk`, () => existsSync(at), 600);
    const took = (Date.now() - began) / 1000;
    const bytes = readFileSync(at);
    const speed = `${(bytes.length / 1e6).toFixed(1)} MB in ${took.toFixed(1)} s`;
    if (originals) must(`${name} arrived byte for byte (${speed})`, sha(bytes) === sha(readFileSync(join(originals, own))));
    else ok(`${name} arrived (${speed})`);
  }
  must('no error and nothing that the policy stopped', tab.trouble.length === 0);
}

async function main() {
  const tab = await browser();
  const [many, alone, folder, full] = await Promise.all([
    share(readdirSync(files)),
    share(['Пляж & море.png']),
    share([trip]),
    share(crowd.map((name) => join(work, name))),
  ]);
  const wrong = many.code === '111 111' ? '222222' : '111111';

  console.log('A link for several files');
  await tab.look('en-US');
  await tab.go(many.link);
  await tab.sees('Someone shares a file with you');
  must('the title is File Syncer', await tab.run('document.title') === 'File Syncer');
  must('nothing of the files stands there before the code', !/Report|Film|MacBook/.test(await tab.run('document.documentElement.outerHTML')));
  must('the button waits for six digits', await tab.run('document.querySelector("form button").disabled'));
  await tab.picture('1-code');
  await tab.give(wrong);
  await tab.sees('Wrong code. Tries left: 4.');
  ok('a wrong code says how many tries are left');
  await tab.picture('2-wrong');

  await tab.give(many.code);
  await tab.sees('From MacBook Pro');
  const text = await tab.text();
  for (const name of readdirSync(files)) must(`it names ${name}`, text.includes(name));
  must('a name is never read as markup', await tab.run('document.querySelectorAll("img").length') === 1 && !tab.trouble.length);
  must('it says until when', /The link works until \d/.test(text));
  must('it explains Chrome\'s question', text.includes('Choose Keep.'));
  await tab.picture('3-files');

  for (const name of readdirSync(files)) {
    await tab.press(name);
    const there = join(saved, name.replace(/[<>"|?*:]/g, '_'));
    // A name that a disk cannot hold is changed by the browser.
    const at = await until(`${name} on the disk`, () => {
      if (existsSync(there)) return there;
      const like = readdirSync(saved).find((one) => !one.endsWith('.crdownload') && sha(readFileSync(join(saved, one))) === sha(readFileSync(join(files, name))));
      return like && join(saved, like);
    }, 30);
    await until(`${name} byte for byte`, () => sha(readFileSync(at)) === sha(readFileSync(join(files, name))));
    ok(`${name} arrived byte for byte`);
  }
  await until('the sender hears of all five', () => (many.said().match(/LinkGiven/g) ?? []).length === 5);
  ok('the sender heard of all five');
  await tab.picture('4-downloaded');

  await tab.go(folder.link);
  await tab.give(folder.code);
  await tab.sees('Trip/day 1/b.bin');
  await tab.press('Trip/day 1/b.bin');
  await until('it', () => existsSync(join(saved, 'b.bin')), 20);
  must('a file of a folder is saved under its own name', sha(readFileSync(join(saved, 'b.bin'))) === sha(readFileSync(join(trip, 'day 1', 'b.bin'))));

  console.log('A network that goes away');
  const wire = await line(many.link);
  await tab.go(wire.link);
  await tab.give(many.code);
  await tab.sees('From MacBook Pro');
  // Slow enough to be caught in the middle.
  const speed = (bytes) => tab.send('Network.emulateNetworkConditions', { offline: false, latency: 0, downloadThroughput: bytes, uploadThroughput: -1 });
  const far = (least) => until(`${least} percent of it`, () => tab.run(`parseFloat([...document.querySelectorAll(".bar i")].map((i) => i.style.width).find(Boolean)) > ${least}`));
  await speed(4e6);
  rmSync(join(saved, 'Film.mp4'));
  const before = tab.asked.length;
  await tab.press('Film.mp4');
  await far(20);
  await tab.picture('5-downloading');
  wire.cut();
  await tab.sees('Trying again');
  ok('it says that the connection broke');
  await tab.picture('5-broken');
  wire.mend();
  await far(45);
  ok('it goes on by itself');
  // Now nothing breaks, and nothing comes either.
  wire.hold();
  await tab.sees('Trying again', 25);
  ok('it finds out that nothing comes any more');
  await speed(-1);
  await until('the film', () => existsSync(join(saved, 'Film.mp4')), 20);
  await until('the film byte for byte', () => sha(readFileSync(join(saved, 'Film.mp4'))) === sha(readFileSync(join(files, 'Film.mp4'))));
  ok('the film arrived byte for byte');
  must('with three requests or more', tab.asked.slice(before).filter((r) => r.url.endsWith('/file')).length >= 3);
  must('of which only the first was for all of it', (many.said().match(/LinkGiving\(2, \d+, 0\)/g) ?? []).length === 1);

  console.log('More files than the browser takes at once');
  await tab.go(full.link);
  await tab.give(full.code);
  await tab.sees('From MacBook Pro');
  await speed(6e6);
  for (const name of crowd) await tab.press(name);
  const lines = () => tab.run('[...document.querySelectorAll(".say")].filter((say) => !say.hidden).map((say) => say.textContent)');
  const waiting = async () => (await lines()).filter((line) => line.startsWith('Waiting for the others')).length;
  await until('the line', async () => (await waiting()) === crowd.length - 4, 5);
  ok('four come, and the others say that they wait');
  await tab.picture('5-crowd');
  let broke = 0;
  await until('all of them', async () => {
    const all = await lines();
    broke += all.filter((line) => line.includes('connection broke')).length;
    return all.filter((line) => /^(Downloaded|Almost done)/.test(line)).length === crowd.length;
  }, 40);
  must('none of them looked broken', broke === 0);
  await speed(-1);
  // This Chrome saves without a question. A person's asks from the second
  // file on that comes without a click, and on Android it then loses some.
  const there = () => crowd.filter((name) => existsSync(join(saved, name)));
  must('after the last click one is saved, the others wait for a click each', await until('it', () => there().length) === 1 && (await lines()).filter((line) => line.startsWith('Almost done')).length === crowd.length - 1);
  await tab.picture('5-ready');
  for (const name of crowd) if (!existsSync(join(saved, name))) await tab.press(name);
  for (const name of crowd) must(`${name} byte for byte`, await until(name, () => existsSync(join(saved, name)) && sha(readFileSync(join(saved, name))) === sha(readFileSync(join(work, name)))));
  must('and all of them say so', (await lines()).every((line) => line.startsWith('Downloaded')));

  console.log('Room in the browser');
  // Two minutes are two seconds here.
  const { identifier } = await tab.send('Page.addScriptToEvaluateOnNewDocument', { source: `{
    const later = setTimeout, revoke = URL.revokeObjectURL.bind(URL);
    window.setTimeout = (what, ms, ...rest) => later(what, ms === 120000 ? 2000 : ms, ...rest);
    window.letGo = 0;
    URL.revokeObjectURL = (url) => { window.letGo++; revoke(url); };
  }` });
  await tab.go(many.link);
  await tab.give(many.code);
  await tab.sees('From MacBook Pro');
  const requests = () => tab.asked.filter((r) => r.url.endsWith('/file')).length;
  for (const [name, again] of [['Report.pdf', 0], ['Film.mp4', 1]]) {
    const at = join(saved, name);
    const same = () => existsSync(at) && sha(readFileSync(at)) === sha(readFileSync(join(files, name)));
    const letGo = await tab.run('letGo');
    rmSync(at);
    await tab.press(name);
    await until(name, same, 20);
    await wait(2500);
    must(`${name} is ${again ? 'let go' : 'kept'} after it was saved`, await tab.run('letGo') - letGo === again);
    rmSync(at);
    const asked = requests();
    await tab.press(name);
    await until(`${name} again`, same, 20);
    must(`and can be saved again${again ? ', from the device' : ''}`, requests() - asked === again);
  }
  await tab.send('Page.removeScriptToEvaluateOnNewDocument', { identifier });

  console.log('A picture alone, in the other languages and in the dark');
  await tab.look('ru-RU', { dark: true });
  await tab.go(alone.link);
  await tab.sees('С вами делятся файлом');
  await tab.picture('6-code-ru-dark');
  await tab.give(alone.code);
  await until('the picture', () => tab.run('(document.querySelector("img") ?? {}).naturalWidth > 100 && !document.querySelector("img").hidden'));
  ok('the picture is shown at once');
  await tab.picture('7-picture-ru-dark');
  await tab.look('sr-Latn-RS', { width: 320, height: 640 });
  await tab.go(alone.link);
  await tab.sees('Neko deli fajl sa vama');
  await tab.give(alone.code);
  await tab.sees('Sa uređaja MacBook Pro');
  await tab.picture('8-picture-sr-small');
  must('nothing is wider than the smallest screen', await tab.run('document.documentElement.scrollWidth <= innerWidth'));

  console.log('What is wrong with a link');
  await tab.look('en-US', { width: 1000, height: 700 });
  await tab.go(many.link.slice(0, -5));
  await tab.sees('This link is not complete');
  await tab.picture('9-cut');
  await tab.go(`${many.link.split('#')[0]}#${'A'.repeat(43)}`);
  await tab.sees('This link is not complete');
  ok('nor is one with a key that no device has');
  await tab.go(`${many.link}.`);
  await tab.sees('Someone shares a file with you');
  ok('a full stop after the link does no harm');
  await tab.go(many.link);
  for (const left of [3, 2, 1]) {
    await tab.give(wrong);
    await tab.sees(`Tries left: ${left}.`);
  }
  await tab.give(wrong);
  await tab.sees('A wrong code was given five times.');
  ok('the fifth wrong code closes it');
  await tab.picture('10-closed');
  await tab.go(alone.link);
  alone.stop();
  await wait(500);
  await tab.give(alone.code);
  await tab.sees('The other device does not answer');
  await tab.picture('11-away');
  await tab.run('document.querySelector("button").click()');
  await tab.sees('Someone shares a file with you');
  ok('a device that does not answer, and a new try');

  console.log('What the browser asked for');
  const own = new Set([many, alone, folder, full, wire].map(({ link }) => new URL(link).origin));
  const asked = tab.asked.filter((r) => !/^(about|blob|data):/.test(r.url));
  must('only the device that shares', asked.every((r) => own.has(new URL(r.url).origin)));
  const keys = [many.link, alone.link].map((link) => link.split('#')[1]);
  must('never with the key or the code in what is sent', asked.every((r) => {
    const sent = JSON.stringify([r.url, r.headers, r.postData ?? '', r.postDataEntries ?? []]);
    return ![...keys, many.code.replace(' ', ''), alone.code.replace(' ', '')].some((secret) => sent.includes(secret));
  }));
  must('no error and nothing that the policy stopped', tab.trouble.length === 0);
}

let failed = false;
try {
  if (given.link) await device(given.link, given.code, rest[0] && resolve(rest[0]));
  else await main();
  console.log('All of it as it should be.');
} catch (error) {
  failed = true;
  console.error(`\n${error.stack}`);
}
for (const one of started) one.kill('SIGINT');
await wait(700);
for (const one of started) one.kill('SIGKILL');
rmSync(work, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
process.exit(failed ? 1 : 0);
