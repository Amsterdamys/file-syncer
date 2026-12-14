import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';

/// The words of the check for duplicates, in the three languages, with
/// the forms a count takes: 1, 2, 5 and 21.
void main() {
  final ru = stringsOf(Lang.ru);
  final sr = stringsOf(Lang.sr);
  const mac = 'MacBook Pro';

  test('the design\'s own words, in English', () {
    expect(en.reviewBefore, 'Review before sending');
    expect(en.toDevices(2), 'To 2 devices');
    expect(en.editFiles, 'Edit files');
    expect(en.newFiles(1), '1 new file');
    expect(en.newFiles(3), '3 new files');
    expect(en.readyToSend(3), 'Ready to send');
    expect(en.alreadyOn(1, mac), '1 file is already on MacBook Pro');
    expect(en.alreadyOn(5, mac), '5 files are already on MacBook Pro');
    expect(
      en.alreadyOn(8, mac, all: true),
      'All 8 files are already on MacBook Pro',
    );
    expect(en.alreadyOn(1, mac, all: true), '1 file is already on MacBook Pro');
    expect(en.contentsMatch, 'The contents match exactly.');
    expect(en.willSkip(1), 'We’ll skip it.');
    expect(en.willSkip(5), 'We’ll skip them.');
    expect(en.nothingNeedsSending, 'Nothing needs to be sent.');
    expect(en.originalsStay(1), 'The original will stay unchanged.');
    expect(en.originalsStay(5), 'The originals will stay unchanged.');
    expect(en.copiesAnyway(1), 'Save a copy anyway');
    expect(en.copiesAnyway(2), 'Save both as copies anyway');
    expect(en.copiesAnyway(5), 'Save all 5 as copies anyway');
    expect(
      en.copiesAnywayOn(5, mac),
      'Save all 5 as copies anyway on MacBook Pro',
    );
    expect(
      en.copyArrow('Coast.mov', 'Coast (2).mov'),
      'Coast.mov → Coast (2).mov',
    );
    expect(en.toSend('12.0 MB'), '12.0 MB to send');
    expect(en.toSkip('1.2 GB'), '1.2 GB to skip');
    expect(en.asCopies(1), '1 as a copy');
    expect(en.asCopies(5), '5 as copies');
    expect(en.nothingSentYet, 'Nothing sent yet');
    expect(en.sendNew(1), 'Send 1 new file');
    expect(en.sendNew(3), 'Send 3 new files');
    expect(en.sendFilesAndCopies(3, 5), 'Send 3 files + 5 copies');
    expect(en.sendFilesAndCopies(1, 1), 'Send 1 file + 1 copy');
    expect(en.sendCopies(8), 'Send 8 copies');
    expect(en.sendCopies(1), 'Send 1 copy');
    expect(en.sendToNamed('iPad'), 'Send to iPad');
    expect(en.checkRequired, 'Check required');
    expect(en.checkingNow, 'Checking…');
    expect(en.planSend(3), 'Send 3');
    expect(en.planSkip(5), 'Skip 5');
    expect(en.copiesCount(1), '1 copy');
    expect(en.copiesCount(2), '2 copies');
    expect(en.hasEverything, 'Up to date');
    expect(en.checkingFile('Coast.mov', 3, 8), 'Checking Coast.mov · 3 of 8');
    expect(en.checkingOn(mac), 'Checking files on MacBook Pro…');
    expect(en.couldntCheck('Route.pdf'), 'Couldn’t check Route.pdf');
    expect(en.couldntCheckCount(3), 'Couldn’t check 3 files');
    expect(
      en.couldntCheckHelp(1),
      'Try again or remove it from your selection. Nothing has been sent.',
    );
    expect(
      en.couldntCheckHelp(3),
      'Try again or remove them from your selection. Nothing has been sent.',
    );
    expect(en.checkAgain, 'Check again');
    expect(en.alreadyOnTitle(mac), 'Already on MacBook Pro');
    expect(
      en.sentBefore(5),
      'You may have sent these files before. The contents match exactly.',
    );
    expect(
      en.sentBefore(1),
      'You may have sent this file before. The contents match exactly.',
    );
    expect(en.backToReview, 'Back to review');
    expect(en.editSelection, 'Edit selection');
    expect(en.clearSelection, 'Clear selection');
    expect(
      en.willCheckOn([mac]),
      'File Syncer will check the selected files on MacBook Pro before '
      'you send.',
    );
    expect(en.willCheckOn([mac, 'iPad']), contains('on both devices'));
    expect(en.willCheckOn([mac, 'iPad', 'Pixel 8']), contains('all 3 devices'));
    expect(en.reviewCount(8), 'Review 8 files');
    expect(en.reviewCount(1), 'Review 1 file');
    expect(en.newFilesTitle, 'New files');
    expect(en.copyAs('Day 1/Coast (2).mov'), 'Copy as Day 1/Coast (2).mov');
    expect(en.pickedCount(8, '1.2 GB'), '8 selected · 1.2 GB');
  });

  test('the words the design left to the builder, in English', () {
    expect(
      en.offlineAtReview(mac),
      'MacBook Pro is offline. We’ll check it when it connects and skip '
      'files it already has.',
    );
    expect(
      en.cannotCheck(mac),
      'MacBook Pro can’t check for duplicates yet. Update File Syncer '
      'there. Files it already has will be saved as numbered copies.',
    );
    expect(
      en.cannotCheck(mac, folders: true),
      'MacBook Pro can’t check for duplicates yet and may save these files '
      'without their folders. Update File Syncer there. Files it already '
      'has will be saved as numbered copies.',
    );
    expect(
      en.fileChanged,
      'A file changed. We checked again — review and send.',
    );
    expect(
      en.differentNote(2, 3, mac, 'Beach (2).jpg'),
      '2 of them have the same name as files on MacBook Pro but different '
      'contents. They’ll be saved with a number, like Beach (2).jpg.',
    );
    expect(
      en.differentNote(1, 3, mac, 'Beach (2).jpg'),
      '1 of them has the same name as a file on MacBook Pro but different '
      'contents. It’ll be saved with a number, like Beach (2).jpg.',
    );
    expect(
      en.differentNote(1, 1, mac, 'Beach (2).jpg'),
      'It has the same name as a file on MacBook Pro but different '
      'contents. It’ll be saved with a number, like Beach (2).jpg.',
    );
    expect(
      en.checkingHint,
      'Comparing file details and contents. No files have been sent.',
    );
  });

  test('Russian: the forms for 1, 2, 5 and 21', () {
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.newFiles(n),
      ],
      ['1 новый файл', '2 новых файла', '5 новых файлов', '21 новый файл'],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.alreadyOn(n, mac),
      ],
      [
        '1 файл уже есть на MacBook Pro',
        '2 файла уже есть на MacBook Pro',
        '5 файлов уже есть на MacBook Pro',
        '21 файл уже есть на MacBook Pro',
      ],
    );
    expect(
      ru.alreadyOn(8, mac, all: true),
      'Все 8 файлов уже есть на MacBook Pro',
    );
    expect(
      ru.alreadyOn(2, mac, all: true),
      'Оба файла уже есть на MacBook Pro',
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.copiesAnyway(n),
      ],
      [
        'Всё равно сохранить копию',
        'Всё равно сохранить оба как копии',
        'Всё равно сохранить все 5 как копии',
        'Всё равно сохранить все 21 как копии',
      ],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.sendCopies(n),
      ],
      [
        'Отправить 1 копию',
        'Отправить 2 копии',
        'Отправить 5 копий',
        'Отправить 21 копию',
      ],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) ru.copiesCount(n),
      ],
      ['1 копия', '2 копии', '5 копий', '21 копия'],
    );
    expect(ru.sendNew(2), 'Отправить 2 новых файла');
    expect(ru.sendFilesAndCopies(3, 5), 'Отправить 3 файла + 5 копий');
    expect(ru.sendFilesAndCopies(21, 1), 'Отправить 21 файл + 1 копию');
    expect(ru.willSkip(1), 'Мы его пропустим.');
    expect(ru.willSkip(5), 'Мы их пропустим.');
    expect(ru.toDevices(2), 'На 2 устройства');
    expect(ru.toDevices(5), 'На 5 устройств');
    expect(ru.reviewCount(2), 'Проверить 2 файла');
    expect(ru.couldntCheckCount(5), 'Не удалось проверить 5 файлов');
    expect(ru.willCheckOn([mac, 'iPad']), contains('на обоих устройствах'));
    expect(ru.toSend('12,0 МБ'), '12,0 МБ отправим');
    expect(ru.toSkip('1,2 ГБ'), '1,2 ГБ пропустим');
  });

  test('Serbian: the forms for 1, 2, 5 and 21', () {
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.newFiles(n),
      ],
      ['1 novi fajl', '2 nova fajla', '5 novih fajlova', '21 novi fajl'],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.alreadyOn(n, mac),
      ],
      [
        '1 fajl je već na MacBook Pro',
        '2 fajla su već na MacBook Pro',
        '5 fajlova je već na MacBook Pro',
        '21 fajl je već na MacBook Pro',
      ],
    );
    expect(
      sr.alreadyOn(8, mac, all: true),
      'Svih 8 fajlova je već na MacBook Pro',
    );
    expect(sr.alreadyOn(2, mac, all: true), 'Oba fajla su već na MacBook Pro');
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.copiesAnyway(n),
      ],
      [
        'Ipak sačuvaj kopiju',
        'Ipak sačuvaj oba kao kopije',
        'Ipak sačuvaj svih 5 kao kopije',
        'Ipak sačuvaj svih 21 kao kopije',
      ],
    );
    expect(sr.copiesAnyway(3), 'Ipak sačuvaj sva 3 kao kopije');
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.sendCopies(n),
      ],
      [
        'Pošalji 1 kopiju',
        'Pošalji 2 kopije',
        'Pošalji 5 kopija',
        'Pošalji 21 kopiju',
      ],
    );
    expect(
      [
        for (final n in [1, 2, 5, 21]) sr.copiesCount(n),
      ],
      ['1 kopija', '2 kopije', '5 kopija', '21 kopija'],
    );
    expect(sr.sendNew(2), 'Pošalji 2 nova fajla');
    expect(sr.sendFilesAndCopies(3, 5), 'Pošalji 3 fajla + 5 kopija');
    expect(sr.willSkip(1), 'Preskočićemo ga.');
    expect(sr.willSkip(5), 'Preskočićemo ih.');
    expect(sr.toDevices(2), 'Na 2 uređaja');
    expect(sr.reviewCount(5), 'Pregledaj 5 fajlova');
    expect(sr.willCheckOn([mac, 'iPad']), contains('na oba uređaja'));
  });

  test('no language leaves a word of the check empty or in English', () {
    for (final s in [ru, sr]) {
      for (final (word, english) in [
        (s.reviewBefore, en.reviewBefore),
        (s.editFiles, en.editFiles),
        (s.contentsMatch, en.contentsMatch),
        (s.nothingNeedsSending, en.nothingNeedsSending),
        (s.nothingSentYet, en.nothingSentYet),
        (s.checkRequired, en.checkRequired),
        (s.checkingNow, en.checkingNow),
        (s.hasEverything, en.hasEverything),
        (s.checkingHint, en.checkingHint),
        (s.checkAgain, en.checkAgain),
        (s.fileChanged, en.fileChanged),
        (s.backToReview, en.backToReview),
        (s.editSelection, en.editSelection),
        (s.clearSelection, en.clearSelection),
        (s.newFilesTitle, en.newFilesTitle),
        (s.offlineAtReview('X'), en.offlineAtReview('X')),
        (s.cannotCheck('X', folders: true), en.cannotCheck('X', folders: true)),
        (s.differentNote(2, 3, 'X', 'a'), en.differentNote(2, 3, 'X', 'a')),
        (s.differentNote(1, 1, 'X', 'a'), en.differentNote(1, 1, 'X', 'a')),
        (s.sentBefore(1), en.sentBefore(1)),
        (s.couldntCheckHelp(2), en.couldntCheckHelp(2)),
        (s.includeFile('a'), en.includeFile('a')),
        (s.copyAs('a'), en.copyAs('a')),
        (s.pickedCount(2, 'x'), en.pickedCount(2, 'x')),
        (s.planSend(3), en.planSend(3)),
        (s.planSkip(3), en.planSkip(3)),
        (s.asCopies(3), en.asCopies(3)),
      ]) {
        expect(word, isNotEmpty);
        expect(word, isNot(english));
      }
    }
  });
}
