/* Home checkboxes set the recipients of the next file or text send. */
(() => {
  const screens = [
    ['home', 'Choose where to send'], ['home-one', 'One device selected'], ['home-empty', 'No devices selected'],
    ['recipients', 'Many nearby devices'], ['searching', 'Searching for devices'],
    ['recipient-missing', 'Remembered recipient not found'], ['no-results', 'No discovery results'],
    ['picker', 'Choose files'], ['source', 'iOS file sources'], ['preparing', 'Preparing iOS files'],
    ['compose', 'Send text']
  ];
  const m = c => c.state.sendUI || (c.state.sendUI = {});
  const uniq = ids => [...new Set(ids)];
  const valid = (c, ids) => uniq(ids || []).filter(id => id !== c.localId && !!c.devices[id]);
  const isIOS = c => c.platform === 'iphone' || c.platform === 'ipad';
  const scopedName = (c, id) => c.esc(c.devices[id].name);
  const fallbackGlyph = (c, id) => c.icon(c.devices[id]?.icon || 'devices', 24);
  const differentCode = c => Boolean(c.state.code && c.state.code !== '483920');
  const noDevice = (c, id) => differentCode(c) || (c.state.unavailable || []).includes(id) || c.devices[id]?.found === false;
  const exceptLocal = c => Object.keys(c.devices).filter(id => id !== c.localId);
  const phrase = (c, en, ru, sr) => c.esc(c.t(en, ru, sr));
  const selected = (c, n) => c.t(n + ' selected', 'Выбрано: ' + n, 'Izabrano: ' + n);
  const sizeText = (c, bytes) => {
    const unit = bytes >= 1e6 ? 1e6 : bytes >= 1e3 ? 1e3 : 1;
    const amount = new Intl.NumberFormat(c.lang, { maximumFractionDigits:1 }).format(bytes / unit);
    const sym = unit === 1e6 ? c.t('MB','МБ','MB') : unit === 1e3 ? c.t('KB','КБ','KB') : c.t('B','Б','B');
    return amount + ' ' + sym;
  };
  const btn = (action, label, style = 'standard', disabled = false) =>
    '<button type="button" class="ms-button ms-' + style + '" data-act="send-' + action + '"' + (disabled ? ' disabled' : '') + '>' + label + '</button>';
  const iconBtn = (c, act, label, glyph) =>
    '<button type="button" class="ms-icon-button" data-act="send-' + act + '" aria-label="' + c.esc(label) + '">' + c.icon(glyph,21) + '</button>';
  const page = (head, content, foot = '', extra = '') =>
    '<section class="ms-page ' + extra + '">' + head + '<div class="ms-body">' + content + '</div>' + (foot ? '<footer class="ms-foot">' + foot + '</footer>' : '') + '</section>';
  const iconBox = (content, kind = '') => '<span class="ms-icon-box '+kind+'" aria-hidden="true">'+content+'</span>';
  const top = c => '<header class="ms-top"><div class="ms-wordmark">'+c.icon('brand',26)+'<b>File Syncer</b></div>'+iconBtn(c,'settings',c.t('Settings','Настройки','Podešavanja'),'settings')+'</header>';
  const subtop = (c, action, label) => '<header class="ms-subtop">'+btn(action,label,'plain')+'</header>';
  const title = (text) => '<h1 class="ms-title">'+text+'</h1>';
  const cancelLabel = c => c.t('Cancel','Отмена','Otkaži');
  const foundNote = c => c.t('Not found in last search','Не найдено при последнем поиске','Poslednja pretraga ga nije pronašla');
  const isLocked = c => Boolean(window.MobileTransfers?.locked(c));

  function textReceipt(c) {
    const receipt = c.state.textReceipt;
    if (!receipt || (c.state.transferJobs || []).some(job=>['moving','waiting','approval','offer'].includes(job.phase))) return '';
    const folder = isIOS(c) ? c.t('Files app › File Syncer','Файлы › File Syncer','Datoteke › File Syncer') : c.state.folder;
    const label = receipt === 'saved' ? c.t('Text saved to '+folder,'Текст сохранён в '+folder,'Tekst je sačuvan u '+folder) : c.t('Text copied','Текст скопирован','Tekst je kopiran');
    return '<div class="ms-idle" role="status">'+c.icon('check-circle',18)+'<span>'+c.esc(label)+'</span></div>';
  }

  function refreshDiscovery(c, delay = 900) {
    const ui = m(c);
    if (ui.searching) return;
    ui.searching = true;
    // The simulated search makes the sample peers available without changing any ticks.
    setTimeout(() => {
      if (!c.isCurrent()) return;
      ui.searching = false;
      ui.touched = [];
      c.state.unavailable = differentCode(c) ? exceptLocal(c) : [];
      if (homeScreens.some(id => c.isCurrent(id))) c.refresh();
    }, delay);
  }

  const homeScreens = ['home','home-one','home-empty','recipients','searching','recipient-missing','no-results'];
  function initHome(c) {
    const ui = m(c);
    if (ui.homeStarted) return;
    ui.homeStarted = true;
    if (c.screen === 'home-one') c.state.recipients = ['mac'];
    if (c.screen === 'home-empty' || c.screen === 'no-results') c.state.recipients = [];
    if (c.screen === 'recipient-missing') {
      c.state.recipients = valid(c,[...c.state.recipients,'pc']);
      c.state.unavailable = valid(c,[...c.state.unavailable,'pc']);
    }
    if (c.screen === 'no-results') c.state.unavailable = exceptLocal(c);
    if (c.screen === 'searching') {
      // Start with the remembered selection. New peers appear unchecked after discovery.
      c.state.unavailable = exceptLocal(c).filter(id => !c.state.recipients.includes(id));
      refreshDiscovery(c,3000);
    }
  }

  function visibleDevices(c) {
    const ui = m(c);
    if (ui.deviceCode !== c.state.code) {
      ui.deviceCode = c.state.code;
      ui.order = [];
      ui.touched = [];
    }
    const found = exceptLocal(c).filter(id => !noDevice(c,id));
    const visible = valid(c,[...found,...c.state.recipients,...ui.touched]);
    // A newly discovered device is appended. Existing rows do not move under a finger.
    ui.order = uniq([...ui.order.filter(id => visible.includes(id)),...visible]);
    return ui.order;
  }

  function deviceList(c, ids, chosen) {
    const ui = m(c);
    const finding = ui.searching;
    const rows = ids.map(id => {
      const tick = chosen.includes(id);
      const note = noDevice(c,id) ? '<small class="ms-missing">'+c.icon('clock',14)+foundNote(c)+'</small>' : '';
      return '<label class="ms-option ms-device-row'+(tick?' is-selected':'')+'">'+iconBox(fallbackGlyph(c,id))+
        '<span class="ms-option-text"><b>'+scopedName(c,id)+'</b>'+note+'</span>'+
        '<input type="checkbox" data-act="send-pick-recipient" value="'+c.esc(id)+'"'+(tick?' checked':'')+'>'+
        '<span class="ms-check" aria-hidden="true">'+c.icon('check',15)+'</span></label>';
    }).join('');
    const retry = btn('search-again',c.t('Search again','Искать ещё раз','Pretraži ponovo'),'plain',ui.searching);
    const miss = chosen.some(id => noDevice(c,id));
    const available = ids.some(id => !noDevice(c,id));
    const none = !available && !finding;
    const scan = finding ? '<div class="ms-searching" role="status"><i></i>'+phrase(c,'Searching Wi-Fi…','Поиск по Wi-Fi…','Pretraga Wi-Fi mreže…')+'</div>' : '';
    let note = '';
    if (none && !ids.length) {
      note = '<div class="ms-empty-note">'+iconBox(c.icon('search',23))+'<h2>'+phrase(c,'No devices found','Устройства не найдены','Nema pronađenih uređaja')+'</h2><p>'+
        phrase(c,'Open File Syncer on the other device. Check that both devices use the same Wi-Fi and code. A VPN can hide devices.','Откройте File Syncer на другом устройстве. Проверьте, что сеть Wi-Fi и код совпадают. VPN может скрывать устройства.','Otvorite File Syncer na drugom uređaju. Proverite da li oba uređaja koriste istu Wi-Fi mrežu i kôd. VPN može da sakrije uređaje.')+'</p>'+retry+'</div>';
    } else if (!finding && ids.some(id=>noDevice(c,id))) {
      note = '<div class="ms-discovery-note">'+(miss?'<p>'+phrase(c,'File Syncer waits up to 10 minutes for a selected device to return.','File Syncer ждёт выбранное устройство до 10 минут.','File Syncer čeka izabrani uređaj do 10 minuta.')+'</p>':'')+retry+'</div>';
    }
    const selectAll = ids.length>1 ? btn('all',c.t('Select all','Выбрать все','Izaberi sve'),'plain',chosen.length===ids.length) : '';
    return '<section class="ms-targets" aria-labelledby="ms-send-to"><div class="ms-heading"><div><h1 id="ms-send-to" class="ms-title">'+c.t('Send to','Кому отправить','Pošalji na')+
      '</h1><span class="ms-selected" role="status">'+c.esc(selected(c,chosen.length))+'</span></div>'+selectAll+'</div>'+
      '<div class="ms-device-scroll">'+(rows?'<div class="ms-options ms-devices" role="group" aria-labelledby="ms-send-to">'+rows+'</div>':'')+
      scan+note+'</div></section>';
  }

  function home(c) {
    initHome(c);
    const ids = visibleDevices(c), chosen = valid(c,c.state.recipients);
    const target = deviceList(c,ids,chosen);
    const canSend = !!chosen.length && !isLocked(c);
    const action = (a, glyph, text) => '<button data-act="send-'+a+'" type="button" class="ms-action"'+(canSend?'':' disabled')+'><span class="ms-action-top">'+iconBox(c.icon(glyph,24),'ms-action-icon')+c.icon('arrow-right',16)+'</span><strong>'+text+'</strong></button>';
    const actions = '<div class="ms-actions">'+action('files','file',c.t('Send file','Отправить файл','Pošalji fajl'))+
      action('text','text',c.t('Send text','Отправить текст','Pošalji tekst'))+'</div>';
    const summary = window.MobileTransfers?.summary(c) || '';
    const status = (textReceipt(c)+summary) || '<div class="ms-idle" role="status">'+c.icon(chosen.length?'wifi':'devices',18)+'<span>'+
      (!chosen.length?c.t('Choose a recipient to start sending.','Выберите получателя для отправки.','Izaberite primaoca da počnete slanje.'):c.t('Ready to send and receive','Можно отправлять и принимать','Spremno za slanje i prijem'))+'</span></div>';
    return page(top(c),'<div class="ms-home-content"><div class="ms-home-tools">'+target+actions+'</div><div class="ms-status">'+status+'</div></div>','','ms-home');
  }

  const sourceButtons = (c,a,glyph,label) => '<button type="button" data-act="send-'+a+'" class="ms-source-choice">'+iconBox(c.icon(glyph,24))+'<strong>'+label+'</strong>'+c.icon('chevron-right',19)+'</button>';
  function sources(c) {
    const heading = title(c.t('Choose files','Выберите файлы','Izaberite fajlove'));
    return page(subtop(c,'back',cancelLabel(c)),heading+'<div class="ms-sources">'+
      sourceButtons(c,'media-picker','image',c.t('Photos and videos','Фото и видео','Fotografije i video-zapisi'))+
      sourceButtons(c,'document-picker','folder',c.t('Files','Файлы','Fajlovi'))+'</div>');
  }
  function pickedFiles(c) {
    return m(c).pickIds || [];
  }
  function filePool(c) {
    if (m(c).source !== 'media') return c.sampleFiles;
    return c.sampleFiles.filter(f => /\.(jpe?g|png|heic|gif|webp|mp4|mov)$/i.test(f.name));
  }
  function picker(c) {
    const ids = pickedFiles(c), media = m(c).source === 'media';
    const heading = media ? c.t('Photos and videos','Фото и видео','Fotografije i video-zapisi') : c.t('Choose files','Выберите файлы','Izaberite fajlove');
    const rows = filePool(c).map(f=>{
      const tick = ids.includes(String(f.id)), photo = /\.(png|jpe?g|heic|mov|mp4|webp)$/i.test(f.name);
      return '<label class="ms-option'+(tick?' is-selected':'')+'">'+iconBox(c.icon(photo?'image':'file',23))+
        '<span class="ms-option-text"><b>'+c.esc(f.name)+'</b><small>'+c.esc(sizeText(c,f.bytes))+'</small></span>'+
        '<input type="checkbox" data-act="send-pick-file" value="'+c.esc(f.id)+'"'+(tick?' checked':'')+'><span class="ms-check" aria-hidden="true">'+c.icon('check',14)+'</span></label>';
    }).join('');
    const body = title(heading)+'<div class="ms-list-tools"><span>'+c.esc(selected(c,ids.length))+'</span></div><div class="ms-options">'+rows+'</div>';
    return page(subtop(c,'back',cancelLabel(c)),body,btn('confirm-files',c.t('Select','Выбрать','Izaberi'),'primary',!ids.length),'ms-picker');
  }
  function preparing(c) {
    return page(subtop(c,'back',cancelLabel(c)),title(c.t('Preparing files','Подготовка файлов','Priprema fajlova'))+
      '<div class="ms-searching" role="status"><i></i>'+c.t('Getting your selection ready…','Готовим выбранные файлы…','Pripremamo izabrane fajlove…')+'</div>');
  }
  function compose(c) {
    const ui = m(c);
    const text = ui.editor ?? (c.state.textDraft || '');
    const ids = valid(c,ui.editorTargets || c.state.recipients);
    const heading = title(c.t('Send text','Отправить текст','Pošalji tekst'));
    const recipientNames = ids.map(id=>'<span class="ms-recipient-chip">'+c.icon(c.devices[id].icon || 'devices',15)+scopedName(c,id)+'</span>').join('');
    const field = '<label class="ms-compose-label" for="ms-content">'+c.t('Message','Сообщение','Poruka')+'</label>'+
      '<textarea id="ms-content" class="ms-editor" data-act="send-content" placeholder="'+c.esc(c.t('Type or paste text','Введите или вставьте текст','Unesite ili nalepite tekst'))+'">'+c.esc(text)+'</textarea>';
    const content = heading+'<div class="ms-compose-to"><span>'+c.t('To','Кому','Za')+'</span><div>'+recipientNames+'</div></div>'+field;
    const submit = btn('submit-text',c.icon('send',17)+c.t('Send text','Отправить текст','Pošalji tekst'),'primary',!text.trim() || !ids.length);
    return page(subtop(c,'cancel-text',cancelLabel(c)),content,submit,'ms-compose');
  }

  function render(c) {
    switch (c.screen) {
      case 'source': return sources(c);
      case 'picker': return picker(c);
      case 'preparing': return preparing(c);
      case 'compose': return compose(c);
      default: return home(c);
    }
  }
  function refreshOption(c,el) {
    const keepFocus = el.matches(':focus-visible');
    c.refresh();
    if (keepFocus) document.querySelector('[data-act="'+el.dataset.act+'"][value="'+CSS.escape(el.value)+'"]')?.focus({preventScroll:true});
  }
  function returnHome(c,opener) {
    c.go('home');
    if (c.isCurrent('home')) document.querySelector('.ms-home [data-act="send-'+opener+'"]')?.focus({preventScroll:true});
  }
  function act(raw, c, el) {
    const action = raw.replace(/^send-/,''), ui = m(c);
    switch (action) {
      case 'settings': c.go('settings'); break;
      case 'search-again':
        refreshDiscovery(c); c.refresh(); break;
      case 'pick-recipient': {
        const rows = visibleDevices(c), id = el.value;
        if (!rows.includes(id)) return;
        ui.touched = uniq([...ui.touched,id]);
        const selection = new Set(c.state.recipients);
        if (el.checked) selection.add(id); else selection.delete(id);
        c.state.recipients = rows.filter(peer => selection.has(peer));
        refreshOption(c,el); break;
      }
      case 'all': {
        c.state.recipients = [...visibleDevices(c)];
        ui.touched = [...c.state.recipients];
        c.refresh(); break;
      }
      case 'files':
        if (isLocked(c) || !c.state.recipients.length) return;
        if (differentCode(c)) c.state.unavailable = exceptLocal(c);
        ui.pickIds = [];
        ui.source = 'documents';
        c.go(isIOS(c)?'source':'picker'); break;
      case 'media-picker': case 'document-picker':
        ui.source = action==='media-picker'?'media':'documents';
        ui.pickIds = [];
        c.go('picker'); break;
      case 'pick-file':
        ui.pickIds = el.checked ? uniq([...pickedFiles(c),el.value]) : pickedFiles(c).filter(x=>x!==el.value);
        refreshOption(c,el); break;
      case 'confirm-files': {
        const files = filePool(c).filter(file=>pickedFiles(c).includes(String(file.id)));
        if (!files.length) return;
        c.state.files = files.map(file=>({...file})); c.state.kind = 'files';
        if (!isIOS(c)) { window.MobileTransfers.review(c); return; }
        const ticket = ui.prepareTicket = (ui.prepareTicket || 0)+1;
        c.go('preparing');
        setTimeout(()=>{
          if (c.isCurrent('preparing') && ui.prepareTicket === ticket) window.MobileTransfers.review(c);
        }, 1250);
        break;
      }
      case 'back': ui.prepareTicket = (ui.prepareTicket || 0)+1; ui.pickIds=[]; returnHome(c,'files'); break;
      case 'text':
        if (isLocked(c) || !c.state.recipients.length) return;
        if (differentCode(c)) c.state.unavailable = exceptLocal(c);
        ui.editor = c.state.textDraft || '';
        ui.editorTargets = [...c.state.recipients];
        c.go('compose'); break;
      case 'content':
        ui.editor = el.value;
        el.closest('.ms-page').querySelector('[data-act="send-submit-text"]').disabled = !el.value.trim() || !valid(c,ui.editorTargets || c.state.recipients).length;
        break;
      case 'cancel-text': delete ui.editor; delete ui.editorTargets; returnHome(c,'text'); break;
      case 'submit-text': {
        const text = ui.editor ?? c.state.textDraft ?? '';
        const ids = valid(c,ui.editorTargets || c.state.recipients);
        if (!text.trim() || !ids.length) return;
        c.state.kind = 'text';
        delete ui.editor; delete ui.editorTargets;
        window.MobileTransfers.startText(c,text,ids); break;
      }
    }
  }
  window.MobileSend = {screens,render,act};
})();
