// The approved English drawing is also the list of source labels.
// Use the app's Windows and Android translations from v2.0.0, including
// different wording for the access heading and its action button.
export const locale=process.env.VIDEO_LANG || 'en';
export const appLocales={en:'en',ru:'ru',sr:'sr-Latn'};
const languages=Object.values(appLocales);
const index=languages.indexOf(locale);
if(index<0)throw Error('VIDEO_LANG must be en, ru or sr-Latn');
export const local=(en,ru,sr)=>[en,ru,sr][index];
export const english=index===0;
export const basename='File-Syncer'+(english?'':'.'+locale);
export const movieTitle=local('Send a photo from Android to Windows',
  'Как отправить фото с Android на Windows','Kako poslati fotografiju sa Androida na Windows');
export const stepNumber=n=>local('STEP '+n+' OF 5','ШАГ '+n+' ИЗ 5','KORAK '+n+' OD 5');
export const chapterPrefix=local('Step','Шаг','Korak');
export const permissionTitle=local('Allow file access','Разрешите доступ к файлам','Dozvolite pristup fajlovima');

const words={
  // Opening, chapter titles and progress strip
  'PHOTO':['ФОТО','FOTO'],
  'From phone':['С телефона','Sa telefona'],
  'to PC':['на ПК','na računar'],
  'Android to Windows in 5 steps.':['С Android на Windows за 5 шагов.','Sa Androida na Windows u 5 koraka.'],
  'From phone to PC':['С телефона на ПК','Sa telefona na računar'],
  'Before you start • Same Wi-Fi':['Перед началом • Одна сеть Wi-Fi','Pre početka • Ista Wi-Fi mreža'],
  'Install File Syncer':['Установите File Syncer','Instalirajte File Syncer'],
  'Set up your first device':['Настройте первое устройство','Podesite prvi uređaj'],
  'Pair the other device':['Подключите второе устройство','Povežite drugi uređaj'],
  'Choose a photo':['Выберите фото','Izaberite fotografiju'],
  'Send the photo':['Отправьте фото','Pošaljite fotografiju'],
  'Next time':['В следующий раз','Sledeći put'],
  'Install':['Установка','Instalacija'],
  'First device':['Настройка','Prvi uređaj'],
  'Pair devices':['Подключение','Povezivanje'],
  'Choose photo':['Выбор фото','Izbor slike'],
  'Send':['Отправить','Pošalji'],
  'One-time setup':['Первая настройка','Prvo podešavanje'],
  'Each transfer':['При каждой отправке','Svako slanje'],

  // Connection and file acquisition
  'BEFORE YOU START':['ПЕРЕД НАЧАЛОМ','PRE POČETKA'],
  'Use the same Wi-Fi network.':['Подключитесь к одной сети Wi-Fi.','Povežite se na istu Wi-Fi mrežu.'],
  'Connect your Android phone and Windows PC to the same router.':[
    'Подключите телефон Android и ПК с Windows к одному роутеру.',
    'Povežite Android telefon i Windows računar na isti ruter.'],
  'Home Wi-Fi':['Домашний Wi-Fi','Kućni Wi-Fi'],
  'Connected':['Подключено','Povezano'],
  'Connecting…':['Подключение…','Povezivanje…'],
  'Home router':['Домашний роутер','Kućni ruter'],
  'Android phone':['Телефон Android','Android telefon'],
  'Windows PC':['ПК с Windows','Windows računar'],
  'Both connected':['Оба подключены','Oba su povezana'],
  'Download':['Скачать','Preuzimanje'],
  'Run the EXE on Windows.':['Запустите EXE в Windows.','Pokrenite EXE na Windowsu.'],
  'On GitHub, find Download in':['В README на GitHub найдите','Na GitHubu u datoteci README'],
  'the File Syncer README.':['ссылку для Windows.','nađite link za Windows.'],
  'Allow network access on your':['Если появится запрос,','Ako se to traži, dozvolite'],
  'home Wi-Fi if prompted.':['разрешите доступ к сети.','pristup kućnoj Wi-Fi mreži.'],
  'Open the APK on Android.':['Откройте APK на Android.','Otvorite APK na Androidu.'],
  'Use the Android download link':['На телефоне скачайте','Na telefonu preuzmite'],
  'on your phone.':['версию для Android.','verziju za Android.'],
  'Open File Syncer.':['Откройте File Syncer.','Otvorite File Syncer.'],
  'On your Android phone.':['На телефоне с Android.','Na Android telefonu.'],
  'Tap Allow file access.':['Разрешите доступ к файлам.','Dozvolite pristup fajlovima.'],
  'Turn it on in Android settings.':['Включите его в настройках Android.','Uključite ga u podešavanjima Androida.'],

  // Checklist prompts. Keep UI wording in quotation marks as in the app.
  'Choose one device.':['Выберите одно устройство.','Izaberite jedan uređaj.'],
  'You can start with your phone':['Можно начать с телефона','Možete početi od telefona'],
  'or your computer.':['или компьютера.','ili računara.'],
  'On this device only, choose':['Только на нём выберите','Samo na njemu izaberite'],
  '“This is my first device”.':['«Это моё первое устройство».','„Ovo je moj prvi uređaj“.'],
  'Open Settings.':['Откройте «Настройки».','Otvorite „Podešavanja“.'],
  'Look at the top of the window.':['Кнопка вверху окна.','Dugme je na vrhu prozora.'],
  'Click Add a device.':['Нажмите «Добавить устройство».','Kliknite na „Dodaj uređaj“.'],
  'Find it under This PC.':['В разделе «Этот компьютер».','U odeljku „Ovaj računar“.'],
  'Leave the code window open.':['Не закрывайте окно с кодом.','Ostavite prozor sa kodom otvoren.'],
  'Phone':['Телефон','Telefon'],
  'or':['или','ili'],
  'PC':['ПК','Računar'],
  'We’ll start on the PC':['Начнём с ПК','Počećemo od računara'],
  'Tap Add to my devices.':['«Добавить к моим устройствам»','„Dodaj mojim uređajima“'],
  'In this example, the phone':['Нажмите эту кнопку','Dodirnite ovo dugme'],
  'joins the PC.':['на телефоне.','na telefonu.'],
  'Enter the six digits.':['Введите шесть цифр.','Unesite šest cifara.'],
  'Use the code shown on':['Код показан на первом','Kod vidite na prvom'],
  'your first device.':['устройстве.','uređaju.'],
  'Tap Join, then Done.':['Нажмите «Присоединиться».','„Pridruži se“, pa „Gotovo“.'],
  'Keep the code window open.':['Не закрывайте окно с кодом.','Ne zatvarajte prozor sa kodom.'],
  'Choose Done on both devices.':['Нажмите «Готово» на обоих.','Izaberite „Gotovo“ na oba uređaja.'],
  'Example code':['Пример кода','Primer koda'],
  'Select your PC.':['Выберите компьютер.','Izaberite računar.'],
  'Under Send to, make sure your':['В разделе «Куда отправить»','U odeljku „Pošalji na“ proverite'],
  'computer is checked.':['поставьте галочку рядом с ПК.','da li je računar označen.'],
  'Tap Send file.':['Нажмите «Отправить файл».','Dodirnite „Pošalji fajl“.'],
  'This opens the file picker.':['Откроется список файлов.','Otvoriće se izbor fajlova.'],
  'Tap your photo.':['Нажмите на фото.','Dodirnite fotografiju.'],
  'Find it in Recent files.':['Найдите его в разделе «Недавние».','Nađite je u odeljku „Nedavno“.'],
  'Check the details.':['Проверьте данные.','Proverite podatke.'],
  'Confirm the recipient and photo.':['Проверьте получателя и фото.','Proverite primaoca i fotografiju.'],
  'Tap Send.':['Нажмите «Отправить».','Dodirnite „Pošalji“.'],
  'Look at the bottom of the screen.':['Кнопка внизу экрана.','Dugme je pri dnu ekrana.'],
  'Sending over Wi-Fi…':['Отправка по Wi-Fi…','Slanje preko Wi-Fi mreže…'],
  'Photo sent.':['Фото отправлено.','Fotografija je poslata.'],
  'Open the photo on your PC.':['Откройте фото на ПК.','Otvorite sliku na računaru.'],
  'The default folder is':['Папка по умолчанию','Podrazumevana fascikla je'],
  'Downloads  ›  File Syncer.':['Загрузки  ›  File Syncer.','Preuzimanja  ›  File Syncer.'],
  'Next time on the same Wi-Fi':['В следующий раз в той же сети Wi-Fi','Sledeći put na istoj Wi-Fi mreži'],
  'Repeat steps 4 and 5.':['Повторите шаги 4 и 5.','Ponovite korake 4 i 5.'],
  'Choose your photo and tap Send.':['Выберите фото и нажмите «Отправить».','Izaberite fotografiju i dodirnite „Pošalji“.'],

  // Sample names, OS controls, file picker and measurement formats
  'Recent':['Недавние','Nedavno'],
  'Recent files':['Недавние файлы','Nedavni fajlovi'],
  'Images':['Изображения','Slike'],
  'Videos':['Видео','Video'],
  'Audio':['Аудио','Zvuk'],
  'Desktop':['Рабочий стол','Radna površina'],
  'Downloads':['Загрузки','Preuzimanja'],
  'Pictures':['Изображения','Slike'],
  'Windows laptop':['Ноутбук с Windows','Laptop sa Windowsom'],
  'Added: Pixel 8':['Добавлено: Pixel 8','Dodato: Pixel 8'],
  'From Pixel 8':['От Pixel 8','Sa uređaja Pixel 8'],
  '1 file · 3.2 MB':['1 файл · 3,2 МБ','1 fajl · 3,2 MB'],
  '3.2 MB':['3,2 МБ','3,2 MB'],
  '1 selected':['Выбрано: 1','Izabrano: 1'],
  'This PC':['Этот компьютер','Ovaj računar'],

  // App controls from app/lib/src/l10n.dart
  'Allow file access':['Разрешить доступ к файлам','Dozvoli pristup fajlovima'],
  'Connect your devices':['Соедините устройства','Povežite svoje uređaje'],
  'This is my first device':['Это моё первое устройство','Ovo je moj prvi uređaj'],
  'Add to my devices':['Добавить к моим устройствам','Dodaj mojim uređajima'],
  'Add a device':['Добавить устройство','Dodaj uređaj'],
  'Waiting for the new device…':['Ждём новое устройство…','Čeka se novi uređaj…'],
  'Looking for your other device…':['Ищем ваше другое устройство…','Traži se vaš drugi uređaj…'],
  'Join':['Присоединиться','Pridruži se'],
  'Six-digit code':['Шестизначный код','Šestocifreni kod'],
  'Done':['Готово','Gotovo'],
  'Send to':['Куда отправить','Pošalji na'],
  'Send file':['Отправить файл','Pošalji fajl'],
  'Send text':['Отправить текст','Pošalji tekst'],
  'Ready to send and receive.':['Можно отправлять и принимать.','Spremno za slanje i prijem.'],
  'Review files':['Проверьте файлы','Pregled fajlova'],
  'Files sent':['Файлы отправлены','Fajlovi su poslati'],
  'Sending files':['Отправка файлов','Slanje fajlova'],
  'Recipient':['Получатель','Primalac'],
  'Delivered':['Доставлено','Isporučeno'],
  'Files':['Файлы','Fajlovi'],
  'Sent':['Отправлен','Poslat'],
  'Close':['Закрыть','Zatvori'],
  'Cancel':['Отмена','Otkaži'],
  'Stop sending':['Остановить отправку','Zaustavi slanje'],
  'Hide':['Свернуть','Skloni'],
  'Settings':['Настройки','Podešavanja'],
  'Back to home':['На главный экран','Na početni ekran'],
  'Receiving':['Приём файлов','Prijem fajlova'],
  'General':['Основные','Opšte'],
  'Device name':['Имя устройства','Ime uređaja'],
  'Your devices':['Ваши устройства','Vaši uređaji'],
  'Other devices':['Другие устройства','Drugi uređaji'],
  'Key':['Ключ','Ključ'],
  'Change':['Изменить','Promeni'],
  'Start over':['Начать заново','Počni ispočetka'],
  'Activity':['Передачи','Prenosi'],
  'Searching your Wi-Fi…':['Поиск устройств в сети Wi-Fi…','Pretraga uređaja na Wi-Fi mreži…'],
  'No transfers yet':['Передач пока нет','Još nema prenosa'],
  'Receiving files':['Получение файлов','Prijem fajlova'],
};

// Longer paragraphs have deliberate breaks to keep the same controls
// and gestures in the same positions in all three movies.
export const paragraphs={
  permission:local(
    ['Allow file access so File Syncer can','save incoming files to Download/File Syncer.'],
    ['Разрешите доступ к файлам, чтобы File Syncer','мог сохранять полученные файлы в папку','Download/File Syncer.'],
    ['Dozvolite pristup fajlovima da bi File Syncer','mogao da sačuva primljene fajlove u fascikli','Download/File Syncer.']),
  phone:local(
    ['Your devices share a key that only they','know. Start on your first device, then','add the others from it.'],
    ['У ваших устройств общий ключ, который','знают только они. Начните с первого','устройства, затем добавьте с него остальные.'],
    ['Vaši uređaji dele ključ koji znaju samo oni.','Počnite na prvom uređaju, pa sa njega','dodajte ostale.']),
  pc:local(
    ['Your devices share a key that only they know. Start on','your first device, then add the others from it.'],
    ['У ваших устройств общий ключ, который знают только они.','Начните с первого устройства, затем добавьте с него остальные.'],
    ['Vaši uređaji dele ključ koji znaju samo oni. Počnite na prvom','uređaju, pa sa njega dodajte ostale.']),
  enter:local(
    ['Type the six digits that “Add a device”','shows on one of your devices.'],
    ['Введите шесть цифр, которые показывает','«Добавить устройство» на одном из ваших','устройств.'],
    ['Unesite šest cifara koje „Dodaj uređaj“','prikazuje na jednom od vaših uređaja.']),
  code:local(
    ['On the new device, choose “Add to my devices”','and type:'],
    ['На новом устройстве выберите «Добавить','к моим устройствам» и введите:'],
    ['Na novom uređaju izaberite „Dodaj mojim','uređajima“ i unesite:'])
};
export function translate(source){
  if(english)return source;
  if(Object.hasOwn(words,source))return words[source][index-1];
  if(source.startsWith('Open for '))return local('','Открыто ещё ','Otvoreno još ')+source.slice(9);
  return source
}
