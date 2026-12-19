import 'package:flutter/material.dart';

import 'activity_page.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'tutorial_page.dart';

/// The short guide the question mark opens (`help` in the design): four
/// numbered steps (connect the devices, choose who gets a copy, pick
/// what to send, review and send), **Watch how it works**, which opens
/// the film ([TutorialPage]), and, on a device that is set up, **Set up
/// another device**, which opens **Add another device**.
///
/// The third step names the cards this device has: a computer has no
/// **Media**, an iPhone or iPad no **Folder**.
///
/// Opened from Home ([send] is its list of devices) with two devices or
/// more, it ends with **Arrange devices**: how a device is moved, and
/// **Reorder devices**, which goes back to Home with the choosing of two
/// devices by tapping begun (`SendController.beginReorder`).
class HelpPage extends StatelessWidget {
  const HelpPage({
    super.key,
    required this.app,
    this.send,
    this.home = '',
    this.toHome,
  });

  /// On a computer, the user's home folder: Activity, opened from here,
  /// shows folders without it.
  final String home;

  /// What else brings Home back besides leaving the pages over it: a
  /// computer's window closes its Settings, which the guide was opened
  /// from.
  final VoidCallback? toHome;

  final AppController app;

  /// Home's list of devices; `null` where the guide is not opened from
  /// Home.
  final SendController? send;

  /// Opens the guide over what is on the screen.
  static Future<void> open(
    BuildContext context,
    AppController app, {
    SendController? send,
    String home = '',
    VoidCallback? toHome,
  }) => showPage<void>(
    context,
    builder: (_) => HelpPage(app: app, send: send, home: home, toHome: toHome),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final s = app.strings;
      final shell = app.shell;
      final desktop = !Device.phoneOf(context);
      void leave() => Navigator.of(context).maybePop();
      final cards = s.names([
        if (shell.listsRecent) s.recentTitle,
        s.sendFiles,
        s.sendTextButton,
        if (shell.sendsMedia) s.sendMedia,
        if (shell.sendsFolders) s.sendFolder,
      ]);
      final steps = [
        (s.helpConnectTitle, s.helpConnectText),
        (s.helpChooseTitle, s.helpChooseText),
        (
          s.helpPickTitle,
          s.helpPickText(
            cards,
            media: shell.sendsMedia,
            recent: shell.listsRecent,
          ),
        ),
        (s.helpReviewTitle, s.helpReviewText(desktop: desktop)),
      ];
      return TidePage(
        title: s.tutorialTitle,
        barTitle: s.help,
        onBack: leave,
        onEscape: leave,
        actions: const [],
        body: [
          for (final (i, (title, text)) in steps.indexed)
            _Step(number: i + 1, title: title, text: text),
          const SizedBox(height: 6),
          TxButton(
            key: const ValueKey('help-watch'),
            label: s.watchTutorial,
            symbol: Symbol.play,
            kind: AppButtonKind.primary,
            onPressed: () => TutorialPage.open(context, app),
          ),
          // Only a device that is set up has others to add.
          if (app.hasKey) ...[
            const SizedBox(height: 9),
            TxButton(
              key: const ValueKey('help-setup'),
              label: s.setUpAnother,
              kind: AppButtonKind.quiet,
              onPressed: () => showAddDevice(context, app),
            ),
          ],
          // One device alone has nothing to exchange places with.
          if (send case final send?
              when app.hasKey && send.recipients.length > 1) ...[
            const SizedBox(height: 26),
            _Arrange(
              title: s.helpArrangeTitle,
              texts: [
                s.helpArrangeText(touch: !desktop),
                s.helpArrangeTap(touch: !desktop),
              ],
            ),
            TxButton(
              key: const ValueKey('help-reorder'),
              label: s.reorderDevices,
              symbol: Symbol.move,
              kind: AppButtonKind.quiet,
              onPressed: () {
                send.beginReorder();
                // Home is under everything: the guide is opened from
                // Settings now.
                Navigator.of(context).popUntil((route) => route.isFirst);
                toHome?.call();
              },
            ),
          ],
          // The history of what was sent and received, where there is
          // a list of devices to come back to.
          if (send case final send? when app.hasKey) ...[
            const SizedBox(height: 26),
            _Arrange(
              key: const ValueKey('help-activity-text'),
              title: s.activity,
              texts: [s.helpActivityText, s.helpActivityPrivate],
            ),
            TxButton(
              key: const ValueKey('help-activity'),
              label: s.viewActivity,
              symbol: Symbol.history,
              kind: AppButtonKind.quiet,
              onPressed: () =>
                  ActivityScreen.open(context, app, send, home: home),
            ),
          ],
        ],
      );
    },
  );
}

/// One step of the guide: its number in a small tile, its title, and what
/// to do under it.
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.text});

  final int number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      key: ValueKey('help-step-$number'),
      padding: const EdgeInsets.only(bottom: 17),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.fileCard,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$number',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 15,
                  height: 1,
                  fontWeight: FontWeight.w500,
                  color: p.fileInk,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              // Where the text is large and the screen narrow, a long
              // word is drawn smaller sooner than cut in two.
              child: LayoutBuilder(
                builder: (context, box) {
                  const titleStyle = TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.34,
                  );
                  const textStyle = TextStyle(fontSize: 14.5, height: 1.48);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        textScaler: wholeWordScaler(
                          context,
                          title,
                          titleStyle,
                          box.maxWidth,
                        ),
                        style: titleStyle.copyWith(color: p.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        textScaler: wholeWordScaler(
                          context,
                          text,
                          textStyle,
                          box.maxWidth,
                        ),
                        style: textStyle.copyWith(color: p.muted),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The guide's part about the order of the devices: its heading, and
/// what to do under it.
class _Arrange extends StatelessWidget {
  const _Arrange({super.key, required this.title, required this.texts});

  final String title;
  final List<String> texts;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const titleStyle = TextStyle(
      fontSize: 18,
      height: 1.25,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
    );
    const textStyle = TextStyle(fontSize: 14.5, height: 1.48);
    return Padding(
      key: key ?? const ValueKey('help-arrange'),
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                textScaler: wholeWordScaler(
                  context,
                  title,
                  titleStyle,
                  box.maxWidth,
                ),
                style: titleStyle.copyWith(color: p.ink),
              ),
            ),
            for (final text in texts) ...[
              const SizedBox(height: 6),
              Text(
                text,
                textScaler: wholeWordScaler(
                  context,
                  text,
                  textStyle,
                  box.maxWidth,
                ),
                style: textStyle.copyWith(color: p.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
