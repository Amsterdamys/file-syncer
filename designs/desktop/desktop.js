// Desktop-specific composition for the shared, offline design reviewer.
(() => {
  const home=window.DesktopHome, prefs=window.DesktopPrefs, send=window.MobileSend, tx=window.MobileTransfers;
  const homeScreens=new Set(home.screens.map(([id])=>id));
  const pickerAndText={...send,screens:send.screens.filter(([id])=>['picker','compose'].includes(id))};
  const modules=[home,pickerAndText,tx,prefs];
  const groups=[
    ['Home', [...homeScreens]],
    ['Prepare a send',['picker','review','compose']],
    ['Sending & waiting',['sending','sending-one','waiting-device','waiting-busy','waiting-approval']],
    ['Delivery results',['completed','mixed-result','expired','stopped']],
    ['Receiving',['incoming-offer','receiving','received','receive-stopped','received-text']],
    ['Settings & setup',prefs.screens.map(([id])=>id).filter(id=>id!=='received-text')]
  ];
  function seed(platform,screen) {
    const mac=platform==='mac';
    return {
      localName:mac?'MacBook Pro':'Windows laptop',
      folder:mac?'~/Documents/phone-screenshots':'Downloads\\File Syncer',
      recipients:screen==='review'?['pixel','ipad',mac?'pc':'mac']:['pixel','ipad'],
      showOnReceive:!mac,startAtLogin:true
    };
  }
  let barLayout;
  function chrome(c) {
    const bar=document.getElementById('windowbar');
    const settings=c.t('Settings','Настройки','Podešavanja');
    const isPrefs=prefs.screens.some(([id])=>id===c.screen && id!=='received-text');
    const standalone=c.platform==='mac'&&['incoming-offer','received-text'].includes(c.screen);
    const app=document.getElementById('device');
    app.classList.toggle('desk-panel',standalone);
    app.classList.toggle('desk-prefs',isPrefs);
    app.dataset.kind=homeScreens.has(c.screen)?'home':isPrefs?'settings':'detail';
    app.lang=c.lang==='sr'?'sr-Latn':c.lang;
    const logo='<span class="dw-logo"><img src="../mobile/assets/app-icon.svg" alt=""><b>File Syncer</b></span>';
    if(app.dataset.lastPreset!==app.dataset.size) {
      app.style.removeProperty('width');app.style.removeProperty('height');app.dataset.lastPreset=app.dataset.size;
    }
    const maximized=app.dataset.size==='maximized';
    const zoom=maximized?c.t('Restore window','Восстановить размер окна','Vrati veličinu prozora'):c.t('Maximize window','Развернуть окно','Uvećaj prozor');
    const zoomButton=(style,content)=>'<button type="button" data-window-zoom class="'+style+'" aria-label="'+zoom+'" title="'+zoom+'">'+content+'</button>';
    const lights='<span class="dw-lights"><i aria-hidden="true"></i><i aria-hidden="true"></i>'+zoomButton('dw-mac-zoom','')+'</span>';
    const controls='<span class="dw-win-controls"><i aria-hidden="true">−</i>'+zoomButton('dw-win-zoom',maximized?'❐':'□')+'<i aria-hidden="true">×</i></span>';
    const gear='<button type="button" class="dw-settings" data-screen-link="settings">'+c.icon('settings',16)+'<span>'+settings+'</span></button>';
    const tool=standalone||isPrefs||!homeScreens.has(c.screen)?'':gear;
    const html=(c.platform==='mac'&&!standalone?lights:'')+logo+'<span class="dw-space"></span>'+tool+(c.platform==='windows'?controls:'');
    if(barLayout!==html){bar.innerHTML=html;barLayout=html;}
  }
  function attach(context,navigate) {
    const bar=document.getElementById('windowbar');
    let previous;
    function resize() {
      const app=document.getElementById('device');
      if(app.classList.contains('desk-panel')) return;
      if(app.dataset.size==='maximized') {
        const restore=previous?.platform===app.dataset.platform ? previous : {size:'default',width:'',height:''};
        navigate({size:restore.size});
        app.style.width=restore.width;
        app.style.height=restore.height;
      } else {
        previous={platform:app.dataset.platform,size:app.dataset.size,width:app.style.width,height:app.style.height};
        navigate({size:'maximized'});
      }
    }
    bar.addEventListener('click',e=>{if(e.target.closest('[data-window-zoom]'))resize();});
    bar.addEventListener('dblclick',e=>{if(!e.target.closest('button'))resize();});
    document.addEventListener('keydown',e=>{
      const c=context();
      if(c.platform==='mac' && e.metaKey && !e.ctrlKey && e.key===','){
        e.preventDefault();c.go('settings');
      }
    });
  }
  function dismiss(screen) {
    if(screen.startsWith('settings'))return ['pref-home'];
    const to={name:'settings','change-code':'settings',folder:'settings-receiving','reveal-folder':'settings-receiving',created:'setup','enter-code':'setup','received-text':'home',update:'settings-general'};
    return to[screen]?['pref-'+to[screen]]:[];
  }
  function restoreFocus(screen,previous) {
    if(screen!=='home')return false;
    const target=previous.startsWith('settings')?'[data-screen-link="settings"]':
      previous==='compose'?'[data-act="desk-text"]':['picker','review'].includes(previous)?'[data-act="desk-files"]':'button[data-act^="tx-open-"]';
    const button=document.querySelector(target);
    if(!button||button.disabled) return false;
    button.focus({preventScroll:true});return true;
  }
  window.DesktopPreview={modules,groups,homeScreens,seed,chrome,attach,dismiss,restoreFocus,supported:(platform,id)=>prefs.supported?.(platform,id)??true};
})();
