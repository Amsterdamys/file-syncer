import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'send_controller.dart';
import 'settings.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'text.dart';

/// The one status of a device, for both directions.
Status statusOf(AppController app, SendController send) => status(
  s: app.strings,
  now: app.now(),
  problem: app.problem,
  sending: send.sending,
  receiving: app.receiving,
  sendingProgress: send.progress,
  receivingProgress: app.receivingProgress,
  waiting: send.waiting?.line(app.strings),
  waitingDetail: send.waiting?.detail(app.strings),
  waitingSince: send.waiting?.since,
  sent: send.lastSent,
  sentOk: send.lastSentOk,
  received: app.lastReceived,
  hasTarget: send.target != null,
);

/// The status of the device as both kinds of device show it, with what a
/// transfer under way adds: how far it is, and the Cancel that stops what
/// the line is about: the send that runs, the files that arrive, or the
/// sends that wait for their device.
StatusView statusView(
  AppController app,
  SendController send, {
  String? warning,
}) {
  final s = app.strings;
  final state = statusOf(app, send);
  return StatusView(
    line: state.line,
    tone: state.tone,
    label: s.transferStatus,
    warning: warning,
    fraction: state.progress?.fraction,
    detail: state.progress?.line(s) ?? state.detail,
    also: state.also,
    onCancel: switch (state.tone) {
      Tone.sending when send.canCancel => send.cancel,
      Tone.receiving when app.canCancelReceiving => app.cancelReceiving,
      Tone.waiting => send.cancelWaiting,
      _ => null,
    },
    cancelLabel: s.cancel,
    // Whatever popup was put away opens again, whichever line stands
    // here: a problem may hide the line of a send or of an arrival.
    onTap: send.canShowCurrent || app.canShowArrival
        ? () {
            if (send.canShowCurrent) send.showCurrent();
            if (app.canShowArrival) app.showArrival();
          }
        : null,
  );
}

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

/// Shows the device files are sent to, or "Choose a device". A tap starts
/// a search and opens the list of devices found on the Wi-Fi. While a send
/// runs the destination stays as it is.
class SendToButton extends StatelessWidget {
  const SendToButton({super.key, required this.send});

  final SendController send;

  void _open(BuildContext context) {
    send.search();
    showPanel<void>(context, builder: (_) => DeviceList(send: send));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([send, send.app]),
    builder: (context, _) {
      final s = send.app.strings;
      final names = [for (final device in send.targets) device.name];
      return TargetPanel(
        label: s.sendTo,
        name: names.isEmpty ? s.chooseDevice : s.names(names),
        names: names,
        listed: s.listed,
        chosen: names.isNotEmpty,
        onTap: send.running ? null : () => _open(context),
      );
    },
  );
}

/// The devices to send to: those found on the Wi-Fi right now, by name,
/// and each chosen one that was not found, which says so. A tap ticks a
/// device or unticks it, **Select all** ticks every one that is listed,
/// and **Done** makes the ticked ones the chosen ones. Leaving the list
/// any other way leaves the choice as it was. The devices show up as
/// they answer, while the search goes on. A device that was ticked or
/// unticked here stays listed while the list is open, also when a search
/// no longer finds it: it then says so, as a chosen one does.
class DeviceList extends StatefulWidget {
  const DeviceList({super.key, required this.send});

  final SendController send;

  @override
  State<DeviceList> createState() => _DeviceListState();
}

class _DeviceListState extends State<DeviceList> {
  /// The ids that are ticked, once the user has ticked or unticked
  /// something; before that the list shows the choice as it is, also
  /// when a search changes it meanwhile (a device that is alone on the
  /// Wi-Fi is chosen by itself before the first choice).
  Set<String>? _ticked;

  Set<String> get _shown =>
      _ticked ?? {for (final device in widget.send.targets) device.id};

  /// Each device a row was shown for since the list opened, by id.
  final _seen = <String, SavedDevice>{};

  /// The devices the user ticked or unticked here.
  final _touched = <String>{};

  /// The rows: [SendController.choices], then each device that was
  /// touched here and is no longer among them, as not found. Without
  /// that, a device ticked a moment before a search ended without it
  /// would vanish with its tick.
  List<DeviceChoice> get _rows {
    final rows = widget.send.choices;
    for (final row in rows) {
      _seen[row.device.id] = row.device;
    }
    return [
      ...rows,
      for (final id in _touched)
        if (!rows.any((row) => row.device.id == id))
          if (_seen[id] case final device?)
            DeviceChoice(device, found: false, chosen: false),
    ];
  }

  void _toggle(String id) => setState(() {
    final ticked = {..._shown};
    if (!ticked.remove(id)) ticked.add(id);
    _ticked = ticked;
    _touched.add(id);
  });

  void _all() => setState(() {
    final ids = {for (final row in _rows) row.device.id};
    _ticked = ids;
    _touched.addAll(ids);
  });

  void _done() {
    final ticked = _shown;
    final rows = _rows;
    // Closed first: a second tap while the choice is saved must not
    // close the screen underneath.
    Navigator.of(context).pop();
    widget.send.chooseDevices(
      [
        for (final row in rows)
          if (ticked.contains(row.device.id)) row.device.id,
      ],
      gone: [
        for (final row in rows)
          if (!row.found) row.device,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final send = widget.send;
    return ListenableBuilder(
      listenable: Listenable.merge([send, send.app]),
      builder: (context, _) {
        final s = send.app.strings;
        final phone = Device.phoneOf(context);
        final rows = _rows;
        final ticked = _shown;
        // Nothing answered: what to check, and a way to look again.
        final nothing = send.devices.isEmpty && !send.searching;
        return Panel(
          title: s.chooseDevices,
          symbol: Symbol.wifi,
          description: !phone && rows.isNotEmpty ? s.deviceHint : null,
          cancelLabel: s.cancel,
          actions: [
            if (rows.isNotEmpty)
              AppButton(
                label: s.done,
                kind: AppButtonKind.primary,
                onPressed: _done,
              ),
            if (nothing)
              AppButton(
                label: s.searchAgain,
                kind: rows.isEmpty ? AppButtonKind.primary : AppButtonKind.base,
                symbol: phone ? Symbol.search : null,
                onPressed: send.search,
              ),
          ],
          aside: rows.length > 1
              ? AppButton(
                  label: s.selectAll,
                  kind: phone ? AppButtonKind.base : AppButtonKind.link,
                  onPressed: _all,
                )
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // A gap between the lines, none after the last.
            spacing: phone ? 8 : 15,
            children: [
              for (final row in rows)
                DeviceOption(
                  name: row.device.name,
                  chosen: ticked.contains(row.device.id),
                  note: row.found ? null : s.notFoundNow,
                  onTap: () => _toggle(row.device.id),
                ),
              if (send.searching)
                _Searching(s.searching)
              else if (nothing)
                _NoDevices(title: s.noDevices, help: s.noDevicesHelp),
            ],
          ),
        );
      },
    );
  }
}

/// The frame around one line of the list of devices.
BoxDecoration _optionFrame(BuildContext context) {
  final p = Palette.of(context);
  final phone = Device.phoneOf(context);
  return BoxDecoration(
    color: phone ? p.surface : p.paper,
    borderRadius: BorderRadius.circular(phone ? 12 : 8),
    border: Border.all(color: p.line),
  );
}

/// One device in the list, with a box that is ticked when it is one of
/// the [chosen], and a [note] after its name (that it was not found).
class DeviceOption extends StatelessWidget {
  const DeviceOption({
    super.key,
    required this.name,
    required this.chosen,
    required this.onTap,
    this.note,
  });

  final String name;
  final bool chosen;
  final VoidCallback onTap;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final radius = BorderRadius.circular(phone ? 12 : 8);
    final side = phone ? 24.0 : 17.0;
    final box = Container(
      width: side,
      height: side,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: chosen ? p.accent : p.surface,
        borderRadius: BorderRadius.circular(phone ? 7 : 5),
        border: Border.all(color: chosen ? p.accent : p.muted, width: 1.5),
      ),
      child: chosen
          ? SymbolIcon(Symbol.check, size: phone ? 16 : 12, color: p.onAccent)
          : null,
    );
    // The app's own mark stands for "a device with File Syncer": whether
    // it is a phone or a computer is not known.
    final mark = phone
        ? Container(
            width: 45,
            height: 45,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: BrandMark(size: 25, color: p.ink),
          )
        : BrandMark(size: 21, color: p.ink);
    final note = this.note;
    return Semantics(
      button: true,
      checked: chosen,
      label: note == null ? name : '$name, $note',
      child: Material(
        color: phone ? p.surface : p.paper,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.all(phone ? 10 : 13),
              child: Row(
                children: [
                  box,
                  SizedBox(width: phone ? 12 : 10),
                  mark,
                  SizedBox(width: phone ? 12 : 10),
                  // The note stands at the end of the name's line, and
                  // under the name when the two don't fit side by side
                  // (a long name, large text).
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: phone ? 17 : 13,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: p.ink,
                          ),
                        ),
                        if (note != null)
                          Text(
                            note,
                            style: TextStyle(
                              fontSize: phone ? 13 : 11.5,
                              height: 1.3,
                              color: p.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final side = phone ? 18.0 : 16.0;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: phone
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 17)
            : const EdgeInsets.all(13),
        decoration: _optionFrame(context),
        child: Row(
          children: [
            SizedBox.square(
              dimension: side,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: p.accent,
                backgroundColor: p.line,
                // Stands still where the system asks for less motion.
                value: MediaQuery.disableAnimationsOf(context) ? 0.25 : null,
              ),
            ),
            SizedBox(width: phone ? 12 : 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: phone ? 15 : 13, color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoDevices extends StatelessWidget {
  const _NoDevices({required this.title, required this.help});

  final String title;
  final String help;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final heading = Text(
      title,
      style: TextStyle(
        fontSize: phone ? 18 : 13,
        fontWeight: FontWeight.w700,
        letterSpacing: phone ? -0.6 : 0,
        color: p.ink,
      ),
    );
    final words = Text(
      help,
      style: TextStyle(
        fontSize: phone ? 14 : 13,
        height: phone ? 1.42 : 1.55,
        color: p.muted,
      ),
    );
    if (!phone) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: _optionFrame(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [heading, const SizedBox(height: 6), words],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          margin: const EdgeInsets.only(top: 4, bottom: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SymbolIcon(Symbol.wifi, size: 29, color: p.ink),
        ),
        heading,
        const SizedBox(height: 6),
        words,
      ],
    );
  }
}

/// Opens the "Send text" box in the language [s], for the device named
/// [target], with [initial] already in it; the typed text on Send, `null`
/// when the box was left.
Future<String?> showSendText(
  BuildContext context, {
  required Strings s,
  required String target,
  String initial = '',
}) => showPanel<String>(
  context,
  builder: (_) => _SendTextBox(initial: initial, s: s, target: target),
);

class _SendTextBox extends StatefulWidget {
  const _SendTextBox({
    required this.initial,
    required this.s,
    required this.target,
  });

  final String initial;
  final Strings s;
  final String target;

  @override
  State<_SendTextBox> createState() => _SendTextBoxState();
}

class _SendTextBoxState extends State<_SendTextBox> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    // A phone held sideways with its keyboard up leaves a strip: a short
    // field there, so the text being typed stays in sight.
    final short = phone && isShort(context);
    return Panel(
      title: s.sendTextTitle,
      kicker: s.toTarget(widget.target),
      symbol: Symbol.text,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: phone ? s.sendTextButton : s.send,
          kind: AppButtonKind.primary,
          symbol: Symbol.arrowRight,
          symbolAfter: !phone,
          onPressed: _text.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_text.text),
        ),
      ],
      child: Semantics(
        container: true,
        label: s.textToSend,
        child: TextField(
          controller: _text,
          autofocus: true,
          minLines: short ? 1 : 5,
          maxLines: short ? 2 : 8,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          style: TextStyle(
            fontSize: phone ? 16 : 13,
            height: phone ? 1.4 : 1.5,
            color: p.ink,
          ),
          decoration: fieldDecoration(context, hint: s.textPlaceholder),
        ),
      ),
    );
  }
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

/// Opens the box a code is typed into, in the language [s]; the six digits
/// on Save, `null` when the box was left. To [change] the code a device
/// already has, the box says what follows from it and can make a new code
/// up.
Future<String?> showCodeBox(
  BuildContext context, {
  required Strings s,
  bool change = false,
}) => showPanel<String>(
  context,
  builder: (_) => _CodeBox(s: s, change: change),
);

/// Asks for another code for this device and gives it to [app].
Future<void> changeCode(BuildContext context, AppController app) async {
  final code = await showCodeBox(context, s: app.strings, change: true);
  if (code != null) await app.setCode(code);
}

class _CodeBox extends StatefulWidget {
  const _CodeBox({required this.s, required this.change});

  final Strings s;
  final bool change;

  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final code = cleanCode(_text.text);
    if (code != null) Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final size = phone ? 29.0 : 26.0;
    final field = TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      textAlign: phone ? TextAlign.start : TextAlign.center,
      inputFormatters: const [CodeFormatter()],
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _save(),
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w600,
        fontFamily: phone ? null : 'Menlo',
        fontFamilyFallback: phone ? null : kFixedWidthFallback,
        fontFeatures: const [FontFeature.tabularFigures()],
        letterSpacing: size * (phone ? 0.135 : 0.17),
        height: 1.2,
        color: p.ink,
      ),
      decoration: fieldDecoration(context, hint: '••• •••'),
    );
    return Panel(
      title: widget.change ? s.changeCodeTitle : s.enterCode,
      symbol: Symbol.link,
      description: widget.change
          ? (phone ? s.changeCodeHelp : s.changeCodeHelpDesktop)
          : s.enterCodeHelp,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: s.save,
          kind: AppButtonKind.primary,
          onPressed: cleanCode(_text.text) == null ? null : _save,
        ),
      ],
      aside: widget.change
          ? AppButton(
              label: s.newCodeButton,
              kind: phone ? AppButtonKind.base : AppButtonKind.link,
              symbol: phone ? Symbol.plus : null,
              onPressed: () =>
                  setState(() => _text.text = CodeFormatter.grouped(newCode())),
            )
          : null,
      child: Semantics(
        container: true,
        label: s.sixDigitCode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (phone) ExcludeSemantics(child: _FieldLabel(s.sixDigitCode)),
            field,
          ],
        ),
      ),
    );
  }
}

/// Opens the box this device's [name] is changed in, in the language [s];
/// what was typed on Save, `null` when the box was left.
Future<String?> showNameBox(
  BuildContext context, {
  required Strings s,
  required String name,
}) => showPanel<String>(
  context,
  builder: (_) => _NameBox(s: s, name: name),
);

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

  void _save() {
    if (_text.text.trim().isNotEmpty) Navigator.of(context).pop(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    return Panel(
      title: s.deviceName,
      symbol: Symbol.edit,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: s.save,
          kind: AppButtonKind.primary,
          onPressed: _text.text.trim().isEmpty ? null : _save,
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
            TextField(
              controller: _text,
              autofocus: true,
              maxLength: kMaxNameLength,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
              style: TextStyle(fontSize: 16, color: p.ink),
              decoration: fieldDecoration(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the first screens, on a page of its own: a drawing, a heading,
/// perhaps something to show ([middle]), a few words, and what to do.
///
/// On a phone the buttons stand at the bottom, or beside the words when it
/// is held sideways; on a computer everything is in the middle.
class IntroPage extends StatelessWidget {
  const IntroPage({
    super.key,
    required this.title,
    required this.text,
    required this.actions,
    this.art,
    this.middle,
  });

  final Widget? art;
  final String title;
  final Widget? middle;
  final String text;

  /// The buttons, the most important first.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) =>
      Device.phoneOf(context) ? _phone(context) : _desk(context);

  Widget _buttons({double minHeight = 0}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, action) in actions.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: action,
        ),
      ],
    ],
  );

  Widget _phone(BuildContext context) {
    final p = Palette.of(context);
    final short = isShort(context);
    final width = MediaQuery.sizeOf(context).width;
    final pad = pageGutter(context);
    // Side by side only where there is the width for it: a small phone
    // with its keyboard up is short too.
    final columns = short && width >= 480;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?art,
        Padding(
          padding: EdgeInsets.only(top: short ? 12 : 25, bottom: 11),
          child: Semantics(
            header: true,
            child: Text(
              title,
              textScaler: headingScaler(context),
              style: TextStyle(
                fontSize: short ? 27 : (width * 0.085).clamp(29.0, 39.0),
                fontWeight: FontWeight.w600,
                letterSpacing: -2,
                height: 1.08,
                color: p.ink,
              ),
            ),
          ),
        ),
        if (middle case final middle?)
          Padding(
            padding: EdgeInsets.symmetric(vertical: short ? 7 : 20),
            child: middle,
          ),
        Text(text, style: TextStyle(fontSize: 16, height: 1.5, color: p.muted)),
      ],
    );
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: const Masthead(),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(pad, short ? 12 : 22, pad, 16),
                child: columns
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 10, child: content),
                          const SizedBox(width: 25),
                          Expanded(flex: 7, child: _buttons()),
                        ],
                      )
                    : ConstrainedBox(
                        // The buttons at the bottom of the screen while
                        // there is room, under the words when there isn't.
                        constraints: BoxConstraints(
                          minHeight: (box.maxHeight - 38).clamp(
                            0,
                            double.infinity,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            content,
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 25,
                                bottom: 6,
                              ),
                              child: _buttons(),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desk(BuildContext context) {
    final p = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 330),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (art case final art?) ...[art, const SizedBox(height: 25)],
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.3,
                    height: 1.12,
                    color: p.ink,
                  ),
                ),
              ),
              if (middle case final middle?)
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 2),
                  child: middle,
                ),
              const SizedBox(height: 10),
              Text(
                text,
                style: TextStyle(fontSize: 13, height: 1.55, color: p.muted),
              ),
              const SizedBox(height: 23),
              _buttons(minHeight: 39),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a new device shows before anything else: what a code is for, and
/// the two ways to get one. A code the device made for itself is shown big
/// first, to be typed on the other devices, and counts once that screen
/// was left. [onDone] is called once the device has a code.
class CodeSetup extends StatefulWidget {
  const CodeSetup({super.key, required this.app, this.onDone});

  final AppController app;
  final void Function()? onDone;

  @override
  State<CodeSetup> createState() => _CodeSetupState();
}

class _CodeSetupState extends State<CodeSetup> {
  /// The code the device made for itself is on the screen.
  bool _created = false;

  AppController get _app => widget.app;

  Future<void> _keep() async {
    if (await _app.setCode(_app.settings.code)) widget.onDone?.call();
  }

  Future<void> _enter() async {
    final code = await showCodeBox(context, s: _app.strings);
    if (code != null && await _app.setCode(code)) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = _app.strings;
    final phone = Device.phoneOf(context);
    if (_created) {
      return PopScope(
        // Back shows the two ways again instead of leaving the app.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _created = false);
        },
        child: IntroPage(
          art: phone ? null : const PairArt(),
          title: s.codeCreatedTitle,
          middle: CodeTicket(_app.settings.code),
          text: phone ? s.codeCreatedText : s.codeCreatedTextDesktop,
          actions: [
            AppButton(
              label: phone ? s.continueButton : s.done,
              kind: AppButtonKind.primary,
              symbol: phone ? Symbol.arrowRight : null,
              onPressed: _keep,
            ),
          ],
        ),
      );
    }
    return IntroPage(
      art: phone
          ? const Schematic(lead: Symbol.phone, end: Symbol.laptop)
          : const PairArt(),
      title: s.codeSetupTitle,
      text: s.codeSetupText,
      actions: [
        AppButton(
          label: s.createCode,
          kind: AppButtonKind.primary,
          symbol: phone ? Symbol.plus : null,
          onPressed: () => setState(() => _created = true),
        ),
        AppButton(label: s.haveCode, onPressed: _enter),
      ],
    );
  }
}

/// This device's name in a row of a computer's settings, to be changed
/// where it stands. It hands the text to [onSubmit] on Enter and when the
/// field loses focus, but only when it differs from [name]. [label] says
/// what the field is to a screen reader.
class NameField extends StatefulWidget {
  const NameField({
    super.key,
    required this.name,
    required this.onSubmit,
    this.label,
  });

  final String name;
  final String? label;
  final void Function(String name) onSubmit;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.name,
  );
  late final FocusNode _focus = FocusNode()..addListener(_focusChanged);

  void _focusChanged() {
    if (!_focus.hasFocus) _submit();
  }

  /// What was handed over last, so Enter followed by the loss of focus
  /// doesn't hand the same text over twice.
  late String _handed = widget.name;

  void _submit() {
    if (_text.text == _handed) return;
    _handed = _text.text;
    widget.onSubmit(_text.text);
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    // The saved name may differ from what was typed (trimmed, cut short).
    if (widget.name != old.name) {
      _handed = widget.name;
      if (widget.name != _text.text) _text.text = widget.name;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: color, width: width),
        );
    return Semantics(
      container: true,
      label: widget.label,
      // As wide as the name, so the pencil stands right behind it.
      child: IntrinsicWidth(
        child: TextField(
          controller: _text,
          focusNode: _focus,
          maxLength: kMaxNameLength,
          textInputAction: TextInputAction.done,
          textAlign: TextAlign.right,
          onSubmitted: (_) => _submit(),
          style: TextStyle(fontSize: 12.5, color: p.ink),
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            filled: true,
            fillColor: Colors.transparent,
            hoverColor: p.paper,
            contentPadding: const EdgeInsets.fromLTRB(5, 6, 2, 6),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(left: 4, right: 4),
              child: SymbolIcon(Symbol.edit, size: 13, color: p.muted),
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 21,
              minHeight: 13,
            ),
            border: border(Colors.transparent),
            enabledBorder: border(Colors.transparent),
            focusedBorder: border(p.accent, 1.5),
          ),
        ),
      ),
    );
  }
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
