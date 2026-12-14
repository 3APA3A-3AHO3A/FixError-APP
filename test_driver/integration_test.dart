import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Скриншоты из проверки на эмуляторе складываются в build/screens.
Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    final f = File('build/screens/$name.png');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes);
    return true;
  },
);
