// Run directly from index.html, including on a disconnected device.
(() => {
  const app = document.getElementById('device');
  const themeSelect = document.getElementById('theme');
  const languageSelect = document.getElementById('language');
  const sizeSelect = document.getElementById('size');
  const jump = document.getElementById('jump');
  const platformNames = { phone:'Android', mac:'Mac', icon:'Icon' };
  const sizes = {
    phone:[['normal','Portrait'],['small','Narrow'],['wide','Landscape']],
    mac:[['normal','Default'],['small','Minimum'],['wide','Expanded']],
    icon:[['normal','Default']]
  };
  const esc = value => String(value ?? '').replace(/[&<>"']/g, ch => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]));
  const iconPage = {
    screens:[['app-icon','Launcher and status icons']],
    render(ctx) {
      // English review annotations sit outside the product UI.
      return '<div class="icon-top"><div class="icon-well"><img src="assets/app-icon.svg" alt="File Syncer launcher on a light background"></div><div class="icon-well"><img src="assets/app-icon.svg" alt="File Syncer launcher on a dark background"></div></div><div class="icon-content"><h1>One icon for both devices</h1><p>The phone sits in front of the larger screen. The two chevrons and indigo-to-pink tile preserve the icon people already look for.</p><div class="icon-details"><section><h2>Launcher sizes</h2><div class="icon-sizes">' + [64,32,16].map(size=>'<img src="assets/app-icon.svg" alt="" width="'+size+'" height="'+size+'">').join('') + '</div><a href="assets/app-icon.svg">Editable launcher</a> · <a href="assets/app-icon-1024.png">PNG</a></section><section><h2>Menu bar &amp; notifications</h2><div class="icon-sizes">' + [24,20,16].map(size=>ctx.mark(size)).join('') + '</div><a href="assets/status-symbol.svg">Monochrome master</a></section></div></div>';
    },
    act() {}
  };
  const modules = {phone:window.Phone, mac:window.Mac, icon:iconPage};
  const sessions = {phone:{}, mac:{}, icon:{}};
  const focusMemory = new Map();
  let route;
  let lastDrawnHash;
  const exportMode = new URLSearchParams(location.search).has('export');
  document.body.classList.toggle('export', exportMode);

  function readRoute() {
    const [path,query] = location.hash.slice(1).split('?');
    const [p,id] = path.split('/');
    const platform = Object.hasOwn(modules,p) ? p : 'phone';
    const screens = modules[platform].screens;
    const screen = screens.some(([key])=>key===id) ? id : screens[0][0];
    const opt = new URLSearchParams(query);
    const lang = ['en','ru','sr'].includes(opt.get('lang')) ? opt.get('lang') : 'en';
    const theme = opt.get('theme') === 'dark' ? 'dark' : 'light';
    const size = sizes[platform].some(([key])=>key===opt.get('size')) ? opt.get('size') : 'normal';
    return {platform,screen,lang,theme,size};
  }
  function hash(r) {
    const args = new URLSearchParams();
    if (r.lang!=='en' && r.platform!=='icon') args.set('lang',r.lang);
    if (r.theme!=='light') args.set('theme',r.theme);
    if (r.size!=='normal') args.set('size',r.size);
    return '#' + r.platform + '/' + r.screen + (args.size ? '?' + args : '');
  }
  function navigate(changes) {
    const focused = app.contains(document.activeElement) && document.activeElement.closest('[data-act]');
    if (focused) focusMemory.set(route.platform+'/'+route.screen,focused.dataset.act);
    const next = {...route,...changes};
    const target = hash(next);
    // Apply synchronously so consecutive clicks see the current screen.
    if (location.hash !== target) location.hash = target;
    draw();
    if (focused) {
      const previous = focusMemory.get(route.platform+'/'+route.screen);
      const dialog = app.querySelector('[role="dialog"]');
      const scope = dialog || app;
      const control = (previous && scope.querySelector('[data-act="'+CSS.escape(previous)+'"]:not(:disabled)'))
        || (dialog && dialog.querySelector('textarea,input,button:not(:disabled)'));
      if (control) control.focus({preventScroll:true});
    }
  }
  function context() {
    const snapshot = {...route};
    let currentScreen = snapshot.screen;
    function active() {
      return route.platform === snapshot.platform && route.screen === currentScreen;
    }
    const system = () => ['ru','sr'].includes(navigator.language.slice(0,2)) ? navigator.language.slice(0,2) : 'en';
    return {
      ...snapshot, state:sessions[snapshot.platform], ...window.DesignSymbols, esc,
      t:(en,ru,sr) => ({en,ru,sr})[snapshot.lang] ?? en,
      setLang:lang => {if (active()) navigate({lang:lang==='system'?system():lang})},
      go:screen => {
        if (!active()) return;
        currentScreen = screen;
        navigate({screen});
      },
      refresh:() => {if (active()) drawProduct()}
    };
  }
  function groupOf(id) {
    if (['access','setup','created','enter-code','system-access'].includes(id)) return 'First launch';
    if (/^ask$|receiv|notification|menu|desktop|quit|finder/.test(id)) return 'Receiving & system';
    if (/settings|change-code|folder|language|name|background/.test(id)) return 'Preferences';
    if (id==='home') return 'Overview';
    return 'Transfers';
  }
  function optionPairs(pairs) {
    return pairs.map(([id,name])=>'<option value="' + esc(id) + '">' + esc(name) + '</option>').join('');
  }
  function drawProduct() {
    const focused = app.contains(document.activeElement) ? document.activeElement.dataset.act : '';
    const oldScroll = [...app.querySelectorAll('*')].filter(el=>el.scrollTop>0).map(el=>[el.getAttribute('class'),el.scrollTop]);
    app.innerHTML = modules[route.platform].render(context());
    for (const [cls,top] of oldScroll) {
      const el = cls && app.getElementsByClassName(cls)[0];
      if (el) el.scrollTop = top;
    }
    if (focused) app.querySelector('[data-act="'+CSS.escape(focused)+'"]:not(:disabled)')?.focus({preventScroll:true});
  }
  function draw() {
    const old = route;
    route = readRoute();
    // Bookmarks to retired screens open the platform's current home.
    if (location.hash && location.hash.split('?')[0] !== '#' + route.platform + '/' + route.screen) {
      history.replaceState(null, '', hash(route));
    }
    if (old?.platform!==route.platform || old?.screen!==route.screen) app.replaceChildren();
    Object.assign(app.dataset, {theme:route.theme, platform:route.platform, size:route.size, screen:route.screen});
    app.lang = route.platform==='icon' ? 'en' : route.lang==='sr'?'sr-Latn':route.lang;
    const screens = modules[route.platform].screens;
    const label = screens.find(([id])=>id===route.screen)[1];
    document.getElementById('platform-label').textContent = platformNames[route.platform];
    document.getElementById('screen-label').textContent = label;
    document.title = platformNames[route.platform] + ' · ' + label + ' · File Syncer';
    jump.innerHTML = optionPairs(screens);
    jump.value = route.screen;
    sizeSelect.innerHTML = optionPairs(sizes[route.platform]);
    sizeSelect.value = route.size;
    sizeSelect.parentElement.hidden = route.platform==='icon';
    languageSelect.parentElement.hidden = route.platform==='icon';
    themeSelect.value = route.theme;
    languageSelect.value = route.lang;
    document.querySelectorAll('.studio-platforms a').forEach(a=>{
      const p = a.dataset.platform;
      a.href = hash({...route,platform:p,screen:p==='icon'?'app-icon':'home',size:'normal'});
      if (p===route.platform) a.setAttribute('aria-current','page'); else a.removeAttribute('aria-current');
    });
    const groups = ['Overview','First launch','Transfers','Receiving & system','Preferences'];
    document.getElementById('screen-list').innerHTML = groups.map(name=>{
      const items = screens.filter(([id])=>groupOf(id)===name);
      if (!items.length) return '';
      return '<h2>'+esc(route.platform==='icon'?'Assets':name)+'</h2>'+items.map(([id,title])=>
        '<a href="'+esc(hash({...route,screen:id}))+'"'+(route.screen===id?' aria-current="page"':'')+'>'+esc(title)+'</a>'
      ).join('');
    }).join('');
    drawProduct();
    lastDrawnHash = location.hash;
  }
  window.addEventListener('hashchange',()=>{if(lastDrawnHash!==location.hash) draw()});
  jump.addEventListener('change',()=>navigate({screen:jump.value}));
  themeSelect.addEventListener('change',()=>navigate({theme:themeSelect.value}));
  languageSelect.addEventListener('change',()=>navigate({lang:languageSelect.value}));
  sizeSelect.addEventListener('change',()=>navigate({size:sizeSelect.value}));
  app.addEventListener('keydown', event => {
    if (event.key==='Enter' && event.target.matches('input[data-commit="change"]')) event.target.blur();
    if (route.platform!=='phone') return;
    const sheet = app.querySelector('.ph-sheet');
    if (!sheet) return;
    const action = event.target.dataset.act;
    if (event.key==='Escape') {
      event.preventDefault();
      sheet.querySelector('[data-act="dismiss"],[data-act="close-text"]')?.click();
    }
    if (event.key==='Enter' && ['code-input','name-input'].includes(action)) {
      event.preventDefault();
      sheet.querySelector(action==='code-input'?'[data-act="save-code"]:enabled':'[data-act="save-name"]:enabled')?.click();
    }
  });
  for (const type of ['click','input','change']) {
    app.addEventListener(type,event=>{
      const el = event.target.closest('[data-act]');
      if (!el || el.disabled) return;
      const input = el.matches('textarea,input:not([type=checkbox],[type=radio],[type=button],[type=submit],[type=file])');
      const selection = el.matches('select,input[type=checkbox],input[type=radio],input[type=file]');
      const expected = input ? (el.dataset.commit==='change'?'change':'input') : selection?'change':'click';
      if (type!==expected) return;
      modules[route.platform].act(el.dataset.act,context(),el);
    });
  }
  draw();
})();
