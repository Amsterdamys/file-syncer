import 'dart:convert';

import 'package:screensync_protocol/protocol.dart';
import 'package:test/test.dart';

/// What travels for auto-sync folders: the question whether a folder may
/// be copied here by itself, its answers, its end, the receiver's book of
/// what was delivered, and the marks on the requests that exist already.
void main() {
  const pixel = Peer(id: '00000000000000p8', name: 'Pixel 8');
  const rule = '00000000000000c1';

  Object? wire(Object json) => jsonDecode(jsonEncode(json));

  test('the names every device must agree on', () {
    expect(kSyncKey, 'sync');
    expect(kCanSync, '1');
    expect(kSyncSegment, 'sync');
    expect(kSyncAskSegment, 'ask');
    expect(kSyncEndSegment, 'end');
    expect(kSyncKnownSegment, 'known');
    expect(kSyncFileHeader, 'x-sync-file');
    expect(kStateAllowed, 'allowed');
    expect(kStateStopped, 'stopped');
    expect(kStateEnded, 'ended');
    expect(kStateUnapproved, 'unapproved');
    expect(SyncScope.fresh.wire, 'new');
    expect(SyncScope.all.wire, 'all');
  });

  group('ids', () {
    test('a rule id is 16 hex characters, new each time', () {
      final a = newRuleId();
      expect(isRuleId(a), isTrue);
      expect(newRuleId(), isNot(a));
      for (final not in ['', 'abc', 'G' * 16, 'a' * 17, '../../../../etc', 7]) {
        expect(isRuleId(not), isFalse, reason: '$not');
      }
    });

    test('a delivery id is made from the rule, the path, the size and the '
        'time of change, and says none of them', () {
      String make({
        String path = 'Trip/Coast.png',
        int bytes = 5,
        int modified = 1000,
      }) => syncDeliveryId(
        rule: rule,
        path: path,
        bytes: bytes,
        modified: modified,
      );
      final id = make();
      expect(isDeliveryId(id), isTrue);
      expect(id.length, lessThanOrEqualTo(64));
      expect(id, isNot(contains('Coast')));
      expect(make(), id);
      expect(make(path: 'Trip/Coast2.png'), isNot(id));
      expect(make(bytes: 6), isNot(id));
      expect(make(modified: 1001), isNot(id));
      expect(
        syncDeliveryId(
          rule: '00000000000000c2',
          path: 'Trip/Coast.png',
          bytes: 5,
          modified: 1000,
        ),
        isNot(id),
      );
    });

    test('a delivery id is at most 64 plain characters', () {
      expect(isDeliveryId('a-B_9'), isTrue);
      expect(isDeliveryId('a' * 64), isTrue);
      for (final not in ['', 'a' * 65, 'a b', 'a/b', '..', 'é', 5, null]) {
        expect(isDeliveryId(not), isFalse, reason: '$not');
      }
    });

    test('the name of a source folder can be one folder, and no path', () {
      expect(isSyncFolderName('Screenshots'), isTrue);
      for (final not in ['', '.hidden', '..', 'a/b', r'a\b', 'a' * 256, 3]) {
        expect(isSyncFolderName(not), isFalse, reason: '$not');
      }
    });
  });

  group('scopes', () {
    test('"all" covers "new", and not the other way', () {
      expect(SyncScope.all.covers(SyncScope.fresh), isTrue);
      expect(SyncScope.all.covers(SyncScope.all), isTrue);
      expect(SyncScope.fresh.covers(SyncScope.fresh), isTrue);
      expect(SyncScope.fresh.covers(SyncScope.all), isFalse);
    });

    test('only the two written words are scopes', () {
      expect(SyncScope.read('new'), SyncScope.fresh);
      expect(SyncScope.read('all'), SyncScope.all);
      expect(SyncScope.read('fresh'), isNull);
      expect(SyncScope.read(null), isNull);
    });
  });

  group('the question', () {
    const ask = SyncAsk(
      from: pixel,
      to: '00000000000000m1',
      rule: rule,
      folder: 'Screenshots',
      scope: SyncScope.all,
      count: 42,
      bytes: 86000000,
    );

    test('travels with who asks, whom, the rule, the folder, the scope '
        'and how much', () {
      expect(ask.toJson(), {
        'from': {'id': '00000000000000p8', 'name': 'Pixel 8'},
        'to': '00000000000000m1',
        'rule': rule,
        'folder': 'Screenshots',
        'scope': 'all',
        'count': 42,
        'bytes': 86000000,
      });
      final back = SyncAsk.fromJson(wire(ask.toJson()))!;
      expect(back.from, pixel);
      expect(back.to, '00000000000000m1');
      expect(back.rule, rule);
      expect(back.folder, 'Screenshots');
      expect(back.scope, SyncScope.all);
      expect(back.count, 42);
      expect(back.bytes, 86000000);
      expect(back.again, isFalse);
    });

    test('"again" travels only when the user asked once more', () {
      const again = SyncAsk(
        from: pixel,
        to: 'm',
        rule: rule,
        folder: 'Screenshots',
        scope: SyncScope.fresh,
        count: 0,
        bytes: 0,
        again: true,
      );
      expect(again.toJson()['again'], true);
      expect(SyncAsk.fromJson(wire(again.toJson()))!.again, isTrue);
      expect(ask.toJson().containsKey('again'), isFalse);
    });

    test('what is no question is none', () {
      final good = ask.toJson();
      Map<String, Object?> without(String key) => {...good}..remove(key);
      Map<String, Object?> with_(String key, Object? value) => {
        ...good,
        key: value,
      };
      for (final bad in <Object?>[
        null,
        'x',
        without('from'),
        without('to'),
        without('rule'),
        without('folder'),
        without('scope'),
        without('count'),
        without('bytes'),
        with_('rule', '../x'),
        with_('folder', 'a/b'),
        with_('folder', '..'),
        with_('scope', 'everything'),
        with_('count', -1),
        with_('bytes', -1),
        with_('count', '3'),
        with_('to', 5),
      ]) {
        expect(SyncAsk.fromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('the answer', () {
    test('says how the rule stands, and with which scope when allowed', () {
      const answer = SyncAnswer(SyncState.allowed, scope: SyncScope.fresh);
      expect(answer.toJson(), {'state': 'allowed', 'scope': 'new'});
      final back = SyncAnswer.fromJson(wire(answer.toJson()))!;
      expect(back.state, SyncState.allowed);
      expect(back.scope, SyncScope.fresh);
      expect(back.wider, isNull);
    });

    test('says how the question for the earlier files stands beside a '
        'permission for new files', () {
      const answer = SyncAnswer(
        SyncState.allowed,
        scope: SyncScope.fresh,
        wider: SyncWider.declined,
      );
      expect(answer.toJson(), {
        'state': 'allowed',
        'scope': 'new',
        'wider': 'declined',
      });
      expect(
        SyncAnswer.fromJson(wire(answer.toJson()))!.wider,
        SyncWider.declined,
      );
    });

    test('each state is read back; another word is no answer', () {
      for (final state in SyncState.values) {
        expect(
          SyncAnswer.fromJson({'state': state.name, 'scope': 'new'})!.state,
          state,
          reason: state.name,
        );
      }
      expect(SyncAnswer.fromJson({'state': 'busy'}), isNull);
      expect(SyncAnswer.fromJson({'state': 'unapproved'}), isNull);
      expect(SyncAnswer.fromJson(null), isNull);
    });

    test('"allowed" without a scope is no answer', () {
      expect(SyncAnswer.fromJson({'state': 'allowed'}), isNull);
    });
  });

  group('a refusal', () {
    test('says why, in one word', () {
      const refusal = SyncRefusal(SyncWhy.declined);
      expect(refusal.toJson(), {'state': 'unapproved', 'why': 'declined'});
      expect(
        SyncRefusal.fromJson(wire(refusal.toJson()))!.why,
        SyncWhy.declined,
      );
    });

    test('a reason this version does not know is "never"', () {
      expect(
        SyncRefusal.fromJson({'state': 'unapproved', 'why': 'x'})!.why,
        SyncWhy.never,
      );
      expect(SyncRefusal.fromJson({'state': 'unapproved'})!.why, SyncWhy.never);
    });

    test('another state is no refusal', () {
      expect(SyncRefusal.fromJson({'state': 'accepted'}), isNull);
      expect(SyncRefusal.fromJson('unapproved'), isNull);
    });
  });

  group('the end and the book', () {
    test('the end of a rule says who ends it', () {
      const end = SyncEnd(from: pixel);
      expect(end.toJson(), {
        'from': {'id': '00000000000000p8', 'name': 'Pixel 8'},
      });
      expect(SyncEnd.fromJson(wire(end.toJson()))!.from, pixel);
      expect(SyncEnd.fromJson({}), isNull);
      expect(
        SyncEnd.fromJson(wire(const SyncEnd(from: pixel, to: 'm').toJson()))!
            .to,
        'm',
      );
    });

    test('the question which deliveries are in the book', () {
      const asked = SyncKnownRequest(from: pixel, ids: ['a1', 'b2']);
      expect(asked.toJson(), {
        'from': {'id': '00000000000000p8', 'name': 'Pixel 8'},
        'ids': ['a1', 'b2'],
      });
      final back = SyncKnownRequest.fromJson(wire(asked.toJson()))!;
      expect(back.from, pixel);
      expect(back.ids, ['a1', 'b2']);
    });

    test('too many ids, or one that is none, is no question', () {
      Map<String, Object?> q(Object? ids) => {
        'from': pixel.toJson(),
        'ids': ids,
      };
      expect(SyncKnownRequest.fromJson(q(List.filled(501, 'a'))), isNull);
      expect(SyncKnownRequest.fromJson(q(['a/b'])), isNull);
      expect(SyncKnownRequest.fromJson(q('a')), isNull);
      expect(SyncKnownRequest.fromJson(q(List.filled(500, 'a'))), isNotNull);
    });

    test('the answer names each known delivery with the path it was saved '
        'under', () {
      const reply = SyncKnownReply({'a1': 'Trip/Coast (2).png'});
      expect(reply.toJson(), {
        'state': 'allowed',
        'known': [
          {'id': 'a1', 'as': 'Trip/Coast (2).png'},
        ],
      });
      expect(SyncKnownReply.fromJson(wire(reply.toJson()))!.known, {
        'a1': 'Trip/Coast (2).png',
      });
      expect(SyncKnownReply.fromJson({'state': 'unapproved'}), isNull);
      expect(
        SyncKnownReply.fromJson({'state': 'allowed', 'known': 'x'}),
        isNull,
      );
    });
  });

  group('the check for duplicates of a rule', () {
    const check = '00000000000000aa';

    test('names the rule and who asks', () {
      const asked = PresenceRequest(
        check,
        [CheckItem(0, 'a.png', 1)],
        sync: rule,
        from: pixel,
      );
      final json = asked.toJson();
      expect(json['sync'], rule);
      expect(json['from'], pixel.toJson());
      final back = PresenceRequest.fromJson(wire(json))!;
      expect(back.sync, rule);
      expect(back.from, pixel);
    });

    test('a check without a rule travels as before', () {
      const asked = PresenceRequest(check, [CheckItem(0, 'a.png', 1)]);
      expect(asked.toJson().keys, ['check', 'items']);
      final back = PresenceRequest.fromJson(wire(asked.toJson()))!;
      expect(back.sync, isNull);
      expect(back.from, isNull);
    });

    test('a rule that is none, or one without its sender, is no check', () {
      final good = const PresenceRequest(check, [
        CheckItem(0, 'a.png', 1),
      ]).toJson();
      expect(PresenceRequest.fromJson({...good, 'sync': '../x'}), isNull);
      expect(PresenceRequest.fromJson({...good, 'sync': rule}), isNull);
      expect(
        PresenceRequest.fromJson({...good, 'sync': rule, 'from': 'x'}),
        isNull,
      );
    });

    test('the comparison names them the same way', () {
      final asked = SameRequest(
        check,
        [SameItem(0, 'a.png', 1, 'a' * 64)],
        sync: rule,
        from: pixel,
      );
      final back = SameRequest.fromJson(wire(asked.toJson()))!;
      expect(back.sync, rule);
      expect(back.from, pixel);
      final plain = SameRequest(check, [SameItem(0, 'a.png', 1, 'a' * 64)]);
      expect(plain.toJson().keys, ['check', 'items']);
      expect(SameRequest.fromJson({...plain.toJson(), 'sync': rule}), isNull);
    });
  });
}
