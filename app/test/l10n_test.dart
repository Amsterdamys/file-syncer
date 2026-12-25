import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/review_sort.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  group('which language', () {
    test('a stored choice wins over the system', () {
      expect(langOf('ru', ['en']), Lang.ru);
      expect(langOf('sr', ['ru']), Lang.sr);
      expect(langOf('en', ['ru', 'sr']), Lang.en);
    });

    test('with no choice: the first system language the app has', () {
      expect(langOf(null, ['ru', 'en']), Lang.ru);
      expect(langOf(null, ['sr', 'en']), Lang.sr);
      expect(langOf(null, ['en', 'ru']), Lang.en);
      expect(langOf(null, ['de', 'sr', 'ru']), Lang.sr);
    });

    test('with no choice and nothing the app has: English', () {
      expect(langOf(null, ['de', 'fr']), Lang.en);
      expect(langOf(null, []), Lang.en);
    });

    test('a stored choice the app doesn\'t know counts as no choice', () {
      expect(langOf('xx', ['ru']), Lang.ru);
      expect(langOf('', ['sr']), Lang.sr);
    });

    test('each language has its strings, named in its own words', () {
      expect(stringsOf(Lang.en).languageName, 'English');
      expect(stringsOf(Lang.ru).languageName, 'Русский');
      expect(stringsOf(Lang.sr).languageName, 'Srpski');
      for (final lang in Lang.values) {
        expect(stringsOf(lang).lang, lang);
      }
    });
  });

  group('English', () {
    const s = en;
    test('sizes', () {
      expect(s.size(0), '0.0 MB');
      expect(s.size(1), '0.1 MB');
      expect(s.size(4200000), '4.2 MB');
      expect(s.size(400000), '0.4 MB');
      expect(s.size(1272877), '1.3 MB');
      expect(s.size(1000), '0.1 MB');
    });
    test('files', () {
      expect(s.files(1), '1 file');
      expect(s.files(3), '3 files');
    });
    test('phrases', () {
      expect(
        s.ask('Phone', 3, 4200000),
        'Phone wants to send 3 files (4.2 MB)',
      );
      expect(s.receivedTitle('S', 1), 'File received from S');
      expect(s.receivedTitle('S', 3), '3 files received from S');
      expect(s.textTitle('S'), 'Text from S');
      expect(s.textSavedTitle('S'), 'Text from S saved');
      expect(s.noDevicesHelp, 'Open File Syncer on the same Wi-Fi.');
      expect(s.sent(3, 'Mac'), 'Sent 3 to Mac.');
      expect(s.sentFailed(3, 1), 'Sent 3 files. 1 file could not be sent.');
      expect(s.stopped(3, 5), 'Sent 3 of 5. The connection was lost.');
      expect(
        s.textFileName(DateTime(2026, 11, 29, 12, 30, 5)),
        'Text 2026-11-29 12.30.05.txt',
      );
    });
  });

  group('Russian', () {
    const s = ru;
    test('sizes use a comma', () {
      expect(s.size(4200000), '4,2 МБ');
    });
    test('files: 1 файл, 2 файла, 5 файлов, 11 файлов, 21 файл, 22 файла, '
        '112 файлов', () {
      expect(s.files(1), '1 файл');
      expect(s.files(2), '2 файла');
      expect(s.files(4), '4 файла');
      expect(s.files(5), '5 файлов');
      expect(s.files(11), '11 файлов');
      expect(s.files(14), '14 файлов');
      expect(s.files(21), '21 файл');
      expect(s.files(22), '22 файла');
      expect(s.files(100), '100 файлов');
      expect(s.files(112), '112 файлов');
    });
    test('phrases', () {
      expect(s.ask('Mac', 3, 4200000), 'Mac хочет отправить 3 файла (4,2 МБ)');
      expect(s.receivedTitle('Mac', 1), 'Получен файл от Mac');
      expect(s.receivedTitle('Mac', 3), 'Получено 3 файла от Mac');
      expect(s.receivedTitle('Mac', 5), 'Получено 5 файлов от Mac');
      expect(s.receivedTitle('Mac', 21), 'Получен 21 файл от Mac');
      expect(s.textTitle('Mac'), 'Текст от Mac');
      expect(
        s.textFileName(DateTime(2026, 11, 29, 12, 30, 5)),
        'Текст 2026-11-29 12.30.05.txt',
      );
    });
  });

  group('Serbian', () {
    const s = sr;
    test('sizes use a comma', () {
      expect(s.size(4200000), '4,2 MB');
    });
    test('files: 1 fajl, 2 fajla, 5 fajlova, 11 fajlova, 21 fajl, '
        '22 fajla', () {
      expect(s.files(1), '1 fajl');
      expect(s.files(2), '2 fajla');
      expect(s.files(4), '4 fajla');
      expect(s.files(5), '5 fajlova');
      expect(s.files(11), '11 fajlova');
      expect(s.files(21), '21 fajl');
      expect(s.files(22), '22 fajla');
      expect(s.files(100), '100 fajlova');
    });
    test('phrases', () {
      expect(s.ask('Mac', 3, 4200000), 'Mac želi da pošalje 3 fajla (4,2 MB)');
      expect(s.receivedTitle('Mac', 1), 'Primljen fajl od Mac');
      expect(s.receivedTitle('Mac', 3), 'Primljena 3 fajla od Mac');
      expect(s.receivedTitle('Mac', 5), 'Primljeno 5 fajlova od Mac');
      expect(s.textTitle('Mac'), 'Tekst od Mac');
      expect(
        s.textFileName(DateTime(2026, 11, 29, 12, 30, 5)),
        'Tekst 2026-11-29 12.30.05.txt',
      );
    });
  });

  test('the files a question does not list by name are counted under the '
      'list', () {
    expect(en.moreFiles(2), 'and 2 more');
    expect(en.moreFiles(1), 'and 1 more');
    expect(ru.moreFiles(2), 'и ещё 2');
    expect(ru.moreFiles(21), 'и ещё 21');
    expect(sr.moreFiles(2), 'i još 2');
    expect(stringsOf(Lang.ru, windows: true).moreFiles(5), 'и ещё 5');
  });

  group('sending to several devices', () {
    test('several names in a sentence, in each language', () {
      expect(en.names(['A']), 'A');
      expect(en.names(['A', 'B']), 'A and B');
      expect(en.names(['A', 'B', 'C']), 'A, B and C');
      expect(ru.names(['A', 'B']), 'A и B');
      expect(ru.names(['A', 'B', 'C']), 'A, B и C');
      expect(sr.names(['A', 'B']), 'A i B');
      expect(sr.names(['A', 'B', 'C']), 'A, B i C');
      expect(en.names(const []), '');
    });

    test('how far a send is, in one line', () {
      expect(
        en.meter(
          done: 21200000,
          total: 50200000,
          speed: 4200000,
          left: const Duration(minutes: 1),
        ),
        '21.2 MB of 50.2 MB · 4.2 MB/s · about 1 min left',
      );
      expect(en.meter(done: 0, total: 50200000), '0.0 MB of 50.2 MB');
    });

    test('how it went: who has it, who was not found, for whom it was '
        'stopped', () {
      expect(en.werentFound(['iPad']), 'iPad wasn’t found.');
      expect(en.werentFound(['iPad', 'PC']), 'iPad and PC weren’t found.');
      expect(ru.werentFound(['iPad', 'PC']), 'Не удалось найти iPad и PC.');
      expect(sr.werentFound(['iPad']), 'Uređaj iPad nije pronađen.');
      expect(
        sr.werentFound(['iPad', 'PC']),
        'Uređaji iPad i PC nisu pronađeni.',
      );
      expect(en.stoppedFor('iPad'), 'Stopped for iPad.');
    });

    test('what to check when several devices were not found', () {
      expect(
        en.notFoundCheck,
        'Check that all the devices use the same Wi-Fi, and open File '
        'Syncer on them.',
      );
      expect(
        ru.notFoundCheck,
        'Проверьте, что все устройства в одной сети Wi-Fi. Откройте на них '
        'File Syncer.',
      );
      expect(
        sr.notFoundCheck,
        'Proverite da svi uređaji koriste istu Wi-Fi mrežu. Otvorite File '
        'Syncer na njima.',
      );
    });

    test('how a device stands, beside its name', () {
      expect(en.deviceLooking, 'Looking for it…');
      expect(ru.deviceLooking, 'Ищем…');
      expect(sr.deviceLooking, 'Tražim…');
      expect(en.briefPart(2, 3), '2 of 3 sent');
      expect(ru.briefPart(2, 3), 'Отправлено 2 из 3');
      expect(sr.briefPart(2, 3), 'Poslato 2 od 3');
      // A device that got only some of the files, with why.
      expect(en.partThen(2, 3, en.briefLost), 'Connection lost · 2 of 3 sent');
      expect(
        ru.partThen(2, 3, ru.briefLost),
        'Связь прервалась · Отправлено 2 из 3',
      );
      expect(
        sr.partThen(2, 3, sr.briefLost),
        'Veza je prekinuta · Poslato 2 od 3',
      );
      expect(ru.deviceSent, 'Доставлено');
      expect(sr.deviceSent, 'Isporučeno');
      expect(ru.deviceWaits, 'В очереди');
      expect(sr.deviceWaits, 'Na redu');
      expect(en.deviceSent, 'Delivered');
      expect(en.deviceWaits, 'Next');
    });

    test('a sentence that does not name its device gets the name in '
        'front, and a VPN that may hide several devices is said once', () {
      expect(
        en.deviceLine('PC', en.stopped(1, 2)),
        'PC: Sent 1 of 2. The connection was lost.',
      );
      expect(
        en.vpnMayHide,
        'A VPN is on and may be hiding them. Turn off the VPN or exclude '
        'File Syncer in its settings.',
      );
    });
  });

  test('the pages that follow a transfer count devices as each language '
      'does, and say the time that is left as a line', () {
    expect(
      [
        for (final n in [1, 2, 5]) en.deviceCount(n),
      ],
      ['1 device', '2 devices', '5 devices'],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.deviceCount(n),
      ],
      ['1 устройство', '2 устройства', '5 устройств', '21 устройство'],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.deviceCount(n),
      ],
      ['1 uređaj', '2 uređaja', '5 uređaja', '21 uređaj'],
    );
    expect(en.sendingNowCount(3), 'Sending now · 3');
    expect(en.notSentCount(2), '2 not sent');
    expect(
      en.timeLeftLine(const Duration(seconds: 11)),
      'Less than a minute left',
    );
    for (final s in [en, ru, sr]) {
      final line = s.timeLeftLine(const Duration(minutes: 4));
      expect(line[0], line[0].toUpperCase(), reason: '${s.lang}');
    }
  });

  test('no phrase is left in English: every text of the other languages '
      'differs from the English one', () {
    for (final other in [ru, sr]) {
      final english = phrases(en);
      final theirs = phrases(other);
      expect(theirs.keys, english.keys);
      for (final key in english.keys) {
        expect(theirs[key], isNotEmpty, reason: '${other.lang} $key');
        if (sameInAll.contains(key)) continue;
        expect(
          theirs[key],
          isNot(english[key]),
          reason: '${other.lang} $key is still English',
        );
      }
    }
  });

  group('the device type and the tiles of the devices', () {
    final now = DateTime(2026, 12, 14, 12);

    test('the three types and the one that is not known have a word each, '
        'by type', () {
      expect(
        [for (final type in DeviceType.values) en.typeName(type)],
        ['Phone', 'Tablet', 'Computer', 'Device'],
      );
      expect(
        [for (final type in DeviceType.values) ru.typeName(type)],
        ['Телефон', 'Планшет', 'Компьютер', 'Устройство'],
      );
      expect(
        [for (final type in DeviceType.values) sr.typeName(type)],
        ['Telefon', 'Tablet', 'Računar', 'Uređaj'],
      );
    });

    test('the page of the device type', () {
      expect(en.deviceType, 'Device type');
      expect(ru.deviceType, 'Тип устройства');
      expect(sr.deviceType, 'Vrsta uređaja');
      expect(
        en.deviceTypeText('Pixel 8'),
        'Choose how Pixel 8 appears on your other devices over Wi-Fi.',
      );
      expect(
        ru.deviceTypeText('Pixel 8'),
        'Выберите, как Pixel 8 выглядит на других ваших устройствах в '
        'сети Wi-Fi.',
      );
      expect(
        sr.deviceTypeText('Pixel 8'),
        'Izaberite kako se Pixel 8 prikazuje na vašim drugim uređajima '
        'preko Wi-Fi mreže.',
      );
      expect(en.onOtherDevices, 'On your other devices');
      expect(ru.onOtherDevices, 'На других ваших устройствах');
      expect(sr.onOtherDevices, 'Na vašim drugim uređajima');
    });

    test('how many are there and how many are not, each on its own', () {
      expect(
        (en.onlineCount(4), en.offlineCount(2)),
        ('4 online', '2 offline'),
      );
      expect(
        (ru.onlineCount(4), ru.offlineCount(2)),
        ('4 в сети', '2 не в сети'),
      );
      expect(
        (sr.onlineCount(4), sr.offlineCount(2)),
        ('4 na mreži', '2 van mreže'),
      );
      // Together they are the line that was there before.
      for (final s in [en, ru, sr]) {
        expect(
          '${s.onlineCount(4)} · ${s.offlineCount(2)}',
          s.devicesCount(4, 2),
        );
        expect(s.onlineCount(1), s.devicesCount(1, 0));
      }
    });

    test('when a device was last there, as its tile says it: the time '
        'alone, with one or several of each', () {
      SeenAgo ago(SeenUnit unit, int count) => SeenAgo(unit, count: count);
      String tile(Strings s, SeenUnit unit, int count) =>
          s.seenTile(ago(unit, count), now: now);
      expect(
        en.seenTile(const SeenAgo(SeenUnit.justNow), now: now),
        'just now',
      );
      expect(tile(en, SeenUnit.minutes, 1), '1 min ago');
      expect(tile(en, SeenUnit.minutes, 12), '12 min ago');
      expect(tile(en, SeenUnit.hours, 1), '1 hour ago');
      expect(tile(en, SeenUnit.hours, 2), '2 hours ago');
      expect(tile(en, SeenUnit.days, 1), '1 day ago');
      expect(tile(en, SeenUnit.days, 3), '3 days ago');
      expect(
        en.seenTile(
          SeenAgo(SeenUnit.date, date: DateTime(2026, 12, 1)),
          now: now,
        ),
        'Dec 1',
      );
      expect(tile(ru, SeenUnit.minutes, 12), '12 мин назад');
      expect(tile(ru, SeenUnit.hours, 1), '1 час назад');
      expect(tile(ru, SeenUnit.hours, 2), '2 часа назад');
      expect(tile(ru, SeenUnit.hours, 5), '5 часов назад');
      expect(tile(ru, SeenUnit.hours, 21), '21 час назад');
      expect(tile(ru, SeenUnit.days, 1), '1 день назад');
      expect(tile(ru, SeenUnit.days, 2), '2 дня назад');
      expect(tile(ru, SeenUnit.days, 5), '5 дней назад');
      expect(tile(sr, SeenUnit.minutes, 12), 'pre 12 min');
      expect(tile(sr, SeenUnit.hours, 1), 'pre 1 sat');
      expect(tile(sr, SeenUnit.hours, 2), 'pre 2 sata');
      expect(tile(sr, SeenUnit.hours, 5), 'pre 5 sati');
      expect(tile(sr, SeenUnit.days, 1), 'pre 1 dan');
      expect(tile(sr, SeenUnit.days, 3), 'pre 3 dana');
    });
  });

  test('the tutorial\'s words, as the owner reads them', () {
    expect(en.watchTutorial, 'Watch how it works');
    expect(en.tutorialTitle, 'How to use File Syncer');
    expect(en.tutorialSteps, 'Steps');
    expect(en.tutorialFailed, 'This video can’t be played on this device.');
    expect(ru.tutorialSteps, 'Шаги');
    expect(sr.tutorialSteps, 'Koraci');
    for (final s in [en, ru, sr]) {
      // The app's name is the same everywhere, and the length is said.
      expect(s.tutorialTitle, contains('File Syncer'));
      expect(s.tutorialSoundOn, isNot(s.tutorialSoundOff));
      expect(s.tutorialCaptionsOn, isNot(s.tutorialCaptionsOff));
    }
  });

  group('an update', () {
    test('in English', () {
      expect(en.version('1.2.0'), 'Version 1.2.0');
      expect(en.autoUpdate, 'Check automatically');
      expect(en.updateToLatest, 'Check for updates');
      expect(en.preferences, 'Preferences');
      expect(ru.preferences, 'Параметры');
      expect(sr.preferences, 'Opcije');
      expect(ru.updateToLatest, 'Проверить обновления');
      expect(sr.updateToLatest, 'Proveri ažuriranja');
      expect(en.checkingForUpdate, 'Checking…');
      expect(en.upToDate, 'You have the latest version');
      expect(en.cantCheckUpdate, 'Can’t check right now');
      expect(en.updatingTitle, 'Updating File Syncer');
      expect(en.updateAvailable, 'Update available');
      expect(en.updateFromTo('2.1.0', '2.1.2'), 'File Syncer 2.1.0 → 2.1.2');
      expect(en.whatsNewIn('2.1.2'), 'What’s new in 2.1.2');
      expect(en.alsoIncludedIn('2.1.1'), 'Also included in 2.1.1');
      expect(
        en.updateOpensPage,
        'The download page opens in your browser. Replace the app in '
        'Applications, then open File Syncer again.',
      );
      expect(en.updateNow, 'Update now');
      expect(en.openDownloadPage, 'Open download page');
      expect(en.later, 'Later');
      expect(en.readyToInstall, 'Ready to install');
      expect(en.upToDateTitle, 'You’re up to date');
      expect(en.versionInstalled('2.1.2'), 'File Syncer 2.1.2 is installed.');
      expect(en.updateWaiting, 'Waiting for the transfer to finish…');
      expect(
        en.updateFailed,
        'The update didn’t work. File Syncer will offer it again tomorrow.',
      );
    });

    test('every language names both versions in its question, and the '
        'version in the settings', () {
      for (final lang in Lang.values) {
        final s = stringsOf(lang);
        expect(s.updateFromTo('1.2.0', '1.3.0'), contains('1.3.0'));
        expect(s.updateFromTo('1.2.0', '1.3.0'), contains('1.2.0'));
        expect(s.whatsNewIn('1.3.0'), contains('1.3.0'));
        expect(s.alsoIncludedIn('1.2.1'), contains('1.2.1'));
        expect(s.versionInstalled('1.3.0'), contains('1.3.0'));
        expect(s.version('1.2.0'), contains('1.2.0'));
      }
    });

    test('what is said once the file is handed over fits the system: a '
        'PC restarts the app by itself, Android may ask first and closes '
        'the app', () {
      expect(
        stringsOf(Lang.en, windows: true).updateInstalling,
        'Installing… File Syncer will restart by itself.',
      );
      expect(
        en.updateInstalling,
        'If Android asks, confirm the update. File Syncer closes while it '
        'is updated: open it again afterwards.',
      );
      for (final lang in Lang.values) {
        final pc = stringsOf(lang, windows: true).updateInstalling;
        final phone = stringsOf(lang).updateInstalling;
        expect(pc, isNot(contains('Android')), reason: '$lang');
        expect(phone, contains('Android'), reason: '$lang');
        expect(pc, contains('File Syncer'));
        expect(phone, contains('File Syncer'));
      }
    });
  });

  test('every language names the folder it is given when it asks for file '
      'access, and the notes of the phone\'s settings name none', () {
    for (final lang in Lang.values) {
      final s = stringsOf(lang);
      expect(
        s.needsAccess('Documents/Received'),
        contains('Documents/Received'),
      );
      expect(s.needsAccess('Documents/Received'), isNot(contains('Download')));
      expect(s.phoneNote, isNot(contains('Download')));
      expect(s.phoneNoteBackground, isNot(contains('Download')));
    }
    expect(
      en.phoneNote,
      'This phone receives only while File Syncer is on screen.',
    );
    expect(
      en.phoneNoteBackground,
      'Android shows a notification for as long as File Syncer can '
      'receive.',
    );
    expect(en.folderUnusableTitle, 'This folder can’t be used');
  });

  group('on Windows', () {
    test('the tables the Mac and the phones use are what they were', () {
      expect(stringsOf(Lang.en), same(en));
      expect(en.windows, isFalse);
      expect(en.thisComputer, 'This Mac');
      expect(en.showInFinder, 'Show in Finder');
      expect(en.showThemInFinder, 'Show in Finder');
      expect(en.justNotify, 'Just notify me');
      expect(en.computerNotFindable, contains('System Settings'));
      expect(ru.thisComputer, 'Этот Mac');
      expect(sr.thisComputer, 'Ovaj Mac');
    });

    test('every language has a table for Windows', () {
      for (final lang in Lang.values) {
        final s = stringsOf(lang, windows: true);
        expect(s.windows, isTrue);
        expect(s.lang, lang);
        expect(s.languageName, stringsOf(lang).languageName);
      }
    });

    test('in English it says PC and Explorer', () {
      final s = stringsOf(Lang.en, windows: true);
      expect(s.thisComputer, 'This PC');
      expect(s.showInFinder, 'Show in Explorer');
      expect(s.showThemInFinder, 'Show in Explorer');
      expect(s.justNotify, 'Just notify me');
      expect(
        s.computerNotFindable,
        "Other devices can't find this PC. Check that Wi-Fi is on.",
      );
      expect(s.quitApp, 'Quit File Syncer');
    });

    test('in Russian and Serbian too', () {
      final r = stringsOf(Lang.ru, windows: true);
      expect(r.thisComputer, 'Этот компьютер');
      expect(r.showInFinder, 'Показать в Проводнике');
      expect(r.showThemInFinder, 'Показывать в Проводнике');
      expect(r.justNotify, 'Только уведомлять');
      expect(r.quitApp, 'Выйти из File Syncer');
      final z = stringsOf(Lang.sr, windows: true);
      expect(z.thisComputer, 'Ovaj računar');
      expect(z.showInFinder, 'Prikaži u Exploreru');
      expect(z.justNotify, 'Samo me obavesti');
      expect(z.quitApp, 'Izađi iz aplikacije File Syncer');
    });

    test('the receiving folder and what closing the window does', () {
      for (final windows in [false, true]) {
        final en = stringsOf(Lang.en, windows: windows);
        final ru = stringsOf(Lang.ru, windows: windows);
        final sr = stringsOf(Lang.sr, windows: windows);
        expect(en.changeFolder, 'Change folder');
        expect(ru.changeFolder, 'Изменить папку');
        expect(sr.changeFolder, 'Promeni fasciklu');
        expect(
          en.quitNote,
          'Closing the window keeps File Syncer running: its icon stays next '
          'to the clock. Quit to stop receiving.',
        );
        expect(
          ru.quitNote,
          'После закрытия окна File Syncer работает дальше: его значок '
          'остаётся рядом с часами. Чтобы прекратить приём, выйдите из '
          'приложения.',
        );
        expect(
          sr.quitNote,
          'Kada zatvorite prozor, File Syncer radi dalje: njegova ikonica '
          'ostaje pored sata. Izađite iz aplikacije da zaustavite prijem.',
        );
      }
    });

    test('no phrase names the Mac or Finder, and none is left in English', () {
      final english = phrases(stringsOf(Lang.en, windows: true));
      for (final lang in Lang.values) {
        final theirs = phrases(stringsOf(lang, windows: true));
        for (final MapEntry(:key, :value) in theirs.entries) {
          expect(value, isNot(contains('Mac')), reason: '$lang $key');
          expect(value, isNot(contains('Finder')), reason: '$lang $key');
          if (lang == Lang.en || sameInAll.contains(key)) continue;
          expect(value, isNot(english[key]), reason: '$lang $key');
        }
      }
    });
  });

  group('on an iPhone or iPad', () {
    test('the tables of the other devices are what they were', () {
      expect(stringsOf(Lang.en), same(en));
      expect(en.apple, isNull);
      expect(en.thisPhone, 'This phone');
      expect(
        en.phoneNotFindable,
        "Other devices can't find this phone. Check that Wi-Fi is on.",
      );
      expect(
        en.phoneNote,
        'This phone receives only while File Syncer is on screen.',
      );
      expect(ru.thisPhone, 'Этот телефон');
      expect(sr.thisPhone, 'Ovaj telefon');
    });

    test('every language has a table for each of the two', () {
      for (final lang in Lang.values) {
        for (final apple in ['iPad', 'iPhone']) {
          final s = stringsOf(lang, apple: apple);
          expect(s.apple, apple);
          expect(s.windows, isFalse);
          expect(s.lang, lang);
          expect(stringsOf(lang, apple: apple), same(s));
        }
      }
    });

    test('in English it names the device and where to allow the network', () {
      final s = stringsOf(Lang.en, apple: 'iPad');
      expect(s.thisPhone, 'This iPad');
      expect(
        s.phoneNote,
        'This iPad receives only while File Syncer is on screen.',
      );
      expect(
        s.phoneNotFindable,
        "Other devices can't find this iPad. Check that Wi-Fi is on, and "
        'allow File Syncer under Settings › Privacy & Security › Local '
        'Network.',
      );
      expect(stringsOf(Lang.en, apple: 'iPhone').thisPhone, 'This iPhone');
    });

    test('in Russian and Serbian too', () {
      final r = stringsOf(Lang.ru, apple: 'iPhone');
      expect(r.thisPhone, 'Этот iPhone');
      expect(r.phoneNote, startsWith('iPhone принимает файлы'));
      expect(r.phoneNotFindable, contains('Локальная сеть'));
      final z = stringsOf(Lang.sr, apple: 'iPad');
      expect(z.thisPhone, 'Ovaj iPad');
      expect(z.phoneNote, startsWith('iPad prima fajlove'));
      expect(z.phoneNotFindable, contains('Lokalna mreža'));
    });

    test('the three sentences about the device say nothing of a phone', () {
      for (final lang in Lang.values) {
        for (final apple in ['iPad', 'iPhone']) {
          final s = stringsOf(lang, apple: apple);
          for (final sentence in [
            s.thisPhone,
            s.phoneNote,
            s.phoneNotFindable,
          ]) {
            expect(sentence, contains(apple), reason: '$lang $apple');
            for (final word in ['phone', 'телефон', 'elefon']) {
              expect(
                sentence.replaceAll('iPhone', ''),
                isNot(contains(word)),
                reason: '$lang $apple: $sentence',
              );
            }
          }
        }
      }
    });

    test('what only these devices show: where files come from and go to', () {
      expect(en.preparingFiles, 'Getting your selection ready…');
      expect(en.filesFolder, 'Files app › File Syncer');
      expect(ru.preparingFiles, 'Готовим выбранные файлы…');
      expect(ru.filesFolder, 'Приложение «Файлы» › File Syncer');
      expect(sr.preparingFiles, 'Pripremamo izabrane fajlove…');
      expect(sr.filesFolder, 'Aplikacija Files › File Syncer');
      expect(en.notRead(1), "Couldn't read 1 file");
      expect(en.notRead(3), "Couldn't read 3 files");
      expect(ru.notRead(3), 'Не удалось прочитать: 3 файла');
      expect(sr.notRead(3), 'Nije pročitano: 3 fajla');
      for (final s in [en, ru, sr]) {
        expect(s.notReadText, contains('iCloud'));
      }
    });

    test('what another app shared: ready to send, with the right plurals', () {
      expect(en.sharedReady(1), '1 file ready to send');
      expect(en.sharedReady(3), '3 files ready to send');
      expect(ru.sharedReady(1), '1 файл готов к отправке');
      expect(ru.sharedReady(3), '3 файла готовы к отправке');
      expect(ru.sharedReady(5), '5 файлов готовы к отправке');
      expect(ru.sharedReady(21), '21 файл готов к отправке');
      expect(sr.sharedReady(1), '1 fajl spreman za slanje');
      expect(sr.sharedReady(3), '3 fajla spremna za slanje');
      expect(sr.sharedReady(5), '5 fajlova spremno za slanje');
      expect(sr.sharedReady(21), '21 fajl spreman za slanje');
      expect(en.sharedOneReady, 'Ready to send');
      expect(en.sharedTextReady, 'Text ready to send');
      expect(en.sharedReview, 'Review');
      expect(en.sharedChoose, contains(en.sharedReview));
      expect(ru.sharedChoose, contains(ru.sharedReview));
      expect(sr.sharedChoose, contains(sr.sharedReview));
      for (final s in [en, ru, sr]) {
        expect(s.sharedBusy, isNotEmpty);
        // An Android phone has no iCloud.
        expect(s.sharedNotReadText, isNot(contains('iCloud')));
        expect(s.sharedNotReadText, contains(s.sendFiles));
      }
    });
  });

  group('a transfer under way', () {
    const gb = 1000 * 1000 * 1000;

    test('from a thousand megabytes on, sizes are in gigabytes', () {
      expect(en.size(999900000), '999.9 MB');
      expect(en.size(999960000), '1.0 GB');
      expect(en.size(1500000000), '1.5 GB');
      expect(en.size(20 * gb), '20.0 GB');
      expect(ru.size(20 * gb), '20,0 ГБ');
      expect(sr.size(1500000000), '1,5 GB');
    });

    test('how much of how much', () {
      expect(en.progressOf(1200000000, 10 * gb), '1.2 GB of 10.0 GB');
      expect(ru.progressOf(4200000, 10 * gb), '4,2 МБ из 10,0 ГБ');
      expect(sr.progressOf(4200000, 10 * gb), '4,2 MB od 10,0 GB');
    });

    test('how fast', () {
      expect(en.speed(31000000), '31.0 MB/s');
      expect(ru.speed(31000000), '31,0 МБ/с');
      expect(sr.speed(31000000), '31,0 MB/s');
    });

    test('how long still: under a minute, in minutes rounded up, in hours '
        'and minutes', () {
      const s59 = Duration(seconds: 59);
      const m4 = Duration(minutes: 3, seconds: 10);
      const h1 = Duration(hours: 1, minutes: 19, seconds: 30);
      expect(en.timeLeft(s59), 'less than a minute left');
      expect(en.timeLeft(const Duration(seconds: 60)), 'about 1 min left');
      expect(en.timeLeft(m4), 'about 4 min left');
      expect(en.timeLeft(const Duration(minutes: 60)), 'about 1 h left');
      expect(en.timeLeft(h1), 'about 1 h 20 min left');
      expect(ru.timeLeft(s59), 'осталось меньше минуты');
      expect(ru.timeLeft(m4), 'осталось около 4 мин');
      expect(ru.timeLeft(h1), 'осталось около 1 ч 20 мин');
      expect(sr.timeLeft(s59), 'još manje od minuta');
      expect(sr.timeLeft(m4), 'još oko 4 min');
      expect(sr.timeLeft(h1), 'još oko 1 h 20 min');
    });

    test('the percent is never a hundred before all of it is through', () {
      expect(en.percent(4200000000, 10 * gb), '42%');
      expect(en.percent(gb - 1, gb), '99%');
      expect(en.percent(0, 0), '0%');
      expect(en.percent(5, 3), '100%');
    });
  });

  group('Activity words', () {
    test('how many sends wait, who has it, and who failed', () {
      expect(en.sendsWaiting(2), '2 sends waiting');
      expect(ru.sendsWaiting(12), 'Отправок в ожидании: 12');
      expect(sr.sendsWaiting(12), 'Slanja na čekanju: 12');
    });
  });

  group('a popup for a send or an arrival', () {
    test(
      'a review of the files to send: its headings and what it comes to',
      () {
        expect(en.reviewFiles, 'Review files');
        expect(ru.reviewFiles, 'Проверьте файлы');
        expect(sr.reviewFiles, 'Pregled fajlova');
        expect(en.perDevice, 'per device');
      },
    );

    test('the composer and the iPhone and iPad pages', () {
      expect(en.composeTo, 'To');
      expect(ru.composeTo, 'Кому');
      expect(sr.composeTo, 'Za');
      expect(en.message, 'Message');
      expect(ru.message, 'Сообщение');
      expect(sr.message, 'Poruka');
      expect(en.preparingTitle, 'Preparing files');
      expect(ru.preparingTitle, 'Подготовка файлов');
      expect(sr.preparingTitle, 'Priprema fajlova');
    });

    test('its buttons', () {
      expect(en.stopSending, 'Stop sending');
      expect(ru.stopSending, 'Остановить');
      expect(sr.stopSending, 'Zaustavi slanje');
      expect(en.stopReceiving, 'Stop receiving');
      expect(ru.stopReceiving, 'Остановить');
      expect(sr.stopReceiving, 'Zaustavi prijem');
      expect(en.leaveOut('photo.jpg'), 'Don’t send photo.jpg');
      expect(ru.leaveOut('photo.jpg'), 'Не отправлять photo.jpg');
      expect(sr.leaveOut('photo.jpg'), 'Ne šalji photo.jpg');
    });

    test('how one file stands', () {
      expect(en.fileSent, 'Sent');
      expect(en.fileSaved, 'Saved');
      expect(en.fileNotSent, 'Not sent');
      expect(ru.fileSent, 'Отправлен');
      expect(ru.fileSaved, 'Сохранён');
      expect(ru.fileNotSent, 'Не отправлен');
      expect(sr.fileSent, 'Poslat');
      expect(sr.fileSaved, 'Sačuvan');
      expect(sr.fileNotSent, 'Nije poslat');
    });

    test('how far one file is: the percentage, what is through, and the '
        'time once it can be told', () {
      const mb = 1000 * 1000;
      expect(
        en.fileProgress(done: 2100000, total: 3800000),
        '55% · 2.1 MB of 3.8 MB',
      );
      expect(
        en.fileProgress(
          done: 4 * mb,
          total: 40 * mb,
          left: const Duration(minutes: 1),
        ),
        '10% · 4.0 MB of 40.0 MB · about 1 min left',
      );
      expect(
        ru.fileProgress(done: 4 * mb, total: 40 * mb),
        '10% · ${ru.progressOf(4 * mb, 40 * mb)}',
      );
      expect(
        sr.fileProgress(
          done: 4 * mb,
          total: 40 * mb,
          left: const Duration(seconds: 70),
        ),
        '10% · ${sr.progressOf(4 * mb, 40 * mb)} · '
        '${sr.timeLeft(const Duration(seconds: 70))}',
      );
    });

    test('a file is not at a hundred before all of it is through, and at '
        'nought before anything is', () {
      const mb = 1000 * 1000;
      expect(
        en.fileProgress(done: 40 * mb - 1, total: 40 * mb),
        startsWith('99% · '),
      );
      expect(
        en.fileProgress(done: 40 * mb, total: 40 * mb),
        startsWith('100% · '),
      );
      expect(en.fileProgress(done: 0, total: 40 * mb), startsWith('0% · '));
      // A file of no bytes has nothing to divide by.
      expect(en.fileProgress(done: 0, total: 0), startsWith('0% · '));
    });

    test('a send that stands behind another one', () {
      expect(en.afterTransfer, 'Starts when the transfer under way is over.');
      expect(ru.afterTransfer, 'Начнётся, когда закончится текущая передача.');
      expect(sr.afterTransfer, 'Počinje kad se završi prenos koji je u toku.');
    });

    test('what an arrival and a text say of themselves', () {
      expect(en.filesSaved, 'Files saved');
      expect(en.receivingStopped, 'Receiving stopped');
      expect(en.receivingInterrupted, 'Receiving interrupted');
      expect(en.fromHeading, 'From');
      expect(en.receivedKept, 'Completed files stay in your receiving folder.');
      expect(en.savedCount(3, 3), '3 of 3 saved');
      expect(en.savedCount(1, 3), '1 of 3 saved');
      expect(ru.filesSaved, 'Файлы сохранены');
      expect(ru.savedCount(1, 3), 'Сохранено 1 из 3');
      expect(sr.filesSaved, 'Fajlovi su sačuvani');
      expect(sr.savedCount(1, 3), 'Sačuvano 1 od 3');
    });
  });

  test('when a search finds no device every language says what to do in '
      'one short line (Add a device is a link under it), and no word of a '
      'code is left', () {
    expect(en.noDevicesHelp, 'Open File Syncer on the same Wi-Fi.');
    expect(ru.noDevicesHelp, 'Откройте File Syncer в той же сети Wi-Fi.');
    expect(sr.noDevicesHelp, 'Otvorite File Syncer na istoj Wi-Fi mreži.');
    expect(en.addDevice, 'Add another device');
    expect(ru.addDevice, 'Добавить ещё устройство');
    expect(sr.addDevice, 'Dodaj još jedan uređaj');
    for (final s in [en, ru, sr]) {
      for (final words in [s.noDevicesHelp, s.notFound('X'), s.notFoundCheck]) {
        for (final code in ['code', 'код', 'kod']) {
          expect(words, isNot(contains(code)), reason: '${s.lang} $words');
        }
      }
    }
  });

  test('in the lines that wrap on a phone Wi-Fi is not cut at its hyphen', () {
    for (final s in [en, ru, sr]) {
      for (final line in [
        s.alreadyAddedHelp,
        s.circleSetupText,
        s.linkHandOver,
        for (final (_, sub) in s.syncSteps) sub,
      ]) {
        expect(line, isNot(contains('Wi-Fi')), reason: s.lang.code);
      }
      expect(s.alreadyAddedHelp, contains('Wi\u2011Fi'));
    }
  });

  test('why the cards of What to send are off', () {
    expect(en.cardsChoose, 'Select a device first.');
    expect(ru.cardsChoose, 'Сначала выберите устройство.');
    expect(sr.cardsChoose, 'Prvo izaberite uređaj.');
    expect(en.cardsBusy, 'You can send more when this send ends.');
    expect(ru.cardsBusy, 'Отправить ещё можно после этой отправки.');
    expect(sr.cardsBusy, 'Još možete poslati posle ovog slanja.');
  });

  group('the first start, adding a device, joining, resetting', () {
    test('in English, as the design has them', () {
      expect(en.codeSetupTitle, 'Connect your devices');
      expect(
        en.circleSetupText,
        'Install File Syncer on each of your devices and use the same '
        'Wi\u2011Fi. You connect them once, with six digits.',
      );
      expect(en.firstDevice, 'Set up my first device');
      expect(en.firstDeviceHint, 'Choose this on one device only: your first.');
      expect(en.joinMine, 'Join my devices');
      expect(
        en.joinMineHint,
        'File Syncer is already on another device? Enter its code here.',
      );
      expect(en.addDevice, 'Add another device');
      expect(
        en.addingText,
        'On the new device, choose "Join my devices". Enter this code '
        'there.',
      );
      expect(
        en.addingOpenFor(const Duration(minutes: 4, seconds: 52)),
        'Expires in 4:52',
      );
      expect(en.addingOpenFor(const Duration(seconds: 9)), 'Expires in 0:09');
      expect(en.addingOpenFor(const Duration(minutes: 5)), 'Expires in 5:00');
      expect(
        en.addingKeepOpen,
        'Keep this screen open and use the same Wi-Fi on both devices.',
      );
      expect(en.addingWaiting, 'Waiting for the new device…');
      expect(en.addedName('Pixel 8'), 'Added: Pixel 8');
      expect(
        (en.connectedTitle, en.expiredTitle, en.tooManyTitle),
        ('Connected', 'Code expired', 'Too many attempts'),
      );
      expect(en.showNewCode, 'Show a new code');
      expect(
        en.addingExpired,
        'The five minutes are up. Start again with a fresh code.',
      );
      expect(
        en.joinText,
        'On a device you already use, open Settings → Devices → Add '
        'another device. It will show six digits.',
      );
      expect(en.sixDigitCode, 'Enter that code here');
      expect(en.joinButton, 'Join devices');
      expect(en.joinIncomplete, 'Enter all six digits.');
      expect(en.joinLooking, 'Looking for your other device…');
      expect(en.joinNoMatch, 'That code didn’t match. Check the other screen.');
      expect(en.joinFailed, "Couldn't add this device. Try again.");
      expect(
        en.joinLeaves,
        'Joining will disconnect this device from your current devices.',
      );
      expect(en.outdatedHint, 'update File Syncer there');
      expect(en.recoveryTitle, 'Encryption & recovery');
      expect(en.lostDevice, 'Lost a device?');
      expect(en.resetEncryption, 'Reset encryption');
      expect(en.resetTitle, 'Reset encryption?');
      expect(
        en.resetWarning,
        'This device will get a new key. Active sends will stop. You’ll need '
        'to add each of your other devices again.',
      );
      expect(en.newKeyTitle, 'New key created');
      expect(en.newKeyText, 'Add your other devices again, one at a time.');
    });

    test('the first start says in every language that one device only is '
        'the first, and that the others join it with a code', () {
      expect(
        ru.circleSetupText,
        'Установите File Syncer на каждое своё устройство и подключите их '
        'к одной сети Wi\u2011Fi. Соединить их нужно один раз, шестью цифрами.',
      );
      expect(
        sr.circleSetupText,
        'Instalirajte File Syncer na svaki svoj uređaj i koristite isti '
        'Wi\u2011Fi. Povezujete ih jednom, pomoću šest cifara.',
      );
      expect(
        ru.firstDeviceHint,
        'Выберите это только на одном устройстве: на первом.',
      );
      expect(
        sr.firstDeviceHint,
        'Izaberite ovo samo na jednom uređaju: na prvom.',
      );
      expect(
        ru.joinMineHint,
        'File Syncer уже есть на другом устройстве? Введите его код здесь.',
      );
      expect(
        sr.joinMineHint,
        'File Syncer je već na drugom uređaju? Unesite njegov kod ovde.',
      );
    });

    test('the settings, as the design has them', () {
      expect(
        (en.tabSetup, en.tabReceiving, en.tabApp),
        ('Devices', 'Receiving', 'App'),
      );
      expect(en.rename, 'Rename');
      expect(en.renameTitle, 'Rename this device');
      expect(en.nameHint, 'This is the name your other devices see.');
      expect(en.nameBlank, 'Enter a name first.');
      expect(en.addDeviceHint, 'Show a code here. Type it on the new device.');
      expect(
        en.joinMineCard,
        'Get a code from your other device. Enter it here.',
      );
      expect(en.missingDevice, 'Missing a device?');
      expect(en.missingDeviceText, 'Check both devices on the same Wi-Fi.');
      expect(en.backgroundGroup, 'Background');
      expect(en.openInFiles, 'Open in Files');
      expect(en.checkPictures, 'Do the pictures match?');
      expect(en.checkReady, 'This device is ready');
      expect(en.reportTitle, 'Copy connection report?');
      expect(
        en.reportNote,
        'The report includes device names, local addresses and recent '
        'connection events. It excludes codes, keys, file names and sent '
        'text.',
      );
    });

    test('a sentence that sends the user to a button names it as the '
        'button is named, in every language', () {
      for (final s in [en, ru, sr]) {
        expect(s.addingText, contains(s.joinMine), reason: '${s.lang}');
        expect(s.joinText, contains(s.settings), reason: '${s.lang}');
        expect(s.joinText, contains(s.tabSetup), reason: '${s.lang}');
        expect(s.joinText, contains(s.addDevice), reason: '${s.lang}');
        expect(s.joinNobody, contains(s.addDevice), reason: '${s.lang}');
      }
    });

    // The names that 2.1.x had for these buttons and sections: each
    // action has one name now, and no text says an old one.
    test('no text in any language still says an old name of a button or '
        'of a section of the settings', () {
      const old = {
        Lang.en: [
          'This is my first device',
          'Join other devices',
          'Add a device',
          'Start over',
          'new key"',
          'Device name"',
          '"Change"',
          '"General"',
          '"Updates"',
          '"Other devices"',
          'Do nothing',
        ],
        Lang.ru: [
          'Это моё первое устройство',
          'Присоединиться к другим устройствам',
          'Добавить устройство',
          'Начать заново с новым ключом',
          '«Другие устройства»',
          '«Основные»',
          '«Обновления»',
          'Ничего не делать',
        ],
        Lang.sr: [
          'Ovo je moj prvi uređaj',
          'Pridruži se drugim uređajima',
          'Dodaj uređaj',
          'Počni ispočetka',
          '„Drugi uređaji“',
          '„Opšte“',
          '„Ažuriranja“',
          'Ne radi ništa',
        ],
      };
      for (final lang in Lang.values) {
        for (final (windows, apple) in [
          (false, null),
          (true, null),
          (false, 'iPhone'),
          (false, 'iPad'),
        ]) {
          final all = phrases(stringsOf(lang, windows: windows, apple: apple));
          for (final MapEntry(:key, :value) in all.entries) {
            for (final name in old[lang]!) {
              expect(
                value,
                isNot(contains(name)),
                reason: '$lang $key still says "$name"',
              );
            }
          }
        }
      }
      // And the buttons themselves, word for word.
      expect(en.firstDevice, isNot('This is my first device'));
      expect(en.joinMine, isNot('Join other devices'));
      expect(en.addDevice, isNot('Add a device'));
      expect(en.rename, isNot('Change'));
    });
  });
  group('one thing has one name (the critique of 2026-12-24)', () {
    test('the first section of the settings is Devices in every language, '
        'and the sentences that send the user there say so', () {
      expect(
        (en.tabSetup, ru.tabSetup, sr.tabSetup),
        ('Devices', 'Устройства', 'Uređaji'),
      );
      expect(
        en.joinText,
        'On a device you already use, open Settings → Devices → Add '
        'another device. It will show six digits.',
      );
      expect(
        en.syncIncomingEmptyText,
        'Set it up on the device that has the folder: Settings, Devices, '
        'Auto-sync folders.',
      );
    });

    test('the page a user sends from is Home, also on the way back from '
        'Activity', () {
      expect(
        (en.activityBackWord, ru.activityBackWord, sr.activityBackWord),
        ('Home', 'Главная', 'Početna'),
      );
      for (final s in [en, ru, sr]) {
        expect(s.backToSend, s.backToHome, reason: '${s.lang}');
      }
    });

    test('Home with no device says that none is added yet, how one is, '
        'and what to do when one was', () {
      expect(
        (en.noDevicesYet, ru.noDevicesYet, sr.noDevicesYet),
        ('No devices yet', 'Пока нет устройств', 'Još nema uređaja'),
      );
      expect(
        en.noDevicesYetHelp,
        'Add your other device here. It takes six digits, once.',
      );
      expect(
        ru.noDevicesYetHelp,
        'Добавьте здесь своё второе устройство. Шесть цифр вводятся один раз.',
      );
      expect(
        sr.noDevicesYetHelp,
        'Dodajte ovde svoj drugi uređaj. Šest cifara se unosi jednom.',
      );
      expect(
        en.alreadyAddedHelp,
        'Already added? Open File Syncer on it, on the same Wi\u2011Fi.',
      );
      expect(
        ru.alreadyAddedHelp,
        'Уже добавили? Откройте на нём File Syncer в той же сети Wi\u2011Fi.',
      );
      expect(
        sr.alreadyAddedHelp,
        'Već ste ga dodali? Otvorite File Syncer na njemu, na istoj Wi\u2011Fi '
        'mreži.',
      );
    });

    test('the line of Home that opens Auto-sync folders', () {
      expect(
        (en.syncHomeSetUp, ru.syncHomeSetUp, sr.syncHomeSetUp),
        (
          'Set up auto-sync',
          'Настроить автокопирование',
          'Podesite automatsko kopiranje',
        ),
      );
      expect(en.syncHomeLine('2 folders'), 'Auto-sync: 2 folders');
      expect(ru.syncHomeLine('2 папки'), 'Автокопирование: 2 папки');
      expect(sr.syncHomeLine('2 fascikle'), 'Automatsko kopiranje: 2 fascikle');
    });

    test('"Needs attention" is one phrase in each language', () {
      for (final s in [en, ru, sr]) {
        expect(s.syncNeedsAttention, s.needsAttention, reason: '${s.lang}');
      }
      expect(ru.needsAttention, 'Нужно внимание');
      expect(sr.needsAttention, 'Traži pažnju');
    });

    test('the guide connects devices with the words of the first start', () {
      for (final s in [en, ru, sr]) {
        expect(s.helpConnectTitle, s.codeSetupTitle, reason: '${s.lang}');
      }
    });

    test('the guide says where each of the two buttons is: the settings of '
        'the first device, the first screen of the new one', () {
      expect(
        en.helpConnectText,
        'Use the same Wi-Fi. On the first device, open Settings → Devices → '
        'Add another device. On the new one, choose Join my devices on its '
        'first screen.',
      );
      expect(
        ru.helpConnectText,
        'Подключите оба устройства к одной сети Wi-Fi. На первом откройте '
        '«Настройки» → «Устройства» → «Добавить ещё устройство». На новом '
        'выберите «Присоединиться к моим устройствам» на первом экране.',
      );
      expect(
        sr.helpConnectText,
        'Povežite oba uređaja na isti Wi-Fi. Na prvom otvorite Podešavanja '
        '→ Uređaji → Dodaj još jedan uređaj. Na novom izaberite „Pridruži se '
        'mojim uređajima“ na prvom ekranu.',
      );
    });

    test('a computer is a computer, also a Mac', () {
      expect(en.typeName(DeviceType.pc), 'Computer');
      expect(ru.typeName(DeviceType.pc), 'Компьютер');
      expect(sr.typeName(DeviceType.pc), 'Računar');
    });

    test('in Russian the button that stops a transfer is one word: the '
        'page over it says which', () {
      expect(ru.stopSending, 'Остановить');
      expect(ru.stopReceiving, 'Остановить');
    });
  });
}

/// Every phrase of [s], with sample values put in.
Map<String, String> phrases(Strings s) => {
  'foldersCount': s.foldersCount(2),
  'includesSubfolders': s.includesSubfolders,
  'foldersAndFiles': s.foldersAndFiles,
  'day': s.day(DateTime(2026, 12, 9)),
  'sortBy': s.sortBy,
  for (final by in ReviewSort.values) 'sort ${by.name}': s.sortChoice(by),
  for (final by in ReviewSort.values)
    for (final reversed in [false, true])
      'sorted ${by.name} $reversed': s.sortedAs(ReviewOrder(by, reversed)),
  'deviceType': s.deviceType,
  'typePhone': s.typePhone,
  'typeTablet': s.typeTablet,
  'typePc': s.typePc,
  'typeUnknown': s.typeUnknown,
  'deviceTypeText': s.deviceTypeText('Pixel 8'),
  'onOtherDevices': s.onOtherDevices,
  'onlineCount': s.onlineCount(4),
  'offlineCount': s.offlineCount(2),
  'seenTile': s.seenTile(
    const SeenAgo(SeenUnit.hours, count: 2),
    now: DateTime(2026, 12, 14),
  ),
  'watchTutorial': s.watchTutorial,
  'checkConnection': s.checkConnection,
  'checkAgain': s.checkAgain,
  'checkLooking': s.checkLooking,
  'checkVpnOn': s.checkVpnOn,
  'checkVpnSeemsOn': s.checkVpnSeemsOn,
  'checkVpnContinue': s.checkVpnContinue,
  'checkVpnOff': s.checkVpnOff,
  'checkHasAddress': s.checkHasAddress,
  'checkNoAddress': s.checkNoAddress,
  'checkNoAddressHelp': s.checkNoAddressHelp,
  'checkSetUp': s.checkSetUp,
  'checkNotSetUp': s.checkNotSetUp,
  'checkNotSetUpHelp': s.checkNotSetUpHelp,
  'checkNotListening': s.checkNotListening,
  'checkNotListeningHelp': s.checkNotListeningHelp,
  'checkHears': s.checkHears,
  'checkHearsNone': s.checkHearsNone,
  'checkHearsNoneHelp': s.checkHearsNoneHelp,
  'checkHearsNoneApple': s.checkHearsNoneApple,
  'checkHearsNoneWindows': s.checkHearsNoneWindows,
  'checkStillListening': s.checkStillListening,
  'checkPictures': s.checkPictures,
  'checkPicturesHelp': s.checkPicturesHelp,
  'checkMatch': s.checkMatch,
  'checkDiffer': s.checkDiffer,
  'checkMatched': s.checkMatched,
  'checkMatchedMore': s.checkMatchedMore,
  'checkDiffered': s.checkDiffered,
  'checkCauseNetworks': s.checkCauseNetworks,
  'checkCauseIsolation': s.checkCauseIsolation,
  'checkCauseFirewall': s.checkCauseFirewall,
  'checkCauseAsleep': s.checkCauseAsleep,
  'checkOnNetwork': s.checkOnNetwork,
  'checkNobody': s.checkNobody,
  'checkYours': s.checkYours,
  'checkNotAdded': s.checkNotAdded,
  'checkKindNotSetUp': s.checkKindNotSetUp,
  'checkVersion1': s.checkVersion1,
  'copyReport': s.copyReport,
  'reportNote': s.reportNote,
  'reportCopied': s.reportCopied,
  'fruitApple': s.fruitApple,
  'fruitBanana': s.fruitBanana,
  'fruitGrapes': s.fruitGrapes,
  'fruitOrange': s.fruitOrange,
  'fruitLemon': s.fruitLemon,
  'fruitWatermelon': s.fruitWatermelon,
  'fruitStrawberry': s.fruitStrawberry,
  'fruitCherries': s.fruitCherries,
  'fruitPineapple': s.fruitPineapple,
  'fruitKiwi': s.fruitKiwi,
  'fruitPear': s.fruitPear,
  'fruitPeach': s.fruitPeach,
  'tutorialTitle': s.tutorialTitle,
  'tutorialSteps': s.tutorialSteps,
  'tutorialSoundOn': s.tutorialSoundOn,
  'tutorialSoundOff': s.tutorialSoundOff,
  'tutorialCaptionsOn': s.tutorialCaptionsOn,
  'tutorialCaptionsOff': s.tutorialCaptionsOff,
  'tutorialPosition': s.tutorialPosition,
  'tutorialFailed': s.tutorialFailed,
  'play': s.play,
  'pause': s.pause,
  'cantSave': s.cantSave,
  'computerNotFindable': s.computerNotFindable,
  'phoneNotFindable': s.phoneNotFindable,
  'notificationsOff': s.notificationsOff,
  'nothingToSend': s.nothingToSend,
  'textSent': s.textSent('X'),
  'textNotSent': s.textNotSent,
  'textTooLong': s.textTooLong,
  'wentWrong': s.wentWrong,
  'chooseDeviceFirst': s.chooseDeviceFirst,
  'sendTo': s.sendTo,
  'noDevices': s.noDevices,
  'cancel': s.cancel,
  'sendFiles': s.sendFiles,
  'sendFolder': s.sendFolder,
  'folderKind': s.folderKind,
  'appearance': s.appearance,
  'appearanceSystem': s.appearanceSystem,
  'appearanceLight': s.appearanceLight,
  'appearanceDark': s.appearanceDark,
  'appearanceSystemNote': s.appearanceSystemNote,
  'appearanceLightNote': s.appearanceLightNote,
  'appearanceDarkNote': s.appearanceDarkNote,
  'switchToDark': s.switchToDark,
  'switchToLight': s.switchToLight,
  'sendMedia': s.sendMedia,
  'sendFolderMessage': s.sendFolderMessage,
  'sendTextButton': s.sendTextButton,
  'sendTextTitle': s.sendTextTitle,
  'deviceName': s.deviceName,
  'whenFilesArrive': s.whenFilesArrive,
  'saveAutomatically': s.saveAutomatically,
  'askMeFirst': s.askMeFirst,
  'language': s.language,
  'systemDefault': s.systemDefault,
  'save': s.save,
  'decline': s.decline,
  'copy': s.copy,
  'saveAsFile': s.saveAsFile,
  'close': s.close,
  'saveTo': s.saveTo,
  'showInFinder': s.showInFinder,
  'afterSaved': s.afterSaved,
  'justNotify': s.justNotify,
  'showThemInFinder': s.showThemInFinder,
  'startAtLogin': s.startAtLogin,
  'menuOpen': s.menuOpen,
  'menuShowFolder': s.menuShowFolder,
  'menuSettings': s.menuSettings,
  'menuQuit': s.menuQuit,
  'chooseFolderPrompt': s.chooseFolderPrompt,
  'chooseFolderMessage': s.chooseFolderMessage,
  'chooseFilesPrompt': s.chooseFilesPrompt,
  'chooseFilesMessage': s.chooseFilesMessage,
  'settings': s.settings,
  'backToHome': s.backToHome,
  'needsAccess': s.needsAccess('Download/File Syncer'),
  'folderUnusableTitle': s.folderUnusableTitle,
  'folderUnusableText': s.folderUnusableText,
  'allowAccess': s.allowAccess,
  'phoneNote': s.phoneNote,
  'phoneNoteBackground': s.phoneNoteBackground,
  'receiveInBackground': s.receiveInBackground,
  'listeningText': s.listeningText,
  'tapToOpen': s.tapToOpen,
  'noticesOff': s.noticesOff,
  'channelListening': s.channelListening,
  'channelEvents': s.channelEvents,
  'size': s.size(4200000),
  'files': s.files(3),
  'ask': s.ask('X', 3, 4200000),
  'receivedTitle': s.receivedTitle('X', 3),
  'textTitle': s.textTitle('X'),
  'textSavedTitle': s.textSavedTitle('X'),
  'inFolder': s.inFolder('F'),
  'portBusy': s.portBusy(8765),
  'textFileName': s.textFileName(DateTime(2026, 11, 29, 15)),
  'notFound': s.notFound('X'),
  'notFoundVpn': s.notFoundVpn('X'),
  'declined': s.declined('X'),
  'noAnswer': s.noAnswer('X'),
  'cantSaveThere': s.cantSaveThere('X'),
  'busy': s.busy('X'),
  'sent': s.sent(3, 'X'),
  'sentFailed': s.sentFailed(3, 1),
  'stopped': s.stopped(3, 5),
  'stopSending': s.stopSending,
  'sendingTitle': s.sendingTitle,
  'receivingTitle': s.receivingTitle,
  'timedOut': s.timedOut,
  'deviceCount': s.deviceCount(2),
  'sendingPercent': s.sendingPercent('28%'),
  'needsApproval': s.needsApproval,
  'notSentCount': s.notSentCount(2),
  'toDevice': s.toDevice('X'),
  'deliveredTo': s.deliveredTo('X'),
  'openAppOn': s.openAppOn('X'),
  'busyNow': s.busyNow('X'),
  'sameWifiVpn': s.sameWifiVpn,
  'needsToAcceptFiles': s.needsToAcceptFiles('X'),
  'startsAfterCurrent': s.startsAfterCurrent,
  'didNotReturn': s.didNotReturn,
  'followCurrent': s.followCurrent,
  'timeLeftLine': s.timeLeftLine(const Duration(minutes: 4)),
  'textKept': s.textKept,
  'sendingNowCount': s.sendingNowCount(3),
  'receivingNowCount': s.receivingNowCount(3),
  'upNextCount': s.upNextCount(2),
  'sentGroup': s.sentGroup(1),
  'notSentGroup': s.notSentGroup(1),
  'savedGroup': s.savedGroup(1),
  'notReceivedGroup': s.notReceivedGroup(1),
  'goTo': s.goTo('X'),
  'largeAlone': s.largeAlone,
  'fileNotSaved': s.fileNotSaved,
  'stopSendingTitle': s.stopSendingTitle,
  'stopSendingText': s.stopSendingText,
  'stopSendingTextOfText': s.stopSendingTextOfText,
  'keepSending': s.keepSending,
  'stopReceivingTitle': s.stopReceivingTitle,
  'stopReceivingText': s.stopReceivingText('X'),
  'keepReceiving': s.keepReceiving,
  'savedIn': s.savedIn('X'),
  'notSentNamed': s.notSentNamed('X'),
  'notSavedNamed': s.notSavedNamed('X'),
  'transfersTabs': s.transfersTabs,
  'stopReceiving': s.stopReceiving,
  'leaveOut': s.leaveOut('X'),
  'fileSent': s.fileSent,
  'fileSaved': s.fileSaved,
  'fileNotSent': s.fileNotSent,
  'afterTransfer': s.afterTransfer,
  'filesSaved': s.filesSaved,
  'receivingStopped': s.receivingStopped,
  'receivingInterrupted': s.receivingInterrupted,
  'fromHeading': s.fromHeading,
  'receivedKept': s.receivedKept,
  'receivedAgain': s.receivedAgain,
  'savedCount': s.savedCount(1, 3),
  'firstDevice': s.firstDevice,
  'circleSetupText': s.circleSetupText,
  'addDevice': s.addDevice,
  'addingText': s.addingText,
  'addingOpenFor': s.addingOpenFor(const Duration(minutes: 4, seconds: 52)),
  'addingWaiting': s.addingWaiting,
  'addedName': s.addedName('X'),
  'addingTooMany': s.addingTooMany,
  'addingExpired': s.addingExpired,
  'addingStrangers': s.addingStrangers,
  'joinText': s.joinText,
  'joinLooking': s.joinLooking,
  'joinNoMatch': s.joinNoMatch,
  'joinNobody': s.joinNobody,
  'joinFailed': s.joinFailed,
  'joinNewDigits': s.joinNewDigits,
  'joinMine': s.joinMine,
  'firstDeviceHint': s.firstDeviceHint,
  'joinMineHint': s.joinMineHint,
  'addingKeepOpen': s.addingKeepOpen,
  'connectedTitle': s.connectedTitle,
  'connectedText': s.connectedText,
  'expiredTitle': s.expiredTitle,
  'showNewCode': s.showNewCode,
  'tooManyTitle': s.tooManyTitle,
  'joinIncomplete': s.joinIncomplete,
  'joinLeaves': s.joinLeaves,
  'codeHere': s.codeHere,
  'codeOther': s.codeOther,
  'addDeviceHint': s.addDeviceHint,
  'joinMineCard': s.joinMineCard,
  'missingDevice': s.missingDevice,
  'missingDeviceText': s.missingDeviceText,
  'recoveryTitle': s.recoveryTitle,
  'recoveryText': s.recoveryText,
  'lostDevice': s.lostDevice,
  'lostDeviceText': s.lostDeviceText,
  'resetEncryption': s.resetEncryption,
  'resetTitle': s.resetTitle,
  'resetWarning': s.resetWarning,
  'newKeyTitle': s.newKeyTitle,
  'newKeyText': s.newKeyText,
  'rename': s.rename,
  'renameTitle': s.renameTitle,
  'nameBlank': s.nameBlank,
  'tabSetup': s.tabSetup,
  'tabReceiving': s.tabReceiving,
  'tabApp': s.tabApp,
  'settingsSections': s.settingsSections,
  'changeFolder': s.changeFolder,
  'backgroundGroup': s.backgroundGroup,
  'openInFiles': s.openInFiles,
  'startAtLoginFailed': s.startAtLoginFailed,
  'checkReady': s.checkReady,
  'checkNotReady': s.checkNotReady,
  'reportTitle': s.reportTitle,
  'joinButton': s.joinButton,
  'outdatedHint': s.outdatedHint,
  'stoppedNewKey': s.stoppedNewKey(1, 3),
  'noDevicesHelp': s.noDevicesHelp,
  'searchAgain': s.searchAgain,
  'selectedCount': s.selectedCount(2),
  'waitsForSelected': s.waitsForSelected,
  'sameNameId': s.sameNameId('A1B2'),
  'selectAll': s.selectAll,
  'names': s.names(['X', 'Y', 'Z']),
  'waitingForApproval': s.waitingForApproval,
  'sendingStopped': s.sendingStopped,
  'waitingForDevice': s.waitingForDevice,
  'waitingForBusy': s.waitingForBusy,
  'waitingTurn': s.waitingTurn,
  'sendingNow': s.sendingNow,
  'fileQueued': s.fileQueued,
  'textKind': s.textKind,
  'hide': s.hide,
  'meter': s.meter(
    done: 1000000,
    total: 3000000,
    speed: 500000,
    left: const Duration(minutes: 4),
  ),
  'deviceSent': s.deviceSent,
  'deviceLooking': s.deviceLooking,
  'deviceWaits': s.deviceWaits,
  'briefNotFound': s.briefNotFound,
  'briefDeclined': s.briefDeclined,
  'briefNoAnswer': s.briefNoAnswer,
  'briefCantSave': s.briefCantSave,
  'briefBusy': s.briefBusy,
  'briefStopped': s.briefStopped,
  'briefStoppedThere': s.briefStoppedThere,
  'briefNotSent': s.briefNotSent,
  'briefLost': s.briefLost,
  'briefPart': s.briefPart(2, 3),
  'werentFound': s.werentFound(['X']),
  'werentFoundSeveral': s.werentFound(['X', 'Y']),
  'notFoundCheck': s.notFoundCheck,
  'stoppedFor': s.stoppedFor('X'),
  'vpnMayHide': s.vpnMayHide,
  'fromDevice': s.fromDevice('X'),
  'textPlaceholder': s.textPlaceholder,
  'reviewFiles': s.reviewFiles,
  'perDevice': s.perDevice,
  'moreFiles': s.moreFiles(2),
  'composeTo': s.composeTo,
  'message': s.message,
  'preparingTitle': s.preparingTitle,
  'send': s.send,
  'receivedTextTitle': s.receivedTextTitle,
  'askTitle': s.askTitle,
  'thisPhone': s.thisPhone,
  'preparingFiles': s.preparingFiles,
  'filesFolder': s.filesFolder,
  'notRead': s.notRead(3),
  'notReadText': s.notReadText,
  'sharedReady': s.sharedReady(3),
  'sharedOneReady': s.sharedOneReady,
  'sharedTextReady': s.sharedTextReady,
  'sharedChoose': s.sharedChoose,
  'sharedBusy': s.sharedBusy,
  'sharedReview': s.sharedReview,
  'sharedNotReadText': s.sharedNotReadText,
  'thisComputer': s.thisComputer,
  'nameHint': s.nameHint,
  'sixDigitCode': s.sixDigitCode,
  'accessTitle': s.accessTitle,
  'codeSetupTitle': s.codeSetupTitle,
  'done': s.done,
  'stopAllWaiting': s.stopAllWaiting,
  'sendsWaiting': s.sendsWaiting(12),
  'showDetails': s.showDetails,
  'quitNote': s.quitNote,
  'cancelled': s.cancelled(2, 5),
  'cancelledNothing': s.cancelled(0, 5),
  'stoppedThere': s.stoppedThere('X', 2, 5),
  'restComing': s.restComing('X'),
  'restBusy': s.restBusy('X'),
  'restGone': s.restGone('X'),
  'restNoAnswer': s.restNoAnswer('X'),
  'progressOf': s.progressOf(4200000, 20000000000),
  'timeLeftShort': s.timeLeft(const Duration(seconds: 5)),
  'timeLeftMinutes': s.timeLeft(const Duration(minutes: 5)),
  'timeLeftHours': s.timeLeft(const Duration(hours: 2, minutes: 5)),
  'quitApp': s.quitApp,
  'version': s.version('1.2.0'),
  'updateToLatest': s.updateToLatest,
  'preferences': s.preferences,
  'checkingForUpdate': s.checkingForUpdate,
  'upToDate': s.upToDate,
  'cantCheckUpdate': s.cantCheckUpdate,
  'autoUpdate': s.autoUpdate,
  'updatingTitle': s.updatingTitle,
  'notUpdatedTitle': s.notUpdatedTitle,
  'updateOpensPage': s.updateOpensPage,
  'updateNow': s.updateNow,
  'updateAvailable': s.updateAvailable,
  'whatsNewIn': s.whatsNewIn('1.3.0'),
  'alsoIncludedIn': s.alsoIncludedIn('1.2.1'),
  'openDownloadPage': s.openDownloadPage,
  'later': s.later,
  'dismissUpdate': s.dismissUpdate,
  'readyToInstall': s.readyToInstall,
  'upToDateTitle': s.upToDateTitle,
  'versionInstalled': s.versionInstalled('1.3.0'),
  'resend': s.resend,
  'resendAllUnsent': s.resendAllUnsent,
  'resendOneTitle': s.resendOneTitle,
  'resendAllTitle': s.resendAllTitle,
  'resendText': s.resendText,
  'resendFileTo': s.resendFileTo('Beach.jpg', 'iPad'),
  'resendingTitle': s.resendingTitle,
  'resendingPercent': s.resendingPercent('40%'),
  'resendingTo': s.resendingTo('iPad'),
  'needsAttention': s.needsAttention,
  'resendLost': s.resendLost('Beach.jpg'),
  'resendLostCopy': s.resendLostCopy('Beach.jpg'),
  'mayLoseFolders': s.mayLoseFolders('iPad'),
  'updateWaiting': s.updateWaiting,
  'updateInstalling': s.updateInstalling,
  'updateFailed': s.updateFailed,
};

/// Phrases that may read the same in two languages.
const sameInAll = <String>{
  // A tablet is a tablet in Serbian.
  'typeTablet',
  // A banana is a banana in Serbian.
  'fruitBanana',
};
