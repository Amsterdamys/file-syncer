/// **Check connection**: the page that finds, with the user, why two
/// devices do not see each other. It draws what `ConnectionCheck` finds
/// and changes no setting.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'census.dart';
import 'connection_check.dart';
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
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
  });

  final AppController app;

  /// The check to run and draw; the page ends it when it closes.
  final ConnectionCheck check;

  /// The system the advice is for, as `Platform.operatingSystem` says it;
  /// without it, this one.
  final String? system;

  /// Opens the page over what is on the screen. Nothing where the app
  /// was given no tools for it.
  static Future<void> open(
    BuildContext context,
    AppController app,
    SendController send,
  ) {
    final tools = send.connection;
    if (tools == null) return Future.value();
    // One check for the page, however often the route builds it.
    final check = checkOf(app, tools);
    return showPage<void>(
      context,
      builder: (_) => ConnectionPage(app: app, check: check),
    );
  }

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  bool _copied = false;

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

  Future<void> _copy() async {
    final head = reportHeadOf(
      widget.app,
      phone: Device.phoneOf(context),
      system: widget.system == null ? null : '${widget.system}',
    );
    await widget.app.shell.copyText(_check.report(head));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.app, _check]),
    builder: (context, _) {
      final Strings s = widget.app.strings;
      final p = Palette.of(context);
      final check = _check;
      final open = !check.checkingVpn && !check.blocked;
      // Escape closes it on a computer, as it closes the tutorial.
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).maybePop(),
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: AuxPage(
            title: s.checkConnection,
            backLabel: MaterialLocalizations.of(context).backButtonTooltip,
            onBack: () => Navigator.of(context).maybePop(),
            body: [
              SettingsGroup(children: [_vpn(s, p)]),
              if (check.canContinue)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppButton(
                      key: const ValueKey('check-continue'),
                      label: s.checkVpnContinue,
                      kind: AppButtonKind.link,
                      onPressed: check.continueWithVpn,
                    ),
                  ),
                ),
              if (open) ...[
                SectionTitle(s.checkThisDevice),
                SettingsGroup(children: _device(s, p)),
                SectionTitle(s.checkPictures),
                _pictures(s, p),
                SectionTitle(s.checkOnNetwork),
                _network(s, p),
              ],
              const SizedBox(height: 21),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  AppButton(
                    key: const ValueKey('check-again'),
                    label: s.checkAgain,
                    kind: check.blocked
                        ? AppButtonKind.primary
                        : AppButtonKind.base,
                    symbol: Symbol.refresh,
                    onPressed: _again,
                  ),
                  AppButton(
                    key: const ValueKey('check-copy'),
                    label: s.copyReport,
                    symbol: Symbol.copy,
                    onPressed: _copy,
                  ),
                ],
              ),
              Note(s.reportNote),
              if (_copied)
                Semantics(
                  liveRegion: true,
                  child: Note(s.reportCopied, color: p.good),
                ),
            ],
          ),
        ),
      );
    },
  );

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
    final small = TextStyle(fontSize: 14, height: 1.5, color: p.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.checkPicturesHelp, style: small),
        const SizedBox(height: 12),
        SettingsGroup(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              child: _Fruits(
                key: const ValueKey('check-fruits'),
                fruits: check.fruits,
                name: (fruit) => fruitName(s, fruit),
              ),
            ),
          ],
        ),
        if (!check.settled)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Semantics(
              liveRegion: true,
              child: Text(s.checkStillListening, style: small),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            AppButton(
              key: const ValueKey('check-match'),
              label: s.checkMatch,
              kind: matches == true
                  ? AppButtonKind.primary
                  : AppButtonKind.base,
              onPressed: check.settled ? () => check.answer(true) : null,
            ),
            AppButton(
              key: const ValueKey('check-differ'),
              label: s.checkDiffer,
              kind: matches == false
                  ? AppButtonKind.primary
                  : AppButtonKind.base,
              onPressed: check.settled ? () => check.answer(false) : null,
            ),
          ],
        ),
        if (matches == true)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SettingsGroup(
                children: [
                  _Line(
                    ok: true,
                    text: s.checkMatched,
                    help: s.checkMatchedMore,
                  ),
                ],
              ),
            ),
          ),
        if (matches == false)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.checkDiffered,
                    style: TextStyle(fontSize: 14, height: 1.5, color: p.ink),
                  ),
                  for (final (i, cause) in [
                    s.checkCauseNetworks,
                    s.checkCauseIsolation,
                    s.checkCauseFirewall,
                    s.checkCauseAsleep,
                  ].indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              '${i + 1}. $cause',
                              style: small.copyWith(color: p.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _network(Strings s, Palette p) {
    final heard = _check.heard;
    if (heard.isEmpty) {
      return Text(
        _check.settled ? s.checkNobody : s.checkStillListening,
        style: TextStyle(fontSize: 14, height: 1.5, color: p.muted),
      );
    }
    return SettingsGroup(
      children: [
        for (final device in heard)
          Padding(
            key: ValueKey('heard-${device.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kindName(s, device.kind),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: device.kind == HeardKind.yours ? p.good : p.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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

/// The three pictures, each with its name under it; with large letters,
/// one under another with the name beside, so that no name is cut.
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
        style: const TextStyle(fontSize: 44, height: 1.2),
      ),
    );
    Widget words(Fruit fruit, TextAlign align) => Text(
      name(fruit),
      textAlign: align,
      style: TextStyle(fontSize: 13, height: 1.3, color: p.ink),
    );
    if (large) {
      return Column(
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
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final fruit in fruits)
          Expanded(
            child: Column(
              children: [
                picture(fruit),
                const SizedBox(height: 4),
                words(fruit, TextAlign.center),
              ],
            ),
          ),
      ],
    );
  }
}
