/* Mobile transfer workspace. All files, peer replies and byte counts are local fixtures. */
window.MobileTransfers = (() => {
  const screens = [
    ['review','Review selected files'], ['sending','Sending to several devices'], ['sending-one','Sending to one device'],
    ['waiting-device','Waiting for a device'], ['waiting-busy','Waiting for a busy device'], ['waiting-approval','Waiting for approval'],
    ['completed','All devices received the files'], ['mixed-result','Partial delivery'], ['expired','Wait expired'], ['stopped','Sending stopped'],
    ['incoming-offer','Incoming file request'], ['receiving','Receiving files'], ['received','Files saved'], ['receive-stopped','Receiving stopped']
  ];
  const routes = new Set(screens.map(([id]) => id));
  const words = {
    review:['Review files','Проверьте файлы','Pregled fajlova'],
    send:['Send','Отправить','Pošalji'], sending:['Sending files','Отправка файлов','Slanje fajlova'],
    receiving:['Receiving files','Получение файлов','Prijem fajlova'], sent:['Files sent','Файлы отправлены','Fajlovi su poslati'],
    textSent:['Text sent','Текст отправлен','Tekst je poslat'], notAll:['Partially delivered','Доставлено частично','Delimično isporučeno'],
    notSent:['Transfer incomplete','Передача не завершена','Prenos nije završen'],
    stopped:['Sending stopped','Отправка остановлена','Slanje je zaustavljeno'],
    receiveStopped:['Receiving stopped','Получение остановлено','Prijem je zaustavljen'], received:['Files saved','Файлы сохранены','Fajlovi su sačuvani'],
    recipient:['Recipient','Получатель','Primalac'], recipients:['Recipients','Получатели','Primaoci'], files:['Files','Файлы','Fajlovi'],
    perDevice:['per device','на устройство','po uređaju'], queued:['Up next','В очереди','Na redu'], done:['Delivered','Доставлено','Isporučeno'],
    saved:['Saved','Сохранено','Sačuvano'], fileSent:['Sent','Отправлено','Poslato'], sendingShort:['Sending','Отправка','Slanje'],
    saving:['Saving','Сохранение','Čuvanje'], pending:['Queued','В очереди','Na čekanju'],
    omitted:['Not sent','Не отправлено','Nije poslato'], notSaved:['Not received','Не получено','Nije primljeno'],
    lost:['Connection lost','Связь потеряна','Veza je prekinuta'], declined:['Declined','Отклонено','Odbijeno'],
    stop:['Stop sending','Остановить отправку','Zaustavi slanje'], stopReceive:['Stop receiving','Остановить получение','Zaustavi prijem'],
    stopWaiting:['Stop all waiting sends','Отменить все ожидающие отправки','Zaustavi sva slanja na čekanju'],
    cancel:['Cancel','Отмена','Otkaži'], hide:['Hide','Свернуть','Skloni'], close:['Close','Закрыть','Zatvori'],
    request:['Save incoming files?','Сохранить файлы?','Sačuvati fajlove?'], decline:['Decline','Отклонить','Odbij'], save:['Save','Сохранить','Sačuvaj'],
    sender:['From','Отправитель','Šalje'], saveTo:['Save to','Папка сохранения','Sačuvaj u'],
    offline:['Device unavailable','Устройство недоступно','Uređaj nije dostupan'], busy:['Device busy','Устройство занято','Uređaj je zauzet'],
    waiting:['Waiting for a device','Ожидание устройства','Čekanje uređaja'], approval:['Waiting for approval','Ожидание разрешения','Čeka se odobrenje'],
    waitBusy:['Waiting for a busy device','Устройство занято','Uređaj je zauzet'],
    expired:['Wait expired','Время ожидания истекло','Čekanje je isteklo'], noReply:['No answer','Нет ответа','Nema odgovora'],
    stoppedShort:['Stopped','Остановлено','Zaustavljeno'], noDelivery:['Nothing was sent','Ничего не отправлено','Ništa nije poslato'],
    items:['Items','Элементы','Stavke'], text:['Text','Текст','Tekst'], sendingText:['Sending text','Отправка текста','Slanje teksta'],
    inProgress:['In progress','Идёт передача','Prenos je u toku'],
    waitHelp:['Open File Syncer on this device. Sending resumes when it responds.','Откройте File Syncer на этом устройстве. Отправка продолжится, когда оно ответит.','Otvorite File Syncer na tom uređaju. Slanje se nastavlja kada odgovori.'],
    busyHelp:['Sending resumes when this device finishes its current transfer.','Отправка продолжится, когда устройство завершит текущую передачу.','Slanje se nastavlja kada uređaj završi trenutni prenos.'],
    askHelp:['The recipient can save or decline this batch.','Получатель может сохранить файлы или отклонить запрос.','Primalac može sačuvati fajlove ili odbiti zahtev.'],
    expiredHelp:['Open File Syncer on the device and start a new send.','Откройте File Syncer на устройстве и отправьте заново.','Otvorite File Syncer na uređaju i pošaljite ponovo.'],
    remainingKept:['Completed files stay on each device.','Уже полученные файлы останутся на устройствах.','Završeni fajlovi ostaju na uređajima.'],
    receivedKept:['Completed files stay in your receiving folder.','Полученные файлы остаются в папке сохранения.','Završeni fajlovi ostaju u prijemnoj fascikli.'],
    scope:['Stops this send for all remaining recipients.','Будет остановлена эта отправка всем оставшимся получателям.','Zaustavlja ovo slanje svim preostalim primaocima.'],
    queuedStart:['Starts after the transfer in progress.','Начнётся после текущей передачи.','Počinje nakon trenutnog prenosa.'],
    receiveLost:['Receiving interrupted','Получение прервано','Prijem je prekinut'],
    turn:['Waiting its turn','Ожидает очереди','Čeka svoj red'],
    confirmed:['Confirmed files','Подтверждённые файлы','Potvrđeni fajlovi']
  };
  const w = (c,key) => c.t(...words[key]);
  const trans = (c,en,ru,sr) => c.t(en,ru,sr);
  const ic = (c,key,size=20) => c.icon(key,size);
  const esc = (c,x) => c.esc(String(x));
  const known = (c,id) => c.devices[id] || {name:id,icon:'devices'};
  const deviceName = (c,id) => known(c,id).name;
  const clock = () => Date.now();
  const filesOf = c => (c.sampleFiles || []).map(f=>({...f}));
  const byteTotal = files => files.reduce((n,f)=>n+f.bytes,0);
  function number(c,n,max=0) {
    return new Intl.NumberFormat(c.lang, {maximumFractionDigits:max}).format(n);
  }
  function size(c,n) {
    if(n<1000) return number(c,n)+' '+trans(c,'B','Б','B');
    const [unit,scale] = n>=1e9 ? [trans(c,'GB','ГБ','GB'),1e9] : n>=1e6 ? [trans(c,'MB','МБ','MB'),1e6] : [trans(c,'KB','КБ','kB'),1000];
    return number(c,n/scale,1)+' '+unit;
  }
  function count(c,n,kind='files') {
    const form = new Intl.PluralRules(c.lang).select(n);
    const file = trans(c, n===1?'file':'files', form==='one'?'файл':form==='few'?'файла':'файлов', form==='one'?'fajl':form==='few'?'fajla':'fajlova');
    const device = trans(c, n===1?'device':'devices', form==='one'?'устройство':form==='few'?'устройства':'устройств', form==='one'?'uređaj':form==='few'?'uređaja':'uređaja');
    return number(c,n)+' '+(kind==='files'?file:device);
  }
  function ratio(c,n,total) {return trans(c,n+' of '+total,n+' из '+total,n+' od '+total);}
  function seconds(c,s) {
    const sec=Math.max(1,Math.ceil(s)), min=Math.ceil(sec/60);
    return sec<60?trans(c,'~'+sec+'s left','ещё ~'+sec+' с','još ~'+sec+' s'):trans(c,'~'+min+' min left','ещё ~'+min+' мин','još ~'+min+' min');
  }
  const liveStage = s=>['next','moving','offline','busy','ask'].includes(s);
  const waiting = s=>s==='offline'||s==='busy';
  const doneFiles = row=>row.fractions.filter(n=>n===1).length;
  function fresh(c,ids,files,direction='out',kind='files') {
    return {
      id:++serial, kind,direction, files:files.map(f=>({...f})), phase:'moving',route:direction==='in'?'receiving':'sending',
      rows:ids.map(id=>({id,stage:'next',fractions:files.map(()=>0)})), details:true, fixed:false, guardedUntil:0
    };
  }
  let serial=0;
  const timers=new WeakMap();
  function jobs(c) {return c.state.transferJobs ||= [];}
  function add(c,j) {
    const list=jobs(c);
    // Terminal results stay available until the next transfer replaces them.
    c.state.transferJobs=list.filter(item=>item.phase==='offer' || item.rows.some(r=>liveStage(r.stage)));
    c.state.transferJobs.push(j); c.state.active=j; return j;
  }
  function hasWire(j){return j.rows.some(r=>r.stage==='moving'||r.stage==='ask');}
  function locked(c){return jobs(c).some(j=>j.direction==='out' && j.phase!=='offer' && hasWire(j));}
  function absent(c,id){return (c.state.unavailable||[]).includes(id) || known(c,id).found===false;}
  function draftBack(c,j){if(j.kind==='text' && j.rows.some(r=>r.stage!=='done')) c.state.textDraft=j.text;}
  function phase(j){
    if(j.phase==='offer') return 'offer';
    if(j.rows.some(r=>r.stage==='moving')) return 'moving';
    if(j.rows.some(r=>r.stage==='ask')) return 'approval';
    if(j.rows.some(r=>liveStage(r.stage))) return 'waiting';
    if(j.rows.every(r=>r.stage==='done')) return 'finished';
    if(j.rows.some(r=>r.stage==='stopped')) return 'stopped';
    return 'partial';
  }
  function routeFor(j) {
    if(j.direction==='in') return {offer:'incoming-offer',moving:'receiving',finished:'received',stopped:'receive-stopped',partial:'receive-stopped'}[j.phase];
    if(j.phase==='waiting') return j.rows.some(r=>r.stage==='busy')?'waiting-busy':'waiting-device';
    if(j.phase==='moving') return 'sending';
    if(j.phase==='approval') return 'waiting-approval';
    if(j.phase==='finished') return 'completed';
    if(j.phase==='stopped') return 'stopped';
    return j.rows.some(r=>r.stage==='expired')?'expired':'mixed-result';
  }
  function heading(c,j) {
    if(j.direction==='in' && j.phase==='partial') return w(c,'receiveLost');
    if(j.phase==='partial' && !j.rows.some(r=>r.stage==='done'||doneFiles(r))) return w(c,j.rows.some(r=>r.stage==='expired')?'expired':'notSent');
    if(j.phase==='partial') return w(c,'notAll');
    if(j.phase==='waiting') return w(c,j.rows.some(r=>r.stage==='busy')?'waitBusy':j.rows.some(r=>r.stage==='offline')?'waiting':'turn');
    if(j.direction==='in') return w(c,{offer:'request',moving:'receiving',finished:'received',stopped:'receiveStopped'}[j.phase]||'notSent');
    return w(c,{moving:j.kind==='text'?'sendingText':'sending',approval:'approval',finished:j.kind==='text'?'textSent':'sent',stopped:'stopped'}[j.phase]||'inProgress');
  }
  function settle(c,j){
    const next=phase(j); if(next===j.phase) return;
    const old=j.route; j.phase=next; j.route=routeFor(j);
    if(next==='waiting'||next==='approval')j.details=false;
    if(next==='moving'){j.details=true;j.detailId=null;}
    if(!j.rows.some(r=>liveStage(r.stage))) {j.endedAt=clock();draftBack(c,j);}
    if(c.state.active===j && c.isCurrent(old)) c.go(j.route);
  }
  function rate(j){return Math.max(32_000,byteTotal(j.files)/12);}
  function move(j,r,dt) {
    const running=r.fractions.map((v,i)=>v<1?i:-1).filter(i=>i>=0).slice(0,3);
    for(const i of running) {
      const bytes=j.files[i].bytes;
      r.fractions[i]=bytes ? Math.min(1,r.fractions[i]+rate(j)*dt/running.length/bytes) : 1;
    }
    if(r.fractions.every(n=>n===1)) r.stage='done';
  }
  function canAutoOpen(c) {return c.isCurrent('home') && !c.state.transferDraft;}
  function advance(c,j,allowWire) {
    if(hasWire(j)) return;
    // Available recipients run before those missed by discovery.
    for(const row of j.rows) {
      if(row.stage==='next' && absent(c,row.id)) {row.stage='offline';row.deadline=clock()+600000;}
    }
    if(allowWire) {
      const next=j.rows.find(r=>r.stage==='next');
      if(next) next.stage='moving';
    }
  }
  function run(c) {
    if(timers.has(c.state)) return;
    let previous=clock();
    const interval=setInterval(()=>{
      if(!c.isCurrent()) {clearInterval(interval);timers.delete(c.state);return;}
      const now=clock(),dt=(now-previous)/1000;previous=now;
      const list=jobs(c); let changed=false;
      for(const j of list) {
        if(j.fixed||j.phase==='offer') continue;
        if(j.phase==='finished' && !j.dismissed && now-j.endedAt>=2000) {
          j.dismissed=true;
          if(c.isCurrent(j.route)&&c.state.active===j) c.go('home');
        }
        if(!j.rows.some(r=>liveStage(r.stage))) continue;
        for(const r of j.rows) {
          if(r.stage==='moving') {move(j,r,dt);changed=true;}
          if((waiting(r.stage)||r.stage==='ask') && now>=r.deadline) {r.stage=r.stage==='ask'?'noReply':'expired';changed=true;}
          if(r.stage==='offline' && !absent(c,r.id) && r.deadline>now) {
            r.stage='next'; changed=true;
            if(j.kind==='files' && canAutoOpen(c)) {c.state.active=j;j.guardedUntil=now+600;c.go(j.route);}
          }
        }
        advance(c,j,!list.some(other=>other!==j && other.direction===j.direction && hasWire(other)));
        settle(c,j);
        if(j.phase==='waiting'||j.phase==='approval') changed=true;
      }
      const viewingDetail=[...routes].some(id=>id!=='review'&&c.isCurrent(id));
      if(changed && (viewingDetail || c.isCurrent('home'))) c.refresh();
      if(!list.some(j=>!j.fixed && (j.rows.some(r=>liveStage(r.stage)) || (j.phase==='finished'&&!j.dismissed)))) {
        clearInterval(interval);timers.delete(c.state);
      }
    },650);
    timers.set(c.state,interval);
  }
  function makeDraft(c) {
    const ids=c.state.recipients.filter(id=>id!==c.localId),files=(c.state.files||[]).map(f=>({...f}));
    return {ids,files};
  }
  function review(c) {
    c.state.transferDraft=makeDraft(c);
    if(c.state.transferDraft.ids.length && c.state.transferDraft.files.length) c.go('review');
  }
  function start(c,ids,files,kind='files',text='') {
    delete c.state.textReceipt;
    const j=add(c,fresh(c,ids,files,'out',kind));
    j.text=text;
    const others=jobs(c).some(other=>other!==j && other.direction==='out' && hasWire(other));
    for(const other of jobs(c)) for(const r of other.rows) {
      if(waiting(r.stage) && ids.includes(r.id))r.deadline=clock()+600000;
    }
    advance(c,j,!others);j.phase=phase(j);j.route=routeFor(j);j.guardedUntil=clock()+600;
    j.details=j.phase==='moving';
    c.state.transferDraft=null;
    c.go(kind==='text'?'home':j.route);run(c);
  }
  function startText(c,text,ids=c.state.recipients) {
    ids=ids.filter(id=>id!==c.localId);
    if(!text.trim()||!ids.length) return;
    c.state.textDraft='';
    start(c,ids,[{id:'text',name:w(c,'text'),bytes:new TextEncoder().encode(text).length}],'text',text);
  }
  function fixture(c,route) {
    const incoming=['incoming-offer','receiving','received','receive-stopped'].includes(route);
    const peers=c.transferPeers || ['mac',c.localId==='ipad'?'pixel':'ipad','pc'];
    const ids=incoming||route==='sending-one'?peers.slice(0,1):peers;
    const files=filesOf(c);
    const j=fresh(c,ids,files,incoming?'in':'out');j.fixed=true;j.route=route;
    const [first,second,last]=j.rows;
    function done(row) {row.stage='done';row.fractions.fill(1);}
    function running(row) {row.stage='moving';row.fractions=row.fractions.map((_,i)=>[1,.64,.36,0][i]||0);}
    if(['sending','sending-one','receiving'].includes(route)) {if(second){done(first);running(second);}else running(first);}
    if(route==='waiting-approval') {done(first);second.stage='ask';second.deadline=clock()+60000;}
    if(['waiting-device','waiting-busy','expired'].includes(route)) {
      done(first);done(second);last.stage=route==='expired'?'expired':route==='waiting-busy'?'busy':'offline';last.deadline=clock()+600000;
      if(last.stage==='offline')c.state.unavailable=[...new Set([...(c.state.unavailable||[]),last.id])];
    }
    if(route==='mixed-result') {done(first);second.stage='failed';second.fractions[0]=1;done(last);}
    if(route==='completed'||route==='received') j.rows.forEach(done);
    if(['stopped','receive-stopped'].includes(route)) {
      if(second) done(first);
      const stopped=second||first;stopped.stage='stopped';stopped.fractions[0]=1;
      if(last) last.stage='stopped';
    }
    if(route==='incoming-offer') j.phase='offer';
    j.phase=phase(j);
    j.details=!['waiting','approval','stopped','partial','finished'].includes(j.phase)||incoming||j.rows.length===1;
    // A review-catalogue jump starts a fresh, stable example of that screen.
    c.state.transferJobs=[j];c.state.active=j;return j;
  }

  function btn(c,act,label,style='',icon='',extra='') {
    return '<button type="button" class="tx-btn '+style+'" data-act="tx-'+act+'" '+extra+'>'+ (icon?ic(c,icon,17):'') +'<span>'+esc(c,label)+'</span></button>';
  }
  function iconBtn(c,act,label,key,style='') {
    return '<button type="button" class="tx-icon-btn '+style+'" data-act="tx-'+act+'" aria-label="'+esc(c,label)+'">'+ic(c,key,17)+'</button>';
  }
  function fileTile(c,file) {
    const ext=(file.name.split('.').length>1?file.name.split('.').pop():'').toUpperCase();
    const type=/^(JPE?G|PNG|HEIC|GIF|WEBP)$/.test(ext)?'image':/^(MP4|MOV|M4V)$/.test(ext)?'video':'doc';
    return '<span class="tx-file-icon tx-format-'+type+'" aria-hidden="true">'+ic(c,type==='image'?'image':type==='video'?'film':'file',21)+'</span>';
  }
  function track(c,value,label) {
    const p=Math.max(0,Math.min(value===1?100:99,Math.floor(value*100)));
    return '<div class="tx-track" role="progressbar" aria-label="'+esc(c,label)+'" aria-valuemin="0" aria-valuemax="100" aria-valuenow="'+p+'"><i style="width:'+p+'%"></i></div>';
  }
  function plainFiles(c,files,remove=false) {
    return '<ul class="tx-file-list">'+files.map((f,i)=>'<li><div class="tx-file-line">'+fileTile(c,f)+'<span class="tx-file-label"><b>'+esc(c,f.name)+'</b><small>'+size(c,f.bytes)+'</small></span>'+
      (remove?iconBtn(c,'remove-'+i,trans(c,'Remove '+f.name,'Убрать '+f.name,'Ukloni '+f.name),'minus'):'')+'</div></li>').join('')+'</ul>';
  }
  function sectionTitle(c,title,meta='') {
    return '<div class="tx-section-title"><h2>'+esc(c,title)+'</h2>'+(meta?'<small>'+esc(c,meta)+'</small>':'')+'</div>';
  }
  function people(c,ids){
    return '<ul class="tx-people">'+ids.map(id=>'<li>'+ic(c,known(c,id).icon,18)+'<b>'+esc(c,deviceName(c,id))+'</b></li>').join('')+'</ul>';
  }
  function frame(c,title,meta,content,actions,footnote=''){
    return '<div class="tx-screen"><div class="tx-scroll"><header class="tx-head"><h1>'+esc(c,title)+'</h1>'+
      (meta?'<p>'+esc(c,meta)+'</p>':'')+'</header>'+content+'</div><footer class="tx-foot">'+
      (footnote?'<p>'+esc(c,footnote)+'</p>':'')+'<div class="tx-act-row">'+actions+'</div></footer></div>';
  }
  function reviewPage(c){
    const ids=c.state.recipients.filter(id=>id!==c.localId);
    const d=c.state.transferDraft ||= {ids:ids.length?ids:[c.transferPeers?.[0] || 'mac'], files:(c.state.files?.length?c.state.files:filesOf(c)).map(f=>({...f}))};
    const sum=byteTotal(d.files);
    const meta=count(c,d.files.length)+' · '+size(c,sum)+(d.ids.length>1?' '+w(c,'perDevice'):'');
    const content='<section>'+sectionTitle(c,w(c,d.ids.length===1?'recipient':'recipients'))+people(c,d.ids)+'</section><section>'+
      sectionTitle(c,w(c,'files'),count(c,d.files.length))+plainFiles(c,d.files,true)+'</section>';
    return frame(c,w(c,'review'),meta,content,btn(c,'cancel',w(c,'cancel'),'tx-secondary')+btn(c,'start',w(c,'send'),'tx-primary','send'),locked(c)?w(c,'queuedStart'):'');
  }
  function tone(stage) {
    if(stage==='done')return 'good';
    if(stage==='moving')return 'live';
    if(['ask','busy','offline'].includes(stage))return 'wait';
    if(['failed','expired','declined','noReply','stopped'].includes(stage))return 'bad';
    return 'quiet';
  }
  function rowStatus(c,j,r) {
    const n=doneFiles(r), total=j.files.length;
    if(r.stage==='done') return w(c,j.direction==='in'?'saved':'done');
    if(r.stage==='moving') return w(c,j.direction==='in'?'saving':'sendingShort');
    if(r.stage==='next')return w(c,'queued');
    if(r.stage==='ask')return w(c,'approval');
    if(r.stage==='offline'||r.stage==='busy')return w(c,r.stage);
    const cause=w(c,({failed:'lost',declined:'declined',stopped:'stopped',expired:'expired',noReply:'noReply'})[r.stage]);
    if(j.kind==='text')return cause;
    const countLabel=j.direction==='in'?w(c,'saved'):w(c,'fileSent');
    const detail=trans(c,ratio(c,n,total)+' '+countLabel.toLowerCase(),countLabel+' '+ratio(c,n,total),countLabel+' '+ratio(c,n,total));
    return cause+' · '+detail;
  }
  function transferred(j,r){return j.files.reduce((n,f,i)=>n+r.fractions[i]*f.bytes,0);}
  function meter(c,j,r) {
    const bytes=byteTotal(j.files),through=transferred(j,r),fraction=bytes?through/bytes:0;
    const eta=(bytes-through)/rate(j);
    const detail=size(c,through)+' / '+size(c,bytes)+' · '+size(c,rate(j))+'/'+trans(c,'s','с','s')+' · '+seconds(c,eta);
    return '<div class="tx-device-meter">'+track(c,fraction,deviceName(c,r.id))+'<small>'+esc(c,detail)+'</small></div>';
  }
  function selectedRow(j) {
    return j.rows.find(r=>r.id===j.detailId) || j.rows.find(r=>r.stage==='moving'||r.stage==='ask') ||
      j.rows.find(r=>tone(r.stage)==='bad'||waiting(r.stage)) || j.rows[0];
  }
  function deviceGroup(c,j) {
    const finished=j.rows.filter(r=>r.stage==='done').length;
    const meta=j.rows.length>1 ? trans(c,finished+'/'+j.rows.length+' delivered',finished+'/'+j.rows.length+' доставлено',finished+'/'+j.rows.length+' isporučeno') : '';
    const selected=selectedRow(j);
    const rows=j.rows.map((r,index)=>{
      const live=r.stage==='moving';
      const pct=Math.min(99,Math.floor(100*transferred(j,r)/(byteTotal(j.files)||1)));
      let hint='';
      if(r.stage==='offline'||r.stage==='busy'||r.stage==='ask') {
        const left=j.fixed ? (r.stage==='ask'?60:600) : Math.max(1,(r.deadline-clock())/1000);
        hint=w(c,r.stage==='ask'?'askHelp':r.stage==='busy'?'busyHelp':'waitHelp')+' '+seconds(c,left)+'.';
      }
      if(r.stage==='expired') hint=w(c,'expiredHelp');
      const label=live ? pct+'%' : r.stage==='done' ? ic(c,'check',14)+' '+esc(c,rowStatus(c,j,r)) : esc(c,rowStatus(c,j,r));
      const selectable=j.kind==='files';
      const open=j.details && selected===r;
      const control=selectable?'<button type="button" class="tx-device-line tx-select" aria-controls="tx-row-files-'+index+' tx-files-pane" aria-expanded="'+open+'" data-act="tx-peer-'+index+'">':'<div class="tx-device-line">';
      return '<li class="tx-device tx-'+tone(r.stage)+(selectable&&open?' tx-selected':'')+'">'+control+'<span class="tx-device-icon">'+ic(c,known(c,r.id).icon,20)+'</span><span class="tx-device-identity"><b>'+esc(c,deviceName(c,r.id))+'</b>'+
        (live?'<small>'+w(c,j.direction==='in'?'saving':'sendingShort')+'</small>':'')+'</span><span class="tx-stage">'+label+'</span>'+(selectable?ic(c,open?'up':'down',14)+'</button>':'</div>')+
        (live?meter(c,j,r):'')+(hint?'<p class="tx-peer-hint">'+esc(c,hint)+'</p>':'')+
        (selectable?'<div id="tx-row-files-'+index+'" class="tx-inline-files">'+(open?fileContents(c,j,r):'')+'</div>':'')+'</li>';
    }).join('');
    return '<section>'+sectionTitle(c,j.direction==='in'?w(c,'sender'):w(c,j.rows.length===1?'recipient':'recipients'),meta)+'<ul class="tx-devices">'+rows+'</ul></section>';
  }
  function detailFiles(c,j,r){
    const activeIndices=r.fractions.map((n,i)=>n<1?i:-1).filter(i=>i>=0).slice(0,3);
    return '<ul class="tx-file-list">'+j.files.map((f,i)=>{
      const part=r.fractions[i],active=r.stage==='moving' && activeIndices.includes(i),completed=part===1;
      const percent=Math.min(99,Math.floor(part*100));
      const end=completed ? w(c,j.direction==='in'?'saved':'fileSent') : active ? percent+'%' :
        w(c,liveStage(r.stage)?'pending':j.direction==='in'?'notSaved':'omitted');
      const fileRate=rate(j)/activeIndices.length;
      const metrics=active?size(c,part*f.bytes)+' / '+size(c,f.bytes)+' · '+size(c,fileRate)+'/'+trans(c,'s','с','s')+' · '+seconds(c,(1-part)*f.bytes/fileRate):size(c,f.bytes);
      return '<li><div class="tx-file-line">'+fileTile(c,f)+'<span class="tx-file-label"><b>'+esc(c,f.name)+'</b>'+
        (active?'':'<small>'+metrics+'</small>')+'</span><span class="tx-file-state '+(completed?'tx-done':active?'tx-running':'')+'">'+
        (completed?ic(c,'check',13):'')+esc(c,end)+'</span></div>'+
        (active?'<div class="tx-file-meter">'+track(c,part,f.name)+'<small>'+esc(c,metrics)+'</small></div>':'')+'</li>';
    }).join('')+'</ul>';
  }
  function fileContents(c,j,row) {
    // The sender retains counts, not a file-by-recipient matrix, after a partial batch.
    if(j.rows.length>1 && tone(row.stage)==='bad')return '<div class="tx-confirmed"><b>'+esc(c,w(c,'confirmed'))+'</b><span>'+esc(c,ratio(c,doneFiles(row),j.files.length))+'</span></div>';
    return detailFiles(c,j,row);
  }
  function fileSection(c,j) {
    const row=selectedRow(j),name=deviceName(c,row.id);
    const title=j.rows.length>1?trans(c,'Files for '+name,'Файлы для '+name,'Fajlovi za '+name):w(c,'files');
    return '<section id="tx-files-pane" class="tx-wide-files">'+(j.details?sectionTitle(c,title,count(c,j.files.length))+fileContents(c,j,row):'')+'</section>';
  }
  function location(c) {
    if(c.platform==='mac' || c.platform==='windows') return c.state.folder;
    if(c.platform==='android') return c.state.folder||'Download/File Syncer';
    return trans(c,c.platform==='ipad'?'On My iPad / File Syncer':'On My iPhone / File Syncer',c.platform==='ipad'?'На iPad / File Syncer':'На iPhone / File Syncer',c.platform==='ipad'?'Na mom iPad-u / File Syncer':'Na mom iPhone-u / File Syncer');
  }
  function saveFolder(c){return '<div class="tx-save-folder">'+ic(c,'folder',16)+'<span>'+esc(c,location(c))+'</span></div>';}
  function render(c) {
    if(c.screen==='review') return reviewPage(c);
    let j=c.state.active;
    if(!j||j.route!==c.screen) j=fixture(c,c.screen);
    const inbound=j.direction==='in',offer=j.phase==='offer',terminal=!j.rows.some(r=>liveStage(r.stage));
    const meta=(j.kind==='text'?w(c,'text'):count(c,j.files.length)+' · '+size(c,byteTotal(j.files)))+
      (j.rows.length>1 && j.kind!=='text'?' '+w(c,'perDevice'):'');
    let body='', actions='', note='';
    if(offer) {
      body='<section>'+sectionTitle(c,w(c,'sender'))+people(c,[j.rows[0].id])+'</section><section>'+sectionTitle(c,w(c,'files'))+plainFiles(c,j.files)+'</section><section>'+sectionTitle(c,w(c,'saveTo'))+saveFolder(c)+'</section>';
      actions=btn(c,'decline',w(c,'decline'),'tx-secondary')+btn(c,'save',w(c,'save'),'tx-primary','download');
    } else {
      body='<div class="tx-groups">'+deviceGroup(c,j)+(j.kind==='files'?fileSection(c,j):'')+'</div>';
      if(inbound && j.phase==='finished')body+=saveFolder(c);
      if(terminal) {
        actions=btn(c,'close',w(c,'close'),'tx-secondary');
        if(j.phase==='stopped'||(inbound&&j.phase==='partial'))note=w(c,inbound?'receivedKept':'remainingKept');
      } else {
        actions=btn(c,'stop',w(c,inbound?'stopReceive':'stop'),'tx-stop','stop')+btn(c,'hide',w(c,'hide'),'tx-secondary');
        if(!inbound && j.rows.length>1)note=w(c,'scope');
      }
    }
    return frame(c,heading(c,j),meta,body,actions,note);
  }
  function topJob(c) {
    const list=jobs(c);
    return list.find(j=>j.direction==='out'&&hasWire(j)) || list.find(j=>j.direction==='in'&&hasWire(j)) ||
      list.find(j=>j.phase==='waiting') || list[list.length-1];
  }
  function summary(c){
    const list=jobs(c), j=topJob(c);
    if(!j)return '';
    if(j.phase==='offer') return '';
    const waits=list.filter(item=>item.phase==='waiting');
    const groupWait=j.phase==='waiting';
    const targetRows=groupWait ? waits.flatMap(item=>item.rows.filter(r=>waiting(r.stage)||r.stage==='next')) : j.rows;
    const names=[...new Set(targetRows.map(r=>deviceName(c,r.id)))].join(', ');
    const compactTitle=heading(c,j);
    const toneKey=groupWait?'wait':j.phase==='finished'?'good':j.phase==='partial'||j.phase==='stopped'?'bad':j.phase==='approval'?'wait':'live';
    const icon=toneKey==='wait'?'clock':toneKey==='good'?'check':toneKey==='bad'?'alert':j.direction==='in'?'download':'send';
    const aggregate=j.rows.find(r=>r.stage==='moving');
    const delivered=groupWait?waits.flatMap(item=>item.rows).filter(r=>r.stage==='done'&&!targetRows.some(other=>r.id===other.id)):j.rows.filter(r=>r.stage==='done');
    const receivedNames=[...new Set(delivered.map(r=>deviceName(c,r.id)))].join(', ');
    const failed=j.rows.filter(r=>tone(r.stage)==='bad');
    const activePeer=aggregate||j.rows.find(r=>r.stage==='ask');
    let sub=(j.direction==='in'?w(c,'sender')+' ':trans(c,'To ','Кому: ','Prima: '))+(activePeer?deviceName(c,activePeer.id):names);
    if(groupWait){
      const deadlines=waits.flatMap(item=>item.rows.filter(r=>waiting(r.stage)).map(r=>item.fixed?600:(r.deadline-clock())/1000));
      sub=names+(deadlines.length?' · '+seconds(c,Math.min(...deadlines)):'');
      if(receivedNames)sub+=' · '+w(c,'done')+' — '+receivedNames;
    } else if(j.phase==='partial' || j.phase==='stopped'){
      sub=failed.map(r=>deviceName(c,r.id)+' — '+rowStatus(c,j,r)).join(' · ');
      if(j.direction==='out' && receivedNames)sub+=' · '+w(c,'done')+' — '+receivedNames;
    } else if(activePeer&&receivedNames){
      sub+=' · '+w(c,'done')+' — '+receivedNames;
    }
    // Text uses the single home status. File details can be reopened.
    const wrap=j.kind==='files'?'button':'div';
    const attrs=wrap==='button'?' type="button" data-act="tx-open-'+j.id+'"':'';
    const affordance=wrap==='button'?ic(c,'chevron-right',16):'';
    const stopButton=groupWait?btn(c,'stop-waiting',w(c,'stopWaiting'),'tx-status-stop') :
      !hasWire(j) ? '' : btn(c,'stop-job-'+j.id,w(c,j.direction==='in'?'stopReceive':'stop'),'tx-status-stop');
    let result= '<div class="tx-summary tx-'+toneKey+'"><'+wrap+attrs+' class="tx-summary-main"><span class="tx-status-icon">'+ic(c,icon,17)+'</span><span class="tx-summary-copy"><b>'+esc(c,compactTitle)+'</b><small>'+esc(c,sub)+'</small></span>'+affordance+'</'+wrap+'>';
    if(aggregate && j.kind==='files')result+=track(c,transferred(j,aggregate)/(byteTotal(j.files)||1),deviceName(c,aggregate.id));
    if(groupWait && waits.length>1) result+='<small>'+esc(c,trans(c,waits.length+' sends waiting','Отправок в ожидании: '+waits.length,'Slanja na čekanju: '+waits.length))+'</small>';
    if(groupWait) {
      const outcomes=list.filter(x=>x.phase==='partial'||x.phase==='stopped');
      if(outcomes.length) result+='<small class="tx-error-text">'+esc(c,heading(c,outcomes[outcomes.length-1]))+'</small>';
    }
    return result+stopButton+'</div>';
  }
  function stop(c,j) {
    if(!j||clock()<j.guardedUntil) return;
    j.fixed=false;
    for(const r of j.rows) if(liveStage(r.stage))r.stage='stopped';
    settle(c,j);c.refresh();
  }
  function openJob(c,j) {
    if(!j) return;
    if(j.rows.some(r=>liveStage(r.stage)))j.dismissed=false;
    c.state.active=j;c.go(j.route);
  }
  function simulate(c,event) {
    const j=c.isCurrent('home')?topJob(c):c.state.active;
    if(!j) return;
    const waitingRow=j.rows.find(r=>waiting(r.stage)||r.stage==='ask');
    if(event==='disconnect') {
      const r=j.rows.find(r=>r.stage==='moving');if(!r)return;r.stage='failed';
    } else if(waitingRow){
      const r=waitingRow;
      if(event==='wake') {c.state.unavailable=(c.state.unavailable||[]).filter(id=>id!==r.id);r.stage='next';}
      if(event==='accept')r.stage='next';
      if(event==='decline')r.stage='declined';
      if(event==='expire')r.stage=r.stage==='ask'?'noReply':'expired';
    } else return;
    j.fixed=false;advance(c,j,true);settle(c,j);
    if(event==='wake' && j.kind==='files' && canAutoOpen(c)) {c.state.active=j;j.guardedUntil=clock()+600;c.go(j.route);}
    c.refresh();run(c);
  }
  function events(c) {
    const j=c.isCurrent('home')?topJob(c):c.state.active;
    if(!j || c.screen==='review' || (!routes.has(c.screen)&&c.screen!=='home'))return [];
    if(j.phase==='waiting')return [['wake','Device responds'],['expire','Wait expires']];
    if(j.phase==='approval')return [['accept','Peer accepts'],['decline','Peer declines'],['expire','No answer']];
    if(j.phase==='moving')return [['disconnect','Connection lost']];
    return [];
  }
  function act(action,c) {
    const a=action.replace(/^tx-/,'');
    const j=c.state.active,d=c.state.transferDraft;
    if(a.startsWith('open-')) {openJob(c,jobs(c).find(x=>x.id===Number(a.slice(5))));return;}
    if(a.startsWith('stop-job-')){stop(c,jobs(c).find(x=>x.id===Number(a.slice(9))));return;}
    if(a.startsWith('remove-') && d) {
      d.files.splice(Number(a.slice(7)),1);
      if(!d.files.length) {c.state.transferDraft=null;c.go('home');} else c.refresh();
      return;
    }
    if(a==='cancel'){c.state.transferDraft=null;c.go('home');return;}
    if(a==='start' && d && d.files.length){start(c,d.ids,d.files);return;}
    if(a==='stop-waiting'){
      for(const item of jobs(c).filter(x=>x.direction==='out')) {
        for(const r of item.rows)if(waiting(r.stage)||r.stage==='next')r.stage='stopped';
        settle(c,item);
      }
      c.refresh();return;
    }
    if(!j)return;
    if(a==='hide'&&clock()<j.guardedUntil)return;
    if(a==='close'||a==='hide') {j.dismissed=true;c.go('home');return;}
    if(a==='stop'){stop(c,j);return;}
    if(a.startsWith('peer-')){
      const r=j.rows[Number(a.slice(5))]; if(!r)return;
      j.details=selectedRow(j)===r?!j.details:true;j.detailId=r.id;c.refresh();return;
    }
    if(a==='decline') {c.state.transferJobs=jobs(c).filter(x=>x!==j);c.state.active=null;c.go('home');return;}
    if(a==='save'){
      j.phase='moving';j.rows[0].stage='moving';j.route='receiving';j.guardedUntil=clock()+600;j.fixed=false;
      c.go(j.route);run(c);
    }
  }
  return {screens,review,startText,locked,render,act,summary,events,simulate};
})();
