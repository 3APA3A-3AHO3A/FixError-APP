import 'dart:convert';
import 'dart:typed_data';

/// Чтение базы MaxMind DB (формат MMDB) — только то, что нужно для страны
/// по IPv4: дерево поиска и раздел данных (карта → строка `country_code`).
/// Формат: https://maxmind.github.io/MaxMind-DB/
class Mmdb {
  Mmdb._(this._b, this._nodes, this._recordSize, this._ipVersion, this._dataStart);

  final Uint8List _b;
  final int _nodes;
  final int _recordSize;
  final int _ipVersion;
  final int _dataStart;
  int? _v4Start;

  static final _marker = [0xab, 0xcd, 0xef, ...ascii.encode('MaxMind.com')];

  /// null — файл не похож на MMDB.
  static Mmdb? open(Uint8List b) {
    final at = _lastIndexOf(b, _marker);
    if (at < 0) return null;
    final meta = _Decoder(b, at + _marker.length).value();
    if (meta is! Map) return null;
    final nodes = meta['node_count'], size = meta['record_size'], ver = meta['ip_version'];
    if (nodes is! int || size is! int || ver is! int || ![24, 28, 32].contains(size)) return null;
    final treeSize = (size * 2 ~/ 8) * nodes;
    return Mmdb._(b, nodes, size, ver, treeSize + 16);
  }

  static int _lastIndexOf(Uint8List b, List<int> m) {
    final from = b.length - m.length;
    final stop = b.length > 128 * 1024 ? b.length - 128 * 1024 : 0;
    for (var i = from; i >= stop; i--) {
      var ok = true;
      for (var j = 0; j < m.length; j++) {
        if (b[i + j] != m[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return i;
    }
    return -1;
  }

  int _record(int node, int bit) {
    final b = _b;
    switch (_recordSize) {
      case 24:
        final o = node * 6 + bit * 3;
        return (b[o] << 16) | (b[o + 1] << 8) | b[o + 2];
      case 28:
        final o = node * 7;
        if (bit == 0) return ((b[o + 3] & 0xf0) << 20) | (b[o] << 16) | (b[o + 1] << 8) | b[o + 2];
        return ((b[o + 3] & 0x0f) << 24) | (b[o + 4] << 16) | (b[o + 5] << 8) | b[o + 6];
      default:
        final o = node * 8 + bit * 4;
        return (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    }
  }

  /// В базе IPv6 адреса IPv4 лежат после 96 нулевых битов.
  int get _start {
    if (_ipVersion == 4) return 0;
    if (_v4Start != null) return _v4Start!;
    var node = 0;
    for (var i = 0; i < 96 && node < _nodes; i++) {
      node = _record(node, 0);
    }
    return _v4Start = node;
  }

  /// Запись для адреса IPv4 или null.
  Object? lookup(List<int> ip4) {
    if (ip4.length != 4) return null;
    var node = _start;
    for (var i = 0; i < 32 && node < _nodes; i++) {
      final bit = (ip4[i >> 3] >> (7 - (i & 7))) & 1;
      node = _record(node, bit);
    }
    if (node <= _nodes) return null; // == _nodes — адреса нет в базе
    final off = node - _nodes - 16;
    return _Decoder(_b, _dataStart + off, base: _dataStart).value();
  }

  /// Код страны (две строчные буквы) для «1.2.3.4» или null.
  String? country(String ip) {
    final p = ip.split('.');
    if (p.length != 4) return null;
    final n = [for (final x in p) int.tryParse(x) ?? -1];
    if (n.any((x) => x < 0 || x > 255)) return null;
    final r = lookup(n);
    if (r is! Map) return null;
    final cc = r['country_code'] ?? (r['country'] is Map ? (r['country'] as Map)['iso_code'] : null);
    return cc is String && cc.length == 2 ? cc.toLowerCase() : null;
  }
}

class _Decoder {
  _Decoder(this.b, this.pos, {this.base = 0});
  final Uint8List b;
  int pos;
  final int base;

  Object? value() {
    final ctrl = b[pos++];
    var type = ctrl >> 5;
    if (type == 1) return _pointer(ctrl);
    if (type == 0) type = 7 + b[pos++];
    var size = ctrl & 0x1f;
    if (size == 29) {
      size = 29 + b[pos++];
    } else if (size == 30) {
      size = 285 + ((b[pos] << 8) | b[pos + 1]);
      pos += 2;
    } else if (size == 31) {
      size = 65821 + ((b[pos] << 16) | (b[pos + 1] << 8) | b[pos + 2]);
      pos += 3;
    }
    switch (type) {
      case 2: // utf8
        final s = utf8.decode(b.sublist(pos, pos + size), allowMalformed: true);
        pos += size;
        return s;
      case 7: // map
        final m = <String, Object?>{};
        for (var i = 0; i < size; i++) {
          final k = value();
          m['$k'] = value();
        }
        return m;
      case 11: // array
        return [for (var i = 0; i < size; i++) value()];
      case 5 || 6 || 9 || 10: // uint16, uint32, uint64, uint128
        var v = 0;
        for (var i = 0; i < size; i++) {
          v = (v << 8) | b[pos + i];
        }
        pos += size;
        return v;
      case 8: // int32
        var v = 0;
        for (var i = 0; i < size; i++) {
          v = (v << 8) | b[pos + i];
        }
        pos += size;
        return size == 4 && v >= 0x80000000 ? v - 0x100000000 : v;
      case 14: // boolean
        return size != 0;
      default: // double, bytes, float и прочее нам не нужны
        pos += type == 3 ? 8 : (type == 15 ? 4 : size);
        return null;
    }
  }

  Object? _pointer(int ctrl) {
    final ss = (ctrl >> 3) & 3, vv = ctrl & 7;
    int p;
    switch (ss) {
      case 0:
        p = (vv << 8) | b[pos];
        pos += 1;
      case 1:
        p = 2048 + ((vv << 16) | (b[pos] << 8) | b[pos + 1]);
        pos += 2;
      case 2:
        p = 526336 + ((vv << 24) | (b[pos] << 16) | (b[pos + 1] << 8) | b[pos + 2]);
        pos += 3;
      default:
        p = (b[pos] << 24) | (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
        pos += 4;
    }
    return _Decoder(b, base + p, base: base).value();
  }
}
