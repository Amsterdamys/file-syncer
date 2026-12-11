// Supplementary mobile screens. The review fixture keeps its data in memory.
(() => {
  const screens = [
    ['settings','Settings'],['name','Device name'],['change-code','Change device code'],['language','App language'],
    ['folder','Receiving folder'],['received-text','Read incoming text'],['notifications','Android notifications'],
    ['notifications-locked','Lock-screen privacy'],['notification-saved','File notification'],['update','Update offer'],
    ['access','Android file access'],['setup','Connect devices'],['created','Created code'],['enter-code','Enter a code']
  ];
  const sample='483920';
  function ui(c) {
    const {t,icon,esc,state:s}=c;
    const b=(act,label,style='base',glyph='',disabled=false)=>'<button type="button" class="aux-btn '+style+'" data-act="aux-'+act+'"'+(disabled?' disabled':'')+'>'+(glyph?icon(glyph,17):'')+label+'</button>';
    const row=(act,label,value='',glyph='chevron-right')=>'<button class="aux-row" type="button" data-act="aux-'+act+'"><span>'+label+(value?'<b>'+esc(value)+'</b>':'')+'</span>'+icon(glyph,16)+'</button>';
    const group=(title,content,note='')=>'<section class="aux-section"><h2>'+title+'</h2><div class="aux-box">'+content+'</div>'+(note?'<p>'+note+'</p>':'')+'</section>';
    const heading=(title,back='home',glyph='back')=>'<header class="aux-nav"><button type="button" data-act="aux-'+back+'" aria-label="'+esc(t('Back','Назад','Nazad'))+'">'+icon(glyph,20)+'</button><span>File Syncer</span></header><h1>'+title+'</h1>';
    const page=(content)=>'<section class="aux">'+content+'</section>';
    const code=(s.code||sample).replace(/^(\d{3})(\d)/,'$1 $2');
    const ios=c.platform!=='android';
    const saveFolder=ios?t('Files app › File Syncer','Файлы › File Syncer','Datoteke › File Syncer'):s.folder;
    const switchRow=(key,label,checked)=>'<button type="button" role="switch" aria-checked="'+checked+'" class="aux-row" data-act="aux-'+key+'"><span>'+label+'</span><i class="aux-switch"><i></i></i></button>';
    const radio=(key,label,selected)=>'<button role="radio" aria-checked="'+selected+'" type="button" class="aux-row" data-act="aux-'+key+'"><span>'+label+'</span><i class="aux-radio">'+(selected?icon('check',13):'')+'</i></button>';
    const noteText=t('Meet by the station entrance at 10:30. I’ll bring the map.','Встречаемся у входа на вокзал в 10:30. Я возьму карту.','Vidimo se kod ulaza u stanicu u 10:30. Poneću mapu.');
    const name=t('Device name','Имя устройства','Ime uređaja'), lang=t('Language','Язык','Jezik'), folder=t('Save files to','Папка для файлов','Sačuvaj fajlove u'), save=t('Save','Сохранить','Sačuvaj'), cancel=t('Cancel','Отмена','Otkaži'), close=t('Close','Закрыть','Zatvori');
    switch(c.screen) {
      case 'settings':
        return page(heading(t('Settings','Настройки','Podešavanja'))+
          group(t('This device','Это устройство','Ovaj uređaj'),row('name',name,s.localName,'edit')+row('change-code',t('Device code','Код устройств','Kôd uređaja'),code,'edit'))+
          group(t('Receiving','Получение','Prijem'),'<div role="radiogroup">'+radio('auto',t('Save automatically','Сохранять автоматически','Sačuvaj automatski'),!s.askFirst)+radio('ask',t('Ask me first','Сначала спрашивать','Prvo me pitaj'),s.askFirst)+'</div>'+row('folder',folder,saveFolder,'folder')+(ios?'':switchRow('background',t('Receive when closed','Принимать в фоне','Primaj kada je aplikacija zatvorena'),s.background)),
          ios?t('Keep File Syncer on screen to receive.','Для получения оставьте File Syncer на экране.','Držite File Syncer na ekranu za prijem.'):s.background?t('Android shows a notification while File Syncer is listening.','Во время ожидания Android показывает уведомление.','Android prikazuje obaveštenje dok File Syncer čeka prijem.'):t('Keep File Syncer open to receive.','Для получения откройте File Syncer.','Otvorite File Syncer za prijem.'))+
          group(t('Preferences','Параметры','Opcije'),row('language',lang,({en:'English',ru:'Русский',sr:'Srpski'})[s.language]||t('System default','Как в системе','Kao u sistemu')))+
          (ios?'':group(t('Updates','Обновления','Ažuriranja'),(s.updated?'<p class="aux-pad">'+t('Version 1.5.0 is up to date.','Установлена актуальная версия 1.5.0.','Verzija 1.5.0 je ažurna.')+'</p>':row('update',t('Check for updates','Проверить обновления','Proveri ažuriranja')))+switchRow('autoupdate',t('Check automatically','Проверять автоматически','Proveri automatski'),s.autoUpdate))));
      case 'language': return page(heading(lang,'settings')+'<div class="aux-box">'+[['system',t('System default','Как в системе','Kao u sistemu')],['en','English'],['ru','Русский'],['sr','Srpski']].map(([v,l])=>radio('lang-'+v,l,s.language===v)).join('')+'</div>');
      case 'name': return page(heading(name,'settings')+'<label class="aux-label">'+t('Shown on your other devices','Так вас видят другие устройства','Prikazuje se na drugim uređajima')+'<input maxlength="30" data-act="aux-edit-name" value="'+esc(s.nameEdit??s.localName)+'"></label>'+b('save-name',save,'primary','',!(s.nameEdit??s.localName).trim()));
      case 'folder': return page(heading(ios?t('Files','Файлы','Datoteke'):folder,'settings')+(ios?'<div class="aux-callout">'+icon('folder',23)+'<strong>'+saveFolder+'</strong></div>':'<div class="aux-box">'+['Download/File Syncer','Documents/Received'].map((v,i)=>radio('folder-'+i,v,s.folder===v)).join('')+'</div>')+b('settings',ios?close:cancel,'base'));
      case 'access': return page(heading(t('Allow file access','Разрешите доступ к файлам','Dozvolite pristup fajlovima'),'home')+'<div class="aux-emblem">'+icon('folder',30)+'</div><p>'+t('Android needs file access to save incoming files in your chosen folder.','Для сохранения полученных файлов в выбранную папку Android нужен доступ к файлам.','Androidu je potreban pristup fajlovima da bi ih sačuvao u odabranoj fascikli.')+'</p>'+b('setup',t('Allow file access','Разрешить доступ','Dozvoli pristup'),'primary','folder'));
      case 'setup': return page(heading(t('Connect your devices','Соедините устройства','Povežite uređaje'))+'<p>'+t('Use the same six-digit code on every device. Create it once, then enter it on the others.','Используйте один шестизначный код на всех устройствах. Создайте код один раз и введите его на остальных устройствах.','Koristite isti šestocifreni kôd na svim uređajima. Napravite ga jednom, pa ga unesite na ostale uređaje.')+'</p>'+b('created',t('Create a code','Создать код','Napravi kôd'),'primary','plus')+b('enter-code',t('I have a code','У меня есть код','Imam kôd')));
      case 'created': return page(heading(t('Your device code','Ваш код устройств','Vaš kôd za uređaje'),'setup')+'<div class="aux-code">483 920</div><p>'+t('Enter this code on your other devices. Find it again in Settings.','Введите этот код на других устройствах. Позже его можно найти в настройках.','Unesite ovaj kôd na ostalim uređajima. Kasnije ga potražite u podešavanjima.')+'</p>'+b('finish',t('Continue','Продолжить','Nastavi'),'primary','arrow-right'));
      case 'change-code': case 'enter-code': {
        const change=c.screen==='change-code',value=s.codeEdit??'';
        return page(heading(change?t('Change device code','Изменить код устройств','Promeni kôd uređaja'):t('Enter your code','Введите код','Unesite kôd'),change?'settings':'setup')+'<label class="aux-label">'+t('Six-digit code','Шестизначный код','Šestocifreni kôd')+'<input class="aux-code-input" inputmode="numeric" autocomplete="off" data-act="aux-edit-code" value="'+esc(value.replace(/^(\d{3})(\d)/,'$1 $2'))+'" placeholder="••• •••"></label><p>'+ (change?t('Your other devices must use the new code to appear here.','Чтобы увидеть другие устройства, введите на них новый код.','Ostali uređaji moraju imati novi kôd da bi se pojavili ovde.'):t('Find it in File Syncer settings on your other device.','Код указан в настройках File Syncer на другом устройстве.','Potražite ga u podešavanjima aplikacije File Syncer na drugom uređaju.'))+'</p>'+b('save-code',save,'primary','',value.length!==6)+(change?b('new-code',t('New code','Новый код','Novi kôd')):''));
      }
      case 'received-text': return page(heading(t('Received text','Получен текст','Primljen tekst'))+'<div class="aux-byline">'+icon('devices',19)+'<b>'+t('From MacBook Pro','От MacBook Pro','Sa uređaja MacBook Pro')+'</b></div><blockquote>'+noteText+'</blockquote>'+b('copy-text',t('Copy','Копировать','Kopiraj'),'primary','copy')+b('save-text',t('Save as file','Сохранить как файл','Sačuvaj kao fajl'),'base','file')+b('home',close,'quiet'));
      case 'notifications': case 'notifications-locked': case 'notification-saved': {
        const locked=c.screen==='notifications-locked',saved=c.screen==='notification-saved';
        return page(heading(t('Notifications','Уведомления','Obaveštenja'))+
          (saved?'<div class="aux-notice">'+icon('check-circle',20)+'<div><small>File Syncer</small><strong>'+t('Files received from MacBook Pro','Получены файлы от MacBook Pro','Primljeni fajlovi sa uređaja MacBook Pro')+'</strong></div></div>':
          (s.noticeAnswered?'':'<div class="aux-notice">'+icon('download',20)+'<div><small>File Syncer</small><strong>'+t('MacBook Pro wants to send 3 files','MacBook Pro хочет отправить 3 файла','MacBook Pro želi da pošalje 3 fajla')+'</strong><div class="aux-inline">'+b('notice-decline',t('Decline','Отклонить','Odbij'),'quiet')+b('notice-save',save,'quiet')+'</div></div></div>')+
          '<div class="aux-notice">'+icon('text',20)+'<div><small>File Syncer</small><strong>'+t('Text from MacBook Pro','Текст от MacBook Pro','Tekst sa uređaja MacBook Pro')+'</strong>'+(locked?'':'<p>'+noteText+'</p>')+'<div class="aux-inline">'+b('received-text',t('Open','Открыть','Otvori'),'quiet')+b('notice-copy',t('Copy','Копировать','Kopiraj'),'quiet')+'</div></div></div>')+
          (s.background?'<div class="aux-notice">'+icon('devices',20)+'<div><small>File Syncer</small><strong>'+t('Ready to receive files','Готово к получению файлов','Spremno za prijem fajlova')+'</strong></div></div>':''));
      }
      case 'update': return page(heading(t('Update File Syncer','Обновить File Syncer','Ažurirajte File Syncer'),'settings')+'<p>'+t('Version 1.5.0 is available. You have 1.4.0.','Доступна версия 1.5.0. У вас установлена 1.4.0.','Dostupna je verzija 1.5.0. Imate verziju 1.4.0.')+'</p>'+group(t('What’s new','Что нового','Šta je novo'),'<p class="aux-pad">'+t('The app checks for a new version every two hours.','Приложение проверяет обновления каждые два часа.','Aplikacija traži novu verziju na svaka dva sata.')+'</p>')+b('demo-update',t('Update','Обновить','Ažuriraj'),'primary','download')+b('settings',t('Not now','Не сейчас','Ne sada'),'quiet'));
    }
  }
  function act(action,c,el) {
    const a=action.slice(4),s=c.state;
    const enable=(name,ok)=>{const b=el.closest('.aux')?.querySelector('[data-act="aux-'+name+'"]');if(b)b.disabled=!ok};
    switch(a){
      case 'edit-name':s.nameEdit=el.value;enable('save-name',!!s.nameEdit.trim());return;
      case 'name':s.nameEdit=s.localName;c.go(a);return;
      case 'save-name':if(s.nameEdit?.trim())s.localName=s.nameEdit.trim().slice(0,30);c.go('settings');return;
      case 'change-code':case 'enter-code':s.codeEdit='';c.go(a);return;
      case 'edit-code':s.codeEdit=el.value.replace(/\D/g,'').slice(0,6);el.value=s.codeEdit.replace(/^(\d{3})(\d)/,'$1 $2');enable('save-code',s.codeEdit.length===6);return;
      case 'new-code':s.codeEdit=sample;c.refresh();return;
      case 'save-code':if(s.codeEdit?.length===6){s.code=s.codeEdit;s.unavailable=[];c.go(c.screen==='enter-code'?'home':'settings')}return;
      case 'finish':s.code=sample;s.unavailable=[];c.go('home');return;
      case 'auto':case 'ask':s.askFirst=a==='ask';c.refresh();return;
      case 'background':case 'autoupdate':{const key=a==='background'?'background':'autoUpdate';s[key]=!s[key];c.refresh();return}
      case 'notice-copy':case 'copy-text':case 'save-text':
        s.textReceipt=a==='save-text'?'saved':'copied';c.go('home');return;
      case 'notice-save':s.noticeAnswered=true;c.go('notification-saved');return;
      case 'notice-decline':s.noticeAnswered=true;c.refresh();return;
      case 'demo-update':s.updated=true;c.go('settings');return;
      default:
        if(a.startsWith('lang-')){s.language=a.slice(5);c.setLang(s.language);c.go('settings');return}
        if(a.startsWith('folder-')){s.folder=['Download/File Syncer','Documents/Received'][Number(a.slice(7))];c.go('settings');return}
        c.go(a);
    }
  }
  window.MobileSettings={screens,render:ui,act};
})();
