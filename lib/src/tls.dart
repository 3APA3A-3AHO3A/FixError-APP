import 'dart:io';

/// Корневые сертификаты для HTTPS на Windows.
///
/// Dart на Windows доверяет только корням, которые уже лежат в системном
/// хранилище. На чистой Windows (новая установка, Windows Sandbox) там лишь
/// часть корней: остальные система догружает по требованию, но только когда
/// проверяет сертификат сама (браузер, Go в ядре), а не для Dart. Поэтому
/// приложение добавляет к системным корням набор Mozilla (assets/certs).
/// Проверка сертификатов остаётся строгой: только расширяется список корней.
void installBundledRoots() {
  if (!Platform.isWindows) return;
  final pem = File('${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\assets\\certs\\cacert.pem');
  if (!pem.existsSync()) return;
  try {
    final ctx = SecurityContext(withTrustedRoots: true)..setTrustedCertificatesBytes(pem.readAsBytesSync());
    HttpOverrides.global = _RootsOverrides(ctx);
  } on Object {
    // Повреждённый файл: остаёмся с системными корнями.
  }
}

class _RootsOverrides extends HttpOverrides {
  _RootsOverrides(this.ctx);
  final SecurityContext ctx;

  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context ?? ctx);
}
