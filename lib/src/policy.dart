import 'dart:convert';
import 'dart:ui' show Color;

import 'news.dart';

/// Настройки, которые провайдер задаёт заголовками ответа подписки.
///
/// Провайдер задаёт значения по умолчанию (`fixerror-split-mode`,
/// `fixerror-auto-connect` …), может запретить пользователю их менять
/// (`fixerror-lock`) и скрыть разделы интерфейса (`fixerror-hide`).
/// Полный справочник — на сайте документации, раздел «Заголовки».
class ProviderPolicy {
  const ProviderPolicy({
    this.brandName,
    this.brandLogo,
    this.brandColor,
    this.announceColor,
    this.announceButtonText,
    this.announceButtonUrl,
    this.renewUrl,
    this.splitMode,
    this.splitApps = const [],
    this.pingUrl,
    this.mainGroup,
    this.autoConnect,
    this.lock = const {},
    this.hide = const {},
    this.description,
    this.buttons = const [],
    this.topupDays,
    this.topupText,
    this.topupUrl,
    this.trafficLeft,
    this.trafficText,
    this.trafficUrl,
    this.news = const [],
    this.newsUrl,
  });

  /// Короткое описание провайдера под названием (если нет объявления).
  final String? description;

  /// Свои кнопки провайдера на главной (fixerror-buttons).
  final List<ProviderButton> buttons;

  /// За сколько дней до конца подписки показать кнопку пополнения.
  final int? topupDays;

  /// Текст кнопки пополнения, по умолчанию «Пополнить баланс».
  final String? topupText;

  /// Куда ведёт кнопка пополнения (иначе fixerror-renew-url).
  final String? topupUrl;

  /// Порог остатка трафика для окна «Заканчивается трафик»: «10%» или «5GB»,
  /// «500MB» (fixerror-traffic-left). 0 — не показывать.
  final String? trafficLeft;

  /// Текст кнопки в окне про трафик, по умолчанию «Купить трафик».
  final String? trafficText;

  /// Куда ведёт кнопка про трафик (иначе fixerror-topup-url или renew-url).
  final String? trafficUrl;

  /// Объявления прямо в заголовке (fixerror-news).
  final List<NewsItem> news;

  /// Лента объявлений провайдера, JSON (fixerror-news-url).
  final String? newsUrl;

  /// Название вместо «FixError» в шапке приложения.
  final String? brandName;

  /// Логотип провайдера (https, SVG или PNG).
  final String? brandLogo;

  /// Цвет акцента, `#RRGGBB`.
  final Color? brandColor;

  /// info, success, warning, danger.
  final String? announceColor;
  final String? announceButtonText;
  final String? announceButtonUrl;

  /// Кнопка «Продлить» на карточке подписки.
  final String? renewUrl;

  /// all, exclude, only.
  final String? splitMode;
  final List<String> splitApps;

  /// Адрес проверки задержки.
  final String? pingUrl;

  /// Группа, выбор которой показан на главной.
  final String? mainGroup;
  final bool? autoConnect;

  /// Что пользователь не может менять: subscription, profiles, servers,
  /// split, auto-connect, update.
  final Set<String> lock;

  /// Что скрыть: servers, profiles, split, connections, log, subscription, update.
  final Set<String> hide;

  bool locked(String key) => lock.contains(key);
  bool hidden(String key) => hide.contains(key);

  static const lockKeys = {
    'subscription',
    'profiles',
    'servers',
    'split',
    'auto-connect',
    'update',
    'mode',
    'dns',
    'lan',
    'ping-url',
  };
  static const hideKeys = {
    'servers',
    'profiles',
    'split',
    'network',
    'connections',
    'log',
    'subscription',
    'update',
    'news',
  };
  static const splitModes = {'all', 'exclude', 'only'};
  static const announceColors = {'info', 'success', 'warning', 'danger'};

  factory ProviderPolicy.fromHeaders(Map<String, String> headers, String Function(String) decode) {
    String? h(String name) {
      final v = headers[name]?.trim();
      if (v == null || v.isEmpty) return null;
      final d = decode(v).trim();
      return d.isEmpty ? null : d;
    }

    Set<String> list(String name, Set<String> allowed) => {
      for (final p in (h(name) ?? '').split(RegExp(r'[,\s]+')))
        if (allowed.contains(p.trim().toLowerCase())) p.trim().toLowerCase(),
    };

    // Совместимые заголовки других клиентов (Happ, FlClashX): берутся, только
    // если нет своего fixerror-*, чтобы провайдеру не дублировать настройки.
    String? any(List<String> names) {
      for (final n in names) {
        final v = h(n);
        if (v != null) return v;
      }
      return null;
    }

    final happMode = h('per-app-proxy-mode')?.toLowerCase();
    final happInvert = h('per-app-proxy-list-invert');
    final happList = happMode == 'off' ? null : happInvert ?? h('per-app-proxy-list');
    final mode =
        h('fixerror-split-mode')?.toLowerCase() ??
        (happMode == 'off'
            ? 'all'
            : happList == null
            ? null
            : happInvert != null || happMode == 'bypass'
            ? 'exclude'
            : 'only');
    final color = h('fixerror-announce-color')?.toLowerCase();
    return ProviderPolicy(
      brandName: any(['fixerror-brand-name', 'flclashx-servicename']),
      brandLogo: _url(any(['fixerror-brand-logo', 'flclashx-servicelogo'])),
      brandColor: parseColor(h('fixerror-brand-color') ?? h('flclashx-hex')?.split(':').first),
      announceColor: announceColors.contains(color) ? color : null,
      announceButtonText: h('fixerror-announce-button-text'),
      announceButtonUrl: _url(h('fixerror-announce-button-url')),
      renewUrl: _url(any(['fixerror-renew-url', 'sub-expire-button-link', 'flclashx-buyplan'])),
      splitMode: splitModes.contains(mode) ? mode : null,
      splitApps: [
        for (final p in (h('fixerror-split-apps') ?? happList ?? '').split(RegExp(r'[,\s]+')))
          if (RegExp(r'^[A-Za-z][\w]*(\.[A-Za-z_][\w]*)+$').hasMatch(p.trim())) p.trim(),
      ],
      pingUrl: _url(any(['fixerror-ping-url', 'check-url-via-proxy'])),
      mainGroup: any(['fixerror-main-group', 'flclashx-serverinfo']),
      autoConnect: _bool(any(['fixerror-auto-connect', 'subscription-autoconnect'])),
      lock: list('fixerror-lock', lockKeys),
      hide: list('fixerror-hide', hideKeys),
      description: h('fixerror-description'),
      buttons: ProviderButton.parseList(h('fixerror-buttons')),
      topupDays: int.tryParse(h('fixerror-topup-days') ?? '')?.clamp(0, 365),
      topupText: h('fixerror-topup-text'),
      topupUrl: _url(h('fixerror-topup-url')),
      trafficLeft: h('fixerror-traffic-left'),
      trafficText: h('fixerror-traffic-text'),
      trafficUrl: _url(h('fixerror-traffic-url')),
      news: NewsItem.parseList(h('fixerror-news')),
      newsUrl: _url(h('fixerror-news-url')),
    );
  }

  Map<String, Object?> toJson() => {
    'brandName': brandName,
    'brandLogo': brandLogo,
    'brandColor': brandColor?.toARGB32(),
    'announceColor': announceColor,
    'announceButtonText': announceButtonText,
    'announceButtonUrl': announceButtonUrl,
    'renewUrl': renewUrl,
    'splitMode': splitMode,
    'splitApps': splitApps,
    'pingUrl': pingUrl,
    'mainGroup': mainGroup,
    'autoConnect': autoConnect,
    'lock': lock.toList(),
    'hide': hide.toList(),
    'description': description,
    'buttons': [for (final b in buttons) b.toJson()],
    'topupDays': topupDays,
    'topupText': topupText,
    'topupUrl': topupUrl,
    'trafficLeft': trafficLeft,
    'trafficText': trafficText,
    'trafficUrl': trafficUrl,
    'news': [for (final n in news) n.toJson()],
    'newsUrl': newsUrl,
  };

  factory ProviderPolicy.fromJson(Map j) => ProviderPolicy(
    brandName: j['brandName'] as String?,
    brandLogo: j['brandLogo'] as String?,
    brandColor: j['brandColor'] == null ? null : Color((j['brandColor'] as num).toInt()),
    announceColor: j['announceColor'] as String?,
    announceButtonText: j['announceButtonText'] as String?,
    announceButtonUrl: j['announceButtonUrl'] as String?,
    renewUrl: j['renewUrl'] as String?,
    splitMode: j['splitMode'] as String?,
    splitApps: [for (final a in (j['splitApps'] as List? ?? const [])) '$a'],
    pingUrl: j['pingUrl'] as String?,
    mainGroup: j['mainGroup'] as String?,
    autoConnect: j['autoConnect'] as bool?,
    lock: {for (final a in (j['lock'] as List? ?? const [])) '$a'},
    hide: {for (final a in (j['hide'] as List? ?? const [])) '$a'},
    description: j['description'] as String?,
    buttons: [
      for (final b in (j['buttons'] as List? ?? const []))
        if (b is Map) ?ProviderButton.fromJson(b),
    ],
    topupDays: (j['topupDays'] as num?)?.toInt(),
    topupText: j['topupText'] as String?,
    topupUrl: j['topupUrl'] as String?,
    trafficLeft: j['trafficLeft'] as String?,
    trafficText: j['trafficText'] as String?,
    trafficUrl: j['trafficUrl'] as String?,
    news: [
      for (final n in (j['news'] as List? ?? const []))
        if (n is Map) ?NewsItem.fromJson(n),
    ],
    newsUrl: j['newsUrl'] as String?,
  );

  static String? _url(String? v) => safeUrl(v);

  static bool? _bool(String? v) => switch (v?.toLowerCase()) {
    '1' || 'true' || 'yes' || 'on' => true,
    '0' || 'false' || 'no' || 'off' => false,
    _ => null,
  };

  /// `#RRGGBB` или `RRGGBB`.
  static Color? parseColor(String? v) {
    final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(v ?? '');
    return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }
}

/// Только https-ссылки: провайдер не может открыть приложение или файл.
String? safeUrl(String? v) {
  final u = v == null ? null : Uri.tryParse(v.trim());
  return u != null && u.isScheme('https') && u.host.isNotEmpty ? u.toString() : null;
}

/// Ссылки на Telegram (tg://) тоже можно открыть кнопкой.
String? buttonUrl(String? v) {
  final u = v == null ? null : Uri.tryParse(v.trim());
  if (u != null && u.isScheme('tg')) return u.toString();
  return safeUrl(v);
}

/// Своя кнопка провайдера: текст, ссылка и иконка из набора приложения.
class ProviderButton {
  const ProviderButton(this.text, this.url, {this.icon});
  final String text;
  final String url;

  /// Имя иконки: chat, send, globe, gift, star, help, user, wallet, link…
  final String? icon;

  static ProviderButton? fromJson(Map j) {
    final text = '${j['text'] ?? ''}'.trim();
    final url = buttonUrl(j['url'] as String?);
    if (text.isEmpty || url == null) return null;
    final icon = j['icon'] as String?;
    return ProviderButton(text.length > 24 ? text.substring(0, 24) : text, url, icon: icon);
  }

  Map<String, Object?> toJson() => {'text': text, 'url': url, 'icon': icon};

  /// JSON-массив (или base64 от него) — не больше 4 кнопок.
  static List<ProviderButton> parseList(String? raw) {
    final list = decodeJsonList(raw);
    return [
      for (final b in list)
        if (b is Map) ?fromJson(b),
    ].take(4).toList();
  }
}

/// JSON-массив из заголовка: как есть или в base64.
List<Object?> decodeJsonList(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  var t = raw.trim();
  if (!t.startsWith('[')) {
    try {
      t = utf8.decode(base64.decode(base64.normalize(t)));
    } on FormatException {
      return const [];
    }
  }
  try {
    final v = jsonDecode(t);
    return v is List ? v : const [];
  } on FormatException {
    return const [];
  }
}

/// Порог остатка трафика в байтах: «10%» от [total] или «5GB», «500MB», «1.5 ГБ».
/// null — порог не понят; 0 — окно выключено.
int? trafficThreshold(String raw, int total) {
  final v = raw.trim().toLowerCase().replaceAll(',', '.').replaceAll(' ', '');
  final m = RegExp(r'^(\d+(?:\.\d+)?)(%|kb|mb|gb|tb|кб|мб|гб|тб)?$').firstMatch(v);
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  final unit = m.group(2) ?? '%';
  const k = 1024;
  final mul = switch (unit) {
    '%' => total / 100,
    'kb' || 'кб' => k.toDouble(),
    'mb' || 'мб' => (k * k).toDouble(),
    'gb' || 'гб' => (k * k * k).toDouble(),
    _ => (k * k * k * k).toDouble(),
  };
  return (n * mul).round();
}
