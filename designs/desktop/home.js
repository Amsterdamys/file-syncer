// Desktop Send workspace. The checked devices belong to the next transfer.
window.DesktopHome = (() => {
  const screens = [
    ['home', 'Send workspace'],
    ['home-empty', 'No recipients selected'],
    ['recipient-missing', 'Selected device unavailable'],
    ['no-results', 'No devices found'],
    ['home-active', 'Send with an active transfer'],
    ['home-waiting', 'Waiting transfer on home']
  ];
  const homeIds = new Set(screens.map(([id]) => id));

  function peers(c) {
    const first = ['pixel', 'ipad', 'mac', 'pc'];
    return [...new Set([...first, ...Object.keys(c.devices)])]
      .filter(id => id !== c.localId && Object.hasOwn(c.devices, id));
  }
  function missing(c, id) {
    return c.state.unavailable.includes(id) || c.devices[id].found === false ||
      Boolean(c.state.code && c.state.code !== '483920');
  }
  function workspace(c) {
    if (c.state.desktopHome) return c.state.desktopHome;
    const ui = c.state.desktopHome = {order:[], touched:[], scanning:false};
    c.state.unavailable ||= [];
    if (c.state.initialScreen !== c.screen) return ui;

    if (c.screen === 'home-empty' || c.screen === 'no-results') c.state.recipients = [];
    if (c.screen === 'no-results') c.state.unavailable = peers(c);
    if (c.screen === 'recipient-missing') {
      const unavailable = c.state.recipients.at(-1) || 'ipad';
      c.state.recipients = [...new Set([...c.state.recipients, unavailable])];
      c.state.unavailable = [...new Set([...c.state.unavailable, unavailable])];
    }
    // Catalog examples are seeded only on entry. Returning from a real
    // prototype interaction keeps its own last transfer or quiet workspace.
    const example = {home:'received', 'home-active':'sending', 'home-waiting':'waiting-device'}[c.screen];
    if (example && !c.state.transferJobs?.length) window.MobileTransfers.render({...c, screen:example});
    return ui;
  }
  function listed(c, ui) {
    const visible = peers(c).filter(id => !missing(c,id) || c.state.recipients.includes(id) || ui.touched.includes(id));
    ui.order = [...ui.order.filter(id => visible.includes(id)), ...visible.filter(id => !ui.order.includes(id))];
    return ui.order;
  }
  function number(c, n, fraction = 0) {
    return new Intl.NumberFormat(c.lang, {maximumFractionDigits:fraction}).format(n);
  }
  function countSelected(c) {
    const n = number(c, c.state.recipients.length);
    return c.t(n + ' selected', 'Выбрано: ' + n, 'Izabrano: ' + n);
  }
  function countFiles(c, n) {
    const form = new Intl.PluralRules(c.lang).select(n);
    return number(c,n) + ' ' + c.t(n === 1 ? 'file' : 'files',
      form === 'one' ? 'файл' : form === 'few' ? 'файла' : 'файлов',
      form === 'one' ? 'fajl' : form === 'few' ? 'fajla' : 'fajlova');
  }
  function bytes(c, n) {
    const units = n >= 1e9 ? [1e9,c.t('GB','ГБ','GB')] : n >= 1e6 ? [1e6,c.t('MB','МБ','MB')] :
      n >= 1e3 ? [1e3,c.t('KB','КБ','kB')] : [1,c.t('B','Б','B')];
    return number(c, n / units[0], 1) + ' ' + units[1];
  }
  function recipientRow(c, id) {
    const checked = c.state.recipients.includes(id);
    const warning = missing(c,id) ? '<small class="dh-offline">' +
      c.icon('clock',13) + c.t('Not found in last search','Не найдено при последнем поиске','Poslednja pretraga ga nije pronašla') +
      '</small>' : '';
    return '<label class="dh-device' + (checked ? ' dh-selected' : '') + '">' +
      '<span class="dh-peer-icon">' + c.icon('devices',22) + '</span>' +
      '<span class="dh-peer-name"><strong>' + c.esc(c.devices[id].name) + '</strong>' + warning + '</span>' +
      '<input type="checkbox" data-act="desk-toggle" value="' + c.esc(id) + '"' + (checked ? ' checked' : '') + '>' +
      '<span class="dh-tick" aria-hidden="true">' + c.icon('check',13) + '</span></label>';
  }
  function recipients(c, ui) {
    const ids = listed(c,ui);
    const retry = c.t('Search for devices','Поиск устройств','Potraži uređaje');
    const search = '<button type="button" data-act="desk-search" class="dh-search" aria-label="' +
      c.esc(retry) + '" title="' + c.esc(retry) + '"' + (ui.scanning ? ' disabled' : '') + '>' + c.icon('refresh',17) + '</button>';
    const heading = '<header class="dh-group-heading"><h1 id="dh-targets">' + c.t('Send to','Кому отправить','Pošalji na') + '</h1>' + search + '</header>';
    const none = '<div class="dh-no-peers">' + c.icon('wifi',25) + '<strong>' +
      c.t('No devices found','Устройства не найдены','Nijedan uređaj nije pronađen') +
      '</strong><p>' + c.t('Open File Syncer on another device using the same Wi-Fi and device code.',
        'Откройте File Syncer на другом устройстве с тем же кодом в той же сети Wi-Fi.',
        'Otvorite File Syncer na drugom uređaju sa istim kodom, na istoj Wi-Fi mreži.') + '</p></div>';
    const list = ids.length ?
      '<div class="dh-peers" role="group" aria-labelledby="dh-targets">' + ids.map(id => recipientRow(c,id)).join('') + '</div>' :
      none;
    const counter = ui.scanning ? c.t('Searching…','Поиск…','Traženje…') : countSelected(c);
    const selectAll = ids.length > 1 && ids.some(id => !c.state.recipients.includes(id))
      ? '<button type="button" class="dh-all" data-act="desk-all">' + c.t('Select all','Выбрать все','Izaberi sve') + '</button>' : '';
    return heading + '<div class="dh-recipient-box">' + list + '<div class="dh-selection"><span role="status" aria-live="polite">' +
      counter + '</span>' + selectAll + '</div></div>';
  }
  function sendButton(c, action, glyph, label, disabled) {
    return '<button type="button" class="dh-action" data-act="desk-' + action + '"' + (disabled ? ' disabled' : '') + '>' +
      '<span class="dh-action-icon">' + c.icon(glyph,22) + '</span><b>' + label + '</b>' + c.icon('arrow-right',16) + '</button>';
  }
  function formatIcon(name) {
    if (/\.(mp4|mov|m4v|webm)$/i.test(name)) return 'film';
    if (/\.(jpe?g|png|heic|gif|webp)$/i.test(name)) return 'image';
    return 'file';
  }
  function manifest(c, job) {
    const total = job.files.reduce((sum, f) => sum + f.bytes, 0);
    const rows = job.files.map(file => {
      const icon = formatIcon(file.name);
      return '<li><span class="dh-type dh-' + icon + '">' + c.icon(icon,18) + '</span>' +
        '<span>' + c.esc(file.name) + '</span><small>' + bytes(c,file.bytes) + '</small></li>';
    }).join('');
    return '<div class="dh-manifest"><h3>' + countFiles(c,job.files.length) + '<span> · ' + bytes(c,total) + '</span></h3>' +
      '<ul>' + rows + '</ul></div>';
  }
  function emptyActivity(c) {
    return '<div class="dh-quiet">' + c.icon('activity',22) + '<span>' +
      c.t('No transfers yet','Передач пока нет','Još nema prenosa') + '</span></div>';
  }
  function activity(c) {
    const jobs = c.state.transferJobs || [];
    const summary = window.MobileTransfers.summary(c);
    const single = jobs.length === 1 ? jobs[0] : null;
    const files = single?.kind === 'files' && single.phase === 'finished' ? manifest(c,single) : '';
    const receipt = c.state.textReceipt && !jobs.some(j => ['moving','waiting','approval','offer'].includes(j.phase))
      ? '<div class="dh-receipt">' + c.icon('check-circle',17) + (c.state.textReceipt === 'saved' ?
        c.t('Text saved to receiving folder','Текст сохранён в папке получения','Tekst je sačuvan u prijemnoj fascikli') :
        c.t('Text copied','Текст скопирован','Tekst je kopiran')) + '</div>' : '';
    const compactCount = files && !receipt ? '<small class="dh-brief">' + countFiles(c,single.files.length) + '</small>' : '';
    const body = receipt || (summary ? '<div class="dh-activity-card">' + summary + files + '</div>' : emptyActivity(c));
    return '<section class="dh-activity" aria-labelledby="dh-activity-heading"><header class="dh-group-heading"><h2 id="dh-activity-heading">' +
      c.t('Activity','Передачи','Prenosi') + '</h2>' + compactCount + '</header>' + body + '</section>';
  }
  function render(c) {
    const ui = workspace(c);
    const locked = window.MobileTransfers.locked(c);
    const disabled = !c.state.recipients.length || locked;
    const sending = '<div class="dh-actions">' + sendButton(c,'files','file',c.t('Send file','Отправить файл','Pošalji fajl'),disabled) +
      sendButton(c,'text','text',c.t('Send text','Отправить текст','Pošalji tekst'),disabled) + '</div>';
    return '<div class="dh-home"><div class="dh-layout"><section class="dh-send">' +
      recipients(c,ui) + sending + '</section>' + activity(c) + '</div></div>';
  }
  function act(action, c, el) {
    const ui = workspace(c);
    switch (action) {
      case 'desk-toggle': {
        const ids = listed(c,ui), id = el.value;
        if (!ids.includes(id)) return;
        const selected = new Set(c.state.recipients);
        if (el.checked) selected.add(id); else selected.delete(id);
        ui.touched = [...new Set([...ui.touched,id])];
        c.state.recipients = ids.filter(peer => selected.has(peer));
        c.refresh();
        break;
      }
      case 'desk-all':
        c.state.recipients = listed(c,ui);
        ui.touched = [...new Set([...ui.touched,...c.state.recipients])];
        c.refresh();
        break;
      case 'desk-search':
        if (ui.scanning) return;
        ui.scanning = true;
        c.refresh();
        setTimeout(() => {
          if (!c.isCurrent()) return;
          ui.scanning = false;
          ui.touched = [];
          if (!c.state.code || c.state.code === '483920') c.state.unavailable = [];
          if ([...homeIds].some(id => c.isCurrent(id))) c.refresh();
        }, 900);
        break;
      case 'desk-files': case 'desk-text':
        window.MobileSend.act(action === 'desk-files' ? 'send-files' : 'send-text', c, el);
        break;
    }
  }
  return {screens,render,act};
})();
