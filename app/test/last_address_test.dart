import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/last_address.dart';

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('last_address_test');
    file = File('${tmp.path}/last_mac.txt');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('missing file → null', () async {
    expect(await LastAddress(file).read(), isNull);
  });

  test('round-trips', () async {
    await LastAddress(file).write(Uri.parse('http://192.168.1.23:8765'));
    expect(
      await LastAddress(file).read(),
      Uri.parse('http://192.168.1.23:8765'),
    );
  });

  test('tolerates a trailing newline', () async {
    file.writeAsStringSync('http://10.0.2.2:8765\n');
    expect(await LastAddress(file).read(), Uri.parse('http://10.0.2.2:8765'));
  });

  test('garbage → null', () async {
    file.writeAsStringSync('not a url');
    expect(await LastAddress(file).read(), isNull);
    file.writeAsStringSync('http://:8765');
    expect(await LastAddress(file).read(), isNull);
  });
}
