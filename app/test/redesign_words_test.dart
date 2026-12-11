import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/text.dart';

/// The sentences the approved design shows, with its sample names.
void main() {
  final at = DateTime(2026, 11, 29, 9, 41);

  test('English', () {
    expect(en.ready, 'Ready to send and receive.');
    expect(en.sent(3, 'MacBook Pro'), 'Sent 3 to MacBook Pro.');
    expect(en.textSent('MacBook Pro'), 'Text sent to MacBook Pro.');
    expect(en.sentFailed(2, 1), 'Sent 2 files. 1 file could not be sent.');
    expect(
      en.readyLast(en.lastReceivedFiles('MacBook Pro', 3), en.when(at, at)),
      'Last received: 3 files from MacBook Pro, today at 09:41.',
    );
    expect(
      en.readyLast(en.lastReceivedText('MacBook Pro'), en.when(at, at)),
      'Last received: text from MacBook Pro, today at 09:41.',
    );
    expect(en.when(at, DateTime(2026, 12, 1)), '29 Nov at 09:41');
    expect(en.receiving(2, 3), 'Receiving file 2 of 3…');
    expect(en.declined('MacBook Pro'), 'Declined on MacBook Pro.');
    expect(
      en.notFound('Pixel 8'),
      'Pixel 8 wasn’t found. Check that both devices use the same Wi-Fi '
      'and code, and open File Syncer on Pixel 8.',
    );
    expect(
      en.notFoundVpn('MacBook Pro'),
      'MacBook Pro wasn’t found. A VPN is on and may be hiding it. Turn '
      'off the VPN or exclude File Syncer in its settings.',
    );
    expect(
      en.textNotSent,
      'Text wasn’t sent. Open Send text to try your draft again.',
    );
    expect(
      en.textTooLong,
      'Text is too long. Shorten your draft in Send text and try again.',
    );
    expect(en.chooseDeviceFirst, 'Choose a device to start sending.');
    expect(en.sendFiles, 'Send file');
    expect(en.sendTextButton, 'Send text');
    expect(en.send, 'Send');
    expect(en.toTarget('MacBook Pro'), 'To MacBook Pro');
    expect(en.fromDevice('MacBook Pro'), 'From MacBook Pro');
    expect(en.total(en.size(2400000)), '2.4 MB total');
    expect(en.askTitle, 'Save incoming files?');
    expect(en.askDetail('Pixel 8'), 'Pixel 8 wants to send files to this Mac.');
    expect(en.receivedTextTitle, 'Received text');
    expect(en.searching, 'Searching your Wi-Fi…');
    expect(en.noDevices, 'No devices found');
    expect(en.searchAgain, 'Search again');
    expect(en.deviceName, 'Device name');
    expect(en.deviceCode, 'Device code');
    expect(en.receiveInBackground, 'Receive when closed');
    expect(en.codeSetupTitle, 'Connect your devices');
    expect(en.codeCreatedTitle, 'Your device code');
    expect(en.continueButton, 'Continue');
    expect(en.saveTo, 'Save files to');
    expect(en.afterSaved, 'After saving');
  });

  test('Russian', () {
    expect(ru.ready, 'Можно отправлять и принимать.');
    expect(ru.sent(3, 'MacBook Pro'), 'Отправлено на MacBook Pro: 3.');
    expect(ru.textSent('MacBook Pro'), 'Текст отправлен на MacBook Pro.');
    expect(
      ru.sentFailed(2, 1),
      'Отправлено 2 файла. Не удалось отправить 1 файл.',
    );
    expect(
      ru.sentFailed(5, 21),
      'Отправлено 5 файлов. Не удалось отправить 21 файл.',
    );
    expect(
      ru.readyLast(ru.lastReceivedFiles('MacBook Pro', 3), ru.when(at, at)),
      'Последнее получение: 3 файла от MacBook Pro, сегодня в 09:41.',
    );
    expect(ru.receiving(2, 3), 'Получение файла 2 из 3…');
    expect(ru.declined('MacBook Pro'), 'Отклонено на MacBook Pro.');
    expect(ru.looking('MacBook Pro'), 'Ищем MacBook Pro…');
    expect(ru.sendingOf(2, 3), 'Отправка: 2 из 3…');
    expect(ru.chooseDeviceFirst, 'Выберите устройство для отправки.');
    expect(ru.sendTo, 'Куда отправить');
    expect(ru.sendFiles, 'Отправить файл');
    expect(ru.sendTextButton, 'Отправить текст');
    expect(ru.toTarget('MacBook Pro'), 'На MacBook Pro');
    expect(ru.total(ru.size(2400000)), 'Всего 2,4 МБ');
    expect(ru.askTitle, 'Сохранить файлы?');
    expect(ru.receiveInBackground, 'Принимать, когда приложение закрыто');
    expect(ru.codeSetupTitle, 'Соедините устройства');
  });

  test('Serbian', () {
    expect(sr.ready, 'Spremno za slanje i prijem.');
    expect(sr.sent(3, 'MacBook Pro'), 'Poslato na MacBook Pro: 3.');
    expect(sr.textSent('MacBook Pro'), 'Tekst je poslat na MacBook Pro.');
    expect(
      sr.sentFailed(2, 1),
      'Poslato: 2 fajla. Slanje nije uspelo: 1 fajl.',
    );
    expect(
      sr.readyLast(sr.lastReceivedFiles('MacBook Pro', 3), sr.when(at, at)),
      'Poslednje primljeno: 3 fajla sa uređaja MacBook Pro, danas u 09:41.',
    );
    expect(sr.receiving(2, 3), 'Prijem fajla 2 od 3…');
    expect(sr.declined('MacBook Pro'), 'Odbijeno na uređaju „MacBook Pro“.');
    expect(sr.looking('MacBook Pro'), 'Tražim uređaj „MacBook Pro“…');
    expect(sr.chooseDeviceFirst, 'Izaberite uređaj za slanje.');
    expect(sr.sendTo, 'Pošalji na');
    expect(sr.sendFiles, 'Pošalji fajl');
    expect(sr.total(sr.size(2400000)), 'Ukupno 2,4 MB');
    expect(sr.askTitle, 'Sačuvati primljene fajlove?');
    expect(sr.codeSetupTitle, 'Povežite svoje uređaje');
  });

  test('the computer\'s home and its settings page have their words', () {
    expect(en.activity, 'Activity');
    expect(en.backToHome, 'Back to home');
    expect(en.noTransfersYet, 'No transfers yet');
    expect(ru.activity, 'Передачи');
    expect(ru.backToHome, 'На главный экран');
    expect(ru.noTransfersYet, 'Передач пока нет');
    expect(sr.activity, 'Prenosi');
    expect(sr.backToHome, 'Na početni ekran');
    expect(sr.noTransfersYet, 'Još nema prenosa');
  });

  group('what the status says', () {
    final now = DateTime(2026, 11, 29, 15);
    final earlier = DateTime(2026, 11, 29, 14, 9);
    final later = DateTime(2026, 11, 29, 14, 30);

    test('nothing yet: ready', () {
      expect(status(s: en, now: now), 'Ready to send and receive.');
    });

    test('a problem comes before everything', () {
      expect(
        status(
          s: en,
          now: now,
          problem: 'Port 8765 is in use.',
          sending: 'Sending 1 of 2…',
        ),
        'Port 8765 is in use.',
      );
    });

    test('sending, then receiving, then the past', () {
      expect(
        status(
          s: en,
          now: now,
          sending: 'Sending 1 of 2…',
          receiving: 'Receiving file 1 of 3…',
        ),
        'Sending 1 of 2…',
      );
      expect(
        status(
          s: en,
          now: now,
          receiving: 'Receiving file 1 of 3…',
          sent: ('Sent 5 to Mac.', later),
        ),
        'Receiving file 1 of 3…',
      );
    });

    test('the last send is said as it is, a failed one too', () {
      expect(
        status(s: en, now: now, sent: ('Sent 5 to Mac.', later)),
        'Sent 5 to Mac.',
      );
      expect(
        status(
          s: en,
          now: now,
          sent: ('Declined on Mac.', later),
          received: ('3 files from Phone', earlier),
        ),
        'Declined on Mac.',
      );
    });

    test('the last arrival, when it is the newer', () {
      expect(
        status(
          s: en,
          now: now,
          sent: ('Declined on Mac.', earlier),
          received: ('3 files from Phone', later),
        ),
        'Last received: 3 files from Phone, today at 14:30.',
      );
      expect(
        status(s: en, now: now, received: ('text from Phone', earlier)),
        'Last received: text from Phone, today at 14:09.',
      );
    });

    test('statusLine is the same sentence', () {
      expect(statusLine(s: en, now: now), 'Ready to send and receive.');
      expect(
        statusLine(s: en, now: now, sent: ('Sent 5 to Mac.', later)),
        'Sent 5 to Mac.',
      );
    });
  });
}
