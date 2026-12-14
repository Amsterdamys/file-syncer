import 'package:flutter/material.dart';

import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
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
class HelpPage extends StatelessWidget {
  const HelpPage({super.key, required this.app});

  final AppController app;

  /// Opens the guide over what is on the screen.
  static Future<void> open(BuildContext context, AppController app) =>
      showPage<void>(context, builder: (_) => HelpPage(app: app));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.strings;
      final shell = app.shell;
      final desktop = !Device.phoneOf(context);
      void leave() => Navigator.of(context).maybePop();
      final cards = s.names([
        s.sendFiles,
        if (shell.sendsFolders) s.sendFolder,
        if (shell.sendsMedia) s.sendMedia,
        s.sendTextButton,
      ]);
      final steps = [
        (s.helpConnectTitle, s.helpConnectText),
        (s.helpChooseTitle, s.helpChooseText),
        (s.helpPickTitle, s.helpPickText(cards, media: shell.sendsMedia)),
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
