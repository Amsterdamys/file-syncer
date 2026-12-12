import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'joiner.dart';
import 'l10n.dart';
import 'parts.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

/// How a field to type into looks: on a phone and on a computer.
InputDecoration fieldDecoration(BuildContext context, {String? hint}) {
  final p = Palette.of(context);
  final phone = Device.phoneOf(context);
  final radius = BorderRadius.circular(phone ? 12 : 8);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w400),
    filled: true,
    fillColor: phone ? p.surface : p.paper,
    hoverColor: Colors.transparent,
    isDense: true,
    counterText: '',
    contentPadding: phone
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 13)
        : const EdgeInsets.all(12),
    border: border(p.line),
    enabledBorder: border(phone ? p.muted : p.line),
    focusedBorder: border(p.accent, 2),
  );
}

/// The words above a field in a phone's sheet.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Palette.of(context).ink,
      ),
    ),
  );
}

/// Tells [onFront] each time the app comes back to the front: a phone's
/// app opened again, a computer's window made the active one or shown
/// again after it was hidden.
class OnFront extends StatefulWidget {
  const OnFront({super.key, required this.onFront, required this.child});

  final VoidCallback onFront;
  final Widget child;

  @override
  State<OnFront> createState() => _OnFrontState();
}

class _OnFrontState extends State<OnFront> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.onFront();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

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

/// Asks for another name for this device and gives it to [app].
Future<void> changeName(BuildContext context, AppController app) async {
  final name = await showNameBox(
    context,
    s: app.strings,
    name: app.settings.name,
  );
  if (name != null) await app.setName(name);
}

/// Opens the page (on a phone) or the box (on a computer) this device's
/// [name] is changed in, in the language [s]; what was typed on Save,
/// `null` when it was left.
Future<String?> showNameBox(
  BuildContext context, {
  required Strings s,
  required String name,
}) {
  Widget build(BuildContext _) => _NameBox(s: s, name: name);
  return Device.phoneOf(context)
      ? showPage<String>(context, builder: build)
      : showPanel<String>(context, builder: build);
}

/// Where the name is changed: one state (the text, Save, the field's rules)
/// and two layouts. On a phone a page as the design's `android-name.png`:
/// the way back (which leaves the name as it was), the title, the words
/// about who sees it, the field, and Save. On a computer a box with the
/// field, Cancel and Save.
class _NameBox extends StatefulWidget {
  const _NameBox({required this.s, required this.name});

  final Strings s;
  final String name;

  @override
  State<_NameBox> createState() => _NameBoxState();
}

class _NameBoxState extends State<_NameBox> {
  late final _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _blank => _text.text.trim().isEmpty;

  void _save() {
    if (!_blank) Navigator.of(context).pop(_text.text);
  }

  /// The field, the same on both: at most [kMaxNameLength] letters, each
  /// word capital, Done saves.
  Widget _field(TextStyle style, InputDecoration decoration) => TextField(
    controller: _text,
    autofocus: true,
    maxLength: kMaxNameLength,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.words,
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => _save(),
    style: style,
    decoration: decoration,
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    if (Device.phoneOf(context)) {
      OutlineInputBorder border(Color color, [double width = 1]) =>
          OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide(color: color, width: width),
          );
      return AuxPage(
        title: s.deviceName,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: () => Navigator.of(context).maybePop(),
        body: [
          Semantics(
            container: true,
            label: s.nameHint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      s.nameHint,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                  ),
                ),
                _field(
                  TextStyle(fontSize: 17, color: p.ink),
                  fieldDecoration(context).copyWith(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: border(p.line),
                    enabledBorder: border(p.line),
                    focusedBorder: border(p.accent, 2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TxButton(
            label: s.save,
            kind: AppButtonKind.primary,
            onPressed: _blank ? null : _save,
          ),
        ],
      );
    }
    return Panel(
      title: s.deviceName,
      symbol: Symbol.edit,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: s.save,
          kind: AppButtonKind.primary,
          onPressed: _blank ? null : _save,
        ),
      ],
      child: Semantics(
        container: true,
        label: s.nameHint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: _FieldLabel(s.nameHint)),
            _field(
              TextStyle(fontSize: 16, color: p.ink),
              fieldDecoration(context),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------- the first screens' parts

/// A part of a phone's page, with the room the design leaves above and
/// under it (`settings.css`).
class _Spaced {
  const _Spaced(this.child, {this.top = 0, this.bottom = 0});

  final Widget child;
  final double top;
  final double bottom;
}

/// [parts] one under the other as a browser stands them: between two of
/// them the larger of the room under the one and the room above the other.
List<Widget> _stacked(List<_Spaced> parts) => [
  for (final (i, part) in parts.indexed) ...[
    SizedBox(
      height: i == 0 ? part.top : math.max(parts[i - 1].bottom, part.top),
    ),
    part.child,
  ],
];

/// `.aux>p` (`settings.css:6`): muted words, 14 on 1.5, with 9 above them
/// and 14 under.
_Spaced _auxText(BuildContext context, String text) => _Spaced(
  Text(
    text,
    style: TextStyle(
      fontSize: 14,
      height: 1.5,
      color: Palette.of(context).muted,
    ),
  ),
  top: 9,
  bottom: 14,
);

/// `.aux-btn` (`settings.css:16-18`): a button across the page, 9 under
/// what is above it.
_Spaced _auxButton(
  String label, {
  required VoidCallback? onPressed,
  AppButtonKind kind = AppButtonKind.base,
  Symbol? symbol,
}) => _Spaced(
  TxButton(label: label, kind: kind, symbol: symbol, onPressed: onPressed),
  top: 9,
);

/// `.dp-dialog p` (`preferences.css:52-53`): muted words, 14 on 1.55.
class _DeskText extends StatelessWidget {
  const _DeskText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 14,
      height: 1.55,
      color: Palette.of(context).muted,
    ),
  );
}

/// [child] in the accent, in a square of the tint at the start of the
/// line: `.aux-emblem` on a phone, 60 rounded 15 (`settings.css:22`);
/// `.dp-emblem` on a computer, 46 rounded 12 (`preferences.css:56`).
class _Emblem extends StatelessWidget {
  const _Emblem({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final phone = Device.phoneOf(context);
    return ExcludeSemantics(
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          width: phone ? 60 : 46,
          height: phone ? 60 : 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Palette.of(context).tint,
            borderRadius: BorderRadius.circular(phone ? 15 : 12),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A computer's first screen, as the design's `.dp-centered > .dp-dialog`
/// (`preferences.css:49-56`): a card at most 458 wide in the middle of
/// what the window has left, scrolling where it does not fit; in it,
/// 15 apart, the [emblem], the title and the [body], and the [buttons] in
/// a row at the end, the most important last.
class _DeskCard extends StatelessWidget {
  const _DeskCard({
    required this.title,
    required this.body,
    required this.buttons,
    this.emblem,
  });

  final Widget? emblem;
  final String title;
  final List<Widget> body;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // The design measures the window's whole width (`cqw`).
    final width = MediaQuery.sizeOf(context).width;
    final heading = deskHeadingSize(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all((width * 0.045).clamp(13.0, 42.0)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 458),
          child: Container(
            padding: EdgeInsets.all((width * 0.04).clamp(17.0, 29.0)),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 15,
              children: [
                if (emblem case final emblem?) _Emblem(child: emblem),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textScaler: headingScaler(context),
                    style: TextStyle(
                      fontSize: heading,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.045 * heading,
                      height: 1.13,
                      color: p.ink,
                    ),
                  ),
                ),
                ...body,
                // `.dp-buttons`: 4 more above them.
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 7,
                    runSpacing: 7,
                    children: buttons,
                  ),
                ),
              ],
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

// ------------------------------------------------------ the first screens

/// One button of an [IntroPage]: its words, its sign, whether it is the
/// one thing to do, and what it does.
class IntroAction {
  const IntroAction(
    this.label, {
    required this.onPressed,
    this.primary = false,
    this.symbol,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final Symbol? symbol;
}

/// One of the first screens, on a page of its own: perhaps an [emblem], a
/// heading, a few words, and what to do, the most important first.
///
/// On a phone it is the design's `.aux` page (`settings.css`): the bar
/// with the app's name (a first screen has nothing to go back to), the
/// title, the emblem, the words, and the buttons across the page, one
/// under the other. On a computer it is the design's card in the middle
/// of the window (`.dp-dialog`, `preferences.css:49-56`), with the buttons
/// in a row at its end, the most important last.
class IntroPage extends StatelessWidget {
  const IntroPage({
    super.key,
    required this.title,
    required this.text,
    required this.actions,
    this.emblem,
  });

  /// What stands in the tinted square: a sign, or the app's mark.
  final Widget? emblem;
  final String title;
  final String text;
  final List<IntroAction> actions;

  @override
  Widget build(BuildContext context) =>
      Device.phoneOf(context) ? _phone(context) : _desk(context);

  Widget _phone(BuildContext context) => AuxPage(
    title: title,
    body: _stacked([
      if (emblem case final emblem?) _Spaced(_Emblem(child: emblem)),
      _auxText(context, text),
      for (final action in actions)
        _auxButton(
          action.label,
          kind: action.primary ? AppButtonKind.primary : AppButtonKind.base,
          symbol: action.symbol,
          onPressed: action.onPressed,
        ),
    ]),
  );

  Widget _desk(BuildContext context) => _DeskCard(
    emblem: emblem,
    title: title,
    body: [_DeskText(text)],
    buttons: [
      for (final action in actions.reversed)
        AppButton(
          label: action.label,
          kind: action.primary ? AppButtonKind.primary : AppButtonKind.base,
          symbol: action.symbol,
          onPressed: action.onPressed,
        ),
    ],
  );
}

/// What a device shows before anything else while it has no key, as the
/// design's setup screen: what the key is, and the two ways to have one.
/// **This is my first device** makes a key; **Add to my devices** joins
/// the user's devices that have one ([showJoinBox]). [onDone] is called
/// once this device has its key.
class CircleSetup extends StatelessWidget {
  const CircleSetup({
    super.key,
    required this.app,
    required this.joiner,
    this.onDone,
  });

  final AppController app;
  final Joiner joiner;
  final VoidCallback? onDone;

  Future<void> _first() async {
    await app.startFirstDevice();
    if (app.hasKey) onDone?.call();
  }

  Future<void> _join(BuildContext context) async {
    if (await showJoinBox(context, app, joiner)) onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final p = Palette.of(context);
    return IntroPage(
      // The computer's card has the app's mark above its title
      // (`preferences.js:137`); the phone's page has none (`settings.js:36`).
      emblem: Device.phoneOf(context)
          ? null
          : BrandMark(size: 25, color: p.accent),
      title: s.codeSetupTitle,
      text: s.circleSetupText,
      actions: [
        IntroAction(
          s.firstDevice,
          primary: true,
          symbol: Symbol.plus,
          onPressed: _first,
        ),
        IntroAction(s.addToMine, onPressed: () => _join(context)),
      ],
    );
  }
}

// ------------------------------------------------------------- joining

/// Whether a join box added this device: kept apart from what the box is
/// closed with, because it may be left any way once the device is in.
class _Joined {
  bool added = false;
}

/// Opens **Add to my devices** (on the first start) or **Join other
/// devices** (in the settings), as the design's enter-code screen: the six
/// digits that another device of the user's shows under **Add a device**,
/// typed here, then the search for that device, then how it went. A page
/// on a phone, a box on a computer; leaving it stops the search, and
/// nothing comes of it. `true` once this device was added.
///
/// A device that has a key, and whose last search found [leaving] of its
/// devices, first says that it will leave them, and goes on only on
/// **Continue**.
Future<bool> showJoinBox(
  BuildContext context,
  AppController app,
  Joiner joiner, {
  int leaving = 0,
}) async {
  final s = app.strings;
  if (app.hasKey && leaving > 0) {
    final go = await confirmBox(
      context,
      s: s,
      title: s.joinOther,
      text: s.leaveWarning(leaving),
      action: s.continueButton,
    );
    if (!go || !context.mounted) return false;
  }
  final joined = _Joined();
  Widget build(BuildContext _) =>
      _JoinBox(app: app, joiner: joiner, joined: joined);
  if (Device.phoneOf(context)) {
    await showPage<void>(context, builder: build);
  } else {
    await showPanel<void>(context, builder: build);
  }
  return joined.added;
}

/// How many of its devices this device leaves by joining others: those of
/// its last search that share its key.
int devicesToLeave(SendController send) =>
    send.devices.where((device) => !device.outdated).length;

class _JoinBox extends StatefulWidget {
  const _JoinBox({
    required this.app,
    required this.joiner,
    required this.joined,
  });

  final AppController app;
  final Joiner joiner;
  final _Joined joined;

  @override
  State<_JoinBox> createState() => _JoinBoxState();
}

class _JoinBoxState extends State<_JoinBox> {
  final _text = TextEditingController();

  /// The field's focus, which it loses while it is off during a search.
  final _focus = FocusNode();

  /// The button that led here: on the first start, or in the settings.
  late final String _title = widget.app.hasKey
      ? widget.app.strings.joinOther
      : widget.app.strings.addToMine;

  /// A search runs.
  bool _looking = false;

  /// How the last typing ended; `null` while none has, and once the digits
  /// are changed.
  JoinResult? _result;

  /// The page or box is being left: nothing more is looked for.
  bool _leaving = false;

  @override
  void dispose() {
    // Taken down without being left the usual way.
    _leave();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Leaving stops the search at once, while the page or box still goes
  /// away: nothing comes of it, not even a key that comes meanwhile.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    if (_looking) widget.joiner.cancel();
  }

  bool get _added => _result == JoinResult.added;

  bool get _canJoin =>
      !_leaving && !_looking && !_added && cleanCode(_text.text) != null;

  Future<void> _join() async {
    if (!_canJoin) return;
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
      // A page or box that is going away stays as it was.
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

  /// The search, or how it ended.
  Widget? _status(BuildContext context) {
    final s = widget.app.strings;
    final p = Palette.of(context);
    if (_looking) return _Busy(s.joinLooking);
    final failed = switch (_result) {
      null || JoinResult.added || JoinResult.cancelled => null,
      JoinResult.noMatch => s.joinNoMatch,
      JoinResult.nobodyAdding => s.joinNobody,
      JoinResult.failed => s.joinFailed,
      JoinResult.newDigits => s.joinNewDigits,
    };
    if (failed == null) return null;
    return _Outcome(failed, color: p.danger, symbol: Symbol.alert);
  }

  /// The field, as the design's code input: on a phone `.aux input` with
  /// `.aux-code-input` (`settings.css:19-20`, weight 650), on a computer
  /// `.dp-field input` with `.dp-code-input` (`preferences.css:58-59`),
  /// whose weight is the label's 560 (`font:inherit`,
  /// `preferences.css:11`). Flutter's nearest weight is 600 for both.
  Widget _field(BuildContext context, {required bool phone}) {
    final p = Palette.of(context);
    final size = phone ? 32.0 : 16.0;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: size * 0.12,
      height: 1.2,
      color: p.ink,
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(phone ? 9 : 8),
          borderSide: BorderSide(color: color, width: width),
        );
    final edge = phone ? p.line : p.muted;
    return TextField(
      controller: _text,
      focusNode: _focus,
      autofocus: true,
      enabled: !_looking,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: const [CodeFormatter()],
      onChanged: (_) => setState(() => _result = null),
      onSubmitted: (_) => _join(),
      style: style,
      decoration: fieldDecoration(context, hint: '••• •••').copyWith(
        hintStyle: style.copyWith(color: p.muted),
        fillColor: p.surface,
        contentPadding: phone
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 13)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: border(edge),
        enabledBorder: border(edge),
        disabledBorder: border(p.line),
        focusedBorder: border(p.accent, 2),
      ),
    );
  }

  /// The words over the field, which name it for a screen reader: on a
  /// phone `.aux-label` (`settings.css:19`), on a computer `.dp-field`
  /// (`preferences.css:57`).
  Widget _labelled(BuildContext context, {required bool phone}) {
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
                fontSize: 13,
                fontWeight: phone ? FontWeight.w500 : FontWeight.w600,
                color: phone ? p.muted : p.ink,
              ),
            ),
          ),
          SizedBox(height: phone ? 6 : 7),
          _field(context, phone: phone),
        ],
      ),
    );
  }

  /// The page or box, which stops the search as soon as it is left: by
  /// its arrow, Cancel, Done, the system's Back, Escape or a click beside
  /// it.
  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _leave();
    },
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final s = widget.app.strings;
    final p = Palette.of(context);
    final added = _Outcome(
      s.addedName(widget.app.settings.name),
      color: p.good,
      symbol: Symbol.checkCircle,
    );
    final status = _status(context);
    if (Device.phoneOf(context)) {
      return AuxPage(
        title: _title,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: _close,
        body: _stacked([
          if (_added) ...[
            _Spaced(added, top: 9, bottom: 14),
            _auxButton(s.done, kind: AppButtonKind.primary, onPressed: _close),
          ] else ...[
            _Spaced(_labelled(context, phone: true), bottom: 16),
            _auxText(context, s.joinText),
            if (status != null) _Spaced(status, bottom: 14),
            _auxButton(
              s.joinButton,
              kind: AppButtonKind.primary,
              onPressed: _canJoin ? _join : null,
            ),
          ],
        ]),
      );
    }
    if (_added) {
      return Panel(
        title: _title,
        actions: [
          AppButton(
            label: s.done,
            kind: AppButtonKind.primary,
            onPressed: _close,
          ),
        ],
        child: added,
      );
    }
    return Panel(
      title: _title,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: s.joinButton,
          kind: AppButtonKind.primary,
          onPressed: _canJoin ? _join : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 15,
        children: [
          _labelled(context, phone: false),
          _DeskText(s.joinText),
          ?status,
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- asking

/// Asks before something that cannot be undone, as the design's
/// change-code screen: the words, [action] and **Cancel**; a page on a
/// phone, a box on a computer. `true` on [action]; **Cancel**, or leaving
/// it any other way, is `false`. A [danger] action is drawn as one.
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
    if (Device.phoneOf(context)) {
      return AuxPage(
        title: title,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: () => Navigator.of(context).maybePop(),
        body: _stacked([
          _auxText(context, text),
          _auxButton(
            action,
            kind: danger ? AppButtonKind.stop : AppButtonKind.primary,
            onPressed: () => answer(true),
          ),
          _auxButton(s.cancel, onPressed: () => answer(false)),
        ]),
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
      child: _DeskText(text),
    );
  }
}

// -------------------------------------------------------- adding a device

/// Opens **Add a device**, as the design's created screen: what the new
/// device is to do, the six digits it types, how long they still work, and
/// how it stands; then how it ended. A page on a phone, a box on a
/// computer. Opening it opens Add a device ([AppController.openAdding]),
/// and leaving it, whichever way, closes it.
Future<void> showAddingBox(BuildContext context, AppController app) {
  Widget build(BuildContext _) => _AddingBox(app: app);
  return Device.phoneOf(context)
      ? showPage<void>(context, builder: build)
      : showPanel<void>(context, builder: build);
}

class _AddingBox extends StatefulWidget {
  const _AddingBox({required this.app});

  final AppController app;

  @override
  State<_AddingBox> createState() => _AddingBoxState();
}

class _AddingBoxState extends State<_AddingBox> {
  AppController get _app => widget.app;

  /// The **Add a device** this box opened; `null` until it has, and on a
  /// device without a key, where nothing opens.
  Adding? _mine;

  /// The box is being left, or is gone.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Once this frame is built: opening tells the app's other screens,
    // which are not to be changed while this one is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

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

  /// Leaving closes what this box opened at once, while the box still goes
  /// away: its digits add no device meanwhile. An **Add a device** opened
  /// after it stays open.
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
        // digits, not an empty box.
        final adding = _leaving ? _mine : _app.adding;
        if (adding == null) return _box(context, null);
        return ListenableBuilder(
          listenable: adding,
          builder: (context, _) => _box(context, adding),
        );
      },
    ),
  );

  /// How it ended, with the line that goes with it; `null` while it is
  /// open, or not open yet.
  (Widget, String?)? _ending(BuildContext context, Adding? adding) {
    final s = _app.strings;
    final p = Palette.of(context);
    return switch (adding?.state) {
      // Closed by the user: the box is going.
      null || JoinHostState.open || JoinHostState.cancelled => null,
      JoinHostState.added => (
        _Outcome(
          s.addedName(adding?.addedName ?? ''),
          color: p.good,
          symbol: Symbol.checkCircle,
        ),
        null,
      ),
      // Wrong tries may not be the user's own: anybody on the Wi-Fi can
      // try digits.
      JoinHostState.tooManyTries => (
        _Outcome(s.addingTooMany, color: p.danger, symbol: Symbol.alert),
        s.addingStrangers,
      ),
      JoinHostState.expired => (
        _Outcome(s.addingExpired, color: p.warning, symbol: Symbol.clock),
        null,
      ),
    };
  }

  /// How long the digits still work, under them in the middle, in
  /// figures of one width so that the line keeps still while it counts.
  Widget _left(BuildContext context, Adding adding) => Text(
    _app.strings.addingOpenFor(adding.left),
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 14,
      height: 1.5,
      color: Palette.of(context).muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _box(BuildContext context, Adding? adding) {
    final s = _app.strings;
    final p = Palette.of(context);
    final open = adding != null && adding.state == JoinHostState.open;
    final ending = _ending(context, adding);
    Widget note(String text) =>
        Text(text, style: TextStyle(fontSize: 13, height: 1.5, color: p.muted));
    if (Device.phoneOf(context)) {
      return AuxPage(
        title: s.addDevice,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: _close,
        body: _stacked([
          if (open) ...[
            _auxText(context, s.addingText),
            _Spaced(CodeTicket(adding.digits)),
            _Spaced(_left(context, adding), top: 9),
            _auxText(context, s.addingWaiting),
          ],
          if (ending case (final outcome, final line)) ...[
            _Spaced(outcome, top: 9, bottom: line == null ? 14 : 8),
            if (line != null) _Spaced(note(line), bottom: 14),
          ],
          if (ending == null)
            _auxButton(s.cancel, onPressed: _close)
          else
            _auxButton(s.done, kind: AppButtonKind.primary, onPressed: _close),
        ]),
      );
    }
    return Panel(
      title: s.addDevice,
      cancelLabel: ending == null ? s.cancel : null,
      actions: [
        if (ending != null)
          AppButton(
            label: s.done,
            kind: AppButtonKind.primary,
            onPressed: _close,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 15,
        children: [
          if (open) ...[
            _DeskText(s.addingText),
            CodeTicket(adding.digits),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 9,
              children: [_left(context, adding), _DeskText(s.addingWaiting)],
            ),
          ],
          if (ending case (final outcome, final line)) ...[
            outcome,
            if (line != null) note(line),
          ],
        ],
      ),
    );
  }
}

/// **Start over with a new key**: asks first, then this device has a key
/// that no other device has, and every other one has to be added again.
Future<void> startOverWithNewKey(
  BuildContext context,
  AppController app,
) async {
  final s = app.strings;
  final yes = await confirmBox(
    context,
    s: s,
    title: s.startOver,
    text: s.startOverWarning,
    action: s.startOverButton,
    danger: true,
  );
  if (yes) await app.startOver();
}

/// How Flutter names a language of the interface. Serbian is written in
/// Latin letters here.
Locale localeOf(Lang lang) => switch (lang) {
  Lang.en => const Locale('en'),
  Lang.ru => const Locale('ru'),
  Lang.sr => const Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn'),
};

/// The languages to choose from, each under the words it is shown by, in
/// the language [s]: the system's first (its key is empty), then the app's
/// own, each under its own name.
Map<String, String> languageChoices(Strings s) => {
  '': s.systemDefault,
  for (final lang in Lang.values) lang.code: stringsOf(lang).languageName,
};

/// Which of [languageChoices] is in force for [app].
String languageChoice(AppController app) {
  final chosen = app.settings.language;
  return Lang.values.any((lang) => lang.code == chosen) ? chosen! : '';
}

/// Sets the language to the one of [languageChoices] under [key].
Future<void> chooseLanguage(AppController app, String key) =>
    app.setLanguage(key.isEmpty ? null : key);

/// The app around [home], in the language of [app], so the words Flutter
/// brings itself ("Paste", "Back") are in it too, and in the design's
/// colours for light and dark. [phone] says which kind of device the parts
/// are drawn for; left out, the system the app runs on decides.
class LocalizedApp extends StatelessWidget {
  const LocalizedApp({
    super.key,
    required this.app,
    required this.home,
    this.navigatorKey,
    this.phone,
  });

  final AppController app;
  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool? phone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final material = MaterialApp(
        title: 'File Syncer',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        locale: localeOf(app.strings.lang),
        supportedLocales: [for (final lang in Lang.values) localeOf(lang)],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(Brightness.light, desktop: phone == false),
        darkTheme: appTheme(Brightness.dark, desktop: phone == false),
        // No page has a bar of its own to tell the system which colour its
        // clock and its buttons should have over the app's background.
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          final signs = dark ? Brightness.light : Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: signs,
              statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: Palette.of(context).paper,
              systemNavigationBarIconBrightness: signs,
              // Newer Androids draw the app behind the bar and ignore the
              // colour; with three buttons they would lay a pale veil
              // over the page instead.
              systemNavigationBarContrastEnforced: false,
            ),
            child: child!,
          );
        },
        home: home,
      );
      return switch (phone) {
        final phone? => Device(phone: phone, child: material),
        null => material,
      };
    },
  );
}
