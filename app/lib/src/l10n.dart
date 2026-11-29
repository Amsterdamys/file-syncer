/// Every text the app shows, in each language it speaks.
library;

/// The languages of the interface.
enum Lang {
  en('en'),
  ru('ru'),
  sr('sr');

  const Lang(this.code);

  /// How the choice is stored, and how the system names the language.
  final String code;
}

/// The language to show: the stored [choice] when the app has it, else the
/// first of the system's languages ([system], most wanted first, as
/// language codes) the app has, else English.
Lang langOf(String? choice, List<String> system) {
  for (final code in [?choice, ...system]) {
    for (final lang in Lang.values) {
      if (lang.code == code) return lang;
    }
  }
  return Lang.en;
}

Strings stringsOf(Lang lang) => switch (lang) {
  Lang.en => en,
  Lang.ru => ru,
  Lang.sr => sr,
};

const Strings en = _En();
const Strings ru = _Ru();
const Strings sr = _Sr();

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime at) => '${_two(at.hour)}:${_two(at.minute)}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Megabytes with one decimal, never "0.0" for a real file, as
/// (whole, tenth).
(int, int) _megabytes(int bytes) {
  if (bytes <= 0) return (0, 0);
  final tenths = (bytes / 100000).round();
  final shown = tenths < 1 ? 1 : tenths;
  return (shown ~/ 10, shown % 10);
}

String _stamp(DateTime now) =>
    '${now.year}-${_two(now.month)}-${_two(now.day)} '
    '${_two(now.hour)}.${_two(now.minute)}.${_two(now.second)}';

/// Which of three word forms a count takes in Russian and in Serbian:
/// 1, 21, 31… → [one]; 2–4, 22–24… → [few]; everything else, 11–14 among
/// them → [many].
String _slavic(int n, String one, String few, String many) {
  final tens = n % 100;
  final units = n % 10;
  if (tens >= 11 && tens <= 14) return many;
  if (units == 1) return one;
  if (units >= 2 && units <= 4) return few;
  return many;
}

/// The texts of one language. A device's name ([from], [target]) is put in
/// as it is.
abstract class Strings {
  const Strings();

  Lang get lang;

  /// The language's own name for itself, for the list of languages.
  String get languageName;

  // Sizes, counts, times.

  /// "4.2 MB".
  String size(int bytes);

  /// "3 files" / "1 file".
  String files(int count);

  /// "today 14:09", or "26 Nov 09:05" for another day.
  String when(DateTime at, DateTime now);

  // Receiving.

  /// The question a receiver puts to its user.
  String ask(String from, int count, int bytes);

  /// The notification's title once files arrived.
  String receivedTitle(String from, int count);

  /// The heading of the window that shows a received text.
  String textTitle(String from);

  /// The notification's title once a received text was saved as a file.
  String textSavedTitle(String from);

  /// What arrived last, for the status line.
  String lastReceivedFiles(String from, int count);
  String lastReceivedText(String from);

  /// The notification's body for several files: "in phone-screenshots".
  String inFolder(String folder);
  String get ready;
  String readyLast(String what, String when);
  String receiving(int index, int count);
  String portBusy(int port);
  String get cantSave;
  String get macNotFindable;
  String get phoneNotFindable;
  String get notificationsOff;

  // Sending.

  /// The name of the file a sent text travels as, in local time.
  String textFileName(DateTime now);
  String get nothingToSync;
  String get nothingToSend;
  String notFound(String target);
  String notFoundVpn(String target);
  String declined(String target);
  String noAnswer(String target);
  String cantSaveThere(String target);
  String busy(String target);
  String get textSent;
  String get textNotSent;
  String sent(int count);
  String sentFailed(int sent, int failed);
  String stopped(int sent, int total);
  String looking(String target);
  String waiting(String target);
  String sendingOf(int index, int total);
  String get sendingText;
  String get textTooLong;
  String get wentWrong;
  String cantRead(String path);
  String get chooseDeviceFirst;

  // Both screens.
  String get sendTo;
  String get chooseDevice;
  String get searching;
  String get noDevices;
  String get cancel;
  String get sendFiles;
  String get sendTextButton;
  String get sendTextTitle;
  String get share;
  String get deviceName;
  String get whenFilesArrive;
  String get saveAutomatically;
  String get askMeFirst;
  String get language;
  String get systemDefault;

  // The pop-ups.
  String get save;
  String get decline;
  String get copy;
  String get saveAsFile;
  String get close;

  // The computer's window and menu.
  String get saveTo;
  String get change;
  String get showInFinder;
  String get afterSaved;
  String get justNotify;
  String get showThemInFinder;
  String get startAtLogin;
  String get menuOpen;
  String get menuShowFolder;
  String get menuQuit;
  String get chooseFolderPrompt;
  String get chooseFolderMessage;
  String get chooseFilesPrompt;
  String get chooseFilesMessage;

  // The phone's screens.
  String get settings;
  String get screenshotsFolder;
  String get counting;
  String notSynced(int count);
  String get sync;
  String get needsAccess;
  String get allowAccess;
  String get phoneNote;

  /// [phoneNote] for a phone that receives in the background.
  String get phoneNoteBackground;
  String get backgroundTitle;
  String get receiveInBackground;

  /// The permanent notification of a phone that receives in the background.
  String get listeningText;

  /// Under the notification of a text, whose words are not shown there.
  String get tapToOpen;

  /// [notificationsOff] on a phone.
  String get noticesOff;

  /// The names of the two kinds of notification in the phone's settings.
  String get channelListening;
  String get channelEvents;

  // The code that keeps one person's devices apart from another's.

  String get yourCode;

  /// Under the code, in the settings.
  String get codeNote;
  String get changeCode;

  /// The heading of the box a code is typed into.
  String get enterCode;
  String get codeHint;

  /// Puts a new code into that box.
  String get newCodeButton;

  /// What a new device says before it asks about the code.
  String get codeSetupText;
  String get createCode;
  String get haveCode;

  /// Shown once a code was created; [code] is already written in halves.
  String codeCreated(String code);
}

class _En extends Strings {
  const _En();

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Lang get lang => Lang.en;
  @override
  String get languageName => 'English';

  @override
  String size(int bytes) {
    final (whole, tenth) = _megabytes(bytes);
    return '$whole.$tenth MB';
  }

  @override
  String files(int count) => count == 1 ? '1 file' : '$count files';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'today ${_clock(at)}'
      : '${at.day} ${_months[at.month - 1]} ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from wants to send ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'File received from $from'
      : '$count files received from $from';
  @override
  String textTitle(String from) => 'Text from $from';
  @override
  String textSavedTitle(String from) => 'Text from $from saved';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} from $from';
  @override
  String lastReceivedText(String from) => 'a text from $from';
  @override
  String inFolder(String folder) => 'in $folder';
  @override
  String get ready => 'Ready.';
  @override
  String readyLast(String what, String when) =>
      'Ready. Last received: $what, $when';
  @override
  String receiving(int index, int count) => 'Receiving $index of $count…';
  @override
  String portBusy(int port) =>
      'Port $port is in use. Quit the other copy of File Syncer.';
  @override
  String get cantSave => "Can't save to this folder. Choose another one.";
  @override
  String get macNotFindable =>
      "Other devices can't find this Mac. Allow File Syncer under "
      'System Settings › Privacy & Security › Local Network.';
  @override
  String get phoneNotFindable =>
      "Other devices can't find this phone. Check that Wi-Fi is on.";
  @override
  String get notificationsOff =>
      'Notifications are off. Turn them on in System Settings › '
      'Notifications.';

  @override
  String textFileName(DateTime now) => 'Text ${_stamp(now)}.txt';
  @override
  String get nothingToSync => 'Nothing to sync';
  @override
  String get nothingToSend => 'Nothing to send';
  @override
  String notFound(String target) =>
      '$target not found. Make sure both devices are on the same '
      'Wi-Fi, and that File Syncer is open there.';
  @override
  String notFoundVpn(String target) =>
      '$target not found. A VPN is on and may be hiding it. Turn it '
      "off, or exclude this app in the VPN's settings.";
  @override
  String declined(String target) => 'Declined on $target';
  @override
  String noAnswer(String target) => 'No answer from $target';
  @override
  String cantSaveThere(String target) => "$target can't save files";
  @override
  String busy(String target) => '$target is busy. Try again in a moment.';
  @override
  String get textSent => 'Text sent';
  @override
  String get textNotSent => 'Text not sent';
  @override
  String sent(int count) => 'Sent $count';
  @override
  String sentFailed(int sent, int failed) => 'Sent $sent, failed $failed';
  @override
  String stopped(int sent, int total) =>
      'Sent $sent of $total, stopped: connection lost';
  @override
  String looking(String target) => 'Looking for $target…';
  @override
  String waiting(String target) => 'Waiting for an answer on $target…';
  @override
  String sendingOf(int index, int total) => 'Sending $index of $total…';
  @override
  String get sendingText => 'Sending text…';
  @override
  String get textTooLong => 'Text is too long to send';
  @override
  String get wentWrong => 'Something went wrong. Try again.';
  @override
  String cantRead(String path) => "Can't read $path";
  @override
  String get chooseDeviceFirst => 'Choose a device first';

  @override
  String get sendTo => 'Send to';
  @override
  String get chooseDevice => 'Choose a device…';
  @override
  String get searching => 'Searching…';
  @override
  String get noDevices =>
      'No devices found. Make sure both devices are on the same Wi-Fi and '
      'have the same code, and that File Syncer is open on the other one.';
  @override
  String get cancel => 'Cancel';
  @override
  String get sendFiles => 'Send files…';
  @override
  String get sendTextButton => 'Send text…';
  @override
  String get sendTextTitle => 'Send text';
  @override
  String get share => 'Share';
  @override
  String get deviceName => "This device's name";
  @override
  String get whenFilesArrive => 'When files arrive';
  @override
  String get saveAutomatically => 'Save automatically';
  @override
  String get askMeFirst => 'Ask me first';
  @override
  String get language => 'Language';
  @override
  String get systemDefault => 'System default';

  @override
  String get save => 'Save';
  @override
  String get decline => 'Decline';
  @override
  String get copy => 'Copy';
  @override
  String get saveAsFile => 'Save as file';
  @override
  String get close => 'Close';

  @override
  String get saveTo => 'Save to';
  @override
  String get change => 'Change…';
  @override
  String get showInFinder => 'Show in Finder';
  @override
  String get afterSaved => 'After files are saved';
  @override
  String get justNotify => 'Just notify me';
  @override
  String get showThemInFinder => 'Show them in Finder';
  @override
  String get startAtLogin => 'Start at login';
  @override
  String get menuOpen => 'Open File Syncer';
  @override
  String get menuShowFolder => 'Show folder';
  @override
  String get menuQuit => 'Quit';
  @override
  String get chooseFolderPrompt => 'Choose';
  @override
  String get chooseFolderMessage => 'Choose where received files are saved';
  @override
  String get chooseFilesPrompt => 'Send';
  @override
  String get chooseFilesMessage => 'Choose the files to send';

  @override
  String get settings => 'Settings';
  @override
  String get screenshotsFolder => 'Screenshots folder';
  @override
  String get counting => 'Counting…';
  @override
  String notSynced(int count) => '$count not synced';
  @override
  String get sync => 'Sync';
  @override
  String get needsAccess => 'Needs access to all files';
  @override
  String get allowAccess => 'Allow file access';
  @override
  String get phoneNote =>
      'Received files are saved to Download/File Syncer. This phone '
      'receives only while File Syncer is open on its screen.';
  @override
  String get phoneNoteBackground =>
      'Received files are saved to Download/File Syncer. A permanent '
      'notification shows that this phone is ready to receive.';
  @override
  String get backgroundTitle => 'In the background';
  @override
  String get receiveInBackground => 'Receive while File Syncer is closed';
  @override
  String get listeningText => 'Ready to receive';
  @override
  String get tapToOpen => 'Tap to open';
  @override
  String get noticesOff =>
      'Notifications are off for File Syncer, so questions and received '
      'texts show only when you open it.';
  @override
  String get channelListening => 'Ready to receive (permanent)';
  @override
  String get channelEvents => 'Files, texts and questions';

  @override
  String get yourCode => 'Your code';
  @override
  String get codeNote => 'Only devices with the same code see each other.';
  @override
  String get changeCode => 'Change code…';
  @override
  String get enterCode => 'Enter a code';
  @override
  String get codeHint => 'Six digits';
  @override
  String get newCodeButton => 'New code';
  @override
  String get codeSetupText =>
      'File Syncer connects the devices that have the same six-digit code. '
      'Create a code on your first device, then enter it on the '
      'others.';
  @override
  String get createCode => 'Create a new code';
  @override
  String get haveCode => 'I have a code';
  @override
  String codeCreated(String code) =>
      'Your code is $code. Enter it on your other devices. It is always '
      "shown in File Syncer's settings.";
}

class _Ru extends Strings {
  const _Ru();

  static const _months = [
    'янв', 'фев', 'мар', 'апр', 'мая', 'июн', //
    'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
  ];

  @override
  Lang get lang => Lang.ru;
  @override
  String get languageName => 'Русский';

  @override
  String size(int bytes) {
    final (whole, tenth) = _megabytes(bytes);
    return '$whole,$tenth МБ';
  }

  @override
  String files(int count) =>
      '$count ${_slavic(count, 'файл', 'файла', 'файлов')}';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'сегодня ${_clock(at)}'
      : '${at.day} ${_months[at.month - 1]} ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from хочет отправить ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'Получен файл от $from'
      : '${_slavic(count, 'Получен', 'Получено', 'Получено')} '
            '${files(count)} от $from';
  @override
  String textTitle(String from) => 'Текст от $from';
  @override
  String textSavedTitle(String from) => 'Текст от $from сохранён';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} от $from';
  @override
  String lastReceivedText(String from) => 'текст от $from';
  @override
  String inFolder(String folder) => 'в папке $folder';
  @override
  String get ready => 'Готов к работе.';
  @override
  String readyLast(String what, String when) =>
      'Готов к работе. Последнее полученное: $what, $when';
  @override
  String receiving(int index, int count) => 'Приём: $index из $count…';
  @override
  String portBusy(int port) =>
      'Порт $port занят. Закройте другую копию File Syncer.';
  @override
  String get cantSave => 'Не удаётся сохранить в эту папку. Выберите другую.';
  @override
  String get macNotFindable =>
      'Другие устройства не видят этот Mac. Разрешите File Syncer в '
      '«Системные настройки › Конфиденциальность и безопасность › '
      'Локальная сеть».';
  @override
  String get phoneNotFindable =>
      'Другие устройства не видят этот телефон. Проверьте, включён ли '
      'Wi-Fi.';
  @override
  String get notificationsOff =>
      'Уведомления выключены. Включите их в «Системные настройки › '
      'Уведомления».';

  @override
  String textFileName(DateTime now) => 'Текст ${_stamp(now)}.txt';
  @override
  String get nothingToSync => 'Нечего синхронизировать';
  @override
  String get nothingToSend => 'Нечего отправлять';
  @override
  String notFound(String target) =>
      'Устройство «$target» не найдено. Убедитесь, что оба устройства в '
      'одной сети Wi-Fi и что File Syncer там открыт.';
  @override
  String notFoundVpn(String target) =>
      'Устройство «$target» не найдено. Включён VPN, возможно, он его '
      'скрывает. Выключите VPN или исключите это приложение в его '
      'настройках.';
  @override
  String declined(String target) => 'Отклонено на устройстве «$target»';
  @override
  String noAnswer(String target) => 'Нет ответа от устройства «$target»';
  @override
  String cantSaveThere(String target) =>
      'Устройство «$target» не может сохранить файлы';
  @override
  String busy(String target) =>
      'Устройство «$target» занято. Попробуйте чуть позже.';
  @override
  String get textSent => 'Текст отправлен';
  @override
  String get textNotSent => 'Текст не отправлен';
  @override
  String sent(int count) => 'Отправлено: $count';
  @override
  String sentFailed(int sent, int failed) =>
      'Отправлено: $sent, не удалось: $failed';
  @override
  String stopped(int sent, int total) =>
      'Отправлено $sent из $total, остановлено: связь потеряна';
  @override
  String looking(String target) => 'Поиск устройства «$target»…';
  @override
  String waiting(String target) => 'Ожидание ответа на устройстве «$target»…';
  @override
  String sendingOf(int index, int total) => 'Отправка: $index из $total…';
  @override
  String get sendingText => 'Отправка текста…';
  @override
  String get textTooLong => 'Текст слишком длинный для отправки';
  @override
  String get wentWrong => 'Что-то пошло не так. Попробуйте ещё раз.';
  @override
  String cantRead(String path) => 'Не удаётся прочитать $path';
  @override
  String get chooseDeviceFirst => 'Сначала выберите устройство';

  @override
  String get sendTo => 'Куда отправить';
  @override
  String get chooseDevice => 'Выберите устройство…';
  @override
  String get searching => 'Поиск…';
  @override
  String get noDevices =>
      'Устройства не найдены. Убедитесь, что оба устройства в одной сети '
      'Wi-Fi, что на них один и тот же код и что File Syncer открыт на '
      'другом.';
  @override
  String get cancel => 'Отмена';
  @override
  String get sendFiles => 'Отправить файлы…';
  @override
  String get sendTextButton => 'Отправить текст…';
  @override
  String get sendTextTitle => 'Отправить текст';
  @override
  String get share => 'Отправить';
  @override
  String get deviceName => 'Имя этого устройства';
  @override
  String get whenFilesArrive => 'Когда приходят файлы';
  @override
  String get saveAutomatically => 'Сохранять автоматически';
  @override
  String get askMeFirst => 'Сначала спрашивать';
  @override
  String get language => 'Язык';
  @override
  String get systemDefault => 'Как в системе';

  @override
  String get save => 'Сохранить';
  @override
  String get decline => 'Отклонить';
  @override
  String get copy => 'Копировать';
  @override
  String get saveAsFile => 'Сохранить как файл';
  @override
  String get close => 'Закрыть';

  @override
  String get saveTo => 'Сохранять в';
  @override
  String get change => 'Изменить…';
  @override
  String get showInFinder => 'Показать в Finder';
  @override
  String get afterSaved => 'После сохранения файлов';
  @override
  String get justNotify => 'Только уведомлять';
  @override
  String get showThemInFinder => 'Показывать в Finder';
  @override
  String get startAtLogin => 'Запускать при входе в систему';
  @override
  String get menuOpen => 'Открыть File Syncer';
  @override
  String get menuShowFolder => 'Показать папку';
  @override
  String get menuQuit => 'Завершить';
  @override
  String get chooseFolderPrompt => 'Выбрать';
  @override
  String get chooseFolderMessage => 'Выберите, куда сохранять полученные файлы';
  @override
  String get chooseFilesPrompt => 'Отправить';
  @override
  String get chooseFilesMessage => 'Выберите файлы для отправки';

  @override
  String get settings => 'Настройки';
  @override
  String get screenshotsFolder => 'Папка со снимками экрана';
  @override
  String get counting => 'Подсчёт…';
  @override
  String notSynced(int count) => 'Не синхронизировано: $count';
  @override
  String get sync => 'Синхронизировать';
  @override
  String get needsAccess => 'Нужен доступ ко всем файлам';
  @override
  String get allowAccess => 'Разрешить доступ к файлам';
  @override
  String get phoneNote =>
      'Полученные файлы сохраняются в Download/File Syncer. Телефон '
      'принимает файлы, только пока File Syncer открыт на экране.';
  @override
  String get phoneNoteBackground =>
      'Полученные файлы сохраняются в Download/File Syncer. Постоянное '
      'уведомление показывает, что телефон готов принимать файлы.';
  @override
  String get backgroundTitle => 'В фоне';
  @override
  String get receiveInBackground => 'Принимать, когда File Syncer закрыт';
  @override
  String get listeningText => 'Готов принимать файлы';
  @override
  String get tapToOpen => 'Нажмите, чтобы открыть';
  @override
  String get noticesOff =>
      'Уведомления для File Syncer выключены, поэтому вопросы и полученные '
      'тексты видны, только когда вы его открываете.';
  @override
  String get channelListening => 'Готовность к приёму (постоянное)';
  @override
  String get channelEvents => 'Файлы, тексты и вопросы';

  @override
  String get yourCode => 'Ваш код';
  @override
  String get codeNote =>
      'Друг друга видят только устройства с одинаковым кодом.';
  @override
  String get changeCode => 'Изменить код…';
  @override
  String get enterCode => 'Введите код';
  @override
  String get codeHint => 'Шесть цифр';
  @override
  String get newCodeButton => 'Новый код';
  @override
  String get codeSetupText =>
      'File Syncer соединяет устройства, на которых введён один и тот же '
      'шестизначный код. Создайте код на первом устройстве, затем '
      'введите его на остальных.';
  @override
  String get createCode => 'Создать новый код';
  @override
  String get haveCode => 'У меня есть код';
  @override
  String codeCreated(String code) =>
      'Ваш код: $code. Введите его на других своих устройствах. Он всегда '
      'показан в настройках File Syncer.';
}

class _Sr extends Strings {
  const _Sr();

  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'maj', 'jun', //
    'jul', 'avg', 'sep', 'okt', 'nov', 'dec',
  ];

  @override
  Lang get lang => Lang.sr;
  @override
  String get languageName => 'Srpski';

  @override
  String size(int bytes) {
    final (whole, tenth) = _megabytes(bytes);
    return '$whole,$tenth MB';
  }

  @override
  String files(int count) =>
      '$count ${_slavic(count, 'fajl', 'fajla', 'fajlova')}';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'danas ${_clock(at)}'
      : '${at.day}. ${_months[at.month - 1]} ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from želi da pošalje ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'Primljen fajl od $from'
      : '${_slavic(count, 'Primljen', 'Primljena', 'Primljeno')} '
            '${files(count)} od $from';
  @override
  String textTitle(String from) => 'Tekst od $from';
  @override
  String textSavedTitle(String from) => 'Tekst od $from je sačuvan';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} od $from';
  @override
  String lastReceivedText(String from) => 'tekst od $from';
  @override
  String inFolder(String folder) => 'u fascikli $folder';
  @override
  String get ready => 'Spremno.';
  @override
  String readyLast(String what, String when) =>
      'Spremno. Poslednje primljeno: $what, $when';
  @override
  String receiving(int index, int count) => 'Prijem: $index od $count…';
  @override
  String portBusy(int port) =>
      'Port $port je zauzet. Zatvorite drugu kopiju aplikacije File Syncer.';
  @override
  String get cantSave =>
      'Nije moguće sačuvati u ovu fasciklu. Izaberite drugu.';
  @override
  String get macNotFindable =>
      'Drugi uređaji ne vide ovaj Mac. Dozvolite File Syncer u Sistemska '
      'podešavanja › Privatnost i bezbednost › Lokalna mreža.';
  @override
  String get phoneNotFindable =>
      'Drugi uređaji ne vide ovaj telefon. Proverite da li je Wi-Fi '
      'uključen.';
  @override
  String get notificationsOff =>
      'Obaveštenja su isključena. Uključite ih u Sistemska podešavanja › '
      'Obaveštenja.';

  @override
  String textFileName(DateTime now) => 'Tekst ${_stamp(now)}.txt';
  @override
  String get nothingToSync => 'Nema šta da se sinhronizuje';
  @override
  String get nothingToSend => 'Nema šta da se pošalje';
  @override
  String notFound(String target) =>
      'Uređaj „$target“ nije pronađen. Proverite da li su oba uređaja na '
      'istoj Wi-Fi mreži i da li je File Syncer tamo otvoren.';
  @override
  String notFoundVpn(String target) =>
      'Uređaj „$target“ nije pronađen. VPN je uključen i možda ga sakriva. '
      'Isključite VPN ili izuzmite ovu aplikaciju u njegovim podešavanjima.';
  @override
  String declined(String target) => 'Odbijeno na uređaju „$target“';
  @override
  String noAnswer(String target) => 'Nema odgovora od uređaja „$target“';
  @override
  String cantSaveThere(String target) =>
      'Uređaj „$target“ ne može da sačuva fajlove';
  @override
  String busy(String target) =>
      'Uređaj „$target“ je zauzet. Pokušajte ponovo za koji trenutak.';
  @override
  String get textSent => 'Tekst je poslat';
  @override
  String get textNotSent => 'Tekst nije poslat';
  @override
  String sent(int count) => 'Poslato: $count';
  @override
  String sentFailed(int sent, int failed) =>
      'Poslato: $sent, neuspešno: $failed';
  @override
  String stopped(int sent, int total) =>
      'Poslato $sent od $total, prekinuto: veza je izgubljena';
  @override
  String looking(String target) => 'Tražim uređaj „$target“…';
  @override
  String waiting(String target) => 'Čeka se odgovor na uređaju „$target“…';
  @override
  String sendingOf(int index, int total) => 'Slanje: $index od $total…';
  @override
  String get sendingText => 'Slanje teksta…';
  @override
  String get textTooLong => 'Tekst je predugačak za slanje';
  @override
  String get wentWrong => 'Nešto nije u redu. Pokušajte ponovo.';
  @override
  String cantRead(String path) => 'Nije moguće pročitati $path';
  @override
  String get chooseDeviceFirst => 'Prvo izaberite uređaj';

  @override
  String get sendTo => 'Pošalji na';
  @override
  String get chooseDevice => 'Izaberite uređaj…';
  @override
  String get searching => 'Pretraga…';
  @override
  String get noDevices =>
      'Nema pronađenih uređaja. Proverite da li su oba uređaja na istoj '
      'Wi-Fi mreži, da li imaju isti kod i da li je File Syncer otvoren na '
      'drugom.';
  @override
  String get cancel => 'Otkaži';
  @override
  String get sendFiles => 'Pošalji fajlove…';
  @override
  String get sendTextButton => 'Pošalji tekst…';
  @override
  String get sendTextTitle => 'Pošalji tekst';
  @override
  String get share => 'Pošalji';
  @override
  String get deviceName => 'Ime ovog uređaja';
  @override
  String get whenFilesArrive => 'Kada stignu fajlovi';
  @override
  String get saveAutomatically => 'Sačuvaj automatski';
  @override
  String get askMeFirst => 'Prvo me pitaj';
  @override
  String get language => 'Jezik';
  @override
  String get systemDefault => 'Kao u sistemu';

  @override
  String get save => 'Sačuvaj';
  @override
  String get decline => 'Odbij';
  @override
  String get copy => 'Kopiraj';
  @override
  String get saveAsFile => 'Sačuvaj kao fajl';
  @override
  String get close => 'Zatvori';

  @override
  String get saveTo => 'Čuvaj u';
  @override
  String get change => 'Promeni…';
  @override
  String get showInFinder => 'Prikaži u Finder-u';
  @override
  String get afterSaved => 'Kada se fajlovi sačuvaju';
  @override
  String get justNotify => 'Samo me obavesti';
  @override
  String get showThemInFinder => 'Prikaži ih u Finder-u';
  @override
  String get startAtLogin => 'Pokreni pri prijavljivanju';
  @override
  String get menuOpen => 'Otvori File Syncer';
  @override
  String get menuShowFolder => 'Prikaži fasciklu';
  @override
  String get menuQuit => 'Zatvori aplikaciju';
  @override
  String get chooseFolderPrompt => 'Izaberi';
  @override
  String get chooseFolderMessage => 'Izaberite gde se čuvaju primljeni fajlovi';
  @override
  String get chooseFilesPrompt => 'Pošalji';
  @override
  String get chooseFilesMessage => 'Izaberite fajlove za slanje';

  @override
  String get settings => 'Podešavanja';
  @override
  String get screenshotsFolder => 'Fascikla sa snimcima ekrana';
  @override
  String get counting => 'Brojim…';
  @override
  String notSynced(int count) => 'Nije sinhronizovano: $count';
  @override
  String get sync => 'Sinhronizuj';
  @override
  String get needsAccess => 'Potreban je pristup svim fajlovima';
  @override
  String get allowAccess => 'Dozvoli pristup fajlovima';
  @override
  String get phoneNote =>
      'Primljeni fajlovi se čuvaju u Download/File Syncer. Telefon prima '
      'fajlove samo dok je File Syncer otvoren na ekranu.';
  @override
  String get phoneNoteBackground =>
      'Primljeni fajlovi se čuvaju u Download/File Syncer. Stalno '
      'obaveštenje pokazuje da je telefon spreman za prijem.';
  @override
  String get backgroundTitle => 'U pozadini';
  @override
  String get receiveInBackground => 'Primaj i kad je File Syncer zatvoren';
  @override
  String get listeningText => 'Spreman za prijem';
  @override
  String get tapToOpen => 'Dodirnite da otvorite';
  @override
  String get noticesOff =>
      'Obaveštenja za File Syncer su isključena, pa se pitanja i primljeni '
      'tekstovi vide tek kad ga otvorite.';
  @override
  String get channelListening => 'Spremnost za prijem (stalno)';
  @override
  String get channelEvents => 'Fajlovi, tekstovi i pitanja';

  @override
  String get yourCode => 'Vaš kod';
  @override
  String get codeNote => 'Samo uređaji sa istim kodom vide jedan drugog.';
  @override
  String get changeCode => 'Promeni kod…';
  @override
  String get enterCode => 'Unesite kod';
  @override
  String get codeHint => 'Šest cifara';
  @override
  String get newCodeButton => 'Novi kod';
  @override
  String get codeSetupText =>
      'File Syncer povezuje uređaje koji imaju isti šestocifreni kod. '
      'Napravite kod na prvom uređaju, pa ga unesite na '
      'ostalima.';
  @override
  String get createCode => 'Napravi novi kod';
  @override
  String get haveCode => 'Imam kod';
  @override
  String codeCreated(String code) =>
      'Vaš kod je $code. Unesite ga na svojim ostalim uređajima. Uvek je '
      'prikazan u podešavanjima File Syncera.';
}
