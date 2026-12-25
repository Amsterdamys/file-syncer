// Draws every screen of the comparison page. Nothing here is the app's code.

// ---- icons: one drawing each, on a 24 unit grid ------------------------
// b = a body, b2 = a body behind it, bk = a badge standing on a body,
// d = a detail drawn on a body, df = a small filled detail, h = a hole,
// o = a line that belongs to no body.
const GEAR = 'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z';
const IC = {
  files: '<rect class="b2" x="4" y="3.5" width="11" height="13.5" rx="2.2"/><path class="b" d="M10.2 7h5.3l4 4v7.3a2.2 2.2 0 0 1-2.2 2.2h-7.1A2.2 2.2 0 0 1 8 18.3V9.2A2.2 2.2 0 0 1 10.2 7z"/><path class="d" d="M15.3 7.2v3.9h4M11.3 14.6h5M11.3 17.4h3"/>',
  text: '<rect class="b2" x="3.5" y="3.5" width="12.5" height="9" rx="2.4"/><path class="b" d="M9.4 8.8h8.9a2.2 2.2 0 0 1 2.2 2.2v4.6a2.2 2.2 0 0 1-2.2 2.2h-4.9l-3.2 2.7v-2.7h-.8a2.2 2.2 0 0 1-2.2-2.2V11a2.2 2.2 0 0 1 2.2-2.2z"/><path class="d" d="M10.6 12.2h6.6M10.6 14.9h4"/>',
  media: '<rect class="b" x="3.5" y="4.5" width="15" height="13" rx="2.4"/><circle class="df" cx="8" cy="9.2" r="1.45"/><path class="d" d="M3.9 15.4l3.9-3.7 3.4 3.2"/><circle class="bk" cx="17.3" cy="16.7" r="4.5"/><path class="df" d="M16.05 14.6v4.2l3.4-2.1z"/>',
  folders: '<path class="b" d="M3.5 7.2A2.2 2.2 0 0 1 5.7 5h3.4a2 2 0 0 1 1.6.8l1 1.4h6.6a2.2 2.2 0 0 1 2.2 2.2v8.4a2.2 2.2 0 0 1-2.2 2.2H5.7a2.2 2.2 0 0 1-2.2-2.2z"/><path class="d" d="M3.8 10.7h16.4"/>',
  recent: '<path class="b" d="M6.2 3.5h6.3l4 4v10.8a2.2 2.2 0 0 1-2.2 2.2H6.2A2.2 2.2 0 0 1 4 18.3V5.7a2.2 2.2 0 0 1 2.2-2.2z"/><path class="d" d="M12.3 3.7v4h4M7 11.5h4M7 14.5h2.5"/><circle class="bk" cx="16.8" cy="16.8" r="4.6"/><path class="d" d="M16.8 14.6v2.4l1.5 1"/>',
  laptop: '<rect class="b" x="4.5" y="5" width="15" height="10.5" rx="2"/><path class="o" d="M2.8 18.8h18.4"/>',
  phone: '<rect class="b" x="7" y="2.8" width="10" height="18.4" rx="2.6"/><path class="d" d="M10.8 18.2h2.4"/>',
  tablet: '<rect class="b" x="4.5" y="3.2" width="15" height="17.6" rx="2.6"/><path class="d" d="M10.6 17.8h2.8"/>',
  moon: '<path class="b" d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z"/>',
  history: '<path class="o" d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path class="o" d="M3 3v5h5M12 7v5l4 2"/>',
  gear: '<path class="b" d="' + GEAR + '"/><circle class="h" cx="12" cy="12" r="3"/>',
  link: '<path class="o" d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path class="o" d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>',
  sync: '<path class="o" d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path class="o" d="M21 3v5h-5M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path class="o" d="M8 16H3v5"/>',
  check: '<path class="o" d="M20 6 9 17l-5-5"/>',
  chev: '<path class="o" d="m9 6 6 6-6 6"/>',
  down: '<path class="o" d="m6 9 6 6 6-6"/>',
  back: '<path class="o" d="M19 12H5M11 6l-6 6 6 6"/>',
  up: '<path class="o" d="M12 19V5M6 11l6-6 6 6"/>',
  plus: '<path class="o" d="M12 5v14M5 12h14"/>',
  stop: '<rect class="o" x="6" y="6" width="12" height="12" rx="2.2"/>',
  send: '<path class="o" d="M14.54 21.69a.5.5 0 0 0 .93-.03l6.5-19a.5.5 0 0 0-.63-.63l-19 6.5a.5.5 0 0 0-.03.93l7.93 3.18a2 2 0 0 1 1.11 1.11z"/><path class="o" d="m21.85 2.15-10.94 10.94"/>',
  drop: '<path class="o" d="M12 4v11M7 11l5 5 5-5M5 20h14"/>',
  alert: '<path class="o" d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path class="o" d="M12 9.5v4M12 17h.01"/>',
  clock: '<circle class="o" cx="12" cy="12" r="9"/><path class="o" d="M12 7v5l3 2"/>',
  move: '<path class="o" d="M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3"/>',
  file: '<path class="b" d="M7 3.5h6.5l4 4v10.8a2.2 2.2 0 0 1-2.2 2.2H7a2.2 2.2 0 0 1-2.2-2.2V5.7A2.2 2.2 0 0 1 7 3.5z"/><path class="d" d="M13.3 3.7v4h4"/>',
  mark: '<rect x="3.4" y="9.5" width="6.4" height="11" rx="1.7" fill="#fff" stroke="none"/><rect x="8.4" y="4" width="12.4" height="9" rx="1.8" fill="none" stroke="#fff" stroke-width="1.9"/><path d="M12 17.2h5.2m-2-2 2 2-2 2" fill="none" stroke="#fff" stroke-width="1.9"/>',
};
function I(name, size, sw) {
  return '<svg class="ic" viewBox="0 0 24 24" style="--s:' + (size || 24) + 'px' + (sw ? ';--sw:' + sw : '') + '">' + IC[name] + '</svg>';
}

// ---- words: the app's own, in English and in Russian -------------------
// The Russian ones are the app's (l10n.dart) where the app has them; the
// few new lines of these drawings are close guesses, for length only.
const W = {
  en: {
    sendTo: 'Send to', sel: (n) => n + ' selected', selectAll: 'Select all', search: 'Search again',
    count: (a, b) => '<span class="g">' + a + ' online</span>' + (b ? ' · ' + b + ' offline' : ''),
    what: 'What to send', byLink: 'By link', files: 'Files', text: 'Text', media: 'Media', folders: 'Folders',
    recent: 'Recent files', sync: 'Auto-sync', syncLine: '2 folders · up to date', online: 'Online', offline: 'Offline',
    ago: '3 hours ago', activity: 'Activity', settings: 'Settings', drop: 'Or drag files and folders into this window',
    dropHere: 'Drop files and folders here', orChoose: 'or choose what to send',
    sendN: (n) => 'Send to ' + n + ' devices', shareLink: 'Share by link', shareSub: 'For someone without the app',
    add: 'Add another device',
  },
  ru: {
    sendTo: 'Куда отправить', sel: (n) => 'Выбрано: ' + n, selectAll: 'Выбрать все', search: 'Искать снова',
    count: (a, b) => '<span class="g">' + a + ' в сети</span>' + (b ? ' · ' + b + ' не в сети' : ''),
    what: 'Что отправить', byLink: 'По ссылке', files: 'Файлы', text: 'Текст', media: 'Медиа', folders: 'Папки',
    recent: 'Недавние файлы', sync: 'Автокопирование', syncLine: '2 папки · всё скопировано', online: 'В сети', offline: 'Не в сети',
    ago: '3 ч назад', activity: 'История передач', settings: 'Настройки', drop: 'Или перетащите файлы и папки в это окно',
    dropHere: 'Перетащите сюда файлы и папки', orChoose: 'или выберите, что отправить',
    sendN: (n) => 'Отправить на ' + n + ' устройства', shareLink: 'Поделиться по ссылке', shareSub: 'Для того, у кого нет приложения',
    add: 'Добавить ещё устройство',
  },
};

function devices(stress, computer) {
  const three = computer
    ? [['Pixel 8', 'phone', 1, 1], ['iPad', 'tablet', 1, 1], ['Windows laptop', 'laptop', 0, 0]]
    : [['MacBook Pro', 'laptop', 1, 1], ['iPad', 'tablet', 1, 1], ['Windows laptop', 'laptop', 0, 0]];
  if (!stress) return three;
  const more = computer
    ? [['Pixel 8', 'phone', 1, 1], ['iPad', 'tablet', 1, 1], ['Ноутбук Windows', 'laptop', 0, 0],
       ['MacBook Pro Джордана', 'laptop', 1, 0], ['Планшет на кухне', 'tablet', 0, 0], ['Телефон', 'phone', 1, 0]]
    : [['MacBook Pro', 'laptop', 1, 1], ['iPad', 'tablet', 1, 1], ['Ноутбук Windows', 'laptop', 0, 0],
       ['MacBook Pro Джордана', 'laptop', 1, 0], ['Планшет на кухне', 'tablet', 0, 0], ['Pixel 8', 'phone', 1, 0]];
  return more;
}
const cls = (d) => (d[3] ? ' sel' : '') + (d[2] ? ' on' : ' off');
const tally = (ds) => [ds.filter((d) => d[3]).length, ds.filter((d) => d[2]).length, ds.filter((d) => !d[2]).length];

// ---- parts -------------------------------------------------------------
const statusBar = '<div class="sb"><b>9:41</b><span><u></u><u></u></span></div>';
const gesture = '<div class="gb"><i></i></div>';
const logo = '<span class="logo"><svg viewBox="0 0 24 24" width="19" height="19">' + IC.mark + '</svg></span>';
function phoneBar(t) {
  return '<div class="bar">' + logo + '<span class="brand">File Syncer</span>' +
    '<span class="ib">' + I('moon', 20) + '</span><span class="ib">' + I('history', 20) + '</span><span class="ib">' + I('gear', 20) + '</span></div>';
}
function winBar(t) {
  return '<div class="tb"><i></i><i></i><i></i><span>File Syncer</span></div><div class="wbar">' + logo + '<span class="brand">File Syncer</span>' +
    '<span class="wb">' + I('moon', 17) + '</span><span class="wb">' + I('history', 17) + t.activity + '</span><span class="wb">' + I('gear', 17) + t.settings + '</span></div>';
}
function tile(d, t) {
  return '<div class="tile' + cls(d) + '"><span class="dt"></span>' + (d[3] ? '<span class="chk">' + I('check', 11, 2.6) + '</span>' : '') +
    '<span class="dv">' + I(d[1], 38, 1.35) + '</span><b>' + d[0] + '</b>' + (d[2] ? '' : '<small>' + t.ago + '</small>') + '</div>';
}
function tileBig(d, t) {
  return '<div class="tile big' + cls(d) + '">' + (d[3] ? '<span class="chk">' + I('check', 11, 2.6) + '</span>' : '') +
    '<span class="dv">' + I(d[1], 44, 1.3) + '</span><b>' + d[0] + '</b><span class="st"><span class="dt"></span>' +
    (d[2] ? t.online : t.offline + ' · ' + t.ago) + '</span></div>';
}
function row(d, t, size) {
  return '<div class="row' + cls(d) + '"><span class="dv">' + I(d[1], size || 28, 1.45) + '</span><span class="nm"><b>' + d[0] + '</b>' +
    '<span class="st"><span class="dt"></span>' + (d[2] ? t.online : t.offline + ' · ' + t.ago) + '</span></span>' +
    '<span class="cb">' + (d[3] ? I('check', 13, 2.6) : '') + '</span></div>';
}
function htile(d, t) {
  return '<div class="htile' + cls(d) + '">' + (d[3] ? '<span class="chk">' + I('check', 11, 2.6) + '</span>' : '') +
    '<span class="dv">' + I(d[1], 32, 1.4) + '</span><span><b>' + d[0] + '</b><span class="st"><span class="dt"></span>' +
    (d[2] ? t.online : t.offline) + '</span>' + (d[2] ? '' : '<small>' + t.ago + '</small>') + '</span></div>';
}
function chip(d) {
  return '<span class="chip' + cls(d) + '"><span class="dv">' + I(d[1], 22, 1.6) + '</span>' + d[0] + '<span class="dt"></span>' +
    (d[3] ? '<span class="chk">' + I('check', 11, 2.6) + '</span>' : '') + '</span>';
}
const act = (name, label, size, wide) => '<div class="act' + (wide ? ' wide' : '') + '">' + I(name, size || 42, 1.35) + label + '</div>';
function syncStrip(t) {
  return '<div class="strip">' + I('sync', 19) + '<span class="stx">' + t.sync + '<em>' + t.syncLine + '</em></span><span class="go">' + I('chev', 17) + '</span></div>';
}
function sendHead(t, n, total, withLinks) {
  return '<div class="hrow"><h2>' + t.sendTo + '</h2><span class="count">' + t.sel(n) + '</span><a class="lk">' + t.selectAll + '</a></div>';
}

// ---- Home on a phone ---------------------------------------------------
function homePhone(o) {
  const t = W[o.stress ? 'ru' : 'en'], ds = devices(o.stress, false), [n, on, off] = tally(ds);
  const four = '<div class="acts a22">' + act('files', t.files) + act('text', t.text) + act('media', t.media) + act('folders', t.folders) + '</div>';
  const meta = '<div class="meta"><span>' + t.count(on, off) + '</span><a class="lk">' + t.search + '</a></div>';
  const what = '<div class="grp2"><div class="hrow"><h2>' + t.what + '</h2><a class="lk">' + I('link', 16) + t.byLink + '</a></div>' + four + '</div>';
  let body;
  if (o.layout === '1') {
    const fits = 4, shown = ds.slice(0, fits);
    const pager = ds.length > fits ? '<span class="pg">1–' + fits + (o.stress ? ' из ' : ' of ') + ds.length + I('down', 13, 2.2) + '</span>' : '';
    body = '<div class="grp1">' + sendHead(t, n) + '<div class="lw"><div class="list">' + shown.map((d) => row(d, t)).join('') + '</div>' +
      (ds.length > fits ? '<span class="lane"><i></i></span>' : '') + '</div>' + meta.replace('<span>', pager + '<span>') + '</div>' + what + syncStrip(t);
  } else if (o.layout === '2') {
    body = '<div class="grp1">' + sendHead(t, n) + '<div class="tiles t3">' + ds.map((d) => tile(d, t)).join('') + '</div>' + meta + '</div>' + what + syncStrip(t);
  } else {
    body = '<div class="grp1">' + sendHead(t, n) + '<div class="tiles t2">' + ds.map((d) => tileBig(d, t)).join('') + '</div>' + meta + '</div>' + syncStrip(t);
    const sheet = o.sheet
      ? '<div class="scrim"></div><div class="sheet"><div class="grab"></div><h3>' + t.what + '</h3>' +
        [['files', t.files], ['media', t.media], ['text', t.text], ['folders', t.folders]].map((a) =>
          '<div class="srow">' + I(a[0], 28, 1.5) + a[1] + '<span class="go">' + I('chev', 17) + '</span></div>').join('') +
        '<div class="srow">' + I('link', 24) + '<span>' + t.shareLink + '<small>' + t.shareSub + '</small></span><span class="go">' + I('chev', 17) + '</span></div></div>'
      : '';
    return '<div class="phone">' + statusBar + phoneBar(t) + '<div class="body">' + body + '</div>' +
      '<div class="bb"><span class="btn">' + I('send', 18) + t.sendN(n) + '</span></div>' + gesture + sheet + '</div>';
  }
  return '<div class="phone">' + statusBar + phoneBar(t) + '<div class="body">' + body + '</div>' + gesture + '</div>';
}

// ---- Home on a computer ------------------------------------------------
function homeWin(o) {
  const t = W[o.stress ? 'ru' : 'en'], ds = devices(o.stress, true), [n, on, off] = tally(ds);
  const meta = '<div class="meta"><span>' + t.count(on, off) + '</span><a class="lk">' + t.search + '</a></div>';
  const whatHead = '<div class="hrow"><h2>' + t.what + '</h2><a class="lk">' + I('link', 16) + t.byLink + '</a></div>';
  const four = (size) => act('recent', t.recent, size) + act('files', t.files, size) + act('text', t.text, size) + act('folders', t.folders, size);
  let main;
  if (o.layout === '1') {
    main = '<div class="rail">' + sendHead(t, n) + '<div class="lw"><div class="list">' + ds.map((d) => row(d, t, 26)).join('') + '</div></div>' + meta +
      '<a class="lk" style="margin:14px 2px 0">' + I('plus', 16) + t.add + '</a><div class="sp"></div>' + syncStrip(t) + '</div>' +
      '<div class="pane">' + whatHead + '<div class="acts a4">' + four(38) + '</div>' +
      '<div class="drop">' + I('drop', 30, 1.5) + t.drop + '</div></div>';
  } else if (o.layout === '2') {
    main = '<div class="col2">' + sendHead(t, n) + '<div class="tiles t2">' + ds.map((d) => htile(d, t)).join('') + '</div>' + meta +
      '<div class="sp"></div>' + syncStrip(t) + '</div>' +
      '<div class="col2">' + whatHead + '<div class="cards2">' + four(38) + '</div>' +
      '<div class="drop" style="margin-top:10px;flex-direction:row;font-size:12.5px">' + I('drop', 20) + t.drop + '</div></div>';
  } else {
    main = '<div class="pane" style="padding:8px 26px 18px"><div class="hrow"><h2>' + t.sendTo + '</h2><span class="count">' + t.sel(n) + '</span>' +
      '<a class="lk">' + t.selectAll + '</a><a class="lk">' + t.search + '</a></div><div class="chips">' + ds.map(chip).join('') + '</div>' +
      '<div class="drop" style="margin-top:16px"><span style="display:contents">' + I('drop', 34, 1.4) + '</span><b>' + t.dropHere + '</b><span>' + t.orChoose + '</span>' +
      '<div class="acts a4">' + four(30) + '</div><a class="lk" style="margin:4px 0 0">' + I('link', 16) + t.shareLink + '</a></div>' + syncStrip(t) + '</div>';
  }
  return '<div class="win">' + winBar(t) + '<div class="wmain">' + main + '</div></div>';
}

// ---- one more screen: Sending (phone), Auto-sync folders (computer) -----
function sendingPhone() {
  const f = (th, name, size, pct) => '<div class="frow"><span class="fill" style="width:' + pct + '%"></span><span class="th ' + th + '"></span><span><b>' + name +
    '</b><small>' + size + '</small></span><span class="p">' + pct + '%</span></div>';
  const q = (th, name, size, label) => '<div class="frow"><span class="th ' + th + '">' + (label || '') + '</span><span><b>' + name +
    '</b><small>' + size + '</small></span><span class="q">Queued</span></div>';
  return '<div class="phone">' + statusBar + '<div class="bar">' + logo + '<span class="brand">File Syncer</span></div><div class="body">' +
    '<div class="title">Sending</div><div class="sub">Trip · 5 files · 2 devices</div>' +
    '<div class="tabs2"><div class="tab sel">MacBook Pro<small>Sending · 28%</small></div><div class="tab">iPad<small>Next</small></div></div>' +
    '<div class="panel"><div class="top"><span class="up">' + I('up', 19, 2) + '</span><span><b>To MacBook Pro</b><small>56.3 MB of 200.0 MB · 14.0 MB/s</small></span><span class="pct">28%</span></div>' +
    '<div class="pbar"><i></i></div><div class="pf"><span>0 of 5 sent</span><span>Less than a minute left</span></div></div>' +
    '<div class="sec">Sending now · 3</div>' + f('th1', 'Beach.jpg', '18.0 MB', 80) + f('th2', 'Sunset.mov', '63.0 MB', 52) + f('th3', 'Lake.jpg', '24.0 MB', 38) +
    '<div class="sec">Up next · 2</div>' + q('thp', 'Route.pdf', '4.0 MB', 'PDF') + q('th4', 'Coast.mov', '91.0 MB') + '</div>' +
    '<div class="bb"><span class="btn stop">' + I('stop', 16, 2) + 'Stop sending</span><span class="btn quiet">' + I('down', 17, 2) + 'Hide</span></div>' + gesture + '</div>';
}
function autosyncWin() {
  const r = (name, to, kind, pill, label) => '<div class="arow">' + I('folders', 30, 1.45) + '<span><b>' + name + '</b><small>' + I(kind, 15, 1.8) + to +
    '</small></span><span class="pill ' + pill + '">' + (pill === 'good' ? I('check', 11, 2.8) : '') + label + '</span></div>';
  return '<div class="win"><div class="tb"><i></i><i></i><i></i><span>File Syncer</span></div><div class="wbar"><span class="back">' + I('back', 18) +
    '</span><span class="brand" style="font-weight:600">Settings</span></div>' +
    '<div class="ccol"><h1>Auto-sync folders</h1><p>From MacBook Pro</p><div class="list">' +
    r('Trip', 'Pixel 8, iPad', 'phone', 'good', 'Active') + r('Camera', 'iPad, Windows laptop', 'tablet', 'warn', 'Needs attention') +
    r('Screenshots', 'Pixel 8', 'phone', 'idle', 'Paused') + '</div></div>' +
    '<div class="wfoot"><span class="btn">' + I('plus', 16, 2) + 'Add folder</span></div></div>';
}

// ---- the icons side by side --------------------------------------------
function iconBoard() {
  const g = (title, items, size) => '<div class="grp"><h4>' + title + '</h4><div class="igrid">' +
    items.map((i) => '<span>' + I(i[0], size, i[2] || 1.4) + '<small>' + i[1] + '</small></span>').join('') + '</div></div>';
  return '<div class="board">' +
    g('What to send', [['files', 'Files'], ['text', 'Text'], ['media', 'Media'], ['folders', 'Folders'], ['recent', 'Recent']], 40) +
    g('Devices', [['laptop', 'Computer'], ['phone', 'Phone'], ['tablet', 'Tablet']], 40) +
    g('Top bar and links', [['moon', 'Dark', 1.7], ['history', 'Activity', 1.7], ['gear', 'Settings', 1.7], ['link', 'By link', 1.7], ['sync', 'Auto-sync', 1.7]], 24) +
    '<div class="ctx"><div class="acts a22">' + act('files', 'Files', 34) + act('media', 'Media', 34) + '</div>' +
    '<div class="list" style="margin-top:8px">' + row(['MacBook Pro', 'laptop', 1, 1], W.en) + row(['Windows laptop', 'laptop', 0, 0], W.en) + '</div></div></div>';
}

function lum(h) {
  const c = [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255).map((v) => (v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)));
  return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
}
const ratio = (a, b) => ((Math.max(lum(a), lum(b)) + 0.05) / (Math.min(lum(a), lum(b)) + 0.05)).toFixed(1);
function swatches() {
  document.querySelectorAll('[data-swatches]').forEach((el) => {
    const s = SCHEMES[el.dataset.swatches];
    const jobs = [['accent', 'Buttons, links, selected'], ['tint', 'Selected ground'], ['paper', 'Page'], ['surface', 'Cards'], ['ink', 'Text'], ['muted', 'Quiet text'], ['good', 'Online, done'], ['warn', 'Needs attention'], ['bad', 'Offline, stop']];
    el.innerHTML = ['light', 'dark'].map((th) => '<div class="swrow"><em>' + (th === 'light' ? 'Light' : 'Dark') + '</em>' +
      jobs.map((j) => '<i title="' + j[1] + ' ' + s[th][j[0]] + '" style="background:' + s[th][j[0]] + '"></i>').join('') + '</div>').join('') +
      '<p class="nums">Contrast, light: button text ' + ratio(s.light.onAccent, s.light.accent) + ', links ' + ratio(s.light.accent, s.light.surface) +
      ', quiet text ' + ratio(s.light.muted, s.light.paper) + '. Dark: button text ' + ratio(s.dark.onAccent, s.dark.accent) + ', links ' +
      ratio(s.dark.accent, s.dark.surface) + ', quiet text ' + ratio(s.dark.muted, s.dark.paper) + '. (4.5 is the least for text.)</p>';
  });
}

// ---- the chosen look, in the states Home already has --------------------
function rowX(d, t) {
  const st = d.old ? '<span class="st old"><span class="dt"></span>Update File Syncer there</span>'
    : '<span class="st"><span class="dt"></span>' + (d.on ? 'Online' : 'Offline · 3 hours ago') + (d.sub ? ' · ' + d.sub : '') + '</span>';
  return '<div class="row' + (d.sel ? ' sel' : '') + (d.on ? ' on' : ' off') + (d.old ? ' old' : '') + (d.cls ? ' ' + d.cls : '') + '"><span class="dv">' + I(d.k, d.size || 28, 1.45) +
    '</span><span class="nm"><b>' + d.n + '</b>' + st + '</span>' + (d.old ? '' : '<span class="cb">' + (d.sel ? I('check', 13, 2.6) : '') + '</span>') + '</div>';
}
function hp(kind, icon, title, pct, meta) {
  return '<div class="hp ' + kind + '"><span class="hpi">' + I(icon, 17, 2) + '</span><span class="hpt"><span class="hp1"><b>' + title + '</b>' + (pct ? '<b>' + pct + '</b>' : '') +
    '</span>' + (pct ? '<span class="hpb"><i style="width:' + pct + '"></i></span>' : '') + '<small>' + meta + '</small></span>' + I('chev', 16, 2) + '</div>';
}
function panelKinds() {
  return '<div class="pboard"><h4>Running</h4>' +
    hp('', 'up', 'Sending to MacBook Pro', '41%', '656.0 MB left · ~21 sec · 1 more device') +
    hp('in', 'drop', 'Receiving from MacBook Pro', '27%', '821.0 MB left · ~29 sec') +
    hp('', 'up', 'Sending text to MacBook Pro', '', 'Text message') +
    '<h4>Done</h4>' + hp('good', 'check', 'Files saved', '', 'From MacBook Pro') +
    '<h4>Needs a look</h4>' + hp('warn', 'clock', 'MacBook Pro needs to accept', '', 'Waiting for approval · 1 more device') +
    hp('warn', 'clock', 'Waiting for Windows laptop', '', '8:40 left to reconnect · 2 sends waiting') +
    hp('warn', 'alert', 'Receiving interrupted', '', 'From MacBook Pro · 5 of 8 saved') +
    hp('warn', 'alert', 'Delivery incomplete', '', '2 unsent · Review') + '</div>';
}
const D = (n, k, on, sel, more) => Object.assign({ n: n, k: k, on: on, sel: sel }, more || {});
function head(title, count, link) {
  return '<div class="hrow"><h2>' + title + '</h2>' + (count ? '<span class="count">' + count + '</span>' : '') + (link ? '<a class="lk">' + link + '</a>' : '') + '</div>';
}
function metaLine(pager, counts, right) {
  return '<div class="meta">' + (pager ? '<span class="pg">' + pager + I('down', 13, 2.2) + '</span>' : '') + '<span>' + counts + '</span><a class="lk">' + right + '</a></div>';
}
const lane = (top, part) => '<span class="lane"><i style="top:' + top + '%;height:' + part + '%"></i></span>';
function cards(dim) {
  const t = W.en;
  return '<div class="grp2"><div class="hrow"><h2>What to send</h2><a class="lk">' + I('link', 16) + 'By link</a></div><div class="acts a22' + (dim ? ' dim' : '') + '">' +
    act('files', t.files) + act('text', t.text) + act('media', t.media) + act('folders', t.folders) + '</div></div>';
}
const g = (a, b) => '<span class="g">' + a + ' online</span> · ' + b + ' offline';

function keepPhone(o) {
  const t = W.en, s = o.state;
  let top = '', one, two = cards(false), strip = syncStrip(t);
  if (s === 'many') {
    one = head('Send to', '3 selected', 'Select all') + '<div class="lw"><div class="list">' +
      [D('MacBook Pro', 'laptop', 1, 1), D('iPad', 'tablet', 1, 1), D('Studio', 'laptop', 1, 1), D('Tablet', 'tablet', 1, 0)].map((d) => rowX(d, t)).join('') +
      '</div>' + lane(0, 31) + '</div>' + metaLine('1–4 of 13', g(9, 4), 'Search again');
  } else if (s === 'busy') {
    top = hp('', 'up', 'Sending to MacBook Pro', '41%', '656.0 MB left · ~21 sec · 1 more device') +
      hp('in', 'drop', 'Receiving from MacBook Pro', '27%', '821.0 MB left · ~29 sec') + '<div class="viewall">View all 3 transfers</div>';
    one = head('Next send', '2 selected', 'Select all') + '<div class="lw"><div class="list">' +
      [D('MacBook Pro', 'laptop', 1, 1), D('iPad', 'tablet', 1, 1), D('Windows laptop', 'laptop', 0, 0)].map((d) => rowX(d, t)).join('') + '</div></div>' +
      metaLine('', g(2, 1), 'Search again');
    two = cards(true); strip = '';
  } else if (s === 'notes') {
    top = '<div class="prob">' + I('alert', 16, 2) + '<span>Port 8765 is in use. Quit the other copy of File Syncer.</span></div>';
    one = head('Send to', '2 selected', 'Select all') + '<div class="lw"><div class="list">' +
      [D('MacBook Pro', 'laptop', 1, 1), D('Windows laptop', 'laptop', 0, 1), D('iPad', 'tablet', 1, 0, { sub: 'ID ending 5F60' }), D('Studio', 'laptop', 1, 0, { old: 1 })].map((d) => rowX(d, t)).join('') +
      '</div>' + lane(0, 78) + '</div>' + metaLine('1–4 of 5', g(4, 1), 'Search again') + '<div class="note">Wait up to 10 min for offline devices.</div>';
  } else if (s === 'order') {
    one = head('Send to', '2 selected', 'Select all') + '<div class="lw"><div class="list open">' +
      rowX(D('MacBook Pro', 'laptop', 1, 1), t) + rowX(D('Tablet', 'tablet', 1, 0), t) +
      '<div class="row free"></div>' + rowX(D('iPad', 'tablet', 1, 1, { cls: 'lift' }), t) + rowX(D('Desk', 'laptop', 1, 0), t) +
      '</div>' + lane(0, 62) + '</div>' + metaLine('1–4 of 6', g(5, 1), 'Search again') + '<div class="oline">Swap with Tablet</div>';
  } else if (s === 'empty') {
    one = head('Send to', '', '') + '<div class="emp"><h3>No devices yet</h3><p>Add your other device here. It takes six digits, once.</p>' +
      '<span class="btn" style="display:inline-flex;flex:none;height:44px">' + I('plus', 17, 2) + 'Add another device</span>' +
      '<small>Already added? Open File Syncer on it, on the same Wi-Fi.</small></div>' +
      '<div class="links"><a class="lk">Search again</a><a class="lk">Check connection</a></div>';
    two = cards(true); strip = '';
  } else {
    one = head('Send to', '1 selected', 'Select all') + '<div class="lw"><div class="list">' +
      [D('MacBook Pro', 'laptop', 1, 1), D('iPad', 'tablet', 1, 0), D('Windows laptop', 'laptop', 0, 0)].map((d) => rowX(d, t)).join('') + '</div></div>' +
      metaLine('', g(2, 1), 'Search again');
    two = '<div class="shared"><div class="sh1"><span class="shi">' + I('file', 22, 1.6) + '</span><span><b>3 files ready to send</b><small>9.1 MB</small></span></div>' +
      '<p>Choose the devices to send to, then tap Review.</p><div class="sh2"><span class="btn">Review</span><span class="btn quiet">Cancel</span></div>' +
      '<a class="lk" style="margin:10px auto 0;display:flex;justify-content:center">' + I('link', 16) + 'Share by link</a></div>';
  }
  return '<div class="phone">' + statusBar + phoneBar(t) + '<div class="body">' + (top ? '<div class="grp0">' + top + '</div>' : '') +
    '<div class="grp1">' + one + '</div>' + two + strip + '</div>' + gesture + '</div>';
}
function keepWin(o) {
  const t = W.en, s = o.state;
  const four = (dim) => '<div class="acts a4' + (dim ? ' dim' : '') + '">' + act('recent', t.recent, 38) + act('files', t.files, 38) + act('text', t.text, 38) + act('folders', t.folders, 38) + '</div>';
  const whatHead = '<div class="hrow"><h2>What to send</h2><a class="lk">' + I('link', 16) + 'By link</a></div>';
  if (s === 'compact') {
    return '<div class="win compact"><div class="tb"><i></i><i></i><i></i><span>File Syncer</span></div><div class="wbar">' + logo + '<span class="brand">File Syncer</span>' +
      '<span class="wb">' + I('moon', 17) + '</span><span class="wb">' + I('history', 17) + '</span><span class="wb">' + I('gear', 17) + '</span></div>' +
      '<div class="pane" style="padding:4px 18px 16px">' + head('Send to', '3 selected', 'Select all') + '<div class="lw"><div class="list">' +
      [D('Pixel 8', 'phone', 1, 1, { size: 26 }), D('iPad', 'tablet', 1, 1, { size: 26 }), D('Studio', 'laptop', 1, 1, { size: 26 })].map((d) => rowX(d, t)).join('') + '</div>' + lane(0, 23) + '</div>' +
      metaLine('1–3 of 13', g(9, 4), 'Search again') + whatHead + four(false) +
      '<div class="drop" style="flex-direction:row;font-size:12.5px;margin-top:10px">' + I('drop', 20) + t.drop + '</div>' + syncStrip(t) + '</div></div>';
  }
  const many = s === 'many';
  const list = many
    ? [D('Pixel 8', 'phone', 1, 1), D('iPad', 'tablet', 1, 1), D('Studio', 'laptop', 1, 1), D('Tablet', 'tablet', 1, 0), D('Desk', 'laptop', 1, 0), D('Studio iPad', 'tablet', 1, 0), D('Desk laptop', 'laptop', 1, 0)]
    : [D('Pixel 8', 'phone', 1, 1), D('iPad', 'tablet', 1, 1), D('Windows laptop', 'laptop', 0, 0)];
  const topAll = many ? '' : '<div class="wtop"><div class="prob">' + I('alert', 16, 2) + '<span>Notifications are off. Turn them on in System Settings › Notifications.</span></div><div class="hps">' +
    hp('', 'up', 'Sending to Pixel 8', '41%', '656.0 MB left · ~21 sec · 1 more device') + hp('in', 'drop', 'Receiving from Pixel 8', '27%', '821.0 MB left · ~29 sec') + '</div></div>';
  return '<div class="win">' + winBar(t) + topAll + '<div class="wmain"><div class="rail">' + head(many ? 'Send to' : 'Next send', (many ? 3 : 2) + ' selected', 'Select all') +
    '<div class="lw"><div class="list">' + list.map((d) => rowX(Object.assign(d, { size: 26 }), t)).join('') + '</div>' + (many ? lane(0, 54) : '') + '</div>' +
    metaLine(many ? '1–7 of 13' : '', many ? g(9, 4) : g(2, 1), 'Search again') +
    '<a class="lk" style="margin:12px 2px 0">' + I('plus', 16) + t.add + '</a><div class="sp"></div>' + syncStrip(t) + '</div>' +
    '<div class="pane">' + whatHead + four(!many) + '<div class="drop">' + I('drop', 30, 1.5) + t.drop + '</div></div></div></div>';
}

// ---- putting a screen into a frame -------------------------------------
const PAIRED = { now: 'duo', iris: 'duo', cobalt: 'line', lagoon: 'solid' };
const state = { scheme: 'cobalt', theme: 'light', icons: 'line', layout: '1', stress: '' };
const SCREENS = { 'home-phone': homePhone, 'home-win': homeWin, sending: sendingPhone, autosync: autosyncWin, icons: iconBoard, 'keep-phone': keepPhone, 'keep-win': keepWin, panels: panelKinds };

function paint(fr) {
  const follow = (fr.dataset.follow || '').split(' ');
  const pick = (k) => (follow.includes(k) ? state[k] : fr.dataset[k]) || state[k];
  const scheme = pick('scheme'), theme = pick('theme');
  const own = fr.dataset.icons || PAIRED[scheme];
  const icons = state.icons === 'paired' || fr.dataset.lockIcons ? own : state.icons;
  const tokens = SCHEMES[scheme][theme];
  let box = fr.querySelector('.scr');
  if (!box) { box = document.createElement('div'); box.className = 'scr'; fr.prepend(box); }
  for (const k in tokens) box.style.setProperty('--' + k, tokens[k]);
  box.dataset.icons = icons;
  box.style.setProperty('--z', fr.dataset.z || '.72');
  box.innerHTML = SCREENS[fr.dataset.screen]({ layout: pick('layout'), stress: pick('stress') === 'ru', sheet: fr.dataset.sheet === '1', state: fr.dataset.state });
}
function paintAll() { document.querySelectorAll('.fr[data-screen]').forEach(paint); }

function controls() {
  document.querySelectorAll('[data-set]').forEach((b) => {
    b.addEventListener('click', () => {
      const [k, v] = b.dataset.set.split('=');
      state[k] = v;
      document.querySelectorAll('[data-set^="' + k + '="]').forEach((x) => x.setAttribute('aria-pressed', x === b ? 'true' : String(x.dataset.set === b.dataset.set)));
      document.body.dataset[k] = v;
      paintAll();
    });
  });
}
// A link can carry a mix: index.html?scheme=cobalt&theme=dark&icons=line&layout=2&stress=ru
function fromLink() {
  new URLSearchParams(location.search).forEach((v, k) => {
    const b = document.querySelector('[data-set="' + k + '=' + v + '"]');
    if (!b) return;
    state[k] = v;
    document.querySelectorAll('[data-set^="' + k + '="]').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
  });
}
document.addEventListener('DOMContentLoaded', () => { controls(); fromLink(); swatches(); paintAll(); });
