import 'package:fixerror/src/update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  test('update.json: файлы по архитектурам, ссылки только на релиз', () {
    final u = UpdateInfo.parse('''{
      "build": 90, "version": "0.2.0", "tag": "v0.2.0", "notes": "n",
      "apks": {
        "arm64-v8a": {"name": "FixError-arm64.apk", "sha256": "$sha", "size": 10},
        "x86_64": {"name": "../evil.apk", "sha256": "$sha"},
        "armeabi-v7a": {"name": "FixError-armv7.apk", "sha256": "short"}
      }
    }''')!;
    expect(u.build, 90);
    expect(u.apks.keys, ['arm64-v8a']);
    expect(u.apks['arm64-v8a']!.url, 'https://github.com/$releasesRepo/releases/download/v0.2.0/FixError-arm64.apk');
    expect(u.pick(['x86_64', 'arm64-v8a'])!.size, 10);
    expect(u.pick(['x86_64']), isNull);
  });

  test('битый update.json — нет обновления', () {
    expect(UpdateInfo.parse('not json'), isNull);
    expect(UpdateInfo.parse('{"build": 5}'), isNull);
  });
}
