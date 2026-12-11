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
    test('when', () {
      final now = DateTime(2026, 11, 29, 15);
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'today at 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26 Nov at 09:05');
      expect(s.when(DateTime(2026, 1, 3, 23, 59), now), '3 Jan at 23:59');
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
      expect(s.lastReceivedFiles('S', 3), '3 files from S');
      expect(s.lastReceivedText('S'), 'text from S');
      expect(s.ready, 'Ready to send and receive.');
      expect(
        s.readyLast('3 files from S', 'today at 14:09'),
        'Last received: 3 files from S, today at 14:09.',
      );
      expect(s.noDevicesHelp, contains('same Wi-Fi and code'));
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
    test('when', () {
      final now = DateTime(2026, 11, 29, 15);
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'сегодня в 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26 ноя в 09:05');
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
    test('when', () {
      final now = DateTime(2026, 11, 29, 15);
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'danas u 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26. nov u 09:05');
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
      expect(en.confirmedOf(1, 3), 'Confirmed files: 1 of 3');
      expect(ru.filesFor('iPad'), 'Файлы для iPad');
      expect(sr.confirmedOf(1, 3), 'Potvrđeni fajlovi: 1 od 3');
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
      expect(en.sentToNames('Pixel 8 and iPad'), 'Sent to Pixel 8 and iPad.');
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
        'Check that all the devices use the same Wi-Fi and code, and open '
        'File Syncer on them.',
      );
      expect(
        ru.notFoundCheck,
        'Проверьте, что все устройства в одной сети Wi-Fi и используют '
        'один код. Откройте на них File Syncer.',
      );
      expect(
        sr.notFoundCheck,
        'Proverite da svi uređaji koriste istu Wi-Fi mrežu i isti kod. '
        'Otvorite File Syncer na njima.',
      );
    });

    test('how a device stands, beside its name', () {
      expect(en.deviceLooking, 'Looking for it…');
      expect(ru.deviceLooking, 'Ищем…');
      expect(sr.deviceLooking, 'Tražim…');
      expect(en.deviceAsked, 'Waiting for an answer…');
      expect(ru.deviceAsked, 'Ждём ответа…');
      expect(sr.deviceAsked, 'Čeka se odgovor…');
      const left = Duration(minutes: 9);
      expect(en.deviceWaitedFor(left), 'Waiting · ${en.timeLeft(left)}');
      expect(en.deviceBusy(left), 'Busy · ${en.timeLeft(left)}');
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

    test('the status line names the device and which of how many', () {
      expect(
        en.toDeviceOf('Sending 1 of 2…', 'PC', 2, 3),
        'Sending 1 of 2… To PC, device 2 of 3.',
      );
      expect(
        en.deviceOf('Looking for PC…', 2, 3),
        'Looking for PC… Device 2 of 3.',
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

  group('an update', () {
    test('in English', () {
      expect(en.version('1.2.0'), 'Version 1.2.0');
      expect(en.updates, 'Updates');
      expect(en.updateToLatest, 'Update to the latest');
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
      expect(en.codeCreatedTextDesktop, endsWith('under This Mac.'));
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
      expect(s.changeCodeHelpDesktop, endsWith('no longer see this PC.'));
      expect(s.codeCreatedTextDesktop, endsWith('under This PC.'));
      expect(s.askDetail('Pixel 8'), 'Pixel 8 wants to send files to this PC.');
      expect(s.keepsRunning, 'Closing the window keeps the app running');
      expect(s.quit, 'Quit');
    });

    test('in Russian and Serbian too', () {
      final r = stringsOf(Lang.ru, windows: true);
      expect(r.thisComputer, 'Этот компьютер');
      expect(r.showInFinder, 'Показать в Проводнике');
      expect(r.showThemInFinder, 'Показывать в Проводнике');
      expect(r.justNotify, 'Ничего не делать');
      expect(r.codeCreatedTextDesktop, endsWith('«Этот компьютер».'));
      expect(r.quit, 'Выйти');
      final z = stringsOf(Lang.sr, windows: true);
      expect(z.thisComputer, 'Ovaj računar');
      expect(z.showInFinder, 'Prikaži u Exploreru');
      expect(z.justNotify, 'Ne radi ništa');
      expect(z.codeCreatedTextDesktop, endsWith('„Ovaj računar“.'));
      expect(z.quit, 'Izađi');
    });

    test('no phrase names the Mac or Finder, and none is left in English', () {
      final english = phrases(stringsOf(Lang.en, windows: true));
      for (final lang in Lang.values) {
        final theirs = phrases(stringsOf(lang, windows: true));
        for (final MapEntry(:key, :value) in theirs.entries) {
          expect(value, isNot(contains('Mac')), reason: '$lang $key');
          expect(value, isNot(contains('Finder')), reason: '$lang $key');
          if (lang == Lang.en) continue;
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
      expect(en.changeCodeHelp, contains('see this phone'));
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
      expect(
        s.changeCodeHelp,
        'Your devices will only see this iPad if they use the new code '
        'too.',
      );
      expect(stringsOf(Lang.en, apple: 'iPhone').thisPhone, 'This iPhone');
    });

    test('in Russian and Serbian too', () {
      final r = stringsOf(Lang.ru, apple: 'iPhone');
      expect(r.thisPhone, 'Этот iPhone');
      expect(r.phoneNote, startsWith('iPhone принимает файлы'));
      expect(r.phoneNotFindable, contains('Локальная сеть'));
      expect(r.changeCodeHelp, contains('этот iPhone'));
      final z = stringsOf(Lang.sr, apple: 'iPad');
      expect(z.thisPhone, 'Ovaj iPad');
      expect(z.phoneNote, startsWith('iPad prima fajlove'));
      expect(z.phoneNotFindable, contains('Lokalna mreža'));
      expect(z.changeCodeHelp, contains('ovaj iPad'));
    });

    test('the four sentences about the device say nothing of a phone', () {
      for (final lang in Lang.values) {
        for (final apple in ['iPad', 'iPhone']) {
          final s = stringsOf(lang, apple: apple);
          for (final sentence in [
            s.thisPhone,
            s.phoneNote,
            s.phoneNotFindable,
            s.changeCodeHelp,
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
      expect(en.preparingFiles, 'Getting the files ready…');
      expect(en.filesFolder, 'Files app › File Syncer');
      expect(ru.photosAndVideos, 'Фото и видео');
      expect(ru.fromFiles, 'Файлы');
      expect(ru.preparingFiles, 'Подготовка файлов…');
      expect(ru.filesFolder, 'Приложение «Файлы» › File Syncer');
      expect(sr.photosAndVideos, 'Fotografije i video');
      expect(sr.fromFiles, 'Fajlovi');
      expect(sr.preparingFiles, 'Priprema fajlova…');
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

    test('all of it in one line; what is not known yet is left out', () {
      expect(
        en.transfer(
          done: 4200000000,
          total: 10 * gb,
          speed: 31000000,
          left: const Duration(minutes: 3, seconds: 10),
        ),
        '42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left',
      );
      expect(ru.transfer(done: 0, total: 10 * gb), '0% · 0,0 МБ из 10,0 ГБ');
      // Not "100%" before it is through, and nothing odd for an empty file.
      expect(en.transfer(done: gb - 1, total: gb), startsWith('99% · '));
      expect(en.transfer(done: 0, total: 0), startsWith('0% · '));
      expect(en.transfer(done: 5, total: 3), startsWith('100% · '));
    });
  });

  group('a send that waits for its device', () {
    test('how many sends: one, a few, many', () {
      expect(en.sends(1), '1 send');
      expect(en.sends(2), '2 sends');
      expect(ru.sends(1), '1 отправка');
      expect(ru.sends(2), '2 отправки');
      expect(ru.sends(5), '5 отправок');
      expect(ru.sends(11), '11 отправок');
      expect(ru.sends(21), '21 отправка');
      expect(ru.sends(22), '22 отправки');
      expect(sr.sends(1), '1 slanje');
      expect(sr.sends(2), '2 slanja');
      expect(sr.sends(5), '5 slanja');
      expect(sr.sends(21), '21 slanje');
    });

    test('the line says whom it waits for and what to do', () {
      expect(
        en.waitingFor(['iPad']),
        'Waiting for iPad. Open File Syncer there.',
      );
      expect(
        en.waitingFor(['iPad', 'Pixel 8']),
        'Waiting for iPad, Pixel 8. Open File Syncer there.',
      );
      expect(ru.waitingFor(['iPad']), 'Ждём iPad. Откройте там File Syncer.');
      expect(
        ru.waitingFor(['iPad', 'Pixel 8']),
        'Ждём iPad, Pixel 8. Откройте там File Syncer.',
      );
      // Serbian names the device as its neighbours do, and follows the
      // number.
      expect(
        sr.waitingFor(['iPad']),
        'Čeka se uređaj „iPad“. Otvorite File Syncer na njemu.',
      );
      expect(
        sr.waitingFor(['iPad', 'Pixel 8']),
        'Čekaju se uređaji: iPad, Pixel 8. Otvorite File Syncer na njima.',
      );
    });

    test('with a VPN on it says so', () {
      expect(
        en.waitingVpn(['iPad']),
        'Waiting for iPad. A VPN is on and may be in the way.',
      );
      expect(
        ru.waitingVpn(['iPad', 'Pixel 8']),
        'Ждём iPad, Pixel 8. Включён VPN: возможно, он мешает.',
      );
      expect(
        sr.waitingVpn(['iPad']),
        'Čeka se uređaj „iPad“. VPN je uključen i možda smeta.',
      );
      expect(
        sr.waitingVpn(['iPad', 'Pixel 8']),
        'Čekaju se uređaji: iPad, Pixel 8. VPN je uključen i možda smeta.',
      );
    });

    test('a busy device is said to be busy, as the line beside it says '
        'it', () {
      expect(
        en.waitingBusy(['iPad']),
        'iPad is busy. Waiting until it is free.',
      );
      expect(
        en.waitingBusy(['iPad', 'Pixel 8']),
        'iPad, Pixel 8 are busy. Waiting until they are free.',
      );
      expect(ru.waitingBusy(['iPad']), 'iPad занят. Ждём, пока освободится.');
      expect(
        ru.waitingBusy(['iPad', 'Pixel 8']),
        'Заняты: iPad, Pixel 8. Ждём, пока освободятся.',
      );
      expect(
        sr.waitingBusy(['iPad']),
        'Uređaj „iPad“ je zauzet. Čeka se da se oslobodi.',
      );
      expect(
        sr.waitingBusy(['iPad', 'Pixel 8']),
        'Uređaji su zauzeti: iPad, Pixel 8. Čeka se da se oslobode.',
      );
    });

    test('the second line: the time, and how many sends when more than '
        'one', () {
      const ten = Duration(minutes: 10);
      expect(en.waitingDetail(1, ten), 'about 10 min left');
      expect(
        en.waitingDetail(2, const Duration(minutes: 9, seconds: 10)),
        '2 sends · about 10 min left',
      );
      expect(
        en.waitingDetail(3, const Duration(seconds: 40)),
        '3 sends · less than a minute left',
      );
      expect(en.waitingDetail(1, Duration.zero), 'less than a minute left');
      expect(ru.waitingDetail(2, ten), '2 отправки · осталось около 10 мин');
      expect(sr.waitingDetail(5, ten), '5 slanja · još oko 10 min');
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
      expect(en.stopReceiving, 'Stop');
      expect(ru.stopReceiving, 'Остановить');
      expect(sr.stopReceiving, 'Zaustavi');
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

    test('how an arrival ended', () {
      expect(en.savedOf(3, 3), 'Saved 3 of 3.');
      expect(en.savedOf(1, 3), 'Saved 1 of 3.');
      expect(ru.savedOf(1, 3), 'Сохранено: 1 из 3.');
      expect(sr.savedOf(1, 3), 'Sačuvano: 1 od 3.');
    });
  });

  test('every language says that an empty search may mean another code', () {
    expect(en.noDevicesHelp, contains('Wi-Fi and code'));
    expect(ru.noDevicesHelp, contains('код'));
    expect(sr.noDevicesHelp, contains('kod'));
  });
}

/// Every phrase of [s], with sample values put in.
Map<String, String> phrases(Strings s) => {
  'ready': s.ready,
  'cantSave': s.cantSave,
  'computerNotFindable': s.computerNotFindable,
  'phoneNotFindable': s.phoneNotFindable,
  'notificationsOff': s.notificationsOff,
  'nothingToSend': s.nothingToSend,
  'textSent': s.textSent('X'),
  'textNotSent': s.textNotSent,
  'sendingText': s.sendingText,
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
  'backgroundTitle': s.backgroundTitle,
  'receiveInBackground': s.receiveInBackground,
  'listeningText': s.listeningText,
  'tapToOpen': s.tapToOpen,
  'noticesOff': s.noticesOff,
  'channelListening': s.channelListening,
  'channelEvents': s.channelEvents,
  'size': s.size(4200000),
  'files': s.files(3),
  'when': s.when(DateTime(2026, 11, 26, 9, 5), DateTime(2026, 11, 29, 15)),
  'ask': s.ask('X', 3, 4200000),
  'receivedTitle': s.receivedTitle('X', 3),
  'textTitle': s.textTitle('X'),
  'textSavedTitle': s.textSavedTitle('X'),
  'lastReceivedFiles': s.lastReceivedFiles('X', 3),
  'lastReceivedText': s.lastReceivedText('X'),
  'inFolder': s.inFolder('F'),
  'readyLast': s.readyLast('W', 'T'),
  'receiving': s.receiving(2, 3),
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
  'looking': s.looking('X'),
  'waiting': s.waiting('X'),
  'sends': s.sends(3),
  'waitingFor': s.waitingFor(['X']),
  'waitingForMany': s.waitingFor(['X', 'Y']),
  'waitingVpn': s.waitingVpn(['X']),
  'waitingVpnMany': s.waitingVpn(['X', 'Y']),
  'waitingBusy': s.waitingBusy(['X']),
  'waitingBusyMany': s.waitingBusy(['X', 'Y']),
  'sendingOf': s.sendingOf(2, 5),
  'stopSending': s.stopSending,
  'stopReceiving': s.stopReceiving,
  'leaveOut': s.leaveOut('X'),
  'fileSent': s.fileSent,
  'fileSaved': s.fileSaved,
  'fileNotSent': s.fileNotSent,
  'fileFailed': s.fileFailed,
  'fileNotReceived': s.fileNotReceived,
  'afterTransfer': s.afterTransfer,
  'savedOf': s.savedOf(1, 3),
  'yourCode': s.yourCode,
  'codeNote': s.codeNote,
  'enterCode': s.enterCode,
  'newCodeButton': s.newCodeButton,
  'codeSetupText': s.codeSetupText,
  'createCode': s.createCode,
  'haveCode': s.haveCode,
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
  'confirmedOf': s.confirmedOf(1, 3),
  'meter': s.meter(
    done: 1000000,
    total: 3000000,
    speed: 500000,
    left: const Duration(minutes: 4),
  ),
  'deviceSent': s.deviceSent,
  'deviceLooking': s.deviceLooking,
  'deviceAsked': s.deviceAsked,
  'deviceNow': s.deviceNow,
  'deviceWaits': s.deviceWaits,
  'deviceWaitedFor': s.deviceWaitedFor(const Duration(minutes: 9)),
  'deviceBusy': s.deviceBusy(const Duration(minutes: 9)),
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
  'sentToNames': s.sentToNames('X'),
  'werentFound': s.werentFound(['X']),
  'werentFoundSeveral': s.werentFound(['X', 'Y']),
  'notFoundCheck': s.notFoundCheck,
  'stoppedFor': s.stoppedFor('X'),
  'vpnMayHide': s.vpnMayHide,
  'deviceOf': s.deviceOf('L', 2, 3),
  'toDeviceOf': s.toDeviceOf('L', 'X', 2, 3),
  'fromDevice': s.fromDevice('X'),
  'textPlaceholder': s.textPlaceholder,
  'reviewFiles': s.reviewFiles,
  'recipientHeading': s.recipientHeading,
  'recipientsHeading': s.recipientsHeading,
  'filesHeading': s.filesHeading,
  'perDevice': s.perDevice,
  'batchMeta': s.batchMeta(3, 50200000, perDevice: true),
  'composeTo': s.composeTo,
  'message': s.message,
  'chooseFiles': s.chooseFiles,
  'preparingTitle': s.preparingTitle,
  'send': s.send,
  'receivedTextTitle': s.receivedTextTitle,
  'askTitle': s.askTitle,
  'askDetail': s.askDetail('X'),
  'total': s.total('S'),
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
  'deviceCode': s.deviceCode,
  'nameHint': s.nameHint,
  'changeCodeTitle': s.changeCodeTitle,
  'sixDigitCode': s.sixDigitCode,
  'changeCodeHelp': s.changeCodeHelp,
  'changeCodeHelpDesktop': s.changeCodeHelpDesktop,
  'enterCodeHelp': s.enterCodeHelp,
  'accessTitle': s.accessTitle,
  'codeSetupTitle': s.codeSetupTitle,
  'codeCreatedTitle': s.codeCreatedTitle,
  'codeCreatedText': s.codeCreatedText,
  'codeCreatedTextDesktop': s.codeCreatedTextDesktop,
  'continueButton': s.continueButton,
  'done': s.done,
  'transferStatus': s.transferStatus,
  'keepsRunning': s.keepsRunning,
  'cancelled': s.cancelled(2, 5),
  'cancelledNothing': s.cancelled(0, 5),
  'stoppedThere': s.stoppedThere('X', 2, 5),
  'progressOf': s.progressOf(4200000, 20000000000),
  'timeLeftShort': s.timeLeft(const Duration(seconds: 5)),
  'timeLeftMinutes': s.timeLeft(const Duration(minutes: 5)),
  'timeLeftHours': s.timeLeft(const Duration(hours: 2, minutes: 5)),
  'quit': s.quit,
  'version': s.version('1.2.0'),
  'updates': s.updates,
  'updateToLatest': s.updateToLatest,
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
const sameInAll = <String>{};
