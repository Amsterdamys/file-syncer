import 'dart:math' as math;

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
    // The design measures the window's whole width.
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < _twoColumns;
    final sending = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: RecipientList(send: send, s: s, desktop: true),
        ),
        SizedBox(height: compact ? 9 : 12),
        SendActions(
          s: s,
          desktop: true,
          onFile: onSendFiles,
          onText: onSendText,
        ),
      ],
    );
    Widget activity() => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.activity,
          style: TextStyle(
            fontSize: compact ? 17 : 30,
            fontWeight: FontWeight.w700,
            letterSpacing: compact ? -0.4 : -0.6,
            height: compact ? 1.2 : 1.15,
            color: p.ink,
          ),
        ),
        SizedBox(height: compact ? 6 : 14),
        statusView(app, send, warning: app.hint),
      ],
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest),
        child: LayoutBuilder(
          builder: (context, box) {
            if (compact) {
              // Fills the window's height, 385 at least. The devices
              // take what the status leaves and scroll inside their card;
              // the status stands at the foot.
              final side = (width * 0.04).clamp(14.0, 22.0);
              // About what the heading, two rows, the footer of their
              // card and the actions need at this text size, and what a
              // short status needs: when the window has less, the page
              // scrolls, as it does under 385.
              final scale = MediaQuery.textScalerOf(context)
                  .scale(1)
                  .clamp(1.0, 3.0);
              // Large text can take a second line in the heading and in the
              // words of an action.
              final sendNeeds =
                  (scale > 1.2 ? 160 : 124) * scale +
                  19 +
                  math.max(48.0, 50 * scale);
              final height = math.max(
                math.max(box.maxHeight, 385.0),
                28 + 15 + sendNeeds + 90 * scale,
              );
              return SingleChildScrollView(
                child: SizedBox(
                  height: height,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side, 16, side, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 128),
                              child: sending,
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        ConstrainedBox(
                          // A long status scrolls in its own room, so that the
                          // heading, two rows and the actions keep theirs.
                          constraints: BoxConstraints(
                            maxHeight: math.max(
                              0,
                              height - 28 - 15 - sendNeeds,
                            ),
                          ),
                          child: SingleChildScrollView(child: activity()),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            final side = (width * 0.04).clamp(16.0, 42.0);
            return Padding(
              padding: EdgeInsets.fromLTRB(side, 24, side, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 116,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 30),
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
                      padding: const EdgeInsets.only(bottom: 30),
                      child: activity(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
