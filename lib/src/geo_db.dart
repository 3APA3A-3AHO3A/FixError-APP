import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'mmdb.dart';
import 'update.dart' show releasesRepo;

/// База стран для карты: DB-IP Lite Country, IPv4 (CC BY 4.0,
/// «IP Geolocation by DB-IP»). Зеркало в ветке geoip репозитория релизов,
/// обновляется там раз в месяц; приложение берёт её только с GitHub.
class GeoDb {
  GeoDb(this.home);
  final String home;

  static String get _base => 'https://raw.githubusercontent.com/$releasesRepo/geoip';
  static const _name = 'dbip-country-ipv4.mmdb';
  static const _maxAge = Duration(days: 30);

  Mmdb? _db;
  Future<Mmdb?>? _loading;
  DateTime? _triedAt;

  File get _file => File('$home/geo/$_name');

  bool get ready => _db != null;

  /// Открыть базу (скачать при первом открытии, обновить раз в месяц).
  /// null — базы нет и скачать не удалось.
  Future<Mmdb?> open() {
    if (_db != null && !_stale()) return Future.value(_db);
    return _loading ??= _open().whenComplete(() => _loading = null);
  }

  bool _stale() {
    try {
      return DateTime.now().difference(_file.lastModifiedSync()) > _maxAge;
    } on FileSystemException {
      return true;
    }
  }

  Future<Mmdb?> _open() async {
    final f = _file;
    final have = f.existsSync();
    final retry = _triedAt == null || DateTime.now().difference(_triedAt!) > const Duration(minutes: 10);
    if ((!have || _stale()) && retry) {
      _triedAt = DateTime.now();
      try {
        await _download(f);
      } on Object {
        // нет сети или GitHub недоступен: остаётся прежняя база, если есть
      }
    }
    if (!f.existsSync()) return null;
    try {
      _db = Mmdb.open(await f.readAsBytes());
    } on Object {
      _db = null;
    }
    return _db;
  }

  Future<void> _download(File f) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      Future<List<int>> get(String url) async {
        final rq = await client.getUrl(Uri.parse(url));
        final rs = await rq.close().timeout(const Duration(seconds: 30));
        if (rs.statusCode != 200) throw HttpException('HTTP ${rs.statusCode}');
        final b = BytesBuilder(copy: false);
        await rs.timeout(const Duration(minutes: 2)).forEach(b.add);
        return b.takeBytes();
      }

      final want = String.fromCharCodes(await get('$_base/$_name.sha256')).trim();
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(want)) throw const FormatException('sha256');
      if (f.existsSync() && sha256.convert(await f.readAsBytes()).toString() == want) {
        await f.setLastModified(DateTime.now());
        return;
      }
      final body = await get('$_base/$_name');
      if (sha256.convert(body).toString() != want) throw const FormatException('sha256 mismatch');
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.part');
      await tmp.writeAsBytes(body, flush: true);
      await tmp.rename(f.path);
    } finally {
      client.close(force: true);
    }
  }

  String? country(String ip) => _db?.country(ip);
}
