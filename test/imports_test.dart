import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Material and Cupertino have moved out of Flutter. The package stands without them.
void main() {
  test('the package needs neither Material nor Cupertino', () {
    final files = Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    expect(files, isNotEmpty);
    for (final file in files) {
      expect(
        file.readAsStringSync(),
        isNot(matches(RegExp(r'package:flutter/(material|cupertino)\.dart'))),
        reason: file.path,
      );
    }
  });
}
