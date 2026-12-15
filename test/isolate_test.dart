import 'dart:io';

import 'package:fixerror/src/core.dart';
import 'package:fixerror/src/ui/controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('серверы без VPN разбираются в фоновом изоляте', () async {
    final d = Directory.systemTemp.createTempSync('fxiso').path;
    final a = AppController()..local = LocalState(d);
    final id = a.local!.addProfile('https://example.org/sub');
    a.local!.activeId = id;
    File(a.local!.profileConfig(id))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('''
proxies:
  - {name: "A", type: vless, server: a.example.org, port: 443}
proxy-groups:
  - {name: Сервер VPN, type: select, proxies: [A]}
''');
    a.reloadOfflineForTest();
    for (var i = 0; i < 50 && a.proxies.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(a.proxies['Сервер VPN']?.now, 'A');
  });
}
