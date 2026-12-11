// The reviewer controls choose sample states. Product controls keep the current session.
(() => {
  const desktop = window.DesktopPreview;
  const modules = desktop ? desktop.modules : [window.MobileSend, window.MobileTransfers, window.MobileSettings];
  const scenes = new Map(modules.flatMap(mod => mod.screens.map(([id, title]) => [id, {title, mod}])));
  const groups = desktop ? desktop.groups : [
    ['Home', ['home', 'home-one', 'home-empty', 'recipients', 'searching', 'recipient-missing', 'no-results']],
    ['Prepare a send', ['source', 'picker', 'preparing', 'review', 'compose']],
    ['Sending & waiting', ['sending', 'sending-one', 'waiting-device', 'waiting-busy', 'waiting-approval']],
    ['Delivery results', ['completed', 'mixed-result', 'expired', 'stopped']],
    ['Receiving', ['incoming-offer', 'receiving', 'received', 'receive-stopped', 'received-text']],
    ['Settings & setup', ['settings', 'name', 'change-code', 'language', 'folder', 'setup', 'created', 'enter-code', 'access']],
    ['Android system', ['notifications', 'notifications-locked', 'notification-saved', 'update']]
  ];
  const platforms = desktop ? ['mac','windows'] : ['android','iphone','ipad'];
  const androidOnly = new Set(['access', 'notifications', 'notifications-locked', 'notification-saved', 'update']);
  const appleOnly = new Set(['source', 'preparing']);
  const supported = (platform, id) => scenes.has(id) && (desktop ? desktop.supported(platform,id) : !(platform === 'android' ? appleOnly : androidOnly).has(id));
  const localIds = {android:'pixel', iphone:'iphone', ipad:'ipad',mac:'mac',windows:'pc'};
  const devices = Object.fromEntries(Object.entries({mac:'MacBook Pro', ipad:'iPad', pc:'Windows laptop', pixel:'Pixel 8'}).map(([id,name]) => [id,{name,icon:'devices'}]));
  const extraDevices = Object.fromEntries([
    ['air','MacBook Air'],['mini','Mac mini'],['travel','Travel laptop'],['office','Office PC'],
    ['media','Media PC'],['tablet','Android tablet'],['spare','Spare phone'],['studio','Studio laptop']
  ].map(([id,name])=>[id,{name,icon:'devices'}]));
  let sessionNumber=Date.now();
  const sampleFiles = [
    {id:'notes', name:'Itinerary.pdf', bytes:2400000},
    {id:'image', name:'Coast.jpg', bytes:5800000},
    {id:'video', name:'Harbour walk.mp4', bytes:42000000}
  ];
  const escape = value => String(value ?? '').replace(/[&<>"']/g, char => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
  const $ = id => document.getElementById(id);
  const product = $('product');
  let view;
  let state;
  let revision = '';
  const prefs = {lang:['en','ru','sr'],theme:['light','dark'],size:desktop?['default','compact','wide','maximized']:['default','small','wide']};
  const defaults = {lang:'en',theme:'light',size:'default'};
  function parse() {
    const [path, options] = location.hash.slice(1).split('?');
    const [p, screen] = path.split('/');
    const platform = platforms.includes(p) ? p : platforms[0];
    const result = {platform, screen:supported(platform, screen) ? screen : 'home'};
    const query = new URLSearchParams(options);
    for (const [key, choices] of Object.entries(prefs)) result[key] = choices.includes(query.get(key)) ? query.get(key) : defaults[key];
    return result;
  }
  function hash(config) {
    const query = new URLSearchParams();
    for (const key of Object.keys(defaults)) if (config[key] !== defaults[key]) query.set(key, config[key]);
    return '#' + config.platform + '/' + config.screen + (query.size ? '?' + query : '');
  }
  function fresh({platform,lang,screen}) {
    const homeExample=groups[0][1].includes(screen);
    return {
      initialScreen:screen,sessionId:++sessionNumber,
      devices:screen==='recipients'?{...devices,...extraDevices}:devices,
      localName:{android:'Pixel 8',ipad:'iPad',iphone:'iPhone'}[platform],
      recipients:homeExample?['mac','pc']:['mac',platform==='ipad'?'pixel':'ipad','pc'],
      files:sampleFiles.map(file => ({...file})), code:'483920', unavailable:[],
      askFirst:false, folder:'Download/File Syncer', autoUpdate:true, background:true, language:lang, textDraft:'',
      ...(desktop ? desktop.seed(platform,screen) : {})
    };
  }
  function navigate(edits, reset = false, replace = false) {
    const next = {...view,...edits};
    if (!supported(next.platform,next.screen)) next.screen='home';
    if (reset || next.platform !== view.platform) state=fresh(next);
    const sameURL=hash(next)===location.hash;
    if (!sameURL || reset) history[replace||sameURL ? 'replaceState' : 'pushState']({sessionId:state.sessionId},'',hash(next));
    const changed = view.screen !== next.screen || reset || view.platform !== next.platform;
    const fromProduct = (desktop?$('device'):product).contains(document.activeElement);
    const oldScreen=view.screen;
    view=next;
    draw(changed);
    if (changed && fromProduct) {
      if(desktop && desktop.restoreFocus(next.screen,oldScreen)) return;
      const heading = product.querySelector('h1');
      if (heading) {heading.tabIndex = -1;heading.focus({preventScroll:true});}
    }
  }
  function context() {
    const {platform,screen,theme,lang} = view;
    const session = state;
    const currentSession = () => view.platform === platform && state === session;
    return {
      platform,screen,theme,lang,state:session,localId:localIds[platform],devices:session.devices,sampleFiles,
      transferPeers:desktop ? ['pixel','ipad',platform==='mac'?'pc':'mac'] : undefined,
      esc:escape, icon:window.DesignSymbols.icon,
      t:(en,ru,sr) => (lang==='ru' ? ru : lang==='sr' ? sr : en) ?? en,
      go:id => {if(currentSession() && supported(platform,id)) navigate({screen:id});},
      isCurrent:id => currentSession() && (!id || view.screen === id || (desktop && id==='home' && desktop.homeScreens.has(view.screen))),
      refresh:() => {if(currentSession()) draw(false);},
      setLang:code => {
        if (!currentSession()) return;
        const candidate = code === 'system' ? navigator.language.split('-')[0] : code;
        navigate({lang:prefs.lang.includes(candidate)?candidate:'en'},false,true);
      }
    };
  }
  function reviewer() {
    const nextRevision = hash(view);
    if (revision === nextRevision) return;
    revision=nextRevision;
    const visible = groups.map(([label,ids])=>[label,ids.filter(id=>supported(view.platform,id))]).filter(([,ids])=>ids.length);
    $('scenes').innerHTML=visible.map(([label,ids])=>'<details'+(ids.includes(view.screen)||label==='Home'?' open':'')+'><summary>'+escape(label)+'</summary>'+
      ids.map(id=>'<a data-scene="'+id+'" href="'+hash({...view,screen:id})+'"'+(id===view.screen?' aria-current="page"':'')+'>'+escape(scenes.get(id).title)+'</a>').join('')+'</details>').join('');
    $('jump').innerHTML=visible.map(([label,ids])=>'<optgroup label="'+escape(label)+'">'+ids.map(id=>'<option value="'+id+'">'+escape(scenes.get(id).title)+'</option>').join('')+'</optgroup>').join('');
    $('jump').value=view.screen;
    for(const key of Object.keys(prefs)) $(key).value=view[key];
    for(const anchor of $('platforms').querySelectorAll('a')) {
      const p=anchor.dataset.platform;
      anchor.href=hash({...view,platform:p,screen:supported(p,view.screen)?view.screen:'home'});
      if(p===view.platform) anchor.setAttribute('aria-current','true'); else anchor.removeAttribute('aria-current');
    }
    document.title=scenes.get(view.screen).title+' · File Syncer '+(desktop?'desktop':'mobile')+' design';
  }
  function draw(changed) {
    reviewer();
    const c=context();
    Object.assign($('device').dataset,{platform:view.platform,screen:view.screen,theme:view.theme,size:view.size});
    product.lang=view.lang==='sr'?'sr-Latn':view.lang;
    if(desktop) desktop.chrome(c);
    else $('osbar').innerHTML='<b>9:41</b><span><i class="os-signal"></i>'+c.icon('wifi',14)+'<i class="os-battery"></i></span>';
    const lastFocus=document.activeElement;
    const focusAction=!changed && product.contains(lastFocus) ? lastFocus.dataset.act : null;
    const sameAction=focusAction ? [...product.querySelectorAll('[data-act]')].filter(el=>el.dataset.act===focusAction) : [];
    const focusIndex=sameAction.indexOf(lastFocus);
    const selection=focusAction && lastFocus.selectionStart!=null ? [lastFocus.selectionStart,lastFocus.selectionEnd] : null;
    const scroll=changed ? [] : [product,...product.querySelectorAll('*')].filter(e=>e.scrollTop||e.scrollLeft).map(e=>[e===product?null:e.className,e.scrollTop,e.scrollLeft]);
    product.innerHTML=scenes.get(view.screen).mod.render(c);
    if(changed) product.scrollTop=0;
    if(focusIndex>=0) {
      const target=[...product.querySelectorAll('[data-act]')].filter(el=>el.dataset.act===focusAction)[focusIndex];
      target?.focus({preventScroll:true});
      if(selection && target?.setSelectionRange) target.setSelectionRange(...selection);
    }
    for(const [className,y,x] of scroll) {
      const el=className===null ? product : [...product.querySelectorAll('*')].find(node=>node.className===className);
      if(el){el.scrollTop=y;el.scrollLeft=x;}
    }
    updateMarkLink(c);
    const events=window.MobileTransfers.events(c);
    const controls=$('controls');
    controls.hidden=!events.length;
    const markup=events.map(([key,label])=>'<button type="button" data-event="'+escape(key)+'">'+escape(label)+'</button>').join('');
    if(controls.lastElementChild.innerHTML!==markup) controls.lastElementChild.innerHTML=markup;
  }
  function updateMarkLink(c) {
    const anchor=$('mark-export');
    const area=desktop?'desktop':'mobile';
    const standard=c.platform+'-'+c.screen;
    const route=hash(view).slice(1);
    const [base,query]=route.split('?');
    const params=new URLSearchParams(query);params.sort();
    const key=base+'?'+params;
    const exact=window.DESIGN_SCREENS?.find(item=>item.area===area && item.routeKey===key);
    const hiddenWait=c.platform==='android' && c.screen==='home' && c.state.active?.phase==='waiting';
    const id=hiddenWait?'android-hidden-wait':exact?.id||standard;
    anchor.href='../review/index.html#'+id;
    anchor.title='Annotate the exported reference for this screen';
  }
  function handle(el) {
    if (!el || el.disabled) return;
    const action=el.dataset.act;
    const mod=action.startsWith('send-')?window.MobileSend:action.startsWith('tx-')?window.MobileTransfers:
      desktop?(action.startsWith('desk-')?window.DesktopHome:window.DesktopPrefs):window.MobileSettings;
    mod.act(action,context(),el);
  }
  if(desktop) {
    $('windowbar').addEventListener('click',e=>{
      const button=e.target.closest('[data-screen-link]');
      if(button) context().go(button.dataset.screenLink);
    });
  }
  product.addEventListener('click',event=>{
    const el=event.target.closest('[data-act]');
    if(el && !el.matches('input,textarea,select')) handle(el);
  });
  product.addEventListener('input',event=>{
    if(event.target.matches('textarea[data-act], input[data-act]:not([type=checkbox]):not([type=radio])')) handle(event.target);
  });
  product.addEventListener('change',event=>{
    if(event.target.matches('select[data-act], input[type=checkbox][data-act], input[type=radio][data-act]')) handle(event.target);
  });
  product.addEventListener('keydown',event=>{
    if(event.key==='Escape') {
      const selectors=['send-cancel-text','send-back','tx-hide','tx-close','tx-cancel','aux-settings','aux-home',...(desktop?desktop.dismiss(view.screen):[])];
      const dismissal=selectors.map(action=>product.querySelector('[data-act="'+action+'"]')).find(Boolean);
      if(dismissal){event.preventDefault();dismissal.click();}
      return;
    }
    if(event.key!=='Enter' || !event.target.matches('input[data-act^="aux-edit-"],input[data-act^="pref-edit-"]')) return;
    const prefix=event.target.dataset.act.split('-')[0];
    const button=product.querySelector('[data-act^="'+prefix+'-save-"]:not(:disabled)');
    if(button){event.preventDefault();button.click();}
  });
  $('controls').addEventListener('click',event=>{
    const button=event.target.closest('[data-event]');
    if(button) window.MobileTransfers.simulate(context(),button.dataset.event);
  });
  $('scenes').addEventListener('click',event=>{
    const anchor=event.target.closest('[data-scene]');
    if(anchor && !event.metaKey && !event.ctrlKey){event.preventDefault();navigate({screen:anchor.dataset.scene},true);}
  });
  $('platforms').addEventListener('click',event=>{
    const anchor=event.target.closest('[data-platform]');
    if(anchor && !event.metaKey && !event.ctrlKey){event.preventDefault();navigate({platform:anchor.dataset.platform},true);}
  });
  $('jump').addEventListener('change',event=>navigate({screen:event.target.value},true));
  for(const key of Object.keys(prefs)) $(key).addEventListener('change',event=>{
    if(key==='lang') state.language=event.target.value;
    navigate({[key]:event.target.value});
  });
  window.addEventListener('hashchange',()=>{
    const next=parse();
    if (history.state?.sessionId!==state.sessionId || next.platform!==view.platform) {
      state=fresh(next);
      history.replaceState({sessionId:state.sessionId},'',location.href);
    }
    view=next;draw(true);
  });
  if(desktop) desktop.attach(context,navigate);
  view=parse();state=fresh(view);history.replaceState({sessionId:state.sessionId},'',location.href);draw(true);
})();
