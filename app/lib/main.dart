import 'dart:io';

import 'src/desktop_main.dart';
import 'src/phone_main.dart';

/// One app for every device: a window app on a computer, the phone app on
/// Android, and the phone app as iOS lets it be on an iPhone or iPad.
void main() {
  if (Platform.isMacOS || Platform.isWindows) {
    desktopMain();
  } else if (Platform.isIOS) {
    iosMain();
  } else {
    phoneMain();
  }
}
