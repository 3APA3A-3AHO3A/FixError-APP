import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Контуры стран (Natural Earth 1:110m, общественное достояние):
/// код страны → кольца [lon, lat, lon, lat …], и русские названия.
typedef WorldShapes = Map<String, List<List<double>>>;

class World {
  World(this.shapes, this.names);
  final WorldShapes shapes;
  final Map<String, String> names;

  /// Уже загруженные контуры (или null); в превью — подставленные заранее.
  static World? cached;
  static Future<World>? _loading;

  /// Контуры из ресурсов приложения, один раз на запуск.
  static Future<World> load() async {
    if (cached != null) return cached!;
    return _loading ??= rootBundle.loadString('assets/map/world.json').then((s) {
      return cached = World.parse(jsonDecode(s) as Map<String, dynamic>);
    });
  }

  factory World.parse(Map<String, dynamic> j) {
    final shapes = <String, List<List<double>>>{};
    final names = <String, String>{};
    for (final e in j.entries) {
      final v = e.value as Map;
      names[e.key] = '${v['n']}';
      shapes[e.key] = [
        for (final r in v['r'] as List) [for (final x in r as List) (x as num).toDouble()],
      ];
    }
    return World(shapes, names);
  }

  /// Небольшие страны, которых нет на карте 1:110m.
  static const _small = {
    'sg': 'Сингапур',
    'hk': 'Гонконг',
    'lu': 'Люксембург',
    'mt': 'Мальта',
    'mc': 'Монако',
    'li': 'Лихтенштейн',
    'ad': 'Андорра',
    'bh': 'Бахрейн',
    'mo': 'Макао',
    'mu': 'Маврикий',
    'sc': 'Сейшелы',
    'mv': 'Мальдивы',
    'gi': 'Гибралтар',
    'im': 'Остров Мэн',
    'je': 'Джерси',
    'gg': 'Гернси',
    'ax': 'Аландские острова',
    'va': 'Ватикан',
    'sm': 'Сан-Марино',
  };

  String name(String cc) => names[cc] ?? _small[cc] ?? cc.toUpperCase();
}

/// Проекция Equal Earth: равновеликая, без раздутых полярных областей.
Offset _equalEarth(double lon, double lat) {
  const a1 = 1.340264, a2 = -0.081106, a3 = 0.000893, a4 = 0.003796, m = 0.8660254037844386;
  final th = math.asin(m * math.sin(lat * math.pi / 180));
  final t2 = th * th, t6 = t2 * t2 * t2;
  final x = (lon * math.pi / 180) * math.cos(th) / (m * (a1 + 3 * a2 * t2 + t6 * (7 * a3 + 9 * a4 * t2)));
  final y = th * (a1 + a2 * t2 + t6 * (a3 + a4 * t2));
  return Offset(x, -y);
}

class WorldMap extends StatelessWidget {
  const WorldMap({super.key, required this.shapes, required this.values, this.selected, this.onCountry});
  final WorldShapes shapes;

  /// Доля трафика страны 0…1.
  final Map<String, double> values;
  final String? selected;

  /// Нажатие на страну с трафиком.
  final ValueChanged<String>? onCountry;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final painter = _MapPainter(shapes, values, selected, land: c.high, accent: c.accent, sea: c.surface);
    return AspectRatio(
      aspectRatio: 1.45,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Rad.tile),
        child: GestureDetector(
          onTapUp: onCountry == null
              ? null
              : (d) {
                  for (final e in painter.hits.entries) {
                    if (values.containsKey(e.key) && e.value.contains(d.localPosition)) {
                      onCountry!(e.key);
                      return;
                    }
                  }
                },
          child: RepaintBoundary(
            child: CustomPaint(painter: painter, size: Size.infinite),
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.shapes, this.values, this.selected, {required this.land, required this.accent, required this.sea});
  final WorldShapes shapes;
  final Map<String, double> values;
  final String? selected;
  final Color land, accent, sea;

  /// Контуры стран после последней отрисовки — для нажатий.
  final Map<String, Path> hits = {};

  // Без Антарктиды: от −58° до 84° широты.
  static final _top = _equalEarth(0, 84).dy, _bottom = _equalEarth(0, -58).dy, _half = _equalEarth(180, 0).dx;

  /// Область показа: страны с заметной долей трафика (у России — только
  /// европейская часть), с полями; иначе весь мир. Растянута под пропорции
  /// карточки, чтобы карта заполняла её без пустых полос.
  Rect _view(Size size) {
    Rect? r;
    for (final e in values.entries) {
      if (e.value < 0.1) continue;
      for (final ring in shapes[e.key] ?? const <List<double>>[]) {
        for (var i = 0; i + 1 < ring.length; i += 2) {
          final lon = ring[i], lat = ring[i + 1];
          if (e.key == 'ru' && (lon > 60 || lon < 19)) continue;
          final p = _equalEarth(lon, lat);
          r = r == null ? Rect.fromPoints(p, p) : r.expandToInclude(Rect.fromPoints(p, p));
        }
      }
    }
    final world = Rect.fromLTRB(-_half, _top, _half, _bottom);
    if (r == null) return world;
    final pad = math.max(r.width, r.height) * 0.25;
    var v = r.inflate(pad);
    final aspect = size.width / size.height;
    if (v.width / v.height < aspect) {
      v = Rect.fromCenter(center: v.center, width: v.height * aspect, height: v.height);
    } else {
      v = Rect.fromCenter(center: v.center, width: v.width, height: v.width / aspect);
    }
    // Сдвигаем внутрь мира, если вылезли за край.
    double shift(double lo, double hi, double wlo, double whi) =>
        hi - lo >= whi - wlo ? (wlo + whi - lo - hi) / 2 : (lo < wlo ? wlo - lo : (hi > whi ? whi - hi : 0));
    return v.translate(
      shift(v.left, v.right, world.left, world.right),
      shift(v.top, v.bottom, world.top, world.bottom),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = _view(size);
    final s = math.min(size.width / v.width, size.height / v.height);
    final dx = (size.width - v.width * s) / 2 - v.left * s, dy = (size.height - v.height * s) / 2 - v.top * s;
    canvas.clipRect(Offset.zero & size);
    final fill = Paint()..isAntiAlias = true;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = sea;
    final dots = <(Offset, double)>[];
    for (final e in shapes.entries) {
      if (e.key == 'aq') continue;
      final val = values[e.key];
      fill.color = val == null ? land : Color.lerp(accent.withValues(alpha: 0.35), accent, val.clamp(0, 1))!;
      final path = Path();
      Rect? biggest;
      for (final r in e.value) {
        Rect? rb;
        for (var i = 0; i + 1 < r.length; i += 2) {
          final p = _equalEarth(r[i], r[i + 1]);
          final o = Offset(dx + p.dx * s, dy + p.dy * s);
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
          if (!(e.key == 'ru' && (r[i] > 60 || r[i] < 19))) {
            rb = rb == null ? Rect.fromPoints(o, o) : rb.expandToInclude(Rect.fromPoints(o, o));
          }
        }
        path.close();
        if (rb != null && (biggest == null || rb.width * rb.height > biggest.width * biggest.height)) biggest = rb;
      }
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
      if (val != null) hits[e.key] = path;
      if (e.key == selected) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = accent,
        );
      }
      if (val != null && biggest != null) dots.add((biggest.center, val));
    }
    // Точки поверх: размер — доля трафика.
    for (final (o, val) in dots) {
      final r = 4 + 8 * math.sqrt(val);
      canvas.drawCircle(o, r + 3, Paint()..color = sea.withValues(alpha: 0.55));
      canvas.drawCircle(o, r, Paint()..color = accent);
      canvas.drawCircle(o, r * 0.4, Paint()..color = sea);
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.values != values || o.selected != selected || o.accent != accent;
}
