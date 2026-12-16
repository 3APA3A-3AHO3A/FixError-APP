import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Номер сборки (CI передаёт номер запуска). 0 — местная сборка: обновления не ищем.
const appBuild = int.fromEnvironment('FX_BUILD');

/// Канал обновлений: stable — обычные релизы, test — пред-релиз android-test.
const appChannel = String.fromEnvironment('FX_CHANNEL', defaultValue: 'test');

/// Публичный репозиторий с релизами приложения.
const releasesRepo = '3APA3A-3AHO3A/FixError-releases';

/// Описание релиза: update.json рядом с APK в каждом релизе, у Windows —
/// update-windows.json рядом с установщиком (тестовые сборки — в windows-test).
Uri updateManifestUrl(String channel, {bool windows = false}) {
  final file = windows ? 'update-windows.json' : 'update.json';
  final test = windows ? 'windows-test' : 'android-test';
  return Uri.parse(
    channel == 'stable'
        ? 'https://github.com/$releasesRepo/releases/latest/download/$file'
        : 'https://github.com/$releasesRepo/releases/download/$test/$file',
  );
}

class UpdateApk {
  const UpdateApk(this.url, this.sha256, this.size);
  final String url;
  final String sha256;
  final int size;
}

class UpdateInfo {
  const UpdateInfo({required this.build, required this.version, required this.notes, required this.apks});

  final int build;
  final String version;
  final String notes;

  /// ABI (arm64-v8a, armeabi-v7a, x86_64) → файл.
  final Map<String, UpdateApk> apks;

  static UpdateInfo? parse(String body) {
    try {
      final m = jsonDecode(body);
      if (m is! Map) return null;
      final build = (m['build'] as num?)?.toInt();
      final tag = m['tag'] as String?;
      final files = m['apks'];
      if (build == null || tag == null || files is! Map) return null;
      final apks = <String, UpdateApk>{};
      for (final e in files.entries) {
        final f = e.value;
        if (f is! Map) continue;
        final name = f['name'] as String?;
        final sha = (f['sha256'] as String?)?.toLowerCase();
        // Имя файла — без путей: скачиваем только из релиза этого же репозитория.
        if (name == null || sha == null || !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) continue;
        if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) continue;
        apks['${e.key}'] = UpdateApk(
          'https://github.com/$releasesRepo/releases/download/${Uri.encodeComponent(tag)}/$name',
          sha,
          (f['size'] as num?)?.toInt() ?? 0,
        );
      }
      if (apks.isEmpty) return null;
      return UpdateInfo(
        build: build,
        version: m['version'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        apks: apks,
      );
    } catch (_) {
      return null;
    }
  }

  /// Файл под архитектуру телефона: первая подходящая из списка устройства.
  UpdateApk? pick(List<String> abis) {
    for (final a in abis) {
      final f = apks[a];
      if (f != null) return f;
    }
    return null;
  }
}

/// В канале ещё нет ни одного релиза (ответ 404): это не ошибка.
class NoReleaseYet implements Exception {
  const NoReleaseYet();
}

/// Последний релиз канала или null, если не удалось узнать.
/// [NoReleaseYet] — в канале пока нет релиза для этой системы.
Future<UpdateInfo?> fetchUpdate(String channel) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final rq = await client.getUrl(updateManifestUrl(channel, windows: Platform.isWindows));
    final rs = await rq.close().timeout(const Duration(seconds: 20));
    if (rs.statusCode != 200) {
      await rs.drain<void>();
      if (rs.statusCode == 404) throw const NoReleaseYet();
      return null;
    }
    final body = await rs.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
    return UpdateInfo.parse(body);
  } finally {
    client.close(force: true);
  }
}

/// Скачать APK в [dest], сообщая долю готовности.
Future<void> downloadApk(UpdateApk apk, File dest, void Function(double) onProgress) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  final part = File('${dest.path}.part');
  try {
    final rq = await client.getUrl(Uri.parse(apk.url));
    final rs = await rq.close().timeout(const Duration(seconds: 30));
    if (rs.statusCode != 200) {
      await rs.drain<void>();
      throw HttpException('ответ ${rs.statusCode}');
    }
    await part.parent.create(recursive: true);
    final total = rs.contentLength > 0 ? rs.contentLength : apk.size;
    final sink = part.openWrite();
    var got = 0;
    try {
      await for (final chunk in rs.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress((got / total).clamp(0, 1).toDouble());
      }
    } finally {
      await sink.close();
    }
    await part.rename(dest.path);
  } finally {
    client.close(force: true);
  }
}
