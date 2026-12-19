import 'dart:async';

import 'package:screensync/src/link_door.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

/// What stands for the server of a link: a test says what happens to it.
class FakeDoor implements LinkDoor {
  FakeDoor(this.setup, this._tell, this.port);

  final LinkSetup setup;
  final void Function(LinkEvent event) _tell;

  @override
  int port;

  bool closed = false;
  int wakes = 0;

  /// The port after the system took the socket away, when it is another.
  int? portAfterWake;

  void tell(LinkEvent event) => _tell(event);

  @override
  Future<void> wake() async {
    wakes++;
    port = portAfterWake ?? port;
  }

  @override
  Future<void> close() async => closed = true;
}

/// Opens [FakeDoor]s.
class FakeDoors {
  final all = <FakeDoor>[];
  FakeDoor get last => all.last;

  int port = 8766;

  /// How often one was asked for; [hold] keeps it from opening, and
  /// [fails] makes it fail.
  int asked = 0;
  Completer<void>? hold;
  Object? fails;

  Future<LinkDoor> open(
    LinkSetup setup,
    void Function(LinkEvent event) onEvent,
  ) async {
    asked++;
    await hold?.future;
    if (fails case final fails?) throw fails;
    final door = FakeDoor(setup, onEvent, port);
    all.add(door);
    return door;
  }
}
