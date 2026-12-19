import 'dart:io';

/// Begins keeping the computer awake and hands back the way to let go.
typedef Hold = Future<void Function()> Function();

/// Keeps the computer from falling asleep on its own while files travel,
/// in either direction: a film takes longer than the computer waits before
/// it sleeps, and a sleeping computer breaks the transfer. And while files
/// are shared by link: a sleeping computer answers nobody.
///
/// Held from the first of these that starts to the last one that ends.
class Awake {
  Awake(this._hold, {this.log});

  final Hold _hold;
  final void Function(String line)? log;

  bool _sending = false;
  bool _receiving = false;
  bool _sharing = false;
  bool _wanted = false;
  bool _beginning = false;
  void Function()? _release;

  /// A send from this computer runs, or is over.
  void sending(bool on) {
    _sending = on;
    _apply();
  }

  /// Files are arriving on this computer, or that is over.
  void receiving(bool on) {
    _receiving = on;
    _apply();
  }

  /// Files of this computer are shared by link, or not any more.
  void sharing(bool on) {
    _sharing = on;
    _apply();
  }

  void _apply() {
    final wanted = _sending || _receiving || _sharing;
    if (wanted == _wanted) return;
    _wanted = wanted;
    if (!wanted) {
      _release?.call();
      _release = null;
    } else if (_release == null && !_beginning) {
      _begin();
    }
  }

  Future<void> _begin() async {
    _beginning = true;
    try {
      final release = await _hold();
      // The transfer may be over by now.
      if (_wanted) {
        _release = release;
      } else {
        release();
      }
    } catch (e) {
      // The transfer goes on; the computer may fall asleep during it.
      log?.call('could not keep the computer awake: $e');
    } finally {
      _beginning = false;
    }
  }
}

/// Keeps a Mac awake with the system's own tool. It stops the Mac from
/// sleeping because nobody touches it; closing the lid still puts it to
/// sleep. The tool watches this program and ends with it, so nothing is
/// left behind if the app is quit or crashes in the middle of a transfer.
Future<void Function()> caffeinate() async {
  final holder = await Process.start('/usr/bin/caffeinate', [
    '-i',
    '-w',
    '$pid',
  ]);
  return holder.kill;
}
