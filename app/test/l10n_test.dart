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
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'today 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26 Nov 09:05');
      expect(s.when(DateTime(2026, 1, 3, 23, 59), now), '3 Jan 23:59');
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
      expect(s.lastReceivedText('S'), 'a text from S');
      expect(s.ready, 'Ready.');
      expect(
        s.readyLast('3 files from S', 'today 14:09'),
        'Ready. Last received: 3 files from S, today 14:09',
      );
      expect(s.notSynced(4), '4 not synced');
      expect(
        s.codeCreated('483 920'),
        'Your code is 483 920. Enter it on your other devices. It is always '
        "shown in File Syncer's settings.",
      );
      expect(s.noDevices, contains('have the same code'));
      expect(s.sent(3), 'Sent 3');
      expect(s.sentFailed(3, 1), 'Sent 3, failed 1');
      expect(s.stopped(3, 5), 'Sent 3 of 5, stopped: connection lost');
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
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'сегодня 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26 ноя 09:05');
    });
    test('phrases', () {
      expect(s.ask('Mac', 3, 4200000), 'Mac хочет отправить 3 файла (4,2 МБ)');
      expect(s.receivedTitle('Mac', 1), 'Получен файл от Mac');
      expect(s.receivedTitle('Mac', 3), 'Получено 3 файла от Mac');
      expect(s.receivedTitle('Mac', 5), 'Получено 5 файлов от Mac');
      expect(s.receivedTitle('Mac', 21), 'Получен 21 файл от Mac');
      expect(s.textTitle('Mac'), 'Текст от Mac');
      expect(s.ready, 'Готов к работе.');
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
      expect(s.when(DateTime(2026, 11, 29, 14, 9), now), 'danas 14:09');
      expect(s.when(DateTime(2026, 11, 26, 9, 5), now), '26. nov 09:05');
    });
    test('phrases', () {
      expect(s.ask('Mac', 3, 4200000), 'Mac želi da pošalje 3 fajla (4,2 MB)');
      expect(s.receivedTitle('Mac', 1), 'Primljen fajl od Mac');
      expect(s.receivedTitle('Mac', 3), 'Primljena 3 fajla od Mac');
      expect(s.receivedTitle('Mac', 5), 'Primljeno 5 fajlova od Mac');
      expect(s.textTitle('Mac'), 'Tekst od Mac');
      expect(s.ready, 'Spremno.');
      expect(
        s.textFileName(DateTime(2026, 11, 29, 12, 30, 5)),
        'Tekst 2026-11-29 12.30.05.txt',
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

  test('every language says the code it was given, and that an empty '
      'search may mean another code', () {
    for (final lang in Lang.values) {
      final s = stringsOf(lang);
      expect(s.codeCreated('483 920'), contains('483 920'));
    }
    expect(ru.noDevices, contains('код'));
    expect(sr.noDevices, contains('kod'));
  });
}

/// Every phrase of [s], with sample values put in.
Map<String, String> phrases(Strings s) => {
  'ready': s.ready,
  'cantSave': s.cantSave,
  'macNotFindable': s.macNotFindable,
  'phoneNotFindable': s.phoneNotFindable,
  'notificationsOff': s.notificationsOff,
  'nothingToSync': s.nothingToSync,
  'nothingToSend': s.nothingToSend,
  'textSent': s.textSent,
  'textNotSent': s.textNotSent,
  'sendingText': s.sendingText,
  'textTooLong': s.textTooLong,
  'wentWrong': s.wentWrong,
  'chooseDeviceFirst': s.chooseDeviceFirst,
  'sendTo': s.sendTo,
  'chooseDevice': s.chooseDevice,
  'searching': s.searching,
  'noDevices': s.noDevices,
  'cancel': s.cancel,
  'sendFiles': s.sendFiles,
  'sendTextButton': s.sendTextButton,
  'sendTextTitle': s.sendTextTitle,
  'share': s.share,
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
  'screenshotsFolder': s.screenshotsFolder,
  'counting': s.counting,
  'sync': s.sync,
  'needsAccess': s.needsAccess,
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
  'sent': s.sent(3),
  'sentFailed': s.sentFailed(3, 1),
  'stopped': s.stopped(3, 5),
  'looking': s.looking('X'),
  'waiting': s.waiting('X'),
  'sendingOf': s.sendingOf(2, 5),
  'cantRead': s.cantRead('/p'),
  'notSynced': s.notSynced(3),
  'yourCode': s.yourCode,
  'codeNote': s.codeNote,
  'changeCode': s.changeCode,
  'enterCode': s.enterCode,
  'codeHint': s.codeHint,
  'newCodeButton': s.newCodeButton,
  'codeSetupText': s.codeSetupText,
  'createCode': s.createCode,
  'haveCode': s.haveCode,
  'codeCreated': s.codeCreated('483 920'),
};

/// Phrases that may read the same in two languages.
const sameInAll = <String>{};
