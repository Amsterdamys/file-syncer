/* File Syncer for macOS. All actions below operate on in-memory sample data. */
(() => {
  'use strict';

  const screens = [
    ['home', 'Main window'], ['setup', 'First launch'], ['created', 'Code created'],
    ['enter-code', 'Enter an existing code'], ['change-code', 'Change your code'],
    ['devices', 'Choose a device'], ['empty', 'No devices found'],
    ['compose', 'Send text'], ['files', 'Choose files'], ['ask', 'Incoming files'],
    ['received-text', 'Received text'], ['menu', 'Menu bar'], ['notification', 'Files received'],
    ['warning', 'Permission warnings'], ['transfer-error', 'Device unavailable'],
    ['no-target', 'No destination chosen'], ['folder', 'Choose a folder'], ['finder', 'Show in Finder'],
    ['searching', 'Finding devices'], ['sending', 'Transfer in progress'], ['desktop', 'Window closed'],
    ['quit', 'App quit']
  ];
  const copy = {
    sendTo: ['Send to', 'Куда отправить', 'Pošalji na'],
    sendFile: ['Send file', 'Отправить файл', 'Pošalji fajl'], sendText: ['Send text', 'Отправить текст', 'Pošalji tekst'],
    chooseDevice: ['Choose a device', 'Выберите устройство', 'Izaberite uređaj'],
    thisMac: ['This Mac', 'Этот Mac', 'Ovaj Mac'], receiving: ['Receiving', 'Приём файлов', 'Prijem fajlova'],
    general: ['General', 'Основные', 'Opšte'], name: ['Device name', 'Имя устройства', 'Ime uređaja'],
    code: ['Your code', 'Ваш код', 'Vaš kod'], change: ['Change', 'Изменить', 'Promeni'],
    saveTo: ['Save files to', 'Папка для файлов', 'Fascikla za fajlove'],
    showFinder: ['Show in Finder', 'Показать в Finder', 'Prikaži u Finderu'],
    asks: ['When files arrive', 'При получении файлов', 'Kad stignu fajlovi'],
    automatic: ['Save automatically', 'Сохранять автоматически', 'Sačuvaj automatski'],
    askFirst: ['Ask me first', 'Сначала спрашивать', 'Prvo me pitaj'],
    after: ['After saving', 'После сохранения', 'Nakon čuvanja'],
    notify: ['Just notify me', 'Только уведомлять', 'Samo me obavesti'],
    reveal: ['Show in Finder', 'Показывать в Finder', 'Prikaži u Finderu'],
    login: ['Start at login', 'Запускать при входе', 'Pokreni pri prijavi'],
    language: ['Language', 'Язык', 'Jezik'], system: ['System default', 'Как в системе', 'Kao u sistemu'],
    ready: ['Ready to receive', 'Готов к приёму', 'Spremno za prijem'],
    savedText: ['Text from Pixel 8 saved as a file', 'Текст от Pixel 8 сохранён в файл', 'Tekst sa uređaja Pixel 8 je sačuvan kao fajl'],
    lastText: ['Last received: text from Pixel 8, today 10:42', 'Последнее полученное: текст от Pixel 8, сегодня в 10:42', 'Poslednje primljeno: tekst sa uređaja Pixel 8, danas u 10:42'],
    lastFiles: ['Received 3 files from Pixel 8, today 10:42', 'Получено 3 файла от Pixel 8, сегодня в 10:42', 'Primljena 3 fajla sa uređaja Pixel 8, danas u 10:42'],
    tooLong: ['Text is too long to send', 'Текст слишком длинный для отправки', 'Tekst je predugačak za slanje'],
    sentText: ['Text sent to Pixel 8', 'Текст отправлен на Pixel 8', 'Tekst je poslat na Pixel 8'],
    sentFileCount: ['Files sent to Pixel 8', 'Файлов отправлено на Pixel 8', 'Broj fajlova poslatih na Pixel 8'],
    declined: ['Request from Pixel 8 declined', 'Запрос от Pixel 8 отклонён', 'Zahtev sa uređaja Pixel 8 je odbijen'],
    warning: ['Other devices can’t find this Mac. Allow File Syncer in System Settings › Privacy & Security › Local Network.', 'Другие устройства не видят этот Mac. Разрешите File Syncer доступ в «Системные настройки › Конфиденциальность и безопасность › Локальная сеть».', 'Drugi uređaji ne vide ovaj Mac. Dozvolite aplikaciji File Syncer pristup u System Settings › Privacy & Security › Local Network.'],
    noticeOff: ['Notifications are off. Turn them on in System Settings › Notifications.', 'Уведомления выключены. Включите их в «Системные настройки › Уведомления».', 'Obaveštenja su isključena. Uključite ih u System Settings › Notifications.'],
    notFound: ['Pixel 8 wasn’t found. Check that both devices use the same Wi-Fi and code, and open File Syncer on Pixel 8.', 'Не удалось найти Pixel 8. Проверьте, что устройства в одной сети Wi-Fi и используют один код. Откройте File Syncer на Pixel 8.', 'Uređaj Pixel 8 nije pronađen. Proverite da oba uređaja koriste istu Wi-Fi mrežu i isti kod. Otvorite File Syncer na uređaju Pixel 8.'],
    searching: ['Looking for devices…', 'Поиск устройств…', 'Traženje uređaja…'],
    deviceHint: ['Only devices with your code appear here.', 'Здесь видны устройства с вашим кодом.', 'Ovde se vide samo uređaji sa vašim kodom.'],
    none: ['No devices found', 'Устройства не найдены', 'Nema pronađenih uređaja'],
    noneHelp: ['Open File Syncer on your other device. Check that both devices use the same Wi-Fi and the same six-digit code.', 'Откройте File Syncer на другом устройстве. Проверьте, что оба устройства в одной сети Wi-Fi и используют один шестизначный код.', 'Otvorite File Syncer na drugom uređaju. Proverite da oba uređaja koriste istu Wi-Fi mrežu i isti šestocifreni kod.'],
    again: ['Search again', 'Найти снова', 'Potraži ponovo'], cancel: ['Cancel', 'Отмена', 'Otkaži'],
    close: ['Close', 'Закрыть', 'Zatvori'], save: ['Save', 'Сохранить', 'Sačuvaj'],
    newCode: ['New code', 'Новый код', 'Novi kod'], done: ['Done', 'Готово', 'Gotovo'],
    connect: ['Connect your devices', 'Свяжите устройства', 'Povežite svoje uređaje'],
    setupHint: ['Use one six-digit code on all your devices. Create a code on your first device, then enter it on the others.', 'На всех ваших устройствах нужен один шестизначный код. Создайте его на первом устройстве, затем введите на остальных.', 'Koristite isti šestocifreni kod na svim svojim uređajima. Napravite ga na prvom uređaju, pa ga unesite na ostalima.'],
    create: ['Create a new code', 'Создать новый код', 'Napravi novi kod'], have: ['I have a code', 'У меня есть код', 'Imam kod'],
    created: ['Your device code', 'Код ваших устройств', 'Kod vaših uređaja'],
    codeHelp: ['Enter this code in File Syncer on your other devices. You can find it again under This Mac.', 'Введите этот код в File Syncer на других устройствах. Позже его можно посмотреть в разделе «Этот Mac».', 'Unesite ovaj kod u File Syncer na ostalim uređajima. Kasnije ga možete pronaći u odeljku „Ovaj Mac“.'],
    enter: ['Enter your code', 'Введите свой код', 'Unesite svoj kod'],
    enterHelp: ['Find the six digits in File Syncer on a device you’ve already set up.', 'Посмотрите шесть цифр в File Syncer на уже настроенном устройстве.', 'Pronađite šest cifara u aplikaciji File Syncer na već podešenom uređaju.'],
    changeCode: ['Change your code', 'Изменить код', 'Promeni kod'],
    changeHelp: ['Use the same six digits on every device. After you save, devices with the old code will no longer see this Mac.', 'Введите одинаковые шесть цифр на всех устройствах. После сохранения устройства со старым кодом перестанут видеть этот Mac.', 'Koristite istih šest cifara na svakom uređaju. Kada sačuvate novi kod, uređaji sa starim kodom više neće videti ovaj Mac.'],
    six: ['Six-digit code', 'Шестизначный код', 'Šestocifreni kod'],
    to: ['To Pixel 8', 'На Pixel 8', 'Za Pixel 8'], from: ['From Pixel 8', 'От Pixel 8', 'Sa uređaja Pixel 8'],
    receivedText: ['Text from Pixel 8', 'Текст от Pixel 8', 'Tekst sa uređaja Pixel 8'],
    incoming: ['Save incoming files?', 'Сохранить файлы?', 'Sačuvati primljene fajlove?'],
    askHelp: ['Pixel 8 wants to send files to this Mac.', 'Pixel 8 хочет отправить файлы на этот Mac.', 'Pixel 8 želi da pošalje fajlove na ovaj Mac.'],
    three: ['3 files', '3 файла', '3 fajla'], size: ['2.4 MB', '2,4 МБ', '2,4 MB'],
    decline: ['Decline', 'Отклонить', 'Odbij'], copy: ['Copy', 'Копировать', 'Kopiraj'],
    saveFile: ['Save as file', 'Сохранить как файл', 'Sačuvaj kao fajl'],
    sampleText: ['Meeting moved to 15:30, room 4.', 'Встреча перенесена на 15:30, комната 4.', 'Sastanak je pomeren na 15:30, sala 4.'],
    type: ['Type or paste text…', 'Введите или вставьте текст…', 'Unesite ili nalepite tekst…'],
    send: ['Send', 'Отправить', 'Pošalji'], chooseFiles: ['Choose files to send', 'Выберите файлы для отправки', 'Izaberite fajlove za slanje'],
    chooseFolder: ['Choose a receiving folder', 'Выберите папку для приёма', 'Izaberite fasciklu za prijem'],
    choose: ['Choose', 'Выбрать', 'Izaberi'], showFolder: ['Show folder', 'Показать папку', 'Prikaži fasciklu'],
    open: ['Open File Syncer', 'Открыть File Syncer', 'Otvori File Syncer'], quit: ['Quit', 'Завершить', 'Izađi'],
    menuBar: ['File Syncer menu', 'Меню File Syncer', 'Meni File Syncer'],
    notice: ['3 files received from Pixel 8', 'Получено 3 файла от Pixel 8', 'Primljena 3 fajla sa uređaja Pixel 8'],
    justNow: ['now', 'сейчас', 'sada'],
    sendingText: ['Sending text to Pixel 8…', 'Отправка текста на Pixel 8…', 'Slanje teksta na Pixel 8…'],
    sendingFiles: ['Sending files to Pixel 8…', 'Отправка файлов на Pixel 8…', 'Slanje fajlova na Pixel 8…'],
    waiting: ['Waiting for an answer on Pixel 8…', 'Ожидание ответа на Pixel 8…', 'Čekanje odgovora sa uređaja Pixel 8…'],
    transferStatus: ['Transfer status', 'Состояние передачи', 'Status prenosa'], desktop: ['Desktop', 'Рабочий стол', 'Radna površina']
  };
  const sampleCode = '483920';
  const folders = ['Documents/Received', 'Documents/Projects'];
  const sampleFiles = ['Trail notes.pdf', 'Map.png', 'Packing list.txt'];
  const str = (c, key) => c.t(...copy[key]);
  const value = (c, name, fallback) => c.state['mac' + name] ?? fallback;
  const store = (c, name, val) => { c.state['mac' + name] = val; };
  const attr = (c, key) => c.esc(str(c, key));
  const spaced = code => code.slice(0, 3) + ' ' + code.slice(3);
  const chosen = c => c.screen !== 'no-target' && value(c, 'Chosen', true);
  const control = (c, action, key, style = '', icon = '') => `<button type="button" class="m-btn ${style}" data-act="mac-${action}">${icon ? c.icon(icon, 15) : ''}${str(c, key)}</button>`;
  const actionLink = (c, action, key) => control(c, action, key, 'm-link');
  const group = (c, key, rows) => `<section class="m-group"><h2>${str(c, key)}</h2><div class="m-group-body">${rows}</div></section>`;
  const row = (c, label, right) => `<div class="m-row"><span>${str(c, label)}</span>${right}</div>`;
  const select = (c, label, action, options, selected) => `<label class="m-row m-select-row"><span>${str(c,label)}</span><span class="m-select-wrap"><select aria-label="${attr(c,label)}" data-act="mac-${action}">${options.map(([id,title]) => `<option value="${id}" ${id===selected?'selected':''}>${title}</option>`).join('')}</select>${c.icon('chevron-down',12)}</span></label>`;
  const footerActions = (...children) => `<div class="m-actions">${children.join('')}</div>`;

  function preferences(c) {
    const name = c.esc(value(c, 'Name', 'MacBook Pro'));
    const code = c.esc(spaced(value(c, 'Code', sampleCode)));
    const folder = c.esc(value(c, 'Folder', folders[0]));
    const identity = row(c, 'name', `<label class="m-edit-name"><input aria-label="${attr(c,'name')}" data-act="mac-name" data-commit="change" maxlength="30" value="${name}">${c.icon('edit',13)}</label>`) +
      row(c, 'code', `<span class="m-code-row"><b>${code}</b>${actionLink(c,'change-code','change')}</span>`);
    const files = `<div class="m-folder-row"><div class="m-folder-head"><strong>${str(c,'saveTo')}</strong>${actionLink(c,'folder','change')}</div><div class="m-folder-location">${c.icon('folder',15)}<span dir="ltr">~/${folder}</span></div><button class="m-finder-link" data-act="mac-finder" type="button">${str(c,'showFinder')}${c.icon('arrow-right',12)}</button></div>` +
      select(c,'asks','ask-setting',[['auto',str(c,'automatic')],['ask',str(c,'askFirst')]],value(c,'Ask','auto')) +
      select(c,'after','after-setting',[['notify',str(c,'notify')],['show',str(c,'reveal')]],value(c,'After','notify'));
    const lang = value(c, 'LangChoice', 'system');
    const effective = lang === 'system' || lang === c.lang ? lang : c.lang;
    const general = `<label class="m-row m-toggle-row"><span>${str(c,'login')}</span><input type="checkbox" role="switch" data-act="mac-login" ${value(c,'Login',true)?'checked':''}><span class="m-switch" aria-hidden="true"></span></label>` +
      select(c,'language','language',[['system',str(c,'system')],['en','English'],['ru','Русский'],['sr','Srpski']],effective);
    return group(c,'thisMac',identity) + group(c,'receiving',files) + group(c,'general',general);
  }

  function status(c) {
    let key = value(c,'Status','ready');
    if (c.screen==='warning') key='warning';
    if (c.screen==='transfer-error') key='notFound';
    if (c.screen==='sending') key=value(c,'SendingStatus','sendingFiles');
    const isBad = ['warning','notFound','declined','tooLong'].includes(key);
    const glyph = isBad ? 'alert' : key==='ready' ? 'wifi' : c.screen==='sending' ? 'upload' : 'check';
    const message = str(c,key) + (key==='sentFileCount' ? ' · ' + value(c,'FileCount',3) : '');
    return `<footer class="m-status${isBad?' m-caution':''}" role="status" aria-label="${attr(c,'transferStatus')}"><div>${c.icon(glyph,16)}<span>${message}</span></div>${c.screen==='warning'?`<div class="m-warning">${c.icon('bell',14)}<span>${str(c,'noticeOff')}</span></div>`:''}</footer>`;
  }

  function home(c) {
    const busy=c.screen==='sending';
    const unavailable=busy || !chosen(c);
    return `<div class="m-scroll"><button type="button" class="m-target" data-act="mac-search" ${busy?'disabled':''}>
      <span class="m-target-text"><span class="m-kicker">${str(c,'sendTo')}</span><span class="m-target-name">${chosen(c)?'Pixel 8':str(c,'chooseDevice')}${c.icon('chevron-down',18)}</span></span>
      <span class="m-route" aria-hidden="true"></span></button>
      <div class="m-send-pair">${[['files','file','sendFile'],['compose','text','sendText']].map(([act,icon,key])=>`<button type="button" data-act="mac-${act}" ${unavailable?'disabled':''}>${c.icon(icon,19)}<span>${str(c,key)}</span></button>`).join('')}</div>
      ${preferences(c)}</div>${status(c)}`;
  }

  function titleBar(c) {
    const label=str(c,'close');
    return `<div class="m-titlebar"><div class="m-lights"><button type="button" aria-label="${c.esc(label)}" title="${c.esc(label)}" data-act="mac-desktop"></button><i></i><i></i></div><span>File Syncer</span></div>`;
  }
  function setup(c) {
    const created=c.screen==='created';
    return `<section class="m-setup"><div class="m-setup-inner"><div class="m-pair-art" aria-hidden="true"><span>${c.icon('laptop',40)}</span><i></i><span>${c.icon('phone',30)}</span></div>
      <h1>${str(c,created?'created':'connect')}</h1>
      ${created?`<div class="m-ticket"><b>${spaced(sampleCode)}</b></div>`:''}
      <p>${str(c,created?'codeHelp':'setupHint')}</p><div class="m-setup-actions">${created?control(c,'complete-setup','done','m-primary'):control(c,'created','create','m-primary')+control(c,'enter-code','have')}</div></div></section>`;
  }
  function modal(c, icon, key, body, actions, description='') {
    return `<div class="m-scrim"><section class="m-dialog" role="dialog" aria-modal="true" aria-label="${attr(c,key)}"><div class="m-dialog-head"><span class="m-dialog-icon">${c.icon(icon,21)}</span><h2>${str(c,key)}</h2></div>${description?`<p class="m-desc">${description}</p>`:''}${body}${actions}</section></div>`;
  }
  function codeModal(c) {
    const changing=c.screen==='change-code';
    const code=c.esc(value(c,'CodeDraft',''));
    return modal(c,'link',changing?'changeCode':'enter',`<input class="m-code-input" data-act="mac-code-input" aria-label="${attr(c,'six')}" type="text" inputmode="numeric" autocomplete="off" pattern="[0-9]{6}" placeholder="••• •••" value="${code}">`,footerActions(changing?actionLink(c,'new-code','newCode'):'',control(c,changing?'home':'setup','cancel'),`<button class="m-btn m-primary" type="button" data-act="mac-save-code" ${code.length===6?'':'disabled'}>${str(c,'save')}</button>`),str(c,changing?'changeHelp':'enterHelp'));
  }
  function deviceModal(c) {
    let body;
    if(c.screen==='empty') body=`<div class="m-empty"><strong>${str(c,'none')}</strong><p>${str(c,'noneHelp')}</p></div>`;
    else if(c.screen==='searching') body=`<div class="m-device-option" role="status"><i class="m-spinner"></i>${str(c,'searching')}</div>`;
    else body=`<button type="button" class="m-device-option" data-act="mac-select-device">${c.icon('phone',21)}<b>Pixel 8</b>${chosen(c)?c.icon('check',16):''}</button>`;
    return modal(c,'wifi','chooseDevice',body,footerActions(control(c,'home','cancel'),c.screen==='empty'?control(c,'search','again','m-primary'):''),c.screen==='devices'?str(c,'deviceHint'):'');
  }
  function compose(c) {
    const draft=value(c,'Draft','');
    return modal(c,'text','sendText',`<textarea class="m-compose" data-act="mac-compose-input" aria-label="${attr(c,'sendText')}" placeholder="${attr(c,'type')}">${c.esc(draft)}</textarea>`,footerActions(control(c,'cancel-compose','cancel'),`<button class="m-btn m-primary" type="button" data-act="mac-send-text" ${draft.trim()?'':'disabled'}>${str(c,'send')}${c.icon('arrow-right',14)}</button>`),str(c,'to'));
  }
  function systemChooser(c) {
    const isFolder=c.screen==='folder';
    const list = (isFolder?folders:sampleFiles).map((name,i)=>{
      const checked=isFolder?value(c,'FolderDraft',value(c,'Folder',folders[0]))===name:value(c,'Files',[0]).includes(i);
      return `<label class="m-file-option"><input type="${isFolder?'radio':'checkbox'}" name="mac-pick" data-act="mac-pick-${isFolder?'folder':'file'}" value="${i}" ${checked?'checked':''}>${c.icon(isFolder?'folder':'file',17)}<span>${c.esc(name.split('/').pop())}</span></label>`;
    }).join('');
    return modal(c,'folder',isFolder?'chooseFolder':'chooseFiles',`<div class="m-path">${c.icon('folder',14)} Documents</div><div class="m-file-list">${list}</div>`,footerActions(control(c,'home','cancel'),`<button class="m-btn m-primary" type="button" data-act="mac-${isFolder?'save-folder':'send-files'}" ${!isFolder && value(c,'Files',[0]).length===0?'disabled':''}>${str(c,isFolder?'choose':'send')}</button>`));
  }

  function osBar(c) {
    const menu=c.screen==='menu';
    return `<div class="m-osbar"><strong>Finder</strong><div>${c.screen!=='quit'?`<button type="button" data-act="mac-${menu?'desktop':'menu'}" class="${menu?'m-active-icon':''}" aria-label="${attr(c,'menuBar')}"><img alt="" width="16" height="16" src="assets/status-symbol.svg"></button>`:''}${c.icon('wifi',14)}<span>10:42</span></div></div>`;
  }
  function panel(c) {
    const ask=c.screen==='ask';
    const heading=ask?'incoming':'receivedText';
    return `<section role="dialog" aria-label="${attr(c,heading)}" class="m-float"><div class="m-panel-source"><img src="assets/app-icon.svg" alt="" width="20" height="20"><span>File Syncer</span></div>
      <div class="m-panel-content"><h1>${str(c,heading)}</h1>${ask?`<p>${str(c,'askHelp')}</p><div class="m-parcel">${c.icon('file',23)}<b>${str(c,'three')}</b><i></i><span>${str(c,'size')}</span></div>`:`<div class="m-read-text" role="region" aria-label="${attr(c,'receivedText')}">${str(c,'sampleText')}</div>`}</div>
      <div class="m-panel-actions">${ask?control(c,'decline','decline')+control(c,'accept','save','m-primary'):control(c,'dismiss-text','close','m-quiet')+control(c,'save-text','saveFile')+control(c,'copy-text','copy','m-primary','copy')}</div></section>`;
  }
  function desktop(c) {
    let content='';
    if(c.screen==='menu') content=`<div class="m-menu"><button data-act="mac-home" type="button">${str(c,'open')}</button><button data-act="mac-finder" type="button">${str(c,'showFolder')}</button><hr><button data-act="mac-quit" type="button">${str(c,'quit')}</button></div>`;
    if(c.screen==='ask' || c.screen==='received-text') content=panel(c);
    if(c.screen==='notification') {
      const savedText=value(c,'Notification','files')==='text';
      content=`<button type="button" class="m-notice" data-act="mac-finder-notice"><img src="assets/app-icon.svg" alt="" width="34" height="34"><span><small>File Syncer</small><b>${str(c,savedText?'savedText':'notice')}</b><small>~/${c.esc(value(c,'Folder',folders[0]))}</small></span><time>${str(c,'justNow')}</time></button>`;
      if(value(c,'After','notify')==='show') content+=finder(c,true);
    }
    if(c.screen==='finder') content=finder(c,value(c,'FinderSelection',false));
    if(c.screen==='desktop' || c.screen==='quit') content=`<button type="button" class="m-desktop-app" data-act="mac-home" aria-label="${attr(c,'open')}"><img src="assets/app-icon.svg" alt="" width="43" height="43">File Syncer</button>`;
    return `<div class="m-workspace">${osBar(c)}<div class="m-wallpaper" aria-hidden="true"><i></i><i></i><i></i></div>${content}</div>`;
  }
  function finder(c,highlight) {
    const textFile=value(c,'Notification','files')==='text';
    const names=textFile?['Text 2026-11-29 10.42.00.txt']:sampleFiles;
    return `<section class="m-finder" aria-label="Finder"><div class="m-finder-head"><button data-act="mac-desktop" aria-label="${attr(c,'close')}" type="button">${c.icon('close',13)}</button>Finder</div><div class="m-path">${c.icon('folder',16)} ~/${c.esc(value(c,'Folder',folders[0]))}</div><div class="m-file-list">${names.map(name=>`<div class="m-file-option${highlight?' m-chosen-file':''}">${c.icon('file',16)}${name}</div>`).join('')}</div></section>`;
  }

  function render(c) {
    advancePending(c);
    let inner;
    if(['menu','notification','ask','received-text','desktop','quit','finder'].includes(c.screen)) inner=desktop(c);
    else {
      let body, floating='';
      const gate=['setup','created','enter-code'].includes(c.screen);
      body=gate?setup(c):home(c);
      if(['change-code','enter-code'].includes(c.screen)) floating=codeModal(c);
      if(['devices','empty','searching'].includes(c.screen)) floating=deviceModal(c);
      if(c.screen==='compose') floating=compose(c);
      if(['files','folder'].includes(c.screen)) floating=systemChooser(c);
      inner=`<div class="m-window" ${floating?'inert':''}>${titleBar(c)}${body}</div>${floating}`;
    }
    return `<div class="mac m-root" data-view="${c.screen}">${inner}</div>`;
  }

  function ifStillVisible(c, view, after, callback) {
    const step = value(c,'Step',0) + 1;
    store(c,'Step',step);
    window.setTimeout(() => {
      if (value(c,'Step',0)===step && document.querySelector(`.m-root[data-view="${view}"]`)) callback();
    }, after);
  }
  // A review link stays on its named state. Timed transitions run only after an action.
  function advancePending(c) {
    const pending=value(c,'Pending','');
    if(c.screen==='searching' && pending==='search') {
      store(c,'Pending','');
      ifStillVisible(c,'searching',2300,()=>{
        const found=value(c,'Code',sampleCode)===sampleCode;
        if(found) store(c,'Chosen',true); // The single matching sample device is selected automatically.
        c.go(found?'devices':'empty');
      });
    }
    if(c.screen==='sending' && ['text','files','waiting'].includes(pending)) {
      store(c,'Pending','');
      ifStillVisible(c,'sending',900,()=>{
        if(pending==='waiting') {
          store(c,'SendingStatus','sendingFiles');
          store(c,'Pending','files');
          c.refresh();
        } else if(value(c,'Code',sampleCode)!==sampleCode) {
          store(c,'Status','notFound');
          c.go('transfer-error');
        } else {
          store(c,'Status',pending==='text'?'sentText':'sentFileCount');
          if(pending==='text') store(c,'Draft','');
          c.go('home');
        }
      });
    }
  }
  function search(c) {
    if(c.screen==='no-target') store(c,'Chosen',false);
    store(c,'Pending','search');
    c.go('searching');
  }
  function transfer(c,text) {
    if(text && !value(c,'Draft','').trim()) return;
    if(text && new TextEncoder().encode(value(c,'Draft','')).length>1024*1024) {
      store(c,'Status','tooLong');
      c.go('home');
      return;
    }
    const files=value(c,'Files',[0]);
    if(!text && !files.length) return;
    store(c,'FileCount',files.length);
    store(c,'SendingStatus',text?'sendingText':'waiting');
    store(c,'Pending',text?'text':'waiting');
    c.go('sending');
  }
  function receive(c, type) {
    store(c,'Status',type==='text'?'savedText':'lastFiles');
    store(c,'Notification',type);
    c.go('notification');
  }
  function setEnabled(element, action, enabled) {
    const button=element.closest('.m-root')?.querySelector(`[data-act="mac-${action}"]`);
    if(button) button.disabled=!enabled;
  }
  function act(action,c,el) {
    if(!action.startsWith('mac-')) return;
    const a=action.slice(4);
    switch(a) {
      case 'desktop':
        if(c.screen==='setup' || c.screen==='enter-code') store(c,'NeedsSetup',true);
        c.go('desktop'); return;
      case 'home':
        c.go(['desktop','menu','quit'].includes(c.screen) && value(c,'NeedsSetup',false)?'setup':'home'); return;
      case 'search': search(c); return;
      case 'select-device': store(c,'Chosen',true); c.go('home'); return;
      case 'name': {
        const clean=el.value.trim().slice(0,30);
        if(clean) store(c,'Name',clean);
        el.value=value(c,'Name','MacBook Pro');
        return;
      }
      case 'change-code': case 'enter-code':
        store(c,'CodeDraft',''); c.go(a);
        document.querySelector('.m-code-input')?.focus({preventScroll:true}); return;
      case 'new-code': store(c,'CodeDraft',sampleCode); c.refresh(); return;
      case 'code-input': {
        el.value=el.value.replace(/\D/g,'').slice(0,6);
        store(c,'CodeDraft',el.value);
        setEnabled(el,'save-code',el.value.length===6);
        return;
      }
      case 'save-code': {
        const code=value(c,'CodeDraft','');
        if(!/^\d{6}$/.test(code)) return;
        store(c,'Code',code);
        if(c.screen==='enter-code') {
          store(c,'Chosen',code===sampleCode);
          store(c,'NeedsSetup',false);
        }
        store(c,'CodeDraft','');
        c.go('home'); return;
      }
      case 'complete-setup': store(c,'NeedsSetup',false); store(c,'Code',sampleCode); store(c,'Chosen',true); c.go('home'); return;
      case 'created': store(c,'Code',sampleCode); c.go('created'); return;
      case 'folder': store(c,'FolderDraft',value(c,'Folder',folders[0])); c.go(a); return;
      case 'pick-folder': store(c,'FolderDraft',folders[Number(el.value)]); return;
      case 'save-folder': store(c,'Folder',value(c,'FolderDraft',folders[0])); c.go('home'); return;
      case 'finder': case 'finder-notice': store(c,'FinderSelection',a==='finder-notice'); c.go('finder'); return;
      case 'ask-setting': store(c,'Ask',el.value); return;
      case 'after-setting': store(c,'After',el.value); return;
      case 'login': store(c,'Login',el.checked); return;
      case 'language': {
        store(c,'LangChoice',el.value);
        c.setLang(el.value);
        return;
      }
      case 'compose-input': store(c,'Draft',el.value); setEnabled(el,'send-text',!!el.value.trim()); return;
      case 'compose':
        store(c,'DraftOnOpen',value(c,'Draft','')); c.go('compose');
        document.querySelector('.m-compose')?.focus({preventScroll:true}); return;
      case 'cancel-compose': store(c,'Draft',value(c,'DraftOnOpen','')); c.go('home'); return;
      case 'send-text': transfer(c,true); return;
      case 'files': store(c,'Files',[]); c.go('files'); return;
      case 'pick-file': {
        const indexes=Array.from(el.closest('.m-file-list').querySelectorAll('input:checked'), input=>Number(input.value));
        store(c,'Files',indexes); setEnabled(el,'send-files',indexes.length>0); return;
      }
      case 'send-files': transfer(c,false); return;
      case 'accept': receive(c,'files'); return;
      case 'decline': store(c,'Status','declined'); c.go('desktop'); return;
      case 'save-text': receive(c,'text'); return;
      case 'copy-text': case 'dismiss-text': store(c,'Status','lastText'); c.go('desktop'); return;
      default: if(screens.some(([id])=>id===a)) c.go(a);
    }
  }
  // Handle keyboard shortcuts inside app-owned sheets only. A floating request
  // must never turn a keystroke intended for another window into approval.
  document.addEventListener('keydown',event=>{
    const dialog=event.target.closest?.('.m-dialog');
    if(!dialog) return;
    if(event.key==='Enter' && event.target.matches('.m-code-input')) {
      event.preventDefault();
      dialog.querySelector('[data-act="mac-save-code"]:not(:disabled)')?.click();
    }
    if(event.key==='Escape') {
      event.preventDefault();
      dialog.querySelector('[data-act="mac-cancel-compose"],[data-act="mac-home"],[data-act="mac-setup"]')?.click();
    }
  });
  window.Mac={screens,render,act};
})();
