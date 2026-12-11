// Desktop settings and system surfaces. All edits are confined to this preview session.
(() => {
  const screens = [
    ['settings','Settings · this device'], ['settings-receiving','Settings · receiving'],
    ['settings-general','Settings · general'], ['name','Edit device name'], ['change-code','Change device code'],
    ['folder','Change receiving folder'], ['reveal-folder','View receiving folder'],
    ['setup','Connect your devices'], ['created','Code created'], ['enter-code','Enter a code'],
    ['received-text','Read received text'], ['update','Update available'], ['quit','App quit']
  ];
  const words = {
    settings:['Settings','Настройки','Podešavanja'],home:['Back to home','На главный экран','Na početni ekran'],
    back:['Back','Назад','Nazad'],cancel:['Cancel','Отмена','Otkaži'],close:['Close','Закрыть','Zatvori'],
    save:['Save','Сохранить','Sačuvaj'],change:['Change','Изменить','Promeni'],
    here:['This device','Это устройство','Ovaj uređaj'],receiving:['Receiving','Получение','Prijem'],
    general:['General','Основные','Opšte'],name:['Device name','Имя устройства','Ime uređaja'],
    code:['Device code','Код устройств','Kôd uređaja'],codeNote:['Use this code on your other devices to connect them.','Введите этот код на других устройствах, чтобы связать их.','Unesite ovaj kôd na drugim uređajima da ih povežete.'],
    nameNote:['Shown in the recipient list on your other devices.','Так это устройство называется в списке получателей на других устройствах.','Ovo ime se prikazuje na spisku primalaca na drugim uređajima.'],
    folder:['Receiving folder','Папка для полученных файлов','Prijemna fascikla'],
    arrival:['When files arrive','При получении файлов','Kad stignu fajlovi'],
    auto:['Save automatically','Сохранять автоматически','Sačuvaj automatski'],
    ask:['Ask me first','Сначала спрашивать','Prvo me pitaj'],
    after:['After saving','После сохранения','Nakon čuvanja'],
    windowsShow:['Show in Explorer','Показать в Проводнике','Prikaži u Exploreru'],
    macShow:['Show in Finder','Показать в Finder','Prikaži u Finderu'],
    notify:['Just notify me','Только уведомлять','Samo me obavesti'],
    noAction:['Do nothing','Ничего не делать','Ne radi ništa'],
    language:['Language','Язык','Jezik'],system:['System default','Как в системе','Kao u sistemu'],
    login:['Start at login','Запускать при входе','Pokreni pri prijavi'],
    version:['Version','Версия','Verzija'],updates:['Updates','Обновления','Ažuriranja'],
    check:['Check for updates','Проверить обновления','Proveri ažuriranja'],
    checkAuto:['Check for updates automatically','Проверять обновления автоматически','Automatski proveri ažuriranja'],
    downloadPage:['The download page opens in your browser.','Страница загрузки откроется в браузере.','Stranica za preuzimanje se otvara u pregledaču.'],
    downloadOpened:['Download page opened.','Страница загрузки открыта.','Stranica za preuzimanje je otvorena.'],
    downloaded:['You have the latest version.','Установлена последняя версия.','Imate najnoviju verziju.'],
    update:['Update File Syncer','Обновить File Syncer','Ažurirajte File Syncer'],
    offer:['Version 1.5.0 is available. You have 1.4.0.','Доступна версия 1.5.0. У вас установлена 1.4.0.','Dostupna je verzija 1.5.0. Imate verziju 1.4.0.'],
    news:['What’s new','Что нового','Šta je novo'],
    newsText:['The app checks for a new version every two hours.','Приложение проверяет обновления каждые два часа.','Aplikacija traži novu verziju na svaka dva sata.'],
    updateAction:['Update','Обновить','Ažuriraj'],download:['Download','Скачать','Preuzmi'],
    installing:['Installing update…','Установка обновления…','Instaliranje ažuriranja…'],
    waiting:['The update will install after the transfer finishes.','Обновление установится после завершения передачи.','Ažuriranje će se instalirati kad se prenos završi.'],
    later:['Not now','Не сейчас','Ne sada'],quit:['Quit File Syncer','Выйти из File Syncer','Zatvori File Syncer'],
    quitHelp:['Closing the window minimizes File Syncer. Quit to stop receiving.','Закрытие окна сворачивает File Syncer. Чтобы прекратить приём, выйдите из приложения.','Zatvaranjem prozora File Syncer se umanjuje. Izađite iz aplikacije da zaustavite prijem.'],
    ended:['File Syncer is closed','File Syncer закрыт','File Syncer je zatvoren'],
    reopen:['Open File Syncer','Открыть File Syncer','Otvori File Syncer'],
    folderChoose:['Choose a receiving folder','Выберите папку для файлов','Izaberite prijemnu fasciklu'],
    choose:['Choose folder','Выбрать папку','Izaberi fasciklu'],
    connect:['Connect your devices','Соедините устройства','Povežite uređaje'],
    setupNote:['Use the same six-digit code on your devices. Keep them on the same Wi-Fi.','Используйте один шестизначный код на всех устройствах. Подключите их к одной сети Wi-Fi.','Koristite isti šestocifreni kôd na svim uređajima. Povežite ih na istu Wi-Fi mrežu.'],
    create:['Create a code','Создать код','Napravi kôd'],have:['I have a code','У меня есть код','Imam kôd'],
    created:['Your device code','Ваш код устройств','Vaš kôd za uređaje'],
    createdNote:['Enter this code in File Syncer on your other devices. You can find it again in Settings.','Введите этот код в File Syncer на других устройствах. Позже его можно найти в настройках.','Unesite ovaj kôd u File Syncer na ostalim uređajima. Kasnije ga možete pronaći u podešavanjima.'],
    continue:['Continue','Продолжить','Nastavi'],enter:['Enter your code','Введите код','Unesite kôd'],
    six:['Six-digit code','Шестизначный код','Šestocifreni kôd'],
    fromOther:['Find the code in File Syncer settings on a device you already connected.','Посмотрите код в настройках File Syncer на уже подключённом устройстве.','Potražite kôd u podešavanjima aplikacije File Syncer na već povezanom uređaju.'],
    changeCode:['Change device code','Изменить код устройств','Promeni kôd uređaja'],
    changedNote:['Your other devices must use this code to appear here.','Другие устройства появятся здесь, если у них тот же код.','Drugi uređaji se pojavljuju ovde ako koriste isti kôd.'],
    newCode:['New code','Новый код','Novi kôd'],
    receivedText:['Text from Pixel 8','Текст от Pixel 8','Tekst sa uređaja Pixel 8'],
    message:['Meet by the station entrance at 10:30. I’ll bring the map.','Встречаемся у входа на вокзал в 10:30. Я возьму карту.','Vidimo se kod ulaza u stanicu u 10:30. Poneću mapu.'],
    asFile:['Save as file','Сохранить как файл','Sačuvaj kao fajl'],copy:['Copy','Копировать','Kopiraj']
  };
  const w = (c,key) => c.t(...words[key]);
  const model = c => c.state.desktopPrefs ||= {};
  const sample = '483920';
  const codeText = value => value.replace(/^(\d{3})(\d)/,'$1 $2');
  const isWin = c => c.platform === 'windows';
  const supported = (platform,screen) => screen !== 'quit' || platform === 'windows';
  const routes = new Set(screens.map(([id])=>id));
  const folders = c => [...new Set([c.state.folder, ...(isWin(c) ? ['Downloads\\File Syncer','Documents\\Received'] : ['~/Documents/phone-screenshots','~/Downloads/File Syncer'])].filter(Boolean))];
  function button(c,act,label,style='secondary',icon='',disabled=false) {
    const field = ({name:'name','change-code':'code',folder:'folder'})[act];
    const accessible = field && label===w(c,'change') ? ' aria-label="'+c.esc(label+' · '+w(c,field))+'"' : '';
    return '<button type="button" class="dp-button dp-'+style+'" data-act="pref-'+act+'"'+accessible+(disabled?' disabled':'')+'>'+
      (icon?c.icon(icon,16):'')+c.esc(label)+'</button>';
  }
  const back = (c,to,label='back') => button(c,to,w(c,label),'link','back');
  const notice = (c,key) => key ? '<p class="dp-feedback" role="status">'+c.icon('check-circle',17)+c.esc(w(c,key))+'</p>' : '';
  function select(c,key,label,pairs,value) {
    return '<label class="dp-row"><span>'+c.esc(label)+'</span><select data-act="pref-'+key+'">'+
      pairs.map(([id,text])=>'<option value="'+c.esc(id)+'"'+(id===value?' selected':'')+'>'+c.esc(text)+'</option>').join('')+'</select></label>';
  }
  function toggle(c,key,title,on) {
    return '<label class="dp-row dp-toggle"><span>'+c.esc(title)+'</span><input type="checkbox" role="switch" data-act="pref-'+key+'"'+(on?' checked':'')+'><i aria-hidden="true"></i></label>';
  }
  function panel(c,key,content) {
    return '<section class="dp-card" aria-label="'+c.esc(w(c,key))+'">'+content+'</section>';
  }
  const sections=[['settings','here','laptop'],['settings-receiving','receiving','download'],['settings-general','general','settings']];
  function settings(c) {
    const {state:s,esc}=c, ui=model(c), osFolder=w(c,isWin(c)?'windowsShow':'macShow');
    const nav=sections.map(([route,key,icon])=>'<button type="button" data-act="pref-'+route+'"'+(c.screen===route?' aria-current="page"':'')+'>'+c.icon(icon,17)+esc(w(c,key))+'</button>').join('');
    let content;
    if(c.screen==='settings') {
      content=panel(c,'here','<div class="dp-info-row"><div><small>'+w(c,'name')+'</small><b>'+esc(s.localName)+'</b></div>'+button(c,'name',w(c,'change'),'secondary','edit')+'</div>'+
        '<div class="dp-info-row"><div><small>'+w(c,'code')+'</small><b class="dp-code-sm">'+esc(codeText(s.code||sample))+'</b></div>'+button(c,'change-code',w(c,'change'),'secondary','edit')+'</div>')+'<p class="dp-note">'+w(c,'codeNote')+'</p>';
    } else if(c.screen==='settings-receiving') {
      const where='<div class="dp-folder"><small>'+w(c,'folder')+'</small><strong dir="ltr">'+c.icon('folder',20)+esc(s.folder)+'</strong><div class="dp-tools">'+
        button(c,'folder',w(c,'change'),'secondary')+button(c,'reveal-folder',osFolder,'link','arrow-right')+'</div></div>';
      content=panel(c,'receiving',where+select(c,'ask',w(c,'arrival'),[['auto',w(c,'auto')],['ask',w(c,'ask')]],s.askFirst?'ask':'auto')+
        select(c,'after',w(c,'after'),[['quiet',w(c,isWin(c)?'noAction':'notify')],['reveal',osFolder]],s.showOnReceive?'reveal':'quiet'));
    } else {
      const lang=select(c,'language',w(c,'language'),[['system',w(c,'system')],['en','English'],['ru','Русский'],['sr','Srpski']],s.language||'system');
      content=panel(c,'general',lang+toggle(c,'login',w(c,'login'),s.startAtLogin))+
        '<h3>'+w(c,'updates')+'</h3>'+panel(c,'updates','<div class="dp-info-row"><div><small>'+w(c,'version')+'</small><b>'+(ui.updated?'1.5.0':'1.4.0')+'</b></div>'+
          button(c,'check',w(c,'check'),'secondary')+'</div>'+toggle(c,'auto-update',w(c,'checkAuto'),s.autoUpdate))+notice(c,ui.updateNotice)+
        (isWin(c)?'<div class="dp-quit">'+button(c,'quit',w(c,'quit'),'danger')+'<p>'+w(c,'quitHelp')+'</p></div>':'');
    }
    const current=sections.find(([id])=>id===c.screen)[1];
    return '<section class="dp-page"><div class="dp-wrap">'+back(c,'home','home')+'<h1>'+w(c,'settings')+'</h1>'+
      '<div class="dp-columns"><nav class="dp-nav" aria-label="'+esc(w(c,'settings'))+'">'+nav+'</nav>'+
      '<div class="dp-pane"><h2>'+w(c,current)+'</h2>'+content+'</div></div></div></section>';
  }
  function card(c,title,content,actions,backTo='',icon='') {
    return '<section class="dp-page dp-centered"><div class="dp-dialog">'+(backTo?back(c,backTo):'')+
      (icon?'<div class="dp-emblem">'+c.icon(icon,25)+'</div>':'')+'<h1>'+c.esc(title)+'</h1>'+content+
      (actions?'<div class="dp-buttons">'+actions+'</div>':'')+'</div></section>';
  }
  function render(c) {
    const {state:s,esc}=c,ui=model(c);
    const b=(act,key,style,icon,disabled)=>button(c,act,w(c,key),style,icon,disabled);
    if(sections.some(([id])=>id===c.screen))return settings(c);
    switch(c.screen) {
      case 'name': {
        const name=ui.nameEdit??s.localName;
        return card(c,w(c,'name'),'<label class="dp-field">'+w(c,'name')+'<input maxlength="30" data-act="pref-edit-name" value="'+esc(name)+'"></label>'+
          '<p>'+w(c,'nameNote')+'</p>',b('settings','cancel')+b('save-name','save','primary','',!name.trim()),'settings');
      }
      case 'change-code': case 'enter-code': {
        const change=c.screen==='change-code', value=ui.codeEdit||'', parent=change?'settings':'setup';
        return card(c,w(c,change?'changeCode':'enter'),'<label class="dp-field">'+w(c,'six')+
          '<input class="dp-code-input" inputmode="numeric" autocomplete="off" data-act="pref-edit-code" placeholder="••• •••" value="'+esc(codeText(value))+'"></label>'+
          '<p>'+w(c,change?'changedNote':'fromOther')+'</p>'+(change?b('new-code','newCode','link','refresh'):''),
          b(parent,'cancel')+b('save-code','save','primary','',value.length!==6),parent);
      }
      case 'setup':
        return card(c,w(c,'connect'),'<p>'+w(c,'setupNote')+'</p>',b('enter-code','have')+b('created','create','primary','plus'),'','devices');
      case 'created':
        return card(c,w(c,'created'),'<p>'+w(c,'createdNote')+'</p><div class="dp-pair-code">483 920</div>',b('finish','continue','primary','arrow-right'),'setup');
      case 'folder': {
        const options=folders(c);
        const radios=options.map((f,i)=>'<label class="dp-folder-option">'+c.icon('folder',18)+'<span dir="ltr">'+esc(f)+'</span><input type="radio" name="desktop-folder" value="'+i+'" data-act="pref-select-folder"'+(f===(ui.folderChoice||s.folder)?' checked':'')+'></label>').join('');
        return card(c,w(c,'folderChoose'),'<fieldset class="dp-folder-choices"><legend>'+w(c,'folder')+'</legend>'+radios+'</fieldset>',
          b('settings-receiving','cancel')+b('save-folder','choose','primary'),'settings-receiving');
      }
      case 'reveal-folder':
        return card(c,isWin(c)?'Explorer':'Finder','<div class="dp-path">'+c.icon('folder',22)+'<strong dir="ltr">'+esc(s.folder)+'</strong></div>',
          b('settings-receiving','close'),'','folder');
      case 'received-text':
        return '<section class="dp-page dp-message'+(isWin(c)?' dp-message-in-window':' dp-message-panel')+'"><div class="dp-message-body" role="dialog" aria-labelledby="dp-message-title">'+
          '<h1 id="dp-message-title">'+w(c,'receivedText')+'</h1><blockquote>'+w(c,'message')+'</blockquote>'+
          '<div class="dp-buttons">'+b('home','close','link')+b('save-text','asFile')+b('copy-text','copy','primary','copy')+'</div></div></section>';
      case 'update': {
        if(ui.updateStage==='installing'||ui.updateStage==='waiting') return card(c,w(c,'update'),'<p role="status">'+w(c,ui.updateStage)+'</p>',
          ui.updateStage==='waiting'?b('cancel-update','cancel'):b('complete-update','close'),'','download');
        return card(c,w(c,'update'),'<p>'+w(c,'offer')+'</p><h2>'+w(c,'news')+'</h2><p>'+w(c,'newsText')+'</p>'+
          (isWin(c)?'':'<p class="dp-note">'+w(c,'downloadPage')+'</p>'),
          b('settings-general','later')+b('accept-update',isWin(c)?'updateAction':'download','primary','download'),'settings-general','download');
      }
      case 'quit':return card(c,w(c,'ended'),'',b('home','reopen','primary'),'','devices');
    }
  }
  function installWhenIdle(c) {
    const ui=model(c);
    const busy=(c.state.transferJobs||[]).some(job=>job.phase==='moving'||job.phase==='approval');
    ui.updateStage=busy?'waiting':'installing';
    c.refresh();
    if(busy) setTimeout(()=>{
      if (c.isCurrent('update') && ui.updateStage==='waiting') installWhenIdle(c);
    },1000);
  }
  function act(action,c,el) {
    const op=action.replace(/^pref-/,''),s=c.state,ui=model(c);
    const enable=(key,ok)=>{const target=el.closest('.dp-page')?.querySelector('[data-act="pref-'+key+'"]');if(target)target.disabled=!ok};
    switch(op) {
      case 'edit-name':ui.nameEdit=el.value;enable('save-name',!!el.value.trim());return;
      case 'edit-code':ui.codeEdit=el.value.replace(/\D/g,'').slice(0,6);el.value=codeText(ui.codeEdit);enable('save-code',ui.codeEdit.length===6);return;
      case 'name':ui.nameEdit=s.localName;break;
      case 'enter-code':case 'change-code':ui.codeEdit='';break;
      case 'save-name':if(ui.nameEdit?.trim())s.localName=ui.nameEdit.trim();c.go('settings');return;
      case 'save-code':if(ui.codeEdit?.length===6){s.code=ui.codeEdit;s.unavailable=[];c.go(c.screen==='enter-code'?'home':'settings')}return;
      case 'new-code':ui.codeEdit=sample;c.refresh();return;
      case 'finish':s.code=sample;s.unavailable=[];c.go('home');return;
      case 'folder':ui.folderChoice=s.folder;break;
      case 'select-folder':ui.folderChoice=folders(c)[Number(el.value)];return;
      case 'save-folder':s.folder=ui.folderChoice||s.folder;c.go('settings-receiving');return;
      case 'ask':s.askFirst=el.value==='ask';c.refresh();return;
      case 'after':s.showOnReceive=el.value==='reveal';c.refresh();return;
      case 'language':s.language=el.value;c.setLang(el.value);return;
      case 'login':s.startAtLogin=el.checked;c.refresh();return;
      case 'auto-update':s.autoUpdate=el.checked;c.refresh();return;
      case 'check':if(ui.updated){ui.updateNotice='downloaded';c.refresh()}else{ui.updateStage='';c.go('update')}return;
      case 'accept-update':
        if(!isWin(c)){ui.updateNotice='downloadOpened';c.go('settings-general');return;}
        installWhenIdle(c);return;
      case 'complete-update':ui.updated=true;ui.updateStage='';ui.updateNotice='downloaded';c.go('settings-general');return;
      case 'cancel-update':ui.updateStage='';c.go('settings-general');return;
      case 'copy-text':case 'save-text':
        s.textReceipt=op==='copy-text'?'copied':'saved';
        c.go('home');return;
    }
    if(op==='home'||(routes.has(op)&&supported(c.platform,op))) c.go(op);
  }
  window.DesktopPrefs={screens,supported,render,act};
})();
