import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

void main() {
  test('a free name is kept', () {
    expect(freeName('a.png', (_) => false), 'a.png');
  });

  test('a taken name gets (2), then (3), before its extension', () {
    expect(freeName('a.png', {'a.png'}.contains), 'a (2).png');
    expect(freeName('a.png', {'a.png', 'a (2).png'}.contains), 'a (3).png');
  });

  test('only the last extension counts', () {
    expect(freeName('a.tar.gz', {'a.tar.gz'}.contains), 'a.tar (2).gz');
  });

  test('a name without an extension gets the number at its end', () {
    expect(freeName('README', {'README'}.contains), 'README (2)');
  });

  test('taken is asked until a free name is found', () {
    final asked = <String>[];
    final name = freeName('x.txt', (c) {
      asked.add(c);
      return asked.length < 5;
    });
    expect(name, 'x (5).txt');
    expect(asked, [
      'x.txt',
      'x (2).txt',
      'x (3).txt',
      'x (4).txt',
      'x (5).txt',
    ]);
  });
}
