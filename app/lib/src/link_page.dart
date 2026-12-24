import 'dart:async';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'circle_screens.dart' show confirmBox;
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'link_share.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'recent_page.dart';
import 'recipients.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'tide_page.dart';

/// **Share by link** on Home. The link there is, whatever became of it,
/// is shown. With none, the files are chosen: at once where the system has
/// one chooser for all of them (a computer); a phone has several, and its
/// page asks which.
Future<void> shareByLink(AppController app) async {
  final links = app.links;
  if (links == null) return;
  if (links.link != null || app.shell.sendsMedia) return links.show();
  await links.share(await app.shell.chooseFiles(app.strings));
}

/// **Share by link** of files that another page or panel holds: [from]
/// lets go of them there and gives them ([LinkShare.take]). One link works
/// at a time: with another one open the user is asked first.
Future<void> giveToLink(
  BuildContext context,
  AppController app,
  List<PickedFile> Function() from,
) async {
  final links = app.links;
  if (links == null) return;
  if (links.isOpen) {
    final s = app.strings;
    final yes = await confirmBox(
      context,
      s: s,
      title: s.linkReplaceTitle,
      text: s.linkReplaceText,
      action: s.linkReplace,
    );
    if (!yes) return;
  }
  await links.take(from);
}

/// Shows **How sharing by link works** ([showPoints]): what is done, who
/// it is for beside one's own devices, and what it needs.
Future<void> showLinkHow(BuildContext context, AppController app) {
  final s = app.strings;
  return showPoints(
    context,
    name: 'link-how',
    title: s.linkHowTitle,
    points: s.linkHow,
    close: s.close,
  );
}

/// How [link] stands, in a few words: nobody yet, opened, how far a
/// download is, how many files somebody has.
String linkState(SharedLink link, Strings s) {
  final progress = link.progress;
  if (progress != null) {
    return s.linkGoing(s.percent((progress * 1000).floor(), 1000));
  }
  if (link.givenCount > 0) {
    return s.linkGivenCount(link.givenCount, link.files.length);
  }
  return link.opened ? s.linkOpened : s.linkNobody;
}

/// Why [link] is over, or was never made.
String linkWhy(SharedLink link, Strings s) => switch (link.trouble) {
  LinkTrouble.noNetwork => s.linkNoNetwork,
  LinkTrouble.nothingLeft => s.linkNothingLeft,
  LinkTrouble.failed => s.wentWrong,
  null => switch (link.end) {
    LinkEnd.tooManyTries => s.linkTooMany,
    _ when link.progress != null => s.linkHourOverGoing,
    _ => s.linkHourOver,
  },
};

/// The page of sharing by link, for as long as [LinkShare.shown] says so:
/// what to share; then the link and its code with what is done with them,
/// and each file with what became of it; at the end, why it is over. Going
/// back leaves an open link open: Home has a panel for it.
class LinkPage extends StatefulWidget {
  const LinkPage({super.key, required this.app, required this.links});

  final AppController app;
  final LinkShare links;

  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  AppController get app => widget.app;
  LinkShare get links => widget.links;

  /// What was copied last. It is said for as long as that is still the
  /// link: not of a new one.
  String? _copied;

  /// A chooser of files is open.
  bool _choosing = false;

  Future<void> _copy(String text) async {
    await app.shell.copyText(text);
    if (!mounted) return;
    setState(() => _copied = text);
    links.handedOver();
  }

  Future<void> _send(String text) async {
    await app.shell.shareText(text);
    links.handedOver();
  }

  /// Opens one of the phone's choosers. Nothing chosen: the page stays.
  Future<void> _pick(Future<List<PickedFile>> Function(Strings s) from) async {
    if (_choosing) return;
    _choosing = true;
    try {
      await links.share(await from(app.strings));
    } finally {
      _choosing = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) links.hide();
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([app, links]),
      builder: (context, _) {
        final link = links.link;
        return switch (link?.stage) {
          null => _choose(context),
          LinkStage.opening => _opening(context),
          LinkStage.failed => _failed(context, link!),
          LinkStage.open => _open(context, link!),
          LinkStage.closed => _closed(context, link!),
        };
      },
    ),
  );

  /// How it all works, in the bar.
  Widget _how(BuildContext context) => InfoButton(
    key: const ValueKey('link-info'),
    label: app.strings.linkHowTitle,
    onPressed: () => showLinkHow(context, app),
  );

  Widget _choose(BuildContext context) {
    final s = app.strings;
    final shell = app.shell;
    return TidePage(
      title: s.linkTitle,
      barAction: _how(context),
      onBack: links.hide,
      onEscape: links.hide,
      actions: const [],
      body: [
        PrefsNote(s.linkLead, lead: true),
        SendActions(
          s: s,
          desktop: !Device.phoneOf(context),
          heading: false,
          text: false,
          media: shell.sendsMedia,
          recent: shell.listsRecent,
          onRecent: () => _pick(
            (s) => RecentPage.choose(context, app, action: recentShareAction),
          ),
          onFile: () => _pick(shell.chooseFiles),
          onMedia: () => _pick(shell.chooseMediaToSend),
        ),
      ],
    );
  }

  Widget _opening(BuildContext context) {
    final s = app.strings;
    return TidePage(
      title: s.linkTitle,
      onBack: links.hide,
      onEscape: links.hide,
      body: [PrefsNote(s.linkOpening, lead: true)],
      actions: [TideAction(label: s.cancel, onPressed: links.stop)],
    );
  }

  Widget _failed(BuildContext context, SharedLink link) {
    final s = app.strings;
    return TidePage(
      title: s.linkFailed,
      onBack: links.hide,
      onEscape: links.hide,
      body: [PrefsNote(linkWhy(link, s), lead: true)],
      actions: [
        TideAction(label: s.cancel, onPressed: links.hide),
        if (link.trouble != LinkTrouble.nothingLeft)
          TideAction(
            key: const ValueKey('link-again'),
            label: s.retry,
            primary: true,
            onPressed: links.again,
          ),
      ],
    );
  }

  Widget _open(BuildContext context, SharedLink link) {
    final s = app.strings;
    final shell = app.shell;
    final address = link.address!;
    final message = s.linkMessage(address, spacedCode(link.code), link.until!);
    return TidePage(
      title: s.linkTitle,
      barAction: _how(context),
      onBack: links.hide,
      onEscape: links.hide,
      body: [
        PrefsNote(s.linkHandOver, lead: true),
        LinkTicket(
          address: address,
          code: link.code,
          codeLabel: s.linkCode,
          until: s.linkUntil(link.until!),
          copyLabel: s.linkCopyLink,
          onCopy: () => _copy(address),
        ),
        // A computer has it as the main button of the foot.
        if (shell.sharesText)
          Align(
            alignment: Alignment.center,
            child: PrefsLink(
              key: const ValueKey('link-copy-both'),
              label: s.linkCopyBoth,
              symbol: Symbol.copy,
              onPressed: () => _copy(message),
            ),
          ),
        if (_copied == message || _copied == address)
          NoticeBox(s.linkCopied, key: const ValueKey('link-copied')),
        if (link.offline)
          NoticeBox(
            s.linkOffline,
            key: const ValueKey('link-offline'),
            warning: true,
          )
        else if (link.moved)
          NoticeBox(
            s.linkMoved,
            key: const ValueKey('link-moved'),
            warning: true,
          ),
        if (link.triesLeft case final tries?)
          NoticeBox(
            s.linkTriesLeft(tries),
            key: const ValueKey('link-tries'),
            warning: true,
          ),
        if (app.apple != null) PrefsNote(s.linkKeepOpen),
        // What may keep the other person out, while nobody came in.
        if (!link.opened) PrefsNote(link.vpn ? s.sameWifiVpn : s.linkSameWifi),
        const SizedBox(height: 22),
        ..._standing(context, link),
      ],
      list: _files(link),
      actions: [
        TideAction(
          key: const ValueKey('link-stop'),
          label: s.linkStop,
          stops: true,
          onPressed: links.stop,
        ),
        TideAction(
          key: const ValueKey('link-hand-over'),
          label: shell.sharesText ? s.linkSend : s.linkCopyBoth,
          primary: true,
          symbol: shell.sharesText ? Symbol.send : Symbol.copy,
          onPressed: () => shell.sharesText ? _send(message) : _copy(message),
        ),
      ],
    );
  }

  Widget _closed(BuildContext context, SharedLink link) {
    final s = app.strings;
    final going = link.progress != null;
    return TidePage(
      title: s.linkClosed,
      onBack: links.hide,
      onEscape: links.hide,
      body: [
        Semantics(
          liveRegion: true,
          child: PrefsNote(linkWhy(link, s), lead: true),
        ),
        ..._standing(context, link),
      ],
      list: _files(link),
      actions: going
          ? [
              TideAction(
                key: const ValueKey('link-stop'),
                label: s.linkStop,
                stops: true,
                onPressed: links.stop,
              ),
              TideAction(label: s.hide, primary: true, onPressed: links.hide),
            ]
          : [
              TideAction(
                key: const ValueKey('link-done'),
                label: s.done,
                onPressed: links.hide,
              ),
              TideAction(
                key: const ValueKey('link-again'),
                label: s.linkNew,
                primary: true,
                symbol: Symbol.link,
                onPressed: links.again,
              ),
            ],
    );
  }

  /// The line over the files: how the link stands, and what is shared;
  /// with a bar while something goes out.
  List<Widget> _standing(BuildContext context, SharedLink link) {
    final s = app.strings;
    final progress = link.progress;
    return [
      Semantics(
        key: const ValueKey('link-state'),
        container: true,
        liveRegion: true,
        // Said when it changes, not at every step of the bar.
        label: progress == null ? null : s.linkFileGoing,
        child: CountLine(
          count: linkState(link, s),
          total: '${s.files(link.files.length)} · ${s.size(link.bytes)}',
        ),
      ),
      if (progress != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TransferBar(
            fraction: progress,
            color: Palette.of(context).accent,
          ),
        ),
    ];
  }

  Widget _files(SharedLink link) {
    final s = app.strings;
    return FileList(
      count: link.files.length,
      label: s.files(link.files.length),
      rowBuilder: (context, i) {
        final file = link.files[i];
        final slash = file.name.lastIndexOf('/');
        final state = link.stateOf(i);
        return FileRow(
          place: i,
          name: file.name.substring(slash + 1),
          folder: slash < 0 ? '' : file.name.substring(0, slash),
          detail: [
            s.size(file.bytes),
            switch (state) {
              LinkFileState.going => s.linkFileGoing,
              LinkFileState.broken => s.linkFileBroken,
              LinkFileState.gone => s.linkFileGone,
              LinkFileState.waiting || LinkFileState.given => null,
            },
          ].nonNulls.join(' · '),
          good: state == LinkFileState.given ? s.linkFileGiven : null,
          source: file.path,
        );
      },
    );
  }
}

/// The link and its code in one card, on the tint of every code the app
/// shows ([CodeTicket]): the link on one line, cut short (it is copied,
/// not read), with the button that copies it alone, and the six digits
/// under it, with how long both work.
class LinkTicket extends StatelessWidget {
  const LinkTicket({
    super.key,
    required this.address,
    required this.code,
    required this.codeLabel,
    required this.until,
    required this.copyLabel,
    required this.onCopy,
  });

  final String address;
  final String code;
  final String codeLabel;
  final String until;
  final String copyLabel;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      key: const ValueKey('link-ticket'),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CodeTicket(code, label: codeLabel, expires: until),
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: p.line,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 16,
              end: 4,
              top: 4,
              bottom: 4,
            ),
            child: Row(
              children: [
                SymbolIcon(Symbol.link, size: 16, color: p.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    address,
                    key: const ValueKey('link-address'),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    // The code is what is read out; the address is
                    // copied, so it stands under it, small and quiet.
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      color: p.muted,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('link-copy'),
                  tooltip: copyLabel,
                  onPressed: onCopy,
                  icon: SymbolIcon(Symbol.copy, size: 19, color: p.accent),
                  style: IconButton.styleFrom(
                    fixedSize: const Size(48, 48),
                    minimumSize: const Size(48, 48),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
