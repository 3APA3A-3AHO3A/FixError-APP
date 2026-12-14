import 'dart:ui' show Color;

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
  });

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

  static const lockKeys = {'subscription', 'profiles', 'servers', 'split', 'auto-connect', 'update'};
  static const hideKeys = {'servers', 'profiles', 'split', 'connections', 'log', 'subscription', 'update'};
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

    final mode = h('fixerror-split-mode')?.toLowerCase();
    final color = h('fixerror-announce-color')?.toLowerCase();
    return ProviderPolicy(
      brandName: h('fixerror-brand-name'),
      brandLogo: _url(h('fixerror-brand-logo')),
      brandColor: parseColor(h('fixerror-brand-color')),
      announceColor: announceColors.contains(color) ? color : null,
      announceButtonText: h('fixerror-announce-button-text'),
      announceButtonUrl: _url(h('fixerror-announce-button-url')),
      renewUrl: _url(h('fixerror-renew-url')),
      splitMode: splitModes.contains(mode) ? mode : null,
      splitApps: [
        for (final p in (h('fixerror-split-apps') ?? '').split(RegExp(r'[,\s]+')))
          if (RegExp(r'^[A-Za-z][\w]*(\.[A-Za-z_][\w]*)+$').hasMatch(p.trim())) p.trim(),
      ],
      pingUrl: _url(h('fixerror-ping-url')),
      mainGroup: h('fixerror-main-group'),
      autoConnect: _bool(h('fixerror-auto-connect')),
      lock: list('fixerror-lock', lockKeys),
      hide: list('fixerror-hide', hideKeys),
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
  );

  static String? _url(String? v) {
    final u = v == null ? null : Uri.tryParse(v);
    return u != null && u.isScheme('https') && u.host.isNotEmpty ? u.toString() : null;
  }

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
