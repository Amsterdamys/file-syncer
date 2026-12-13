import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';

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
      expect(s.ready, 'Ready to send and receive.');
      expect(s.noDevicesHelp, contains('Settings › Add a device'));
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
      expect(s.ready, 'Можно отправлять и принимать.');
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
      expect(s.ready, 'Spremno za slanje i prijem.');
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

    test('the sending page words, with the time left capitalised', () {
      const left = Duration(minutes: 10);
      expect(
        en.waitHelp('iPad', left),
        'Open File Syncer on iPad. Sending resumes when it answers. About 10 min left.',
      );
      expect(
        en.busyHelp('iPad', left),
        'Sending resumes when iPad finishes its current transfer. About 10 min left.',
      );
      expect(en.deliveredCount(1, 3), '1/3 delivered');
      expect(en.confirmedLabel, 'Confirmed files');
      expect(en.countOf(1, 3), '1 of 3');
      expect(ru.countOf(1, 3), '1 из 3');
      expect(ru.confirmedLabel, 'Подтверждённые файлы');
      expect(
        en.expiredHelp,
        'Open File Syncer on the device and start a new send.',
      );
      expect(ru.filesFor('iPad'), 'Файлы для iPad');
      expect(sr.countOf(1, 3), '1 od 3');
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
      expect(en.deviceWaits, 'Up next');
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

  test('the tutorial\'s words, as the owner reads them', () {
    expect(en.watchTutorial, 'Watch how it works · 1 min');
    expect(en.tutorialRow, 'How to use File Syncer (video)');
    expect(en.tutorialTitle, 'How to use File Syncer');
    expect(en.tutorialSteps, 'Steps');
    expect(en.tutorialFailed, 'This video can’t be played on this device.');
    expect(ru.tutorialSteps, 'Шаги');
    expect(sr.tutorialSteps, 'Koraci');
    for (final s in [en, ru, sr]) {
      // The app's name is the same everywhere, and the length is said.
      expect(s.tutorialTitle, contains('File Syncer'));
      expect(s.tutorialRow, startsWith(s.tutorialTitle));
      expect(s.watchTutorial, contains(' · 1 '));
      expect(s.tutorialSoundOn, isNot(s.tutorialSoundOff));
      expect(s.tutorialCaptionsOn, isNot(s.tutorialCaptionsOff));
    }
  });

  group('an update', () {
    test('in English', () {
      expect(en.version('1.2.0'), 'Version 1.2.0');
      expect(en.updates, 'Updates');
      expect(en.updateToLatest, 'Check for updates');
      expect(en.preferences, 'Preferences');
      expect(ru.preferences, 'Параметры');
      expect(sr.preferences, 'Opcije');
      expect(ru.updateToLatest, 'Проверить обновления');
      expect(sr.updateToLatest, 'Proveri ažuriranja');
      expect(en.checkingForUpdate, 'Checking…');
      expect(en.upToDate, 'You have the latest version');
      expect(en.cantCheckUpdate, 'Can’t check right now');
      expect(en.autoUpdate, 'Check for updates automatically');
      expect(en.updateTitle, 'Update File Syncer?');
      expect(en.updatingTitle, 'Updating File Syncer');
      expect(
        en.updateText('1.3.0', '1.2.0'),
        'Version 1.3.0 is available. You have 1.2.0.',
      );
      expect(en.updateOpensPage, 'The download page opens in your browser.');
      expect(en.updateNow, 'Update');
      expect(en.notNow, 'Not now');
      expect(en.download, 'Download');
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
        expect(s.updateText('1.3.0', '1.2.0'), contains('1.3.0'));
        expect(s.updateText('1.3.0', '1.2.0'), contains('1.2.0'));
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
      'Android shows a persistent notification while File Syncer is '
      'listening.',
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
      expect(s.justNotify, 'Do nothing');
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
      expect(r.justNotify, 'Ничего не делать');
      expect(r.quitApp, 'Выйти из File Syncer');
      final z = stringsOf(Lang.sr, windows: true);
      expect(z.thisComputer, 'Ovaj računar');
      expect(z.showInFinder, 'Prikaži u Exploreru');
      expect(z.justNotify, 'Ne radi ništa');
      expect(z.quitApp, 'Izađi iz aplikacije File Syncer');
    });

    test('the receiving folder and what closing the window does', () {
      for (final windows in [false, true]) {
        final en = stringsOf(Lang.en, windows: windows);
        final ru = stringsOf(Lang.ru, windows: windows);
        final sr = stringsOf(Lang.sr, windows: windows);
        expect(en.versionLabel, 'Version');
        expect(ru.versionLabel, 'Версия');
        expect(sr.versionLabel, 'Verzija');
        expect(en.receivingFolder, 'Receiving folder');
        expect(ru.receivingFolder, 'Папка для полученных файлов');
        expect(sr.receivingFolder, 'Prijemna fascikla');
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
      expect(en.photosAndVideos, 'Photos and videos');
      expect(en.fromFiles, 'Files');
      expect(en.preparingFiles, 'Getting your selection ready…');
      expect(en.filesFolder, 'Files app › File Syncer');
      expect(ru.photosAndVideos, 'Фото и видео');
      expect(ru.fromFiles, 'Файлы');
      expect(ru.preparingFiles, 'Готовим выбранные файлы…');
      expect(ru.filesFolder, 'Приложение «Файлы» › File Syncer');
      expect(sr.photosAndVideos, 'Fotografije i video');
      expect(sr.fromFiles, 'Fajlovi');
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
      expect(
        en.deliveredTo('Pixel 8 and iPad'),
        'Delivered — Pixel 8 and iPad',
      );
      expect(ru.deliveredTo('iPad'), 'Доставлено — iPad');
      expect(sr.deliveredTo('iPad'), 'Isporučeno — iPad');
      expect(en.failedDevice('iPad', en.briefLost), 'iPad — Connection lost');
    });
  });

  group('a popup for a send or an arrival', () {
    test(
      'a review of the files to send: its headings and what it comes to',
      () {
        expect(en.reviewFiles, 'Review files');
        expect(ru.reviewFiles, 'Проверьте файлы');
        expect(sr.reviewFiles, 'Pregled fajlova');
        expect(en.recipientHeading, 'Recipient');
        expect(en.recipientsHeading, 'Recipients');
        expect(en.filesHeading, 'Files');
        expect(ru.recipientHeading, 'Получатель');
        expect(ru.recipientsHeading, 'Получатели');
        expect(ru.filesHeading, 'Файлы');
        expect(sr.recipientHeading, 'Primalac');
        expect(sr.recipientsHeading, 'Primaoci');
        expect(sr.filesHeading, 'Fajlovi');
        expect(en.perDevice, 'per device');
        expect(
          en.batchMeta(3, 50200000, perDevice: true),
          '3 files · 50.2 MB per device',
        );
        expect(en.batchMeta(1, 2400000, perDevice: false), '1 file · 2.4 MB');
        expect(
          ru.batchMeta(3, 50200000, perDevice: true),
          '3 файла · 50,2 МБ на устройство',
        );
        expect(
          sr.batchMeta(5, 5000000, perDevice: true),
          '5 fajlova · 5,0 MB po uređaju',
        );
      },
    );

    test('the composer and the iPhone and iPad pages', () {
      expect(en.composeTo, 'To');
      expect(ru.composeTo, 'Кому');
      expect(sr.composeTo, 'Za');
      expect(en.message, 'Message');
      expect(ru.message, 'Сообщение');
      expect(sr.message, 'Poruka');
      expect(en.chooseFiles, 'Choose files');
      expect(ru.chooseFiles, 'Выберите файлы');
      expect(sr.chooseFiles, 'Izaberite fajlove');
      expect(en.preparingTitle, 'Preparing files');
      expect(ru.preparingTitle, 'Подготовка файлов');
      expect(sr.preparingTitle, 'Priprema fajlova');
    });

    test('its buttons', () {
      expect(en.stopSending, 'Stop sending');
      expect(ru.stopSending, 'Остановить отправку');
      expect(sr.stopSending, 'Zaustavi slanje');
      expect(en.stopReceiving, 'Stop receiving');
      expect(ru.stopReceiving, 'Остановить получение');
      expect(sr.stopReceiving, 'Zaustavi prijem');
      expect(en.leaveOut('photo.jpg'), 'Don’t send photo.jpg');
      expect(ru.leaveOut('photo.jpg'), 'Не отправлять photo.jpg');
      expect(sr.leaveOut('photo.jpg'), 'Ne šalji photo.jpg');
    });

    test('how one file stands', () {
      expect(en.fileSent, 'Sent');
      expect(en.fileSaved, 'Saved');
      expect(en.fileNotSent, 'Not sent');
      expect(en.fileFailed, 'Could not be sent');
      expect(en.fileNotReceived, 'Not received');
      expect(ru.fileSent, 'Отправлен');
      expect(ru.fileSaved, 'Сохранён');
      expect(ru.fileNotSent, 'Не отправлен');
      expect(ru.fileFailed, 'Не удалось отправить');
      expect(ru.fileNotReceived, 'Не получен');
      expect(sr.fileSent, 'Poslat');
      expect(sr.fileSaved, 'Sačuvan');
      expect(sr.fileNotSent, 'Nije poslat');
      expect(sr.fileFailed, 'Slanje nije uspelo');
      expect(sr.fileNotReceived, 'Nije primljen');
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
      expect(en.receivingFiles, 'Receiving files');
      expect(en.filesSaved, 'Files saved');
      expect(en.receivingStopped, 'Receiving stopped');
      expect(en.receivingInterrupted, 'Receiving interrupted');
      expect(en.fromHeading, 'From');
      expect(en.saveToHeading, 'Save to');
      expect(en.savingNow, 'Saving');
      expect(en.receivedKept, 'Completed files stay in your receiving folder.');
      expect(en.textCopied, 'Text copied');
      expect(en.textSavedToFolder, 'Text saved to receiving folder');
      expect(ru.textSavedToFolder, 'Текст сохранён в папке получения');
      expect(sr.textSavedToFolder, 'Tekst je sačuvan u prijemnoj fascikli');
      expect(en.textSavedTo('Downloads'), 'Text saved to Downloads');
      expect(en.savedCount(3, 3), '3 of 3 saved');
      expect(en.savedCount(1, 3), '1 of 3 saved');
      expect(ru.receivingFiles, 'Получение файлов');
      expect(ru.filesSaved, 'Файлы сохранены');
      expect(ru.textSavedTo('Загрузки'), 'Текст сохранён в Загрузки');
      expect(ru.savedCount(1, 3), 'Сохранено 1 из 3');
      expect(sr.receivingFiles, 'Prijem fajlova');
      expect(sr.filesSaved, 'Fajlovi su sačuvani');
      expect(sr.textSavedTo('Preuzimanja'), 'Tekst je sačuvan u Preuzimanja');
      expect(sr.savedCount(1, 3), 'Sačuvano 1 od 3');
    });
  });

  test('every language says where a device is added when a search finds '
      'none, and no word of a code is left', () {
    expect(en.noDevicesHelp, contains('Add a device'));
    expect(ru.noDevicesHelp, contains('Добавить устройство'));
    expect(sr.noDevicesHelp, contains('Dodaj uređaj'));
    for (final s in [en, ru, sr]) {
      for (final words in [s.noDevicesHelp, s.notFound('X'), s.notFoundCheck]) {
        for (final code in ['code', 'код', 'kod']) {
          expect(words, isNot(contains(code)), reason: '${s.lang} $words');
        }
      }
    }
  });

  group('adding a device, joining, starting over', () {
    test('in English, as the owner reads them', () {
      expect(en.codeSetupTitle, 'Connect your devices');
      expect(en.firstDevice, 'This is my first device');
      expect(en.addToMine, 'Join other devices');
      expect(
        en.circleSetupText,
        'Your devices share a key that only they know. Start on your first '
        'device, then add the others from it.',
      );
      expect(en.addDevice, 'Add a device');
      expect(
        en.addingText,
        'On the new device, choose "Join other devices" and type:',
      );
      expect(
        en.addingAlready,
        'It is on the first screen of a new device, and in the settings '
        'of one that is already set up (on a computer: "Other devices" › '
        '"Join").',
      );
      expect(
        en.addingOpenFor(const Duration(minutes: 4, seconds: 52)),
        'These digits work for 4:52',
      );
      expect(
        en.addingOpenFor(const Duration(seconds: 9)),
        'These digits work for 0:09',
      );
      expect(
        en.addingOpenFor(const Duration(minutes: 5)),
        'These digits work for 5:00',
      );
      expect(en.addingWaiting, 'Waiting for the new device…');
      expect(en.addedName('Pixel 8'), 'Added: Pixel 8');
      expect(
        en.addingTooMany,
        'Three wrong tries. Open "Add a device" again for new digits.',
      );
      expect(
        en.addingExpired,
        'Closed after five minutes. Open "Add a device" again for new digits.',
      );
      expect(
        en.joinText,
        'Type the six digits that "Add a device" shows on one of your '
        'devices. The digits work for five minutes.',
      );
      expect(en.joinLooking, 'Looking for your other device…');
      expect(
        en.joinNoMatch,
        "The code didn't match. Check the six digits on your other device.",
      );
      expect(
        en.joinNobody,
        'No device is adding right now. Open "Add a device" on one of your '
        'devices.',
      );
      expect(en.joinFailed, "Couldn't add this device. Try again.");
      expect(
        en.leaveWarning(2),
        'This device will leave its 2 devices and join the new ones.',
      );
      expect(
        en.leaveWarning(1),
        'This device will leave its 1 device and join the new ones.',
      );
      expect(en.joinOther, 'Join other devices');
      expect(en.startOver, 'Start over with a new key');
      expect(
        en.startOverWarning,
        'Every other device will have to be added again.',
      );
      expect(en.outdatedHint, 'update File Syncer there');
      expect(
        (en.yourDevices, en.otherDevices, en.keyLabel),
        ('Your devices', 'Other devices', 'Key'),
      );
    });

    test('the warning before joining, in Russian for 1, 2, 5 and 21 '
        'devices, with their plural forms', () {
      String leaves(String mine) =>
          'Это устройство отключится от $mine и подключится к новым.';
      expect(ru.leaveWarning(1), leaves('1 вашего устройства'));
      expect(ru.leaveWarning(2), leaves('2 ваших устройств'));
      expect(ru.leaveWarning(5), leaves('5 ваших устройств'));
      expect(ru.leaveWarning(21), leaves('21 вашего устройства'));
      expect(ru.leaveWarning(11), leaves('11 ваших устройств'));
    });

    test('and in Serbian for 1, 2, 5 and 21 devices', () {
      String leaves(String mine) =>
          'Ovaj uređaj će napustiti $mine i pridružiti se novima.';
      expect(sr.leaveWarning(1), leaves('svoj 1 uređaj'));
      expect(sr.leaveWarning(2), leaves('svoja 2 uređaja'));
      expect(sr.leaveWarning(5), leaves('svojih 5 uređaja'));
      expect(sr.leaveWarning(21), leaves('svoj 21 uređaj'));
      expect(sr.leaveWarning(12), leaves('svojih 12 uređaja'));
      expect(sr.leaveWarning(22), leaves('svoja 22 uređaja'));
    });
  });
}

/// Every phrase of [s], with sample values put in.
Map<String, String> phrases(Strings s) => {
  'watchTutorial': s.watchTutorial,
  'tutorialRow': s.tutorialRow,
  'checkConnection': s.checkConnection,
  'checkAgain': s.checkAgain,
  'checkLooking': s.checkLooking,
  'checkVpnOn': s.checkVpnOn,
  'checkVpnSeemsOn': s.checkVpnSeemsOn,
  'checkVpnContinue': s.checkVpnContinue,
  'checkVpnOff': s.checkVpnOff,
  'checkThisDevice': s.checkThisDevice,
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
  'ready': s.ready,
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
  'searching': s.searching,
  'noDevices': s.noDevices,
  'cancel': s.cancel,
  'sendFiles': s.sendFiles,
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
  'change': s.change,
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
  'activity': s.activity,
  'backToHome': s.backToHome,
  'noTransfersYet': s.noTransfersYet,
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
  'stopReceiving': s.stopReceiving,
  'leaveOut': s.leaveOut('X'),
  'fileSent': s.fileSent,
  'fileSaved': s.fileSaved,
  'fileNotSent': s.fileNotSent,
  'fileFailed': s.fileFailed,
  'fileNotReceived': s.fileNotReceived,
  'afterTransfer': s.afterTransfer,
  'receivingFiles': s.receivingFiles,
  'filesSaved': s.filesSaved,
  'receivingStopped': s.receivingStopped,
  'receivingInterrupted': s.receivingInterrupted,
  'fromHeading': s.fromHeading,
  'saveToHeading': s.saveToHeading,
  'savingNow': s.savingNow,
  'receivedKept': s.receivedKept,
  'textCopied': s.textCopied,
  'textSavedToFolder': s.textSavedToFolder,
  'textSavedTo': s.textSavedTo('X'),
  'savedCount': s.savedCount(1, 3),
  'firstDevice': s.firstDevice,
  'addToMine': s.addToMine,
  'circleSetupText': s.circleSetupText,
  'addDevice': s.addDevice,
  'addingText': s.addingText,
  'addingOpenFor': s.addingOpenFor(const Duration(minutes: 4, seconds: 52)),
  'addingWaiting': s.addingWaiting,
  'addingAlready': s.addingAlready,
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
  'leaveWarning': s.leaveWarning(2),
  'joinOther': s.joinOther,
  'startOver': s.startOver,
  'startOverWarning': s.startOverWarning,
  'yourDevices': s.yourDevices,
  'otherDevices': s.otherDevices,
  'keyLabel': s.keyLabel,
  'joinButton': s.joinButton,
  'startOverButton': s.startOverButton,
  'circleNote': s.circleNote,
  'startOverDone': s.startOverDone,
  'outdatedHint': s.outdatedHint,
  'stoppedNewKey': s.stoppedNewKey(1, 3),
  'noDevicesHelp': s.noDevicesHelp,
  'searchAgain': s.searchAgain,
  'selectedCount': s.selectedCount(2),
  'notFoundInLastSearch': s.notFoundInLastSearch,
  'waitsForSelected': s.waitsForSelected,
  'searchForDevices': s.searchForDevices,
  'sameNameId': s.sameNameId('A1B2'),
  'toTarget': s.toTarget('X'),
  'selectAll': s.selectAll,
  'names': s.names(['X', 'Y', 'Z']),
  'sendingFilesTitle': s.sendingFilesTitle,
  'sendingTextTitle': s.sendingTextTitle,
  'waitingForApproval': s.waitingForApproval,
  'filesSent': s.filesSent,
  'textSentTitle': s.textSentTitle,
  'partiallyDelivered': s.partiallyDelivered,
  'transferIncomplete': s.transferIncomplete,
  'waitExpired': s.waitExpired,
  'sendingStopped': s.sendingStopped,
  'waitingForDevice': s.waitingForDevice,
  'waitingForBusy': s.waitingForBusy,
  'waitingTurn': s.waitingTurn,
  'deviceUnavailable': s.deviceUnavailable,
  'deviceBusyState': s.deviceBusyState,
  'sendingNow': s.sendingNow,
  'fileQueued': s.fileQueued,
  'textKind': s.textKind,
  'hide': s.hide,
  'waitHelp': s.waitHelp('X', const Duration(minutes: 9)),
  'busyHelp': s.busyHelp('X', const Duration(minutes: 9)),
  'askHelp': s.askHelp,
  'stopsAllRemaining': s.stopsAllRemaining,
  'completedStay': s.completedStay,
  'deliveredCount': s.deliveredCount(2, 3),
  'filesFor': s.filesFor('X'),
  'confirmedLabel': s.confirmedLabel,
  'countOf': s.countOf(1, 3),
  'expiredHelp': s.expiredHelp,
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
  'recipientHeading': s.recipientHeading,
  'recipientsHeading': s.recipientsHeading,
  'filesHeading': s.filesHeading,
  'perDevice': s.perDevice,
  'batchMeta': s.batchMeta(3, 50200000, perDevice: true),
  'moreFiles': s.moreFiles(2),
  'composeTo': s.composeTo,
  'message': s.message,
  'chooseFiles': s.chooseFiles,
  'preparingTitle': s.preparingTitle,
  'send': s.send,
  'receivedTextTitle': s.receivedTextTitle,
  'askTitle': s.askTitle,
  'thisPhone': s.thisPhone,
  'photosAndVideos': s.photosAndVideos,
  'fromFiles': s.fromFiles,
  'preparingFiles': s.preparingFiles,
  'filesFolder': s.filesFolder,
  'notRead': s.notRead(3),
  'notReadText': s.notReadText,
  'thisComputer': s.thisComputer,
  'receivingGroup': s.receivingGroup,
  'general': s.general,
  'nameHint': s.nameHint,
  'sixDigitCode': s.sixDigitCode,
  'accessTitle': s.accessTitle,
  'codeSetupTitle': s.codeSetupTitle,
  'continueButton': s.continueButton,
  'done': s.done,
  'stopAllWaiting': s.stopAllWaiting,
  'sendsWaiting': s.sendsWaiting(12),
  'deliveredTo': s.deliveredTo('X and Y'),
  'showDetails': s.showDetails,
  'failedDevice': s.failedDevice('X', s.briefLost),
  'versionLabel': s.versionLabel,
  'receivingFolder': s.receivingFolder,
  'quitNote': s.quitNote,
  'cancelled': s.cancelled(2, 5),
  'cancelledNothing': s.cancelled(0, 5),
  'stoppedThere': s.stoppedThere('X', 2, 5),
  'progressOf': s.progressOf(4200000, 20000000000),
  'timeLeftShort': s.timeLeft(const Duration(seconds: 5)),
  'timeLeftMinutes': s.timeLeft(const Duration(minutes: 5)),
  'timeLeftHours': s.timeLeft(const Duration(hours: 2, minutes: 5)),
  'quitApp': s.quitApp,
  'version': s.version('1.2.0'),
  'updates': s.updates,
  'updateToLatest': s.updateToLatest,
  'preferences': s.preferences,
  'checkingForUpdate': s.checkingForUpdate,
  'upToDate': s.upToDate,
  'cantCheckUpdate': s.cantCheckUpdate,
  'autoUpdate': s.autoUpdate,
  'updateTitle': s.updateTitle,
  'updatingTitle': s.updatingTitle,
  'updateText': s.updateText('1.3.0', '1.2.0'),
  'updateOpensPage': s.updateOpensPage,
  'updateNow': s.updateNow,
  'notNow': s.notNow,
  'download': s.download,
  'updateWaiting': s.updateWaiting,
  'updateInstalling': s.updateInstalling,
  'updateFailed': s.updateFailed,
};

/// Phrases that may read the same in two languages.
const sameInAll = <String>{
  // A banana is a banana in Serbian.
  'fruitBanana',
};
