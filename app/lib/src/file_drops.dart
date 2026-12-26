import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'shell.dart';
import 'symbols.dart';

/// Files that come from another program into a computer's window:
/// dragged onto it, copied there and pasted here, or shared (a Mac's
/// Share menu, Windows' **Send to**).
///
/// Of dragged files it knows whether they are held over the window now,
/// and what was let go there. The system's part tells it through the
/// method channel `screensync/drops` (`entered`, `exited`, `dropped` with
/// the paths), and is told when drops are taken at all (`accept`): only
/// then does the system show that a drop is possible. What is pasted is
/// taken when a drop would be, and goes the same way: the paths of the
/// copied files are asked for (`copied`); a Mac's Edit menu says `paste`.
/// What is shared is said by `shared` and fetched with `takeShared`.
class FileDrops extends ChangeNotifier {
  /// [_accept] tells the system whether drops are taken; [copied] gives
  /// the files on the clipboard, and [shared] those another program
  /// handed over since it was last asked.
  FileDrops(
    this._accept, {
    Future<List<String>> Function()? copied,
    Future<List<String>> Function()? shared,
  }) : _copied = copied ?? _none,
       _shared = shared ?? _none;

  static Future<List<String>> _none() async => const [];

  /// On a computer: through the method channel.
  factory FileDrops.onChannel() {
    const channel = MethodChannel('screensync/drops');
    Future<List<String>> paths(String method) async {
      try {
        return await channel.invokeListMethod<String>(method) ?? const [];
      } on PlatformException {
        return const [];
      } on MissingPluginException {
        return const [];
      }
    }

    final drops = FileDrops(
      (on) async {
        try {
          await channel.invokeMethod<void>('accept', {'on': on});
        } on PlatformException {
          // Then nothing can be dropped: the choosers still work.
        } on MissingPluginException {
          // The same.
        }
      },
      copied: () => paths('copied'),
      shared: () => paths('takeShared'),
    );
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'entered':
          drops.entered();
        case 'exited':
          drops.exited();
        case 'dropped':
          final paths = call.arguments;
          drops.dropped([
            if (paths is List)
              for (final path in paths)
                if (path is String) path,
          ]);
        case 'paste':
          unawaited(drops.paste());
        case 'shared':
          drops.onShared?.call();
      }
    });
    return drops;
  }

  final void Function(bool on) _accept;
  final Future<List<String>> Function() _copied;
  final Future<List<String>> Function() _shared;
  bool _taking = false;
  bool _over = false;

  /// Whether what is dropped is taken now. Set by the screen that takes
  /// it, while it is the one in front.
  bool get taking => _taking;

  set taking(bool on) {
    if (on == _taking) return;
    _taking = on;
    _accept(on);
    if (!on) _over = false;
    notifyListeners();
  }

  /// Whether files are held over the window now, and would be taken.
  bool get over => _taking && _over;

  /// Gets what was let go over the window while drops were taken.
  void Function(List<String> paths)? onDropped;

  /// Called when something is pasted and no file was copied.
  void Function()? onNothingCopied;

  /// Called when another program hands files over; [takeShared] then
  /// gives them.
  void Function()? onShared;

  bool _pasting = false;

  /// Takes the files that were copied in another program, as if they had
  /// been dropped here; nothing while drops are not taken.
  Future<void> paste() async {
    if (!_taking || _pasting) return;
    _pasting = true;
    final List<String> paths;
    try {
      paths = await _copied();
    } finally {
      _pasting = false;
    }
    if (!_taking) return;
    if (paths.isEmpty) return onNothingCopied?.call();
    onDropped?.call(paths);
  }

  /// The paths another program handed over and nobody took yet: also what
  /// the app was started with. Each is given once.
  Future<List<String>> takeShared() => _shared();

  void entered() => _hover(true);

  void exited() => _hover(false);

  void _hover(bool over) {
    if (over == _over) return;
    _over = over;
    notifyListeners();
  }

  void dropped(List<String> paths) {
    final taken = _taking;
    _hover(false);
    if (taken && paths.isNotEmpty) onDropped?.call(paths);
  }
}

/// What the user chose by [paths], as a chooser would give it: a file
/// as itself, a folder as the files under it, each with where it lies.
/// What is there no longer stays in the list: the send says that it is
/// gone.
List<PickedFile> pickedFromPaths(List<String> paths) => [
  for (final path in paths)
    if (FileSystemEntity.isDirectorySync(path))
      ...filesUnder(Directory(path))
    else
      PickedFile(File(path)),
];

/// The part of a window that takes dropped files: all of [child]. While
/// it is [active] and nothing lies over its page, [drops] take what is
/// let go there and give it to [onDropped]; while files are held over
/// the window, [label] says over [child] what letting go does.
class DropZone extends StatefulWidget {
  const DropZone({
    super.key,
    required this.drops,
    required this.active,
    required this.label,
    required this.onDropped,
    this.onNothingCopied,
    required this.child,
  });

  /// `null` where nothing can be dropped (a phone): [child] alone.
  final FileDrops? drops;
  final bool active;
  final String label;
  final void Function(List<String> paths) onDropped;

  /// Something was pasted here, and no file was copied before.
  final VoidCallback? onNothingCopied;
  final Widget child;

  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _wanted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _set();
  }

  @override
  void didUpdateWidget(DropZone old) {
    super.didUpdateWidget(old);
    if (old.drops != widget.drops) {
      if (old.drops?.onDropped == _dropped) {
        old.drops
          ?..onDropped = null
          ..onNothingCopied = null;
      }
      old.drops?.taking = false;
    }
    _set();
  }

  /// A page over this one (a send, Activity, a question) takes the
  /// drops away from it.
  void _set() {
    final drops = widget.drops;
    if (drops == null) return;
    final front = ModalRoute.of(context)?.isCurrent ?? true;
    _wanted = widget.active && front;
    drops
      ..onDropped = _dropped
      ..onNothingCopied = _nothing;
    // Not while the tree is built: listeners of it are in the tree.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) drops.taking = _wanted;
    });
  }

  void _dropped(List<String> paths) => widget.onDropped(paths);
  void _nothing() => widget.onNothingCopied?.call();

  @override
  void dispose() {
    final drops = widget.drops;
    if (drops != null) {
      if (drops.onDropped == _dropped) {
        drops
          ..onDropped = null
          ..onNothingCopied = null;
      }
      // After the frame: a listener may be taken down in this one.
      WidgetsBinding.instance.addPostFrameCallback((_) => drops.taking = false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drops = widget.drops;
    if (drops == null) return widget.child;
    return ListenableBuilder(
      listenable: drops,
      child: widget.child,
      builder: (context, child) => Stack(
        fit: StackFit.passthrough,
        children: [
          child!,
          if (drops.over)
            Positioned.fill(child: _DropHint(label: widget.label)),
        ],
      ),
    );
  }
}

/// What lies over the window while files are held over it: a veil of
/// the page's colour, a frame in the accent, and what letting go does.
class _DropHint extends StatelessWidget {
  const _DropHint({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: label,
        excludeSemantics: true,
        child: Container(
          key: const ValueKey('drop-hint'),
          color: p.paper.withValues(alpha: 0.86),
          padding: const EdgeInsets.all(14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.tint,
              border: Border.all(color: p.accent, width: 2),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SymbolIcon(Symbol.download, size: 34, color: p.accent),
                    const SizedBox(height: 12),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
