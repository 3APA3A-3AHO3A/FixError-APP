import 'dart:async';
import 'dart:io';

import 'package:fixerror/src/ui/controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('сетевые ошибки переводятся в понятный текст', () {
    expect(
      AppController.netReason(const SocketException("Failed host lookup: 'example.org'")),
      'нет сети или сервер провайдера не найден',
    );
    expect(AppController.netReason(TimeoutException('x')), 'сервер не ответил вовремя');
    expect(AppController.netReason(const SocketException('Connection refused')), 'сервер провайдера недоступен');
    expect(AppController.netReason(StateError('другое')), contains('другое'));
  });
}
