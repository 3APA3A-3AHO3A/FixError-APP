import 'dart:convert';
import 'dart:io';

import 'package:fixerror/src/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('управление ядром идёт через unix-сокет, с секретом', () async {
    final dir = Directory.systemTemp.createTempSync('fx-api');
    final path = '${dir.path}/$apiSocketName';
    final server = await HttpServer.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    String? auth;
    server.listen((r) {
      auth = r.headers.value('authorization');
      r.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'version': 'v1.19.34'}))
        ..close();
    });
    try {
      expect(await CoreApi(path, 'sec').version(), 'v1.19.34');
      expect(auth, 'Bearer sec');
    } finally {
      await server.close(force: true);
      dir.deleteSync(recursive: true);
    }
  });
}
