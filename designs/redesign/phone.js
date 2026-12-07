// Editable Android screens and sample interactions. All state stays in this preview.
(() => {
  'use strict';

  const screens = [
    ['home', 'Home'], ['device', 'Choose a device'], ['compose', 'Send text'],
    ['sent', 'After sending'], ['settings', 'Settings'], ['received-text', 'Received text'],
    ['ask', 'Incoming file request'], ['received', 'After receiving'], ['notifications', 'Notification shade'],
    ['access', 'First launch · File access'], ['setup', 'First launch · Connect devices'],
    ['created', 'New code'], ['enter-code', 'Enter an existing code'], ['change-code', 'Change your code'],
    ['searching', 'Searching for devices'], ['empty', 'No devices found'], ['unselected', 'No destination chosen'],
    ['looking', 'Locating the destination'], ['waiting', 'Waiting for approval'], ['sending', 'Transfer in progress'],
    ['not-found', 'Destination unavailable'], ['busy', 'Destination busy'],
    ['partial', 'Partial transfer'], ['declined', 'Request declined'], ['failed-text', 'Failed text · Draft kept'],
    ['vpn', 'VPN troubleshooting'], ['receiving', 'Receiving files'],
    ['picker', 'System file picker'], ['system-access', 'System file access'], ['name', 'Edit device name'],
    ['language', 'Choose a language']
  ];
  const modalIds = new Set(['device', 'searching', 'empty', 'compose', 'received-text', 'ask', 'enter-code', 'change-code', 'name', 'language']);
  const setupIds = new Set(['access', 'setup', 'created']);
  const inFlight = new Set(['looking', 'sending', 'waiting']);
  const errorIds = new Set(['not-found', 'vpn', 'busy', 'partial', 'declined', 'failed-text']);

  function model(c) {
    return c.state.phoneModel ??= {
      name: 'Pixel 8', code: '483920', ask: false, background: true,
      draft: '', digits: '', editor: '', language: 'system', base: 'home', kind: 'text',
      files: [], sentCount: 3, ticket: 0, noRequest: false, noText: false, recording: 'files', chosen: true
    };
  }

  const device = 'MacBook Pro';
  const sample = '483920';
  const filenames = ['Field notes.pdf', 'Trail map.png', 'Itinerary.pdf'];
  const grouped = code => code.length > 3 ? code.slice(0, 3) + ' ' + code.slice(3) : code;
  const disabled = value => value ? ' disabled' : '';
  const tip = (c, en, ru, sr) => c.esc(c.t(en, ru, sr));

  function button(c, act, label, style = 'base', icon = '', off = false) {
    return `<button type="button" class="ph-btn ph-${style}" data-act="${act}"${disabled(off)}>${icon ? c.icon(icon, 18) : ''}<span>${label}</span></button>`;
  }

  function iconButton(c, action, label, icon) {
    return `<button class="ph-icon-btn" type="button" data-act="${action}" aria-label="${c.esc(label)}">${c.icon(icon, 21)}</button>`;
  }

  function nativeBar(c) {
    return `<div class="ph-systembar" aria-hidden="true"><span>9:41</span><span class="ph-radio">${c.icon('wifi', 14)}<i class="ph-signal"></i><i class="ph-battery"></i></span></div>`;
  }

  function masthead(c, settings = false, setup = false) {
    if (settings) return `<header class="ph-masthead ph-subhead">${iconButton(c, 'back-home', c.t('Back', 'Назад', 'Nazad'), 'arrow-left')}<strong>${c.t('Settings', 'Настройки', 'Podešavanja')}</strong></header>`;
    return `<header class="ph-masthead"><div class="ph-brand">${c.mark(32)}<strong>File Syncer</strong></div>${setup ? '' : iconButton(c, 'settings', c.t('Settings', 'Настройки', 'Podešavanja'), 'settings')}</header>`;
  }

  function statusMessage(c, id) {
    const t = c.t, p = model(c);
    const n = p.sentCount;
    switch (id) {
      case 'sent': return p.kind === 'files'
        ? t(`Sent ${n} to ${device}.`, `Отправлено на ${device}: ${n}.`, `Poslato na ${device}: ${n}.`)
        : t(`Text sent to ${device}.`, `Текст отправлен на ${device}.`, `Tekst je poslat na ${device}.`);
      case 'received': return p.recording === 'text'
        ? t(`Last received: text from ${device}, today at 9:41.`, `Последнее получение: текст с ${device}, сегодня в 9:41.`, `Poslednje primljeno: tekst sa uređaja ${device}, danas u 9:41.`)
        : t(`Last received: 3 files from ${device}, today at 9:41.`, `Последнее получение: 3 файла с ${device}, сегодня в 9:41.`, `Poslednje primljeno: 3 fajla sa uređaja ${device}, danas u 9:41.`);
      case 'unselected': return t('Choose a device to start sending.', 'Выберите устройство для отправки.', 'Izaberite uređaj za slanje.');
      case 'looking': return t('Looking for MacBook Pro…', 'Ищем MacBook Pro…', 'Tražim uređaj „MacBook Pro“…');
      case 'waiting': return t('Waiting for an answer on MacBook Pro…', 'Ждём ответа на MacBook Pro…', 'Čeka se odgovor na uređaju „MacBook Pro“…');
      case 'sending': {
        if (p.transferKind === 'text') return t('Sending text…', 'Отправка текста…', 'Slanje teksta…');
        const total = p.transferTotal || 3, index = Math.min(2, total);
        return t(`Sending ${index} of ${total}…`, `Отправка: ${index} из ${total}…`, `Slanje: ${index} od ${total}…`);
      }
      case 'not-found': return t('MacBook Pro wasn’t found. Check that both devices use the same Wi-Fi and code, and open File Syncer on your Mac.', 'Не удалось найти MacBook Pro. Проверьте, что оба устройства в одной сети Wi-Fi, код совпадает и File Syncer открыт на Mac.', 'MacBook Pro nije pronađen. Proverite da li su oba uređaja na istoj Wi-Fi mreži, imaju isti kod i da li je File Syncer otvoren na Mac-u.');
      case 'vpn': return t('MacBook Pro wasn’t found. A VPN is on and may be hiding it. Turn off the VPN or exclude File Syncer in its settings.', 'MacBook Pro не найден. Включённый VPN может его скрывать. Отключите VPN или добавьте File Syncer в исключения в настройках VPN.', 'MacBook Pro nije pronađen. VPN je uključen i možda ga sakriva. Isključite VPN ili izuzmite File Syncer u njegovim podešavanjima.');
      case 'receiving': return t('Receiving file 2 of 3…', 'Получение файла 2 из 3…', 'Prijem fajla 2 od 3…');
      case 'busy': return t('MacBook Pro is busy. Try again in a moment.', 'MacBook Pro занят. Попробуйте ещё раз чуть позже.', 'Uređaj „MacBook Pro“ je zauzet. Pokušajte ponovo za koji trenutak.');
      case 'partial': return t('Sent 2 files. 1 file could not be sent.', 'Отправлено 2 файла. Не удалось отправить 1 файл.', '2 fajla su poslata. Slanje 1 fajla nije uspelo.');
      case 'declined': return t('Declined on MacBook Pro.', 'Отклонено на MacBook Pro.', 'Odbijeno na uređaju „MacBook Pro“.');
      case 'failed-text': return p.textTooLong
        ? t('Text is too long. Shorten your draft in Send text and try again.', 'Текст слишком длинный. Откройте «Отправить текст», сократите его и попробуйте ещё раз.', 'Tekst je predugačak. Otvorite „Pošalji tekst“, skratite ga i pokušajte ponovo.')
        : t('Text wasn’t sent. Open Send text to try your draft again.', 'Не удалось отправить текст. Откройте «Отправить текст», чтобы повторить попытку.', 'Tekst nije poslat. Otvorite „Pošalji tekst“ da pokušate ponovo.');
      default: return t('Ready to send and receive.', 'Можно отправлять и принимать.', 'Spremno za slanje i prijem.');
    }
  }

  function status(c, id) {
    const warn = errorIds.has(id), busy = inFlight.has(id) || id === 'receiving';
    const tone = warn ? 'warn' : busy ? 'pending' : 'ok';
    return `<section class="ph-status ph-${tone}" aria-live="polite"><span class="ph-status-symbol">${c.icon(warn ? 'alert' : busy ? 'clock' : id === 'unselected' ? 'info' : 'check', 16)}</span><div><div class="ph-eyebrow">${c.t('Transfer status', 'Статус передачи', 'Status prenosa')}</div><p>${statusMessage(c, id)}</p></div></section>`;
  }

  function home(c, id) {
    const t = c.t, p = model(c), noPeer = id === 'unselected' || !p.chosen, busy = inFlight.has(id);
    const action = (name, icon, label) => `<button type="button" class="ph-tile" data-act="${name}"${disabled(noPeer || busy)}>
      <span class="ph-tile-icon">${c.icon(icon, 25)}</span><b>${label}</b>${c.icon('arrow-right', 18)}
    </button>`;
    return `${masthead(c)}<main class="ph-main ph-home">
      <button class="ph-target" data-act="choose" type="button"${disabled(busy)}>
        <span class="ph-target-label">
          <span class="ph-target-kicker">${c.icon(noPeer ? 'search' : 'laptop', 17)}${t('Send to', 'Куда отправить', 'Pošalji na')}</span>
          <span class="ph-target-name"><b>${noPeer ? t('Choose a device', 'Выберите устройство', 'Izaberite uređaj') : device}</b>${c.icon('chevron-down', 18)}</span>
        </span>
      </button>
      <div class="ph-actions">
        ${action('files', 'file', t('Send file', 'Отправить файл', 'Pošalji fajl'))}
        ${action('compose', 'text', t('Send text', 'Отправить текст', 'Pošalji tekst'))}
      </div>
      ${status(c, noPeer && id === 'home' ? 'unselected' : id)}
    </main>`;
  }

  function schematic(c, kind) {
    const lead = kind === 'access' ? 'folder' : 'phone';
    const end = kind === 'access' ? 'file' : 'laptop';
    return `<div aria-hidden="true" class="ph-schematic"><div class="ph-scheme-ring"></div><div class="ph-glyph">${c.icon(lead, 34)}</div><div class="ph-track"><i></i><i></i><i></i></div><div class="ph-glyph ph-glyph-last">${c.icon(end, 34)}</div></div>`;
  }

  function onboarding(c, id) {
    const t = c.t;
    const permission = id === 'access', done = id === 'created';
    const title = permission ? t('Allow file access', 'Разрешите доступ к файлам', 'Dozvolite pristup fajlovima') : done ? t('Your device code', 'Ваш код устройств', 'Vaš kod uređaja') : t('Connect your devices', 'Соедините устройства', 'Povežite svoje uređaje');
    const copy = permission
      ? t('Allow file access so File Syncer can save incoming files to Download/File Syncer.', 'Разрешите доступ к файлам, чтобы File Syncer мог сохранять полученные файлы в папку Download/File Syncer.', 'Dozvolite pristup fajlovima da bi File Syncer mogao da sačuva primljene fajlove u fascikli Download/File Syncer.')
      : done ? t('Enter this code on your other devices. You can find it again in Settings.', 'Введите этот код на остальных устройствах. Его всегда можно посмотреть в настройках.', 'Unesite ovaj kod na ostalim uređajima. Uvek ga možete naći u podešavanjima.')
        : t('Use the same six-digit code on every device. Create one on your first device or enter the code you already have.', 'Используйте один шестизначный код на всех устройствах. Создайте его на первом или введите уже существующий.', 'Koristite isti šestocifreni kod na svim uređajima. Napravite ga na prvom uređaju ili unesite kod koji već imate.');
    return `${masthead(c, false, true)}<main class="ph-main ph-intro"><div class="ph-intro-content">
      ${done ? '' : schematic(c, id)}<h1>${title}</h1>
      ${done ? '<div class="ph-code-ticket"><span>483</span><span>920</span></div>' : ''}
      <p>${copy}</p></div><div class="ph-intro-actions">
      ${permission ? button(c, 'system-access', t('Allow file access', 'Разрешить доступ к файлам', 'Dozvoli pristup fajlovima'), 'primary', 'folder')
        : done ? button(c, 'finish-setup', t('Continue', 'Продолжить', 'Nastavi'), 'primary', 'arrow-right')
        : button(c, 'create-code', t('Create a new code', 'Создать новый код', 'Napravi novi kod'), 'primary', 'plus') + button(c, 'enter-code', t('I have a code', 'У меня есть код', 'Imam kod'), 'base')}
      </div></main>`;
  }

  function settings(c) {
    const t = c.t, p = model(c);
    const row = (act, label, detail, icon) => `<button class="ph-setting-row" data-act="${act}" type="button"><span><small>${label}</small><b${act === 'change-code' ? ' class="ph-code-small"' : ''}>${detail}</b></span>${c.icon(icon, 17)}</button>`;
    const radio = (value, label, checked) => `<button type="button" role="radio" aria-checked="${checked}" class="ph-radio-row" data-act="${value}"><i class="ph-choice ${checked ? 'ph-chosen' : ''}"></i>${label}</button>`;
    const languages = {en: 'English', ru: 'Русский', sr: 'Srpski'};
    const title = t('When files arrive', 'Когда приходят файлы', 'Kada stignu fajlovi');
    const langChoice = p.language === 'system' ? t('System default', 'Как в системе', 'Kao u sistemu') : languages[c.lang] || languages.en;
    return `${masthead(c, true)}<main class="ph-main ph-settings">
      <h2>${t('This phone', 'Этот телефон', 'Ovaj telefon')}</h2><div class="ph-group">
      ${row('name', t('Device name', 'Имя устройства', 'Ime uređaja'), c.esc(p.name), 'edit')}
      ${row('change-code', t('Device code', 'Код устройств', 'Kod uređaja'), grouped(p.code), 'edit')}</div>
      <p class="ph-note">${t('Only devices with the same code see each other.', 'Друг друга видят только устройства с одинаковым кодом.', 'Samo uređaji sa istim kodom vide jedan drugog.')}</p>
      <h2>${title}</h2><div class="ph-group" role="radiogroup" aria-label="${c.esc(title)}">
      ${radio('auto', t('Save automatically', 'Сохранять автоматически', 'Sačuvaj automatski'), !p.ask)}
      ${radio('ask-first', t('Ask me first', 'Сначала спрашивать', 'Prvo me pitaj'), p.ask)}</div>
      <div class="ph-setting-label"><h2>${t('Background receiving', 'Фоновый приём', 'Prijem u pozadini')}</h2></div>
      <button class="ph-switch-row" type="button" role="switch" data-act="toggle-background" aria-checked="${p.background}"><span>${t('Receive when closed', 'Принимать, когда приложение закрыто', 'Primaj kada je aplikacija zatvorena')}</span><i class="ph-switch ${p.background ? 'ph-switch-on' : ''}"></i></button>
      <p class="ph-note">${p.background ? t('Android shows a persistent notification while File Syncer is listening.', 'Пока File Syncer ожидает файлы, Android показывает постоянное уведомление.', 'Dok File Syncer čeka fajlove, Android prikazuje stalno obaveštenje.') : t('This phone receives only while File Syncer is on screen.', 'Телефон принимает файлы, только пока File Syncer открыт на экране.', 'Telefon prima fajlove samo dok je File Syncer otvoren na ekranu.')} ${t('Files are saved to', 'Папка для файлов —', 'Fajlovi se čuvaju u fascikli')} <bdi>Download/File Syncer</bdi>.</p>
      <div class="ph-group">${row('language', t('Language', 'Язык', 'Jezik'), langChoice, 'globe')}</div>
    </main>`;
  }

  function sheet(c, id) {
    const t = c.t, p = model(c);
    const cancel = t('Cancel', 'Отмена', 'Otkaži'), save = t('Save', 'Сохранить', 'Sačuvaj');
    const close = t('Close', 'Закрыть', 'Zatvori');
    let title, content, actions = '', icon = '', kicker = '';
    switch (id) {
      case 'device': case 'searching': case 'empty':
        title = t('Choose a device', 'Выберите устройство', 'Izaberite uređaj');
        if (id === 'device') {
          content = `<button class="ph-picker-row" type="button" data-act="pick-peer"><span class="ph-target-icon">${c.icon('laptop', 25)}</span><b>${device}</b>${p.base === 'unselected' ? '' : c.icon('check', 20)}</button>`;
        } else if (id === 'empty') {
          content = `<div class="ph-empty-icon">${c.icon('wifi', 29)}</div><h3>${t('No devices found', 'Устройства не найдены', 'Nema pronađenih uređaja')}</h3><p>${t('Connect both devices to the same Wi-Fi, check their codes match and open File Syncer on the other device.', 'Подключите оба устройства к одной сети Wi-Fi, проверьте, что их коды совпадают, и откройте File Syncer на другом устройстве.', 'Povežite oba uređaja na istu Wi-Fi mrežu, proverite da li imaju isti kod i otvorite File Syncer na drugom uređaju.')}</p>`;
          actions = button(c, 'choose', t('Search again', 'Искать снова', 'Pretraži ponovo'), 'primary', 'search');
        } else {
          content = `<div class="ph-searching" role="status"><i></i>${t('Searching your Wi-Fi…', 'Поиск устройств в сети Wi-Fi…', 'Pretraga uređaja na Wi-Fi mreži…')}</div>`;
        }
        break;
      case 'compose':
        title = t('Send text', 'Отправить текст', 'Pošalji tekst');
        kicker = t('To MacBook Pro', 'На MacBook Pro', 'Na MacBook Pro');
        content = `<textarea class="ph-textarea" rows="5" data-act="draft-input" aria-label="${tip(c, 'Text to send', 'Текст для отправки', 'Tekst za slanje')}" placeholder="${tip(c, 'Type or paste text…', 'Введите или вставьте текст…', 'Unesite ili nalepite tekst…')}">${c.esc(p.editor)}</textarea>`;
        actions = button(c, 'share', t('Send text', 'Отправить текст', 'Pošalji tekst'), 'primary', 'arrow-right', !p.editor.trim());
        break;
      case 'received-text':
        title = t('Received text', 'Получен текст', 'Primljen tekst');
        kicker = t('From MacBook Pro', 'С MacBook Pro', 'Sa uređaja MacBook Pro');
        content = `<div class="ph-message" role="region" aria-label="${tip(c, 'Received message', 'Полученное сообщение', 'Primljena poruka')}">${t('Meet by the station entrance at 10:30. I’ll bring the map.', 'Встречаемся у входа на вокзал в 10:30. Я возьму карту.', 'Vidimo se kod ulaza u stanicu u 10:30. Poneću mapu.')}</div>`;
        actions = button(c, 'copy-text', t('Copy', 'Копировать', 'Kopiraj'), 'primary', 'copy') + button(c, 'save-text', t('Save as file', 'Сохранить как файл', 'Sačuvaj kao fajl'), 'base', 'file') + button(c, 'close-text', close, 'quiet');
        break;
      case 'ask':
        title = t('Save incoming files?', 'Сохранить файлы?', 'Sačuvati primljene fajlove?');
        kicker = t('From MacBook Pro', 'С MacBook Pro', 'Sa uređaja MacBook Pro');
        content = `<div class="ph-offer"><span class="ph-target-icon">${c.icon('file', 24)}</span><div><b>${t('3 files', '3 файла', '3 fajla')}</b><small>${t('2.4 MB total', 'Всего 2,4 МБ', 'Ukupno 2,4 MB')}</small></div></div><p class="ph-save-path">${c.icon('folder', 16)}Download/File Syncer</p>`;
        actions = button(c, 'save-incoming', save, 'primary', 'download') + button(c, 'decline-incoming', t('Decline', 'Отклонить', 'Odbij'), 'base');
        break;
      case 'enter-code': case 'change-code': {
        const change = id === 'change-code';
        title = change ? t('Change device code', 'Изменить код устройств', 'Promenite kod uređaja') : t('Enter your code', 'Введите свой код', 'Unesite svoj kod');
        content = `<label class="ph-field-label">${t('Six-digit code', 'Шестизначный код', 'Šestocifreni kod')}
          <input class="ph-code-input" type="text" inputmode="numeric" autocomplete="off" data-act="code-input" value="${grouped(p.digits)}" placeholder="••• •••"></label>
          <p>${change ? t('Your devices will only see this phone if they use the new code too.', 'Другие устройства увидят этот телефон, только если на них будет такой же новый код.', 'Drugi uređaji će videti ovaj telefon samo ako i na njima unesete novi kod.') : t('Find it in File Syncer settings on a device you’ve already connected.', 'Код указан в настройках File Syncer на устройстве, которое вы уже подключили.', 'Potražite ga u podešavanjima aplikacije File Syncer na uređaju koji je već povezan.')}</p>`;
        actions = button(c, 'save-code', save, 'primary', '', p.digits.length !== 6) + (change ? button(c, 'new-code', t('New code', 'Новый код', 'Novi kod'), 'base', 'plus') : '');
        break;
      }
      case 'name':
        title = t('Device name', 'Имя устройства', 'Ime uređaja');
        content = `<label class="ph-field-label">${t('Shown on your other devices', 'Это имя видно на других устройствах', 'Prikazuje se na drugim uređajima')}<input class="ph-input" maxlength="30" data-act="name-input" value="${c.esc(p.nameDraft ?? p.name)}"></label>`;
        actions = button(c, 'save-name', save, 'primary', '', !(p.nameDraft ?? p.name).trim());
        break;
      case 'language': {
        title = t('Language', 'Язык', 'Jezik');
        const options = [['system', t('System default', 'Как в системе', 'Kao u sistemu')], ['en', 'English'], ['ru', 'Русский'], ['sr', 'Srpski']];
        content = `<div class="ph-group">${options.map(([value, label]) => `<button class="ph-radio-row" data-act="lang-${value}" type="button"><i class="ph-choice ${p.language === value ? 'ph-chosen' : ''}"></i>${label}</button>`).join('')}</div>`;
        break;
      }
    }
    const dismissible = id !== 'ask' && id !== 'received-text';
    return `<div class="ph-layer"><section class="ph-sheet" role="dialog" aria-modal="true" aria-labelledby="ph-sheet-title">
      <div class="ph-handle"></div><div class="ph-sheet-body">
      <div class="ph-sheet-head"><div>${kicker ? `<div class="ph-kicker">${kicker}</div>` : ''}<h2 id="ph-sheet-title">${icon}${title}</h2></div>${dismissible ? iconButton(c, 'dismiss', cancel, 'close') : ''}</div>
      ${content}${actions ? `<div class="ph-sheet-actions">${actions}</div>` : ''}
      </div></section></div>`;
  }

  function notifications(c) {
    const t = c.t, p = model(c);
    const line = (act, copy) => `<button type="button" data-act="${act}" class="ph-notice-body">${copy}</button>`;
    const notice = (content, actions = '') => `<div class="ph-notice"><span class="ph-n-icon">${c.mark(15)}</span><div><small>File Syncer</small>${content}${actions}</div></div>`;
    const askActions = `<div class="ph-n-actions">${button(c, 'notice-decline', t('Decline', 'Отклонить', 'Odbij'), 'quiet')}${button(c, 'notice-save', t('Save', 'Сохранить', 'Sačuvaj'), 'quiet')}</div>`;
    // A text's notice shows the beginning of the text and Copy, which copies
    // it without opening the app. (On a locked phone the app shows
    // "Tap to open" in place of the words.)
    const copyAction = `<div class="ph-n-actions">${button(c, 'notice-copy', t('Copy', 'Копировать', 'Kopiraj'), 'quiet')}</div>`;
    const words = t('Meet by the station entrance at 10:30. I’ll bring the map.', 'Встречаемся у входа на вокзал в 10:30. Я возьму карту.', 'Vidimo se kod ulaza u stanicu u 10:30. Poneću mapu.');
    return `<main class="ph-shade"><div class="ph-shade-head"><strong>9:41</strong><span>${t('Tuesday', 'Вторник', 'Utorak')}</span></div>
      <div class="ph-quick" aria-hidden="true"><div>${c.icon('wifi', 17)} Wi-Fi</div><div>${c.icon('bell', 17)} ${t('Sound', 'Звук', 'Zvuk')}</div></div>
      <h2>${t('Notifications', 'Уведомления', 'Obaveštenja')}</h2>
      ${p.noRequest ? '' : notice(line('ask', t('MacBook Pro wants to send 3 files (2.4 MB).', 'MacBook Pro хочет отправить 3 файла (2,4 МБ).', 'MacBook Pro želi da pošalje 3 fajla (2,4 MB).')), askActions)}
      ${p.noText ? '' : notice(line('received-text', `<strong>${t('Text from MacBook Pro', 'Текст с MacBook Pro', 'Tekst sa uređaja MacBook Pro')}</strong><span class="ph-n-words">${words}</span>`), copyAction)}
      ${notice(line('notice-files', t('3 files received from MacBook Pro', 'Получено 3 файла с MacBook Pro', 'Primljena 3 fajla sa uređaja MacBook Pro')))}
      ${p.background ? `<h3>${t('Silent', 'Без звука', 'Tiho')}</h3>` + notice(line('home', t('Ready to receive files', 'Готов принимать файлы', 'Spreman za prijem fajlova'))) : ''}</main>`;
  }

  function systemScreen(c, id) {
    const t = c.t, p = model(c), picker = id === 'picker';
    const back = picker ? 'dismiss' : 'allow-result';
    const rows = filenames.map((file, i) => `<button type="button" class="ph-os-file" data-act="file-${i}" aria-pressed="${p.files.includes(i)}">${c.icon(i === 1 ? 'image' : 'file', 22)}<b>${file}</b><i class="ph-choice ${p.files.includes(i) ? 'ph-chosen' : ''}"></i></button>`).join('');
    return `<main class="ph-os"><div class="ph-os-back">${iconButton(c, back, t('Back', 'Назад', 'Nazad'), 'arrow-left')}<span>Android</span></div><div class="ph-os-scroll">
      <h2>${picker ? t('Recent files', 'Недавние файлы', 'Nedavni fajlovi') : t('All files access', 'Доступ ко всем файлам', 'Pristup svim fajlovima')}</h2>
      ${picker ? `<div class="ph-group">${rows}</div>` : `<div class="ph-os-app">${c.mark(40)}<b>File Syncer</b></div><button type="button" data-act="grant-access" role="switch" aria-checked="${Boolean(p.granted)}" class="ph-switch-row"><span>${t('Allow access to manage all files', 'Разрешить управление всеми файлами', 'Dozvoli upravljanje svim fajlovima')}</span><i class="ph-switch ${p.granted ? 'ph-switch-on' : ''}"></i></button>`}
      </div>${picker ? button(c, 'pick-files', t('Select', 'Выбрать', 'Izaberi'), 'primary', '', !p.files.length) : ''}</main>`;
  }

  function baseFor(c, id) {
    if (['name', 'language', 'change-code'].includes(id)) return 'settings';
    if (id === 'enter-code') return 'setup';
    return model(c).base || 'home';
  }

  function render(c) {
    const id = c.screen, modal = modalIds.has(id), back = modal ? baseFor(c, id) : id;
    const app = back === 'settings' ? settings(c) : setupIds.has(back) ? onboarding(c, back)
      : back === 'notifications' ? notifications(c) : ['picker', 'system-access'].includes(back) ? systemScreen(c, back) : home(c, back);
    return `<div class="phone${back === 'notifications' ? ' ph-shade-mode' : ''}" lang="${c.lang}" data-phone-screen="${id}">
      ${nativeBar(c)}<div class="ph-screen" ${modal ? 'inert aria-hidden="true"' : ''}>${app}</div>${modal ? sheet(c, id) : ''}
      <div class="ph-nav" aria-hidden="true"><i></i></div></div>`;
  }

  function localButton(el, act) {
    return el.closest('.phone')?.querySelector(`[data-act="${act}"]`);
  }

  function later(c, expected, ms, next) {
    const p = model(c), ticket = ++p.ticket;
    setTimeout(() => {
      if (p.ticket === ticket && document.querySelector(`.phone[data-phone-screen="${expected}"]`)) next();
    }, ms);
  }

  function send(c, kind) {
    const p = model(c);
    p.transferKind = kind;
    p.transferTotal = kind === 'files' ? p.files.length : 1;
    c.go('looking');
    later(c, 'looking', 850, () => {
      if (p.code !== sample) { c.go('not-found'); return; }
      c.go('sending');
      later(c, 'sending', 1250, () => {
        p.kind = kind;
        p.sentCount = p.transferTotal;
        if (kind === 'text') p.draft = p.editor = '';
        c.go('sent');
      });
    });
  }

  function act(action, c, el) {
    const p = model(c), id = c.screen;
    const open = screen => { p.base = modalIds.has(id) ? baseFor(c, id) : id; c.go(screen); };
    switch (action) {
      case 'back-home': case 'home': c.go(p.chosen ? 'home' : 'unselected'); break;
      case 'finish-setup': case 'pick-peer': p.chosen = true; c.go('home'); break;
      case 'settings': case 'system-access': c.go(action); break;
      case 'grant-access': p.granted = !p.granted; c.refresh(); break;
      case 'allow-result': c.go(p.granted ? 'setup' : 'access'); break;
      case 'create-code': p.code = sample; c.go('created'); break;
      case 'enter-code': case 'change-code': p.digits = ''; open(action); break;
      case 'new-code': p.digits = sample; c.refresh(); break;
      case 'code-input': {
        const before = Math.min(el.value.slice(0, el.selectionStart).replace(/\D/g, '').length, 6);
        p.digits = el.value.replace(/\D/g, '').slice(0, 6);
        el.value = grouped(p.digits);
        const caret = before > 3 ? before + 1 : before;
        el.setSelectionRange(caret, caret);
        localButton(el, 'save-code').disabled = p.digits.length !== 6;
        break;
      }
      case 'save-code':
        if (p.digits.length === 6) {
          p.code = p.digits; p.digits = '';
          if (id !== 'change-code') p.chosen = p.code === sample;
          c.go(id === 'change-code' ? 'settings' : p.chosen ? 'home' : 'unselected');
        }
        break;
      case 'choose':
        open('searching'); later(c, 'searching', 2800, () => {
          if (p.code === sample) p.chosen = true;
          c.go(p.code === sample ? 'device' : 'empty');
        }); break;
      case 'compose':
        p.editor = p.draft || (id === 'failed-text' ? c.t('Meet at the station at 10:30.', 'Встречаемся у вокзала в 10:30.', 'Vidimo se kod stanice u 10:30.') : '');
        open('compose'); break;
      case 'draft-input': p.editor = el.value; localButton(el, 'share').disabled = !el.value.trim(); break;
      case 'share':
        if (!p.editor.trim()) break;
        p.draft = p.editor;
        p.textTooLong = new TextEncoder().encode(p.editor).length > 1024 * 1024;
        if (p.textTooLong) c.go('failed-text');
        else send(c, 'text');
        break;
      case 'files': p.files = []; open('picker'); break;
      case 'pick-files': if (p.files.length) send(c, 'files'); break;
      case 'received-text': case 'ask':
        p.base = 'home'; c.go(action); break;
      case 'save-incoming': p.noRequest = true; p.recording = 'files'; c.go('received'); break;
      case 'decline-incoming': p.noRequest = true; c.go('home'); break;
      case 'copy-text': case 'save-text': case 'close-text': p.recording = 'text'; c.go('received'); break;
      case 'notice-files': p.recording = 'files'; c.go('received'); break;
      case 'notice-save': case 'notice-decline': p.noRequest = true; c.refresh(); break;
      case 'notice-copy': p.noText = true; p.recording = 'text'; c.refresh(); break;
      case 'name': p.nameDraft = p.name; open(action); break;
      case 'name-input': p.nameDraft = el.value; localButton(el, 'save-name').disabled = !el.value.trim(); break;
      case 'save-name': if (p.nameDraft?.trim()) { p.name = p.nameDraft.trim().slice(0, 30); c.go('settings'); } break;
      case 'auto': case 'ask-first': p.ask = action === 'ask-first'; c.refresh(); break;
      case 'toggle-background': p.background = !p.background; c.refresh(); break;
      case 'language': open(action); break;
      case 'dismiss': c.go(baseFor(c, id)); break;
      default:
        if (action.startsWith('lang-')) {
          p.language = action.slice(5);
          c.setLang(p.language);
          c.go('settings');
        } else if (action.startsWith('file-')) {
          const file = Number(action.slice(5));
          p.files = p.files.includes(file) ? p.files.filter(i => i !== file) : p.files.concat(file);
          c.refresh();
        }
    }
  }

  window.Phone = {screens, render, act};
})();
