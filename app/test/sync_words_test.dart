import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';

/// The words of auto-sync folders: the guide's own in English, and the
/// counts in the three forms Russian and Serbian have.
void main() {
  test('English says what the guide says', () {
    const s = en;
    expect(s.syncTitle, 'Auto-sync folders');
    expect(s.syncNewOnly, 'New files only');
    expect(s.syncExistingAndNew, 'Existing and new files');
    expect(s.syncNewOnlyHint(42), 'Skip the 42 files already here.');
    expect(s.syncNewOnlyHint(1), 'Skip the 1 file already here.');
    expect(
      s.syncExistingHint(42, 86000000),
      'Copy 42 files (86.0 MB) now and new files as they appear.',
    );
    expect(s.syncCopyTo, 'Copy to');
    expect(s.syncReview, 'Review auto-sync');
    expect(s.syncStart, 'Start auto-sync');
    expect(s.syncAllowTitle, 'Allow auto-sync?');
    expect(s.syncIncomingTitle, 'Incoming folders');
    expect(s.syncAfterArrive, 'After files arrive');
    expect(s.syncNotifyMe, 'Notify me');
    expect(s.syncOpenFolder, 'Open folder');
    expect(s.syncSaveQuietly, 'Save quietly');
    expect(s.syncShowInApp, 'Show in app');
    expect(s.waitingForApproval, 'Waiting for approval');
    expect(s.syncUpToDate, 'Up to date');
    expect(s.syncCheckNow, 'Check now');
    expect(s.syncStopAction, 'Stop sync');
    expect(s.stopReceiving, 'Stop receiving');
    expect(s.syncIncludeExisting, 'Include existing files');
    expect(s.syncIncludeAction(42), 'Include 42 files');
    expect(s.syncCatchUp, 'Open File Syncer to catch up');
    expect(s.syncChooseAgain, 'Choose folder again');
    expect(s.syncFreeUp('MacBook Pro'), 'Free up space on MacBook Pro');
    expect(s.syncThisFolder, 'Auto-sync this folder');
    expect(s.syncDone(2), 'Done · 2 selected');
    expect(s.syncDone(0), 'Done');
  });

  test('a batch is said in files, with no name of a file', () {
    expect(en.syncSavedTitle(3), '3 files saved');
    expect(en.syncSavedTitle(1), '1 file saved');
    expect(
      en.syncSavedFrom('Pixel 8', 'Screenshots'),
      'From Pixel 8 · Screenshots',
    );
    expect(ru.syncSavedTitle(1), 'Сохранён 1 файл');
    expect(ru.syncSavedTitle(3), 'Сохранено 3 файла');
    expect(ru.syncSavedTitle(5), 'Сохранено 5 файлов');
    expect(ru.syncSavedTitle(21), 'Сохранён 21 файл');
    expect(sr.syncSavedTitle(1), 'Sačuvan 1 fajl');
    expect(sr.syncSavedTitle(3), 'Sačuvana 3 fajla');
    expect(sr.syncSavedTitle(5), 'Sačuvano 5 fajlova');
  });

  test('counts take their three forms in Russian and Serbian', () {
    expect(ru.syncFolders(1), '1 папка');
    expect(ru.syncFolders(2), '2 папки');
    expect(ru.syncFolders(5), '5 папок');
    expect(sr.syncFolders(1), '1 fascikla');
    expect(sr.syncFolders(2), '2 fascikle');
    expect(sr.syncFolders(5), '5 fascikli');
    expect(en.syncFolders(1), '1 folder');
    expect(en.syncFolders(2), '2 folders');
    expect(ru.syncFilesWaiting(1), '1 файл ждёт');
    expect(ru.syncFilesWaiting(2), '2 файла ждут');
    expect(ru.syncFilesWaiting(11), '11 файлов ждут');
    expect(sr.syncFilesWaiting(1), '1 fajl čeka');
    expect(sr.syncFilesWaiting(3), '3 fajla čekaju');
    expect(sr.syncFilesWaiting(7), '7 fajlova čeka');
    expect(en.syncFilesWaiting(1), '1 file waiting');
    expect(ru.syncIncludeAction(42), 'Добавить 42 файла');
    expect(sr.syncIncludeAction(42), 'Uključi 42 fajla');
  });

  test('every language has every word of auto-sync', () {
    for (final s in [en, ru, sr]) {
      for (final text in [
        s.syncTitle,
        s.syncRowHint,
        s.syncReceiveOnly,
        s.syncWhatToCopy,
        s.syncEditorNote,
        s.syncDevicesNote,
        s.syncReviewNote,
        s.syncAllowNote,
        s.syncNotifyHint,
        s.syncOpenHint,
        s.syncQuietHint,
        s.syncInAppHint,
        s.syncNoticesOffHint,
        s.syncStopText,
        s.syncStopReceivingText('Pixel 8'),
        s.syncCatchUpText,
        s.syncScanIncomplete,
        s.syncFolderUnreadable,
      ]) {
        expect(text.trim(), isNotEmpty);
      }
    }
    // Not the English words in the other two.
    expect(ru.syncTitle, isNot(en.syncTitle));
    expect(sr.syncTitle, isNot(en.syncTitle));
  });

  test('an iPhone or iPad says that it only receives', () {
    expect(
      stringsOf(Lang.en, apple: 'iPad').syncReceiveOnly,
      'This iPad can receive auto-sync folders, but it cannot be a source.',
    );
  });
}
