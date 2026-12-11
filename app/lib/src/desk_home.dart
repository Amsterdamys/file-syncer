import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'widgets.dart';

/// The bar at the top of a computer's window, 44 high with a line under
/// it. On a Mac it holds the app's mark and name, and **Settings** at the
/// end when [onSettings] is set. On Windows, which keeps its own title,
/// it holds **Settings** alone.
class DeskBar extends StatelessWidget {
  const DeskBar({
    super.key,
    required this.s,
    required this.windows,
    this.onSettings,
    this.settingsFocus,
  });

  final Strings s;
  final bool windows;

  /// Opens the Settings page; without it the button is not there.
  final VoidCallback? onSettings;

  /// Lets the window put the focus on the button when Settings is left.
  final FocusNode? settingsFocus;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.bar,
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 28, right: 15),
          child: Row(
            children: [
              if (!windows) ...[
                BrandMark(size: 20, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'File Syncer',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (onSettings != null)
                AppButton(
                  label: s.settings,
                  kind: AppButtonKind.quiet,
                  symbol: Symbol.settings,
                  focusNode: settingsFocus,
                  onPressed: onSettings,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A computer's home: the devices to send to with their ticks, **Send
/// file** and **Send text**, and room for Activity. From 680 of content
/// width the two stand side by side and scroll each on its own; below
/// that Activity is under the sending controls.
class DeskHome extends StatelessWidget {
  const DeskHome({
    super.key,
    required this.app,
    required this.send,
    required this.home,
    required this.onSendFiles,
    required this.onSendText,
  });

  final AppController app;
  final SendController send;

  /// The user's home folder, for the Activity column.
  final String home;

  /// Null turns the action off.
  final VoidCallback? onSendFiles;
  final VoidCallback? onSendText;

  static const double _widest = 1300;
  static const double _twoColumns = 680;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    final sending = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RecipientList(send: send, s: s, desktop: true),
        const SizedBox(height: 12),
        SendActions(
          s: s,
          desktop: true,
          onFile: onSendFiles,
          onText: onSendText,
        ),
      ],
    );
    final activity = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.activity,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.15,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 14),
        statusView(app, send, warning: app.hint),
      ],
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest + 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 26, 28, 0),
          child: LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth < _twoColumns) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [sending, const SizedBox(height: 26), activity],
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 116,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 26),
                      child: sending,
                    ),
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 28),
                    color: p.line,
                  ),
                  Expanded(
                    flex: 100,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 26),
                      child: activity,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
