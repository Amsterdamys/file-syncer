import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';

/// The sentences the approved design shows, with its sample names.
void main() {
  test('English', () {
    expect(en.sent(3, 'MacBook Pro'), 'Sent 3 to MacBook Pro.');
    expect(en.textSent('MacBook Pro'), 'Text sent to MacBook Pro.');
    expect(en.sentFailed(2, 1), 'Sent 2 files. 1 file could not be sent.');
    expect(en.declined('MacBook Pro'), 'Declined on MacBook Pro.');
    expect(
      en.notFound('Pixel 8'),
      'Pixel 8 wasn’t found. Check that both devices use the same Wi-Fi, '
      'and open File Syncer on Pixel 8.',
    );
    expect(
      en.notFoundVpn('MacBook Pro'),
      'MacBook Pro wasn’t found. A VPN is on and may be hiding it. Turn '
      'off the VPN or exclude File Syncer in its settings.',
    );
    expect(
      en.textNotSent,
      'Text wasn’t sent. Open Text to try your draft again.',
    );
    expect(
      en.textTooLong,
      'Text is too long. Shorten your draft in Text and try again.',
    );
    expect(en.chooseDeviceFirst, 'Choose a recipient to start sending.');
    expect(en.sendFiles, 'Files');
    expect(en.sendFolder, 'Folders');
    expect(en.folderKind, 'Folder');
    expect(en.sendMedia, 'Media');
    expect(en.whatToSend, 'What to send');
    expect(en.nextSend, 'Next send');
    expect(en.sendTextButton, 'Text');
    expect(en.send, 'Send');
    expect(en.fromDevice('MacBook Pro'), 'From MacBook Pro');
    expect(en.askTitle, 'Save incoming files?');
    expect(en.receivedTextTitle, 'Received text');
    expect(en.noDevices, 'No devices nearby');
    expect(en.searchAgain, 'Search again');
    expect(en.deviceName, 'Device name');
    expect(en.receiveInBackground, 'Receive when closed');
    expect(en.codeSetupTitle, 'Connect your devices');
    expect(en.saveTo, 'Save files to');
    expect(en.afterSaved, 'After saving');
  });

  test('Russian', () {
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
    expect(ru.declined('MacBook Pro'), 'Отклонено на MacBook Pro.');
    expect(ru.chooseDeviceFirst, 'Выберите получателя для отправки.');
    expect(ru.sendTo, 'Куда отправить');
    expect(ru.sendFiles, 'Файлы');
    expect(ru.sendFolder, 'Папки');
    expect(ru.folderKind, 'Папка');
    expect(ru.sendMedia, 'Медиа');
    expect(ru.sendTextButton, 'Текст');
    expect(ru.askTitle, 'Сохранить файлы?');
    expect(ru.receiveInBackground, 'Принимать, когда приложение закрыто');
    expect(ru.codeSetupTitle, 'Соедините устройства');
  });

  test('Serbian', () {
    expect(sr.sent(3, 'MacBook Pro'), 'Poslato na MacBook Pro: 3.');
    expect(sr.textSent('MacBook Pro'), 'Tekst je poslat na MacBook Pro.');
    expect(
      sr.sentFailed(2, 1),
      'Poslato: 2 fajla. Slanje nije uspelo: 1 fajl.',
    );
    expect(sr.declined('MacBook Pro'), 'Odbijeno na uređaju „MacBook Pro“.');
    expect(sr.chooseDeviceFirst, 'Izaberite primaoca da počnete slanje.');
    expect(sr.sendTo, 'Pošalji na');
    expect(sr.sendFiles, 'Fajlovi');
    expect(sr.sendFolder, 'Fascikle');
    expect(sr.folderKind, 'Fascikla');
    expect(sr.sendMedia, 'Mediji');
    expect(sr.sendTextButton, 'Tekst');
    expect(sr.askTitle, 'Sačuvati primljene fajlove?');
    expect(sr.codeSetupTitle, 'Povežite svoje uređaje');
  });

  test('the computer\'s settings page has its way back', () {
    expect(en.backToHome, 'Back to home');
    expect(ru.backToHome, 'На главный экран');
    expect(sr.backToHome, 'Na početni ekran');
  });
}
