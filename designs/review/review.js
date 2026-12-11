// One local record per pin so changes to different pins in two tabs can coexist.
(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const screens = Array.isArray(window.DESIGN_SCREENS) ? window.DESIGN_SCREENS : [];
  if (!screens.length) {
    $('notice').textContent = 'The screen catalog is missing. Keep the review directory together with the design exports.';
    document.querySelectorAll('button').forEach(button => { button.disabled = true; });
    return;
  }
  const byId = new Map(screens.map(screen => [screen.id, screen]));
  const platforms = {android:'Android', iphone:'iPhone', ipad:'iPad', mac:'macOS', windows:'Windows', mobile:'Mobile', desktop:'Desktop', assets:'Assets'};
  const label = screen => platforms[screen.platform] || screen.platform;
  const fileType = 'file-syncer-design-review';
  const prefix = fileType + '.v1.';
  const marks = new Map();
  const validId = id => typeof id === 'string' && /^[a-zA-Z0-9_-]{1,80}$/.test(id);
  const ratio = n => typeof n === 'number' && Number.isFinite(n) && n >= 0 && n <= 1;
  const percent = value => Math.round(value * 10000) / 100;
  const key = () => crypto.randomUUID ? crypto.randomUUID() : Array.from(crypto.getRandomValues(new Uint8Array(16)), n => n.toString(16).padStart(2,'0')).join('');
  const list = id => [...marks.values()].filter(mark => mark.screen === id).sort((a,b) => a.number-b.number || a.id.localeCompare(b.id));
  const nextNumber = id => list(id).reduce((n,pin) => Math.max(n,pin.number),0) + 1;
  const message = text => { $('notice').textContent = text; };
  function warn(text) {
    $('storage-warning').hidden = false;
    $('storage-warning').textContent = text;
  }
  function readPin(data) {
    if (!data || !validId(data.id) || !byId.has(data.screen) || !ratio(data.x) || !ratio(data.y) ||
        !Number.isSafeInteger(data.number) || data.number < 1 || data.number > 10000000 ||
        typeof data.note !== 'string' || !data.note.trim() || data.note.length > 16000 || typeof data.resolved !== 'boolean') {
      throw new Error('A pin has an unrecognized screen or invalid note, ID or position.');
    }
    return {id:data.id,screen:data.screen,number:data.number,x:data.x,y:data.y,note:data.note,resolved:data.resolved};
  }
  function sameContent(a,b) {
    return a.screen === b.screen && a.x === b.x && a.y === b.y && a.note === b.note && a.resolved === b.resolved;
  }
  function stored() {
    let invalid = false;
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const name = localStorage.key(i);
        if (!name || !name.startsWith(prefix)) continue;
        try {
          const pin = readPin(JSON.parse(localStorage.getItem(name)));
          if (prefix + pin.id !== name) throw new Error();
          marks.set(pin.id,pin);
        } catch { invalid = true; }
      }
      if (invalid) warn('Some saved pins could not be read. Their original browser records were left in place.');
    } catch { warn('Browser storage is unavailable. Export JSON before closing this page to keep your pins.'); }
  }
  function writePin(pin) {
    marks.set(pin.id,pin);
    try { localStorage.setItem(prefix + pin.id, JSON.stringify(pin)); }
    catch { warn('Some pins are only in this tab. Export JSON before closing it to keep these changes.'); }
  }
  function removePin(pin) {
    try { localStorage.removeItem(prefix + pin.id); }
    catch { warn('Browser storage is unavailable. Export JSON to keep the current review.'); }
    marks.delete(pin.id);
  }
  window.addEventListener('storage', event => {
    if (event.key === null) {
      warn('Browser storage was cleared. Export JSON to keep any notes still in this tab.');
      return;
    }
    if (!event.key.startsWith(prefix)) return;
    const id = event.key.slice(prefix.length);
    try {
      if (event.newValue === null) marks.delete(id);
      else {
        const pin = readPin(JSON.parse(event.newValue));
        if(pin.id !== id) return;
        marks.set(id,pin);
      }
      renderNotes();
      if ($('picker').open) searchScreens();
      if ($('exchange').open) updateCount();
    } catch { warn('Another tab wrote an unreadable review record. Export JSON to keep the current review.'); }
  });
  const node = (tag,text,className) => {
    const el = document.createElement(tag);
    if (text !== undefined) el.textContent = text;
    if (className) el.className = className;
    return el;
  };
  function button(text,callback,className) {
    const el = node('button',text,className);
    el.type = 'button'; el.addEventListener('click',callback);
    return el;
  }
  function pinURL(screen,id) {
    return '#' + encodeURIComponent(screen) + (id ? '?pin=' + encodeURIComponent(id) : '');
  }
  let current, editing;
  function renderScreen() {
    const [id,params=''] = location.hash.slice(1).split('?');
    current = byId.get(id) || byId.get('android-home') || screens[0];
    $('title').textContent = current.title;
    $('platform').textContent = label(current) + ' · ' + current.id;
    document.title = current.title + ' · ' + label(current) + ' · Design review';
    $('sheet').classList.toggle('asset',current.area === 'assets');
    $('preview-note').textContent = current.note || '';
    $('preview-note').hidden = !current.note;
    $('prototype').href = current.preview;
    $('spec').href = '../features.html#' + encodeURIComponent(current.feature);
    $('prototype').textContent = current.area === 'assets' ? 'View assets ↗' : 'Try this screen ↗';
    $('image').alt = current.title + ' on ' + label(current);
    $('image').src = current.image;
    message(id && !byId.has(id) ? 'That screen ID is unavailable. Showing ' + current.title + '.' : '');
    renderNotes();
    const pin = marks.get(new URLSearchParams(params).get('pin'));
    if (pin && pin.screen === current.id) document.getElementById('pin-' + pin.id)?.focus({preventScroll:true});
  }
  $('image').addEventListener('error', () => message('This design image could not be opened. Keep the exported images beside the reviewer.'));
  function renderNotes() {
    const overlay = $('pins'), notes = $('notes-list');
    overlay.replaceChildren(); notes.replaceChildren();
    for (const mark of list(current.id)) {
      const index = 'Pin ' + mark.number;
      const pin = button(String(mark.number),() => edit(mark),'pin' + (mark.resolved ? ' resolved' : ''));
      pin.id = 'pin-' + mark.id;
      pin.setAttribute('aria-label',index + (mark.resolved ? ', resolved. ' : '. ') + mark.note);
      pin.style.left = percent(mark.x) + '%'; pin.style.top = percent(mark.y) + '%';
      overlay.append(pin);
      const item = node('li',undefined,'note'), heading = node('header');
      const anchor = node('a',index);
      anchor.href = pinURL(mark.screen,mark.id);
      anchor.addEventListener('click',() => pin.focus({preventScroll:true}));
      heading.append(anchor);
      if (mark.resolved) heading.append(node('span','Resolved','status'));
      const place = node('small',percent(mark.x) + '% from left · ' + percent(mark.y) + '% from top');
      const actions = node('div',undefined,'note-actions');
      actions.append(button('Edit',() => edit(mark)),button(mark.resolved ? 'Reopen' : 'Resolve',() => {
        writePin({...mark,resolved:!mark.resolved});
        renderNotes(); message(index + (mark.resolved ? ' reopened.' : ' resolved.'));
        $('pin-'+mark.id)?.focus({preventScroll:true});
      }),button('Delete',() => {
        if (!confirm('Delete ' + index + ' from this design?')) return;
        removePin(mark); renderNotes(); message(index + ' deleted.'); $('add').focus();
      },'delete'));
      item.append(heading,place,node('p',mark.note),actions); notes.append(item);
    }
  }
  function edit(pin) {
    editing = {...pin};
    $('editor-title').textContent = marks.has(pin.id) ? 'Edit pin ' + pin.number : 'Add pin ' + pin.number;
    $('note').value = pin.note; $('note').setCustomValidity('');
    $('x').value = percent(pin.x); $('y').value = percent(pin.y);
    $('editor').showModal(); $('note').focus();
  }
  function add(x,y) {
    edit({id:key(),screen:current.id,number:nextNumber(current.id),x,y,note:'',resolved:false});
  }
  $('sheet').addEventListener('click',event => {
    if (event.target.closest('button') || !$('image').naturalWidth) return;
    const box = $('image').getBoundingClientRect();
    const fraction = (value,start,length) => Math.min(1,Math.max(0,(value-start)/length));
    add(fraction(event.clientX,box.left,box.width),fraction(event.clientY,box.top,box.height));
  });
  $('add').addEventListener('click',() => add(.5,.5));
  $('note').addEventListener('input',() => $('note').setCustomValidity(''));
  $('note-form').addEventListener('submit',event => {
    event.preventDefault();
    if (!$('note').value.trim()) {
      $('note').setCustomValidity('Enter a note.'); $('note').reportValidity(); return;
    }
    const updated = {...editing,x:Number($('x').value)/100,y:Number($('y').value)/100,note:$('note').value.trim()};
    const existing = marks.get(updated.id);
    let conflict = false;
    if (editing.note && (!existing || !sameContent(editing,existing))) {
      updated.id = key(); updated.number = nextNumber(updated.screen); conflict = true;
    } else if (!existing && list(updated.screen).some(p => p.number === updated.number)) updated.number = nextNumber(updated.screen);
    writePin(updated); $('editor').close();
    renderNotes();
    message(conflict ? 'The original pin changed in another tab. Your edit was saved as a separate pin.' : 'Pin ' + updated.number + ' saved.');
    $('pin-' + updated.id)?.focus({preventScroll:true});
  });
  function searchScreens() {
    const terms = $('search').value.trim().toLowerCase().split(/\s+/).filter(Boolean);
    const used = new Set([...marks.values()].map(pin => pin.screen));
    const results = screens.filter(screen => {
      const content = [screen.id,screen.title,screen.area,label(screen),screen.feature].join(' ').toLowerCase();
      return (!$('marked').checked || used.has(screen.id)) && terms.every(term => content.includes(term));
    });
    $('match-count').textContent = results.length + (results.length === 1 ? ' screen' : ' screens');
    const items = document.createDocumentFragment();
    for (const screen of results) {
      const link = node('a'), li = node('li');
      link.href = pinURL(screen.id);
      if(screen.id === current.id) link.setAttribute('aria-current','page');
      link.append(node('strong',screen.title),node('small',label(screen) + ' · ' + screen.id + (used.has(screen.id) ? ' · With notes' : '')));
      link.addEventListener('click',() => $('picker').close());
      li.append(link); items.append(li);
    }
    $('matches').replaceChildren(items);
  }
  $('choose').addEventListener('click',() => {
    $('search').value = ''; searchScreens(); $('picker').showModal(); $('search').focus();
    $('matches').scrollTop = 0;
  });
  $('search').addEventListener('input',searchScreens);
  $('search').addEventListener('keydown',event => {
    if (event.key === 'ArrowDown') {
      event.preventDefault(); $('matches').querySelector('a')?.focus();
    }
    if (event.key === 'Enter') {event.preventDefault();$('matches').querySelector('a')?.click();}
  });
  $('marked').addEventListener('change',searchScreens);
  document.querySelectorAll('[data-close]').forEach(el => el.addEventListener('click',() => $(el.dataset.close).close()));
  window.addEventListener('hashchange',renderScreen);
  function download(filename,type,content) {
    const url = URL.createObjectURL(new Blob([content],{type})), a = node('a');
    a.href=url; a.download=filename; document.body.append(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url),1000);
  }
  function updateCount() {
    const count = new Set([...marks.values()].map(p => p.screen)).size;
    $('export-count').textContent = marks.size + (marks.size === 1 ? ' pin across ' : ' pins across ') + count + (count === 1 ? ' screen.' : ' screens.');
  }
  $('files').addEventListener('click',() => {
    updateCount(); $('import-result').textContent=''; $('exchange').showModal();
  });
  $('export-json').addEventListener('click',() => {
    const payload = {format:fileType,version:1,pins:[...marks.values()]};
    download('file-syncer-review.json','application/json',JSON.stringify(payload,null,2)+'\n');
  });
  function markdown() {
    const lines=['# File Syncer design notes','','Save this file in `designs/review/` to follow its relative links. Coordinates are percentages from the left and top of the exported image.',''];
    for (const screen of screens) {
      const notes = list(screen.id); if (!notes.length) continue;
      lines.push('## ' + label(screen) + ' · ' + screen.title,'',
        'Screen `' + screen.id + '` · [Design image](' + screen.image + ') · [Interactive reference](' + screen.preview + ') · [Feature ' + screen.feature + '](../features.html#' + encodeURIComponent(screen.feature) + ')','');
      for (const mark of notes) {
        lines.push('### [Pin ' + mark.number + '](index.html' + pinURL(screen.id,mark.id) + ') · ' + (mark.resolved ? 'Resolved' : 'Open'),'',
          'Position ' + percent(mark.x) + '% from left, ' + percent(mark.y) + '% from top. ID `' + mark.id + '`.','');
        // Fencing preserves user text literally in other Markdown viewers.
        const longest = (mark.note.match(/`+/g) || []).reduce((len,s) => Math.max(len,s.length),0);
        const fence = '`'.repeat(Math.max(3,longest+1));
        lines.push(fence,mark.note,fence,'');
      }
    }
    if (!marks.size) lines.push('No pins have been saved.','');
    return lines.join('\n');
  }
  $('export-md').addEventListener('click',() => download('file-syncer-review.md','text/markdown;charset=utf-8',markdown()));
  $('import-file').addEventListener('change',async event => {
    const file = event.target.files[0]; if (!file) return;
    try {
      const data = JSON.parse(await file.text());
      if (!data || data.format !== fileType || data.version !== 1 || !Array.isArray(data.pins)) throw new Error('Choose a File Syncer review JSON exported by this reviewer.');
      const imported = data.pins.map(readPin);
      if (new Set(imported.map(p => p.id)).size !== imported.length) throw new Error('Duplicate pin IDs in the file. No pins were imported.');
      let added = 0, unchanged = 0, copies = 0;
      for (const incoming of imported) {
        const existing = marks.get(incoming.id), screenPins = list(incoming.screen);
        if (existing) {
          if (sameContent(existing,incoming) || screenPins.some(p => sameContent(p,incoming))) {unchanged++;continue;}
          // Both edits survive a merge. Re-importing the same version is idempotent.
          incoming.id = key(); copies++;
        }
        if (screenPins.some(p => p.number === incoming.number)) incoming.number = nextNumber(incoming.screen);
        writePin(incoming); added++;
      }
      const result = 'Imported ' + added + '. Already present ' + unchanged + '. Conflicting versions kept as separate pins ' + copies + '.';
      $('import-result').textContent = result; message(result); updateCount(); renderNotes();
    } catch (error) {
      $('import-result').textContent = error instanceof SyntaxError ? 'The file is not valid JSON. No pins were imported.' : error.message;
    } finally {event.target.value='';}
  });
  stored(); renderScreen();
})();
