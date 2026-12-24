/// **Check connection**: the page that finds, with the user, why two
/// devices do not see each other. It draws what `ConnectionCheck` finds
/// and changes no setting.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'census.dart';
import 'circle_screens.dart';
import 'connection_check.dart';
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'send_controller.dart';
import 'prefs_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'version.dart';

/// The check that the page of [app] runs with [tools].
ConnectionCheck checkOf(AppController app, CheckTools tools) => ConnectionCheck(
  vpn: tools.vpn,
  hear: tools.census.hear,
  ownAddresses: tools.addresses,
  me: () => app.settings.me,
  tag: () => app.tag,
  listening: () => app.listeningPort != null,
  events: app.events,
);

/// What the report says of [app] and this device. The problem with
/// receiving is said in fixed words: the app's own text for it is in the
/// user's language.
ReportHead reportHeadOf(
  AppController app, {
  required bool phone,
  String? system,
}) => ReportHead(
  version: '$kAppVersion ($kAppBuild)',
  system:
      system ??
      '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
  device: phone ? 'phone or tablet' : 'computer',
  language: app.strings.lang.name,
  running: app.running,
  port: app.port,
  problem: app.portTaken ? 'the port is taken by another app' : null,
  saved: [
    for (final device in app.settings.targets)
      Peer(id: device.id, name: device.name),
  ],
);

/// The name of [fruit] in the language of [s], for a screen reader and
/// for the line under the picture.
String fruitName(Strings s, Fruit fruit) => switch (fruit) {
  Fruit.apple => s.fruitApple,
  Fruit.banana => s.fruitBanana,
  Fruit.grapes => s.fruitGrapes,
  Fruit.orange => s.fruitOrange,
  Fruit.lemon => s.fruitLemon,
  Fruit.watermelon => s.fruitWatermelon,
  Fruit.strawberry => s.fruitStrawberry,
  Fruit.cherries => s.fruitCherries,
  Fruit.pineapple => s.fruitPineapple,
  Fruit.kiwi => s.fruitKiwi,
  Fruit.pear => s.fruitPear,
  Fruit.peach => s.fruitPeach,
};

/// What [kind] is called in the list.
String kindName(Strings s, HeardKind kind) => switch (kind) {
  HeardKind.yours => s.checkYours,
  HeardKind.notAdded => s.checkNotAdded,
  HeardKind.notSetUp => s.checkKindNotSetUp,
  HeardKind.version1 => s.checkVersion1,
};

class ConnectionPage extends StatefulWidget {
  const ConnectionPage({
    super.key,
    required this.app,
    required this.check,
    this.system,
    this.fromSettings = false,
  });

  final AppController app;

  /// The check to run and draw; the page ends it when it closes.
  final ConnectionCheck check;

  /// The system the advice is for, as `Platform.operatingSystem` says it;
  /// without it, this one.
  final String? system;

  /// Opened from the settings: the bar says "Settings" beside the way
  /// back, as on their other pages.
  final bool fromSettings;

  /// Opens the page over what is on the screen. Nothing where the app
  /// was given no tools for it.
  static Future<void> open(
    BuildContext context,
    AppController app,
    SendController send, {
    bool fromSettings = false,
  }) {
    final tools = send.connection;
    if (tools == null) return Future.value();
    // One check for the page, however often the route builds it.
    final check = checkOf(app, tools);
    return showPage<void>(
      context,
      builder: (_) =>
          ConnectionPage(app: app, check: check, fromSettings: fromSettings),
    );
  }

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  bool _copied = false;

  /// Whether the user opened or closed what this device's summary holds;
  /// `null` until they did: then it is open while something is wrong.
  bool? _details;

  ConnectionCheck get _check => widget.check;

  @override
  void initState() {
    super.initState();
    _check.run();
  }

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  void _again() {
    setState(() => _copied = false);
    _check.run();
  }

  String? get _barTitle =>
      widget.fromSettings ? widget.app.strings.settings : null;

  /// Says first what the report holds, and copies it only on **Copy
  /// report** there: leaving that page any other way leaves the clipboard
  /// alone.
  Future<void> _copy() async {
    final phone = Device.phoneOf(context);
    final yes = await showPage<bool>(
      context,
      builder: (_) => _ReportConfirm(app: widget.app, barTitle: _barTitle),
    );
    if (yes != true || !mounted) return;
    final head = reportHeadOf(
      widget.app,
      phone: phone,
      system: widget.system == null ? null : '${widget.system}',
    );
    await widget.app.shell.copyText(_check.report(head));
    if (mounted) setState(() => _copied = true);
  }

  /// How this device stands, all in all: `null` while something is still
  /// looked at, else whether all of it is right.
  bool? get _ready {
    final check = _check;
    if (check.blocked) return false;
    if (check.hasAddress == false || !check.setUp || !check.isListening) {
      return false;
    }
    if (check.hearsOthers == false) return false;
    if (check.checkingVpn ||
        check.hasAddress == null ||
        check.hearsOthers == null) {
      return null;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.app, _check]),
    builder: (context, _) {
      final Strings s = widget.app.strings;
      final p = Palette.of(context);
      final check = _check;
      final open = !check.checkingVpn && !check.blocked;
      void close() => Navigator.of(context).maybePop();
      return TidePage(
        barTitle: _barTitle,
        title: s.checkConnection,
        width: kPrefsWidth + 2 * kTidePagePad,
        onBack: close,
        // Escape closes it on a computer, as it closes the tutorial.
        onEscape: close,
        actions: const [],
        body: [
          _summary(s, p),
          if (check.canContinue)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrefsLink(
                key: const ValueKey('check-continue'),
                label: s.checkVpnContinue,
                onPressed: check.continueWithVpn,
              ),
            ),
          if (open)
            LayoutBuilder(
              builder: (context, box) {
                final pictures = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [PrefsHeading(s.checkPictures), _pictures(s, p)],
                );
                final network = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrefsHeading(s.checkOnNetwork),
                    _network(s, p),
                    // A device that is heard but is none of the user's:
                    // what the words mean, and the way to add it. Only a
                    // device that is set up has others to add.
                    if (widget.app.hasKey &&
                        _check.heard.any(
                          (device) => device.kind == HeardKind.notAdded,
                        )) ...[
                      PrefsNote(s.checkNotAddedHelp),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: PrefsLink(
                          key: const ValueKey('check-add'),
                          symbol: Symbol.plus,
                          label: s.addDevice,
                          onPressed: () => showAddDevice(
                            context,
                            widget.app,
                            fromSettings: widget.fromSettings,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
                // Beside each other where the window is wide, and the
                // letters are not so large that the pictures' names would
                // be cut.
                final beside =
                    box.maxWidth >= 560 &&
                    MediaQuery.textScalerOf(context).scale(13) <= 17;
                if (!beside) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [pictures, network],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: pictures),
                    const SizedBox(width: 28),
                    Expanded(flex: 4, child: network),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 15,
            runSpacing: 4,
            children: [
              if (check.blocked)
                TxButton(
                  key: const ValueKey('check-again'),
                  label: s.checkAgain,
                  kind: AppButtonKind.primary,
                  symbol: Symbol.refresh,
                  onPressed: _again,
                )
              else
                PrefsLink(
                  key: const ValueKey('check-again'),
                  label: s.checkAgain,
                  onPressed: _again,
                ),
              PrefsLink(
                key: const ValueKey('check-copy'),
                label: s.copyReport,
                symbol: Symbol.copy,
                onPressed: _copy,
              ),
            ],
          ),
          StatusNote(_copied ? s.reportCopied : null),
        ],
      );
    },
  );

  /// This device in one line that opens (`details` in the design): that it
  /// is ready, or that something needs a look, with each finding under it.
  /// It opens by itself while something is wrong.
  Widget _summary(Strings s, Palette p) {
    final ready = _ready;
    final shown = _details ?? (ready == false);
    final check = _check;
    final (
      Symbol sign,
      Color color,
      Color ground,
      String words,
    ) = switch (ready) {
      null => (Symbol.clock, p.muted, p.soft, s.checkLooking),
      true => (Symbol.checkCircle, p.good, p.goodSoft, s.checkReady),
      false => (Symbol.alert, p.danger, p.dangerSoft, s.checkNotReady),
    };
    return Material(
      color: ground,
      borderRadius: BorderRadius.circular(13),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            expanded: shown,
            liveRegion: true,
            label: words,
            child: InkWell(
              key: const ValueKey('check-ready'),
              onTap: () => setState(() => _details = !shown),
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        SymbolIcon(sign, size: 19, color: color),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            words,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                              height: 1.3,
                              color: p.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        SymbolIcon(
                          shown ? Symbol.chevronUp : Symbol.chevronDown,
                          size: 15,
                          color: p.ink,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (shown)
            Padding(
              key: const ValueKey('check-details'),
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _vpn(s, p),
                  if (!check.checkingVpn && !check.blocked) ..._device(s, p),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _vpn(Strings s, Palette p) {
    final check = _check;
    if (check.checkingVpn) return _Line.waiting(s.checkLooking);
    if (check.blocked) {
      return _Line(
        ok: false,
        text: (check.vpnState?.certain ?? false)
            ? s.checkVpnOn
            : s.checkVpnSeemsOn,
        alarm: true,
      );
    }
    return _Line(ok: true, text: s.checkVpnOff);
  }

  List<Widget> _device(Strings s, Palette p) {
    final check = _check;
    final system = widget.system ?? Platform.operatingSystem;
    final more = switch (system) {
      'ios' || 'macos' => s.checkHearsNoneApple,
      'windows' => s.checkHearsNoneWindows,
      _ => null,
    };
    return [
      switch (check.hasAddress) {
        null => _Line.waiting(s.checkLooking),
        true => _Line(ok: true, text: s.checkHasAddress),
        false => _Line(
          ok: false,
          text: s.checkNoAddress,
          help: s.checkNoAddressHelp,
        ),
      },
      if (!check.setUp)
        _Line(ok: false, text: s.checkNotSetUp, help: s.checkNotSetUpHelp)
      else if (!check.isListening)
        _Line(
          ok: false,
          text: s.checkNotListening,
          help: s.checkNotListeningHelp,
        )
      else
        _Line(ok: true, text: s.checkSetUp),
      switch (check.hearsOthers) {
        null => _Line.waiting(s.checkStillListening),
        true => _Line(ok: true, text: s.checkHears),
        false => _Line(
          ok: false,
          text: s.checkHearsNone,
          help: more == null
              ? s.checkHearsNoneHelp
              : '${s.checkHearsNoneHelp} $more',
        ),
      },
    ];
  }

  Widget _pictures(Strings s, Palette p) {
    final check = _check;
    final matches = check.matches;
    final small = TextStyle(fontSize: 14, height: 1.48, color: p.muted);
    Widget answer(Key key, String label, bool chosen, bool match) => TxButton(
      key: key,
      label: label,
      kind: chosen ? AppButtonKind.primary : AppButtonKind.base,
      back: chosen ? null : p.tint,
      front: chosen ? null : p.accent,
      onPressed: check.settled ? () => check.answer(match) : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.checkPicturesHelp, style: small),
        const SizedBox(height: 10),
        _Fruits(
          key: const ValueKey('check-fruits'),
          fruits: check.fruits,
          name: (fruit) => fruitName(s, fruit),
        ),
        if (!check.settled)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Semantics(
              liveRegion: true,
              child: Text(s.checkStillListening, style: small),
            ),
          ),
        const SizedBox(height: 13),
        LayoutBuilder(
          builder: (context, box) {
            const style = TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.14,
            );
            final yes = answer(
              const ValueKey('check-match'),
              s.checkMatch,
              matches == true,
              true,
            );
            final no = answer(
              const ValueKey('check-differ'),
              s.checkDiffer,
              matches == false,
              false,
            );
            final room = (box.maxWidth - 10) / 2 - 30;
            final beside = [
              s.checkMatch,
              s.checkDiffer,
            ].every((words) => wordsFit(context, words, style, room));
            if (!beside) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 9,
                children: [yes, no],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Expanded(child: yes),
                  Expanded(child: no),
                ],
              ),
            );
          },
        ),
        if (matches == true)
          NoticeBox(s.checkMatched, more: [s.checkMatchedMore]),
        if (matches == false)
          NoticeBox(
            s.checkDiffered,
            warning: true,
            more: [
              for (final (i, cause) in [
                s.checkCauseNetworks,
                s.checkCauseIsolation,
                s.checkCauseFirewall,
                s.checkCauseAsleep,
              ].indexed)
                '${i + 1}. $cause',
            ],
          ),
      ],
    );
  }

  Widget _network(Strings s, Palette p) {
    final heard = _check.heard;
    if (heard.isEmpty) {
      return Text(
        _check.settled ? s.checkNobody : s.checkStillListening,
        style: TextStyle(fontSize: 14, height: 1.48, color: p.muted),
      );
    }
    return PrefsCard(
      children: [
        for (final device in heard)
          ConstrainedBox(
            key: ValueKey('heard-${device.id}'),
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text(device.name, style: prefsLabel(p)),
                  Text(
                    kindName(s, device.kind),
                    style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Asked before the report is copied: what it holds, **Copy report** and
/// **Cancel**. `true` on **Copy report**; leaving it any other way is not
/// a yes.
class _ReportConfirm extends StatelessWidget {
  const _ReportConfirm({required this.app, required this.barTitle});

  final AppController app;
  final String? barTitle;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.strings;
      void answer(bool yes) => Navigator.of(context).pop(yes);
      return TidePage(
        barTitle: barTitle,
        title: s.reportTitle,
        width: kPrefsPageWidth + 2 * kTidePagePad,
        onBack: () => answer(false),
        onEscape: () => answer(false),
        actions: const [],
        body: [
          PrefsNote(s.reportNote, lead: true),
          TxButton(
            key: const ValueKey('report-copy'),
            label: s.copyReport,
            kind: AppButtonKind.primary,
            symbol: Symbol.copy,
            onPressed: () => answer(true),
          ),
          const SizedBox(height: 10),
          TxButton(
            key: const ValueKey('report-cancel'),
            label: s.cancel,
            kind: AppButtonKind.quiet,
            onPressed: () => answer(false),
          ),
        ],
      );
    },
  );
}

/// One finding: a tick or a cross, what was found, and, when it failed,
/// one line of advice.
class _Line extends StatelessWidget {
  const _Line({
    required bool this.ok,
    required this.text,
    this.help,
    this.alarm = false,
  });

  /// Not known yet.
  const _Line.waiting(this.text) : ok = null, help = null, alarm = false;

  final bool? ok;
  final String text;
  final String? help;

  /// The words themselves are in red: nothing goes on until this is put
  /// right.
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ok = this.ok;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: SymbolIcon(
              switch (ok) {
                null => Symbol.clock,
                true => Symbol.check,
                false => Symbol.alert,
              },
              size: 19,
              color: switch (ok) {
                null => p.muted,
                true => p.good,
                false => p.danger,
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.35,
                    fontWeight: ok == false ? FontWeight.w600 : null,
                    color: alarm ? p.danger : (ok == null ? p.muted : p.ink),
                  ),
                ),
                if (help case final help?)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      help,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: p.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The three pictures, each in a card with its name under it; with large
/// letters, one under another with the name beside, so that no name is
/// cut.
class _Fruits extends StatelessWidget {
  const _Fruits({super.key, required this.fruits, required this.name});

  final List<Fruit> fruits;
  final String Function(Fruit fruit) name;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final large = MediaQuery.textScalerOf(context).scale(13) > 17;
    Widget picture(Fruit fruit) => ExcludeSemantics(
      child: Text(
        fruit.picture,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 37, height: 1.25),
      ),
    );
    Widget words(Fruit fruit, TextAlign align) => Text(
      name(fruit),
      textAlign: align,
      style: TextStyle(
        fontSize: 12.5,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: p.ink,
      ),
    );
    Widget card(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line),
      ),
      child: child,
    );
    if (large) {
      return card(
        Column(
          children: [
            for (final fruit in fruits)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    picture(fruit),
                    const SizedBox(width: 12),
                    Expanded(child: words(fruit, TextAlign.start)),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          for (final fruit in fruits)
            Expanded(
              child: card(
                Column(
                  children: [
                    picture(fruit),
                    const SizedBox(height: 3),
                    words(fruit, TextAlign.center),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
