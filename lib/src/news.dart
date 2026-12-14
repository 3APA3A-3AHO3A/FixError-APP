import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'policy.dart';

/// Объявление провайдера в ленте на главной: из заголовка `fixerror-news`
/// или из ленты `fixerror-news-url` (JSON-массив таких же объектов).
class NewsItem {
  const NewsItem({
    required this.id,
    required this.title,
    this.text = '',
    this.date,
    this.url,
    this.button,
    this.level = 'info',
  });

  final String id;
  final String title;
  final String text;
  final DateTime? date;
  final String? url;
  final String? button;

  /// info, success, warning, danger.
  final String level;

  static const levels = {'info', 'success', 'warning', 'danger'};

  static NewsItem? fromJson(Map j) {
    final title = '${j['title'] ?? ''}'.trim();
    final text = '${j['text'] ?? ''}'.trim();
    if (title.isEmpty && text.isEmpty) return null;
    final id = '${j['id'] ?? ''}'.trim();
    final level = '${j['level'] ?? ''}'.toLowerCase();
    final d = j['date'];
    return NewsItem(
      id: id.isEmpty ? _hash('$title\n$text') : id,
      title: title.isEmpty ? text.split('\n').first : title,
      text: title.isEmpty ? '' : text,
      date: d is num
          ? DateTime.fromMillisecondsSinceEpoch(d.toInt() * (d > 1e11 ? 1 : 1000), isUtc: true)
          : DateTime.tryParse('${d ?? ''}'),
      url: buttonUrl(j['url'] as String?),
      button: (j['button'] as String?)?.trim(),
      level: levels.contains(level) ? level : 'info',
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'date': date?.toUtc().toIso8601String(),
    'url': url,
    'button': button,
    'level': level,
  };

  static List<NewsItem> parseList(String? raw) => [
    for (final n in decodeJsonList(raw))
      if (n is Map) ?fromJson(n),
  ].take(20).toList();

  static String _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in utf8.encode(s)) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16);
  }
}

/// Загрузить ленту объявлений провайдера. Только https, не больше 64 КБ.
Future<List<NewsItem>> fetchNews(String url, Map<String, String> headers, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c.get(Uri.parse(url), headers: headers).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200 || r.bodyBytes.length > 64 * 1024) return const [];
    final body = utf8.decode(r.bodyBytes, allowMalformed: true).trim();
    // Лента может быть массивом или объектом {"items": [...]}.
    if (body.startsWith('{')) {
      final m = jsonDecode(body);
      if (m is Map && m['items'] is List) return NewsItem.parseList(jsonEncode(m['items']));
      return const [];
    }
    return NewsItem.parseList(body);
  } on Object {
    return const [];
  } finally {
    if (client == null) c.close();
  }
}

/// Что человек уже прочитал или закрыл, по подпискам: news-state.json.
class NewsState {
  NewsState(this.home);
  final String home;

  File get _file => File('$home/news-state.json');

  Map<String, Object?> _load() {
    try {
      return Map<String, Object?>.from(jsonDecode(_file.readAsStringSync()) as Map);
    } on Object {
      return {};
    }
  }

  Set<String> _set(String profile, String key) {
    final p = _load()[profile];
    return p is Map ? {for (final v in (p[key] as List? ?? const [])) '$v'} : <String>{};
  }

  Set<String> read(String profile) => _set(profile, 'read');
  Set<String> dismissed(String profile) => _set(profile, 'dismissed');

  void _update(String profile, String key, Iterable<String> ids) {
    final all = _load();
    final p = all[profile] is Map ? Map<String, Object?>.from(all[profile] as Map) : <String, Object?>{};
    final cur = {for (final v in (p[key] as List? ?? const [])) '$v', ...ids};
    // Храним только последние 200 отметок.
    p[key] = cur.toList().reversed.take(200).toList().reversed.toList();
    all[profile] = p;
    try {
      _file.writeAsStringSync(jsonEncode(all));
    } on Object {
      // не страшно: объявление покажется ещё раз
    }
  }

  void markRead(String profile, Iterable<String> ids) => _update(profile, 'read', ids);
  void dismiss(String profile, String id) => _update(profile, 'dismissed', [id]);

  /// Сохранить ленту, чтобы её видела фоновая проверка и офлайн-главная.
  void saveFeed(String profile, List<NewsItem> items) {
    try {
      File('$home/profiles/$profile.news.json').writeAsStringSync(jsonEncode([for (final n in items) n.toJson()]));
    } on Object {
      // каталог появится вместе с подпиской
    }
  }

  List<NewsItem> loadFeed(String profile) {
    try {
      final v = jsonDecode(File('$home/profiles/$profile.news.json').readAsStringSync());
      return [
        for (final n in (v as List))
          if (n is Map) ?NewsItem.fromJson(n),
      ];
    } on Object {
      return const [];
    }
  }
}
