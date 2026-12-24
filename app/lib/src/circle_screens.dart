import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'joiner.dart';
import 'l10n.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'tutorial_page.dart';
import 'widgets.dart';

/// Keeps a code being typed in two groups of three digits, "483 920", and
/// lets nothing but six digits in.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter();

  static final _notDigit = RegExp(r'\D');

  /// [digits] as they are shown while typed.
  static String grouped(String digits) => digits.length > 3
      ? '${digits.substring(0, 3)} ${digits.substring(3)}'
      : digits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final all = newValue.text.replaceAll(_notDigit, '');
    final digits = all.length > 6 ? all.substring(0, 6) : all;
    // The cursor stays behind the digit it was behind.
    final end = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, newValue.text.length)
        : newValue.text.length;
    final before = newValue.text
        .substring(0, end)
        .replaceAll(_notDigit, '')
        .length
        .clamp(0, digits.length);
    return TextEditingValue(
      text: grouped(digits),
      selection: TextSelection.collapsed(
        offset: before > 3 ? before + 1 : before,
      ),
    );
  }
}

// ------------------------------------------------------ the first screens

/// The frame of a first screen, as the design's `.primer`: the app's bar
/// (on a phone; a computer's window has its own), then, in the middle of
/// what is left, the [emblem] in a tinted rounded square, a large [title],
/// a sentence, and the [steps]: what can be done here. In a computer's
/// window of 760 or more the words stand at the left and the steps at the
/// right; under that, and on a phone, one under the other.
class _Primer extends StatelessWidget {
  const _Primer({
    required this.emblem,
    required this.title,
    required this.text,
    required this.steps,
  });

  final Widget emblem;
  final String title;
  final String text;
  final List<Widget> steps;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = !phone && width >= 760;
    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.tint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: emblem,
          ),
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            title,
            textScaler: headingScaler(context),
            style: TextStyle(
              fontSize: wide ? 29 : 27,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.1,
              height: 1.15,
              color: p.ink,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          style: TextStyle(fontSize: 15.5, height: 1.5, color: p.muted),
        ),
      ],
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          step,
        ],
      ],
    );
    final content = wide
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Row(
              children: [
                Expanded(flex: 5, child: intro),
                const SizedBox(width: 56),
                Expanded(flex: 6, child: actions),
              ],
            ),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [intro, const SizedBox(height: 28), actions],
            ),
          );
    final body = LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 36 : kTidePagePad,
                vertical: 20,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
    if (!phone) return body;
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kPageWidth),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: kTidePagePad),
                  child: Masthead(),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// One of the two ways of the first screen (`.step`): a white card with a
/// sign in a tinted square, what it is called, and a line on when to take
/// it. All of it answers a tap.
class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.symbol,
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final Symbol symbol;
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: '$title. $hint',
      child: DecoratedBox(
        decoration: Tide.shadowOf(p, Tide.cardRadius),
        child: Material(
          color: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.cardRadius),
            side: BorderSide(color: p.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, box) {
                    const titleStyle = TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      height: 1.25,
                    );
                    final sign = Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SymbolIcon(symbol, size: 24, color: p.accent),
                    );
                    // With large letters on a narrow phone a long word has
                    // no room beside the sign: the sign goes above. And
                    // where it has none even then, the title is drawn as
                    // large as leaves its longest word whole.
                    final beside = wordsFit(
                      context,
                      title,
                      titleStyle,
                      box.maxWidth - 56,
                    );
                    final scaler = beside
                        ? MediaQuery.textScalerOf(context)
                        : wholeWordScaler(
                            context,
                            title,
                            titleStyle,
                            box.maxWidth,
                          );
                    final words = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          textScaler: scaler,
                          style: titleStyle.copyWith(color: p.ink),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hint,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: p.muted,
                          ),
                        ),
                      ],
                    );
                    if (!beside) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [sign, const SizedBox(height: 10), words],
                      );
                    }
                    return Row(
                      children: [
                        sign,
                        const SizedBox(width: 14),
                        Expanded(child: words),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line that says something is under way: a small turning circle, then
/// the words in the muted colour, read out when it appears.
class _Busy extends StatelessWidget {
  const _Busy(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: p.accent,
              backgroundColor: p.line,
              // Stands still where the system asks for less motion.
              value: MediaQuery.disableAnimationsOf(context) ? 0.25 : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.5, color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// How something ended: a sign, then the words, both in [color]; read
/// out when it appears.
class _Outcome extends StatelessWidget {
  const _Outcome(this.text, {required this.color, required this.symbol});

  final String text;
  final Color color;
  final Symbol symbol;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SymbolIcon(symbol, size: 17, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

/// One button of an [IntroPage]: its words, its sign, whether it is the
/// one thing to do, and what it does.
class IntroAction {
  const IntroAction(
    this.label, {
    required this.onPressed,
    this.primary = false,
    this.quiet = false,
    this.symbol,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// A lesser thing, beside what the screen is for: without a frame.
  final bool quiet;

  AppButtonKind get _kind => primary
      ? AppButtonKind.primary
      : (quiet ? AppButtonKind.quiet : AppButtonKind.base);
  final Symbol? symbol;
}

/// One of the first screens that asks for one thing (a phone's "allow
/// file access"), in the frame of the first start: the [emblem] in its
/// tinted square, a heading, a few words, and the buttons, the most
/// important first.
class IntroPage extends StatelessWidget {
  const IntroPage({
    super.key,
    required this.title,
    required this.text,
    required this.actions,
    required this.emblem,
  });

  /// What stands in the tinted square: a sign.
  final Widget emblem;
  final String title;
  final String text;
  final List<IntroAction> actions;

  @override
  Widget build(BuildContext context) => _Primer(
    emblem: emblem,
    title: title,
    text: text,
    steps: [
      for (final action in actions)
        TxButton(
          label: action.label,
          kind: action._kind,
          symbol: action.symbol,
          onPressed: action.onPressed,
        ),
    ],
  );
}

/// What a device shows before anything else while it has no key, as the
/// design's first screen: the app's mark, "Connect your devices", and the
/// two ways to have a key. **Set up my first device** makes one, and the
/// device is on its home at once; **Join my devices** takes the key of the
/// user's devices that have one ([showJoinDevices]). The key, once there,
/// starts its own search (`SendController`). Under the two, a link opens
/// the tutorial's film.
class CircleSetup extends StatelessWidget {
  const CircleSetup({super.key, required this.app, required this.joiner});

  final AppController app;
  final Joiner joiner;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final p = Palette.of(context);
    return _Primer(
      emblem: BrandMark(size: 36, color: p.accent),
      title: s.codeSetupTitle,
      text: s.circleSetupText,
      steps: [
        _Step(
          key: const ValueKey('step-first'),
          symbol: Symbol.plus,
          title: s.firstDevice,
          hint: s.firstDeviceHint,
          onTap: app.startFirstDevice,
        ),
        _Step(
          key: const ValueKey('step-join'),
          symbol: Symbol.keypad,
          title: s.joinMine,
          hint: s.joinMineHint,
          onTap: () => showJoinDevices(context, app, joiner),
        ),
        // Not a third way: the film that shows the two.
        Center(
          child: PrefsLink(
            key: const ValueKey('watch-tutorial'),
            label: s.watchTutorial,
            symbol: Symbol.play,
            onPressed: () => TutorialPage.open(context, app),
          ),
        ),
      ],
    );
  }
}

/// A button as wide as its page, 10 under what is above it.
Widget _pageButton(
  String label, {
  required VoidCallback? onPressed,
  Key? key,
  AppButtonKind kind = AppButtonKind.base,
  Color? back,
  Color? front,
}) => Padding(
  padding: const EdgeInsets.only(top: 10),
  child: TxButton(
    key: key,
    label: label,
    kind: kind,
    back: back,
    front: front,
    onPressed: onPressed,
  ),
);

/// The picture of which way the digits go, in the middle of a page.
Widget _pagePath(
  BuildContext context,
  AppController app, {
  required bool join,
}) {
  final s = app.strings;
  final p = Palette.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Center(
      child: CodePath(
        join: join,
        computer: !Device.phoneOf(context),
        here: s.codeHere,
        other: s.codeOther,
        color: join ? p.textInk : p.fileInk,
        scale: 1.25,
      ),
    ),
  );
}

// ------------------------------------------------------------- joining

/// Whether a join page added this device: kept apart from what the page is
/// closed with, because it may be left any way once the device is in.
class _Joined {
  bool added = false;
}

/// Opens **Join my devices**, as the design's page: where the six digits
/// come from, the picture with the arrow at this device, the field they
/// are typed into, then the search for the device that shows them, then
/// how it went. A page on a phone and in a computer's window; leaving it
/// stops the search, and nothing comes of it. `true` once this device was
/// added.
///
/// A device that has a key, and whose last search found [leaving] of its
/// devices, is told on the page that joining takes it away from them.
/// [fromSettings] puts "Settings" in the page's bar.
Future<bool> showJoinDevices(
  BuildContext context,
  AppController app,
  Joiner joiner, {
  int leaving = 0,
  bool fromSettings = false,
}) async {
  final joined = _Joined();
  final warns = app.hasKey && leaving > 0;
  await showPage<void>(
    context,
    builder: (_) => _JoinPage(
      app: app,
      joiner: joiner,
      joined: joined,
      warns: warns,
      fromSettings: fromSettings,
    ),
  );
  return joined.added;
}

/// How many of its devices this device leaves by joining others: those of
/// its last search that share its key.
int devicesToLeave(SendController send) =>
    send.devices.where((device) => !device.outdated).length;

class _JoinPage extends StatefulWidget {
  const _JoinPage({
    required this.app,
    required this.joiner,
    required this.joined,
    required this.warns,
    required this.fromSettings,
  });

  final AppController app;
  final Joiner joiner;
  final _Joined joined;
  final bool warns;
  final bool fromSettings;

  @override
  State<_JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<_JoinPage> {
  final _text = TextEditingController();

  /// The field's focus, which it loses while it is off during a search.
  final _focus = FocusNode();

  /// A search runs.
  bool _looking = false;

  /// **Join devices** was pressed with fewer than six digits; until they
  /// are changed.
  bool _incomplete = false;

  /// How the last typing ended; `null` while none has, and once the digits
  /// are changed.
  JoinResult? _result;

  /// The page is being left: nothing more is looked for.
  bool _leaving = false;

  @override
  void dispose() {
    // Taken down without being left the usual way.
    _leave();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Leaving stops the search at once, while the page still goes away:
  /// nothing comes of it, not even a key that comes meanwhile.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    if (_looking) widget.joiner.cancel();
  }

  bool get _added => _result == JoinResult.added;

  Future<void> _join() async {
    if (_leaving || _looking || _added) return;
    if (cleanCode(_text.text) == null) {
      setState(() => _incomplete = true);
      _focusField();
      return;
    }
    setState(() {
      _looking = true;
      _result = null;
    });
    var result = JoinResult.failed;
    try {
      result = await widget.joiner.join(_text.text);
    } catch (_) {
      // A key that came but could not be kept, or anything else that went
      // wrong: this device was not added.
      result = JoinResult.failed;
    } finally {
      if (result == JoinResult.added) widget.joined.added = true;
      // A page that is going away stays as it was.
      if (mounted && !_leaving) {
        setState(() {
          _looking = false;
          _result = result == JoinResult.cancelled ? null : result;
        });
        // Digits to type again: the field is ready for them.
        if (result == JoinResult.noMatch || result == JoinResult.newDigits) {
          _focusField();
        }
      }
    }
  }

  /// Gives the field the focus back once it is on again, after this frame.
  void _focusField() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !_leaving) _focus.requestFocus();
  });

  void _close() => Navigator.of(context).maybePop();

  /// What is wrong with what was typed, or how the search failed.
  String? get _error {
    final s = widget.app.strings;
    if (_incomplete) return s.joinIncomplete;
    return switch (_result) {
      null || JoinResult.added || JoinResult.cancelled => null,
      JoinResult.noMatch => s.joinNoMatch,
      JoinResult.nobodyAdding => s.joinNobody,
      JoinResult.failed => s.joinFailed,
      JoinResult.newDigits => s.joinNewDigits,
    };
  }

  /// The field, as the design's (`.ps-field input[data-pref-digits]`):
  /// large figures of one width in the middle, in two groups of three.
  Widget _field(BuildContext context) {
    final p = Palette.of(context);
    final style = TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: 5,
      height: 1.2,
      color: p.ink,
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    final bad = _error != null;
    // While the keyboard is elsewhere: a rim that is seen on a phone's
    // white field, as its other fields have ([fieldDecoration]).
    final rest = Device.phoneOf(context) ? p.muted : p.line;
    return TextField(
      controller: _text,
      focusNode: _focus,
      autofocus: true,
      enabled: !_looking,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: const [CodeFormatter()],
      onChanged: (_) => setState(() {
        _result = null;
        _incomplete = false;
      }),
      onSubmitted: (_) => _join(),
      style: style,
      decoration: fieldDecoration(context, hint: '••• •••').copyWith(
        hintStyle: style.copyWith(color: p.muted.withValues(alpha: 0.5)),
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: border(rest),
        enabledBorder: border(bad ? p.danger : rest),
        disabledBorder: border(p.line),
        focusedBorder: border(bad ? p.danger : p.accent, 2),
      ),
    );
  }

  /// The words over the field, which name it for a screen reader.
  Widget _labelled(BuildContext context) {
    final s = widget.app.strings;
    final p = Palette.of(context);
    return Semantics(
      container: true,
      label: s.sixDigitCode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              s.sixDigitCode,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(height: 7),
          _field(context),
        ],
      ),
    );
  }

  /// The page, which stops the search as soon as it is left: by its
  /// arrow, Cancel, Done, the system's Back or Escape.
  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _leave();
    },
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final app = widget.app;
    final s = app.strings;
    final p = Palette.of(context);
    final error = _error;
    return TidePage(
      barTitle: widget.fromSettings ? s.settings : null,
      title: _added ? s.connectedTitle : s.joinMine,
      width: kPrefsPageWidth + 2 * kTidePagePad,
      onBack: _close,
      onEscape: _close,
      // The field has the keyboard.
      takesFocus: _added,
      actions: const [],
      body: _added
          ? [
              PrefsNote(s.connectedText, lead: true),
              _Outcome(
                s.addedName(app.settings.name),
                color: p.good,
                symbol: Symbol.checkCircle,
              ),
              const SizedBox(height: 8),
              _pageButton(
                s.done,
                key: const ValueKey('join-done'),
                kind: AppButtonKind.primary,
                onPressed: _close,
              ),
            ]
          : [
              PrefsNote(s.joinText, lead: true),
              _pagePath(context, app, join: true),
              const SizedBox(height: 10),
              _labelled(context),
              if (error != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      error,
                      key: const ValueKey('join-error'),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: p.danger,
                      ),
                    ),
                  ),
                ),
              if (_looking)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _Busy(s.joinLooking),
                ),
              if (widget.warns)
                NoticeBox(
                  s.joinLeaves,
                  key: const ValueKey('join-leaves'),
                  warning: true,
                ),
              const SizedBox(height: 6),
              // The main button once the six digits are there; before
              // that a plain one, which answers with what is missing.
              _pageButton(
                s.joinButton,
                key: const ValueKey('join-go'),
                kind: cleanCode(_text.text) == null
                    ? AppButtonKind.base
                    : AppButtonKind.primary,
                onPressed: _looking ? null : _join,
              ),
              _pageButton(
                s.cancel,
                key: const ValueKey('join-cancel'),
                kind: AppButtonKind.quiet,
                onPressed: _close,
              ),
            ],
    );
  }
}

// --------------------------------------------------------------- asking

/// Asks before something that cannot be undone: the words, [action] and
/// **Cancel**; a page on a phone, a box on a computer. `true` on [action];
/// **Cancel**, or leaving it any other way, is `false`. A [danger] action
/// is drawn as one.
Future<bool> confirmBox(
  BuildContext context, {
  required Strings s,
  required String title,
  required String text,
  required String action,
  bool danger = false,
}) async {
  Widget build(BuildContext _) =>
      _Confirm(s: s, title: title, text: text, action: action, danger: danger);
  final yes = Device.phoneOf(context)
      ? await showPage<bool>(context, builder: build)
      : await showPanel<bool>(context, builder: build);
  return yes ?? false;
}

class _Confirm extends StatelessWidget {
  const _Confirm({
    required this.s,
    required this.title,
    required this.text,
    required this.action,
    required this.danger,
  });

  final Strings s;
  final String title;
  final String text;
  final String action;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    void answer(bool yes) => Navigator.of(context).pop(yes);
    final p = Palette.of(context);
    if (Device.phoneOf(context)) {
      return TidePage(
        title: title,
        onBack: () => Navigator.of(context).maybePop(),
        actions: const [],
        body: [
          PrefsNote(text, lead: true),
          TxButton(
            label: action,
            kind: danger ? AppButtonKind.stop : AppButtonKind.primary,
            onPressed: () => answer(true),
          ),
          _pageButton(s.cancel, onPressed: () => answer(false)),
        ],
      );
    }
    return Panel(
      title: title,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: action,
          kind: danger ? AppButtonKind.danger : AppButtonKind.primary,
          onPressed: () => answer(true),
        ),
      ],
      child: Text(
        text,
        style: TextStyle(fontSize: 14, height: 1.55, color: p.muted),
      ),
    );
  }
}

// -------------------------------------------------------- adding a device

/// The route of **Add another device** ([showAddDevice]).
Route<void> addDeviceRoute(
  BuildContext context,
  AppController app, {
  bool fromSettings = false,
}) => pageRoute<void>(
  context,
  builder: (_) => _AddingPage(app: app, fromSettings: fromSettings),
);

/// Opens **Add another device**, as the design's page: what the new device
/// is to do, the picture with the arrow away from this device, the six
/// digits it types and how long they still work; then how it ended. A
/// page on a phone and in a computer's window. Opening it opens the adding
/// ([AppController.openAdding]), and leaving it, whichever way, closes it.
/// [fromSettings] puts "Settings" in the page's bar.
Future<void> showAddDevice(
  BuildContext context,
  AppController app, {
  bool fromSettings = false,
}) =>
    Navigator.of(context)
        .push(addDeviceRoute(context, app, fromSettings: fromSettings));

class _AddingPage extends StatefulWidget {
  const _AddingPage({required this.app, required this.fromSettings});

  final AppController app;
  final bool fromSettings;

  @override
  State<_AddingPage> createState() => _AddingPageState();
}

class _AddingPageState extends State<_AddingPage> {
  AppController get _app => widget.app;

  /// The adding this page opened; `null` until it has, and on a device
  /// without a key, where nothing opens.
  Adding? _mine;

  /// The page is being left, or is gone.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Once this frame is built: opening tells the app's other screens,
    // which are not to be changed while this one is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  /// Opens the adding, with six new digits: when the page opens, and for
  /// **Show a new code** once the digits ran out or were tried too often.
  void _open() {
    if (!mounted || _leaving) return;
    final opening = _app.openAdding();
    // Open at once; what is waited for is the announcing.
    _mine = _app.adding;
    unawaited(opening);
  }

  @override
  void dispose() {
    // Taken down without being left: closed all the same, once the screens
    // are taken down, for the same reason.
    final mine = _mine;
    if (!_leaving && mine != null) {
      scheduleMicrotask(() => _app.closeAdding(only: mine));
    }
    _leaving = true;
    super.dispose();
  }

  /// Leaving closes what this page opened at once, while the page still
  /// goes away: its digits add no device meanwhile. An adding opened after
  /// it stays open.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    final mine = _mine;
    if (mine != null) _app.closeAdding(only: mine);
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _leave();
    },
    child: ListenableBuilder(
      listenable: _app,
      builder: (context, _) {
        // While it goes away it shows what it opened, as it was then: its
        // digits, not an empty page.
        final adding = _leaving ? _mine : _app.adding;
        if (adding == null) return _page(context, null);
        return ListenableBuilder(
          listenable: adding,
          builder: (context, _) => _page(context, adding),
        );
      },
    ),
  );

  Widget _page(BuildContext context, Adding? adding) {
    final s = _app.strings;
    final p = Palette.of(context);
    final state = adding?.state;
    final (String title, List<Widget> body) = switch (state) {
      JoinHostState.added => (
        s.connectedTitle,
        [
          PrefsNote(s.connectedText, lead: true),
          _Outcome(
            s.addedName(adding?.addedName ?? ''),
            color: p.good,
            symbol: Symbol.checkCircle,
          ),
          const SizedBox(height: 8),
          _pageButton(
            s.done,
            key: const ValueKey('adding-done'),
            kind: AppButtonKind.primary,
            onPressed: _close,
          ),
        ],
      ),
      JoinHostState.expired => (
        s.expiredTitle,
        [
          PrefsNote(s.addingExpired, lead: true),
          TxButton(
            key: const ValueKey('adding-new'),
            label: s.showNewCode,
            kind: AppButtonKind.primary,
            onPressed: _open,
          ),
        ],
      ),
      // Wrong tries may not be the user's own: anybody on the Wi-Fi can
      // try digits.
      JoinHostState.tooManyTries => (
        s.tooManyTitle,
        [
          PrefsNote(s.addingTooMany, lead: true),
          Padding(
            padding: const EdgeInsets.only(bottom: 19),
            child: Text(
              s.addingStrangers,
              style: TextStyle(fontSize: 14, height: 1.48, color: p.muted),
            ),
          ),
          TxButton(
            key: const ValueKey('adding-new'),
            label: s.showNewCode,
            kind: AppButtonKind.primary,
            onPressed: _open,
          ),
        ],
      ),
      // Open; or not open yet, or closed by the user: the page is going.
      null || JoinHostState.open || JoinHostState.cancelled => (
        s.addDevice,
        [
          PrefsNote(s.addingText, lead: true),
          _pagePath(context, _app, join: false),
          if (adding != null && state == JoinHostState.open) ...[
            CodeTicket(adding.digits, expires: s.addingOpenFor(adding.left)),
            PrefsNote(s.addingKeepOpen),
            // Words alone: nothing turns for the five minutes.
            Semantics(liveRegion: true, child: PrefsNote(s.addingWaiting)),
          ],
          const SizedBox(height: 8),
          _pageButton(
            s.cancel,
            key: const ValueKey('adding-cancel'),
            back: p.tint,
            front: p.accent,
            onPressed: _close,
          ),
        ],
      ),
    };
    return TidePage(
      barTitle: widget.fromSettings ? s.settings : null,
      title: title,
      width: kPrefsPageWidth + 2 * kTidePagePad,
      onBack: _close,
      onEscape: _close,
      actions: const [],
      body: body,
    );
  }
}

// ------------------------------------------------- encryption & recovery

/// Where **Encryption & recovery** stands.
enum _Recovery { about, asking, done }

/// Opens **Encryption & recovery**: what the shared key is, and, for a
/// lost device, **Reset encryption**. That asks on a page of its own,
/// which says that the sends under way stop and that every other device
/// has to be added again; **Cancel** there keeps the key. Then this device
/// has a key that no other device has ([AppController.startOver]), and the
/// page offers **Add another device** and **Done**.
Future<void> showRecovery(BuildContext context, AppController app) =>
    showPage<void>(context, builder: (_) => RecoveryPage(app: app));

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({super.key, required this.app});

  final AppController app;

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  var _stage = _Recovery.about;

  /// The new key is being made.
  bool _busy = false;

  void _close() => Navigator.of(context).maybePop();

  /// The way back: from the question to what was before it, with the key
  /// as it was; from anything else out of the page.
  void _back() {
    if (_stage == _Recovery.asking) {
      if (!_busy) setState(() => _stage = _Recovery.about);
    } else {
      _close();
    }
  }

  Future<void> _reset() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.app.startOver();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _stage = _Recovery.done;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final app = widget.app;
      final s = app.strings;
      final p = Palette.of(context);
      final (String title, List<Widget> body) = switch (_stage) {
        _Recovery.about => (
          s.recoveryTitle,
          [
            PrefsNote(s.recoveryText, lead: true),
            PrefsHeading(s.lostDevice, first: true),
            PrefsCard(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3, bottom: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PrefsNote(s.lostDeviceText),
                      _pageButton(
                        s.resetEncryption,
                        key: const ValueKey('recovery-reset'),
                        back: p.tint,
                        front: p.accent,
                        onPressed: () =>
                            setState(() => _stage = _Recovery.asking),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        _Recovery.asking => (
          s.resetTitle,
          [
            PrefsNote(s.resetWarning, lead: true),
            TxButton(
              key: const ValueKey('reset-confirm'),
              label: s.resetEncryption,
              kind: AppButtonKind.primary,
              back: dangerFillOf(context),
              front: Colors.white,
              onPressed: _busy ? null : _reset,
            ),
            _pageButton(
              s.cancel,
              key: const ValueKey('reset-cancel'),
              back: p.tint,
              front: p.accent,
              onPressed: _busy ? null : _back,
            ),
          ],
        ),
        _Recovery.done => (
          s.newKeyTitle,
          [
            Semantics(
              liveRegion: true,
              child: PrefsNote(s.newKeyText, lead: true),
            ),
            TxButton(
              key: const ValueKey('newkey-add'),
              label: s.addDevice,
              kind: AppButtonKind.primary,
              // In this page's place: Back from the digits is the settings.
              onPressed: () => Navigator.of(context).pushReplacement(
                addDeviceRoute(context, app, fromSettings: true),
              ),
            ),
            _pageButton(
              s.done,
              key: const ValueKey('newkey-done'),
              kind: AppButtonKind.quiet,
              onPressed: _close,
            ),
          ],
        ),
      };
      return PopScope<Object?>(
        canPop: _stage != _Recovery.asking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: TidePage(
          barTitle: s.settings,
          title: title,
          width: kPrefsPageWidth + 2 * kTidePagePad,
          onBack: _back,
          onEscape: _back,
          actions: const [],
          body: body,
        ),
      );
    },
  );
}
