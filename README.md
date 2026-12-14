# FixError

VPN-клиент для провайдеров на Remnawave и других панелях с подпиской mihomo.
Flutter, ядро Prizrak-Core отдельным процессом. Сейчас это прототип под Android.

Код закрытый (см. `LICENSE`): открыт для просмотра, использовать нельзя.
Ядро и наши правки к нему открыты в
[FixError-releases](https://github.com/3APA3A-3AHO3A/FixError-releases).

## Как устроено

- `lib/` — интерфейс и логика на Dart: подписка и её заголовки, сборка конфига ядра,
  управление ядром через его REST API на `127.0.0.1`.
- `android/app/src/main/kotlin/` — `FixVpnService`: открывает TUN через VpnService и
  запускает ядро.
- `android/app/src/main/cpp/launcher.c` — запуск ядра отдельным процессом: TUN передаётся
  ему дескриптором 3 (`tun.file-descriptor: 3` в конфиге). Ядро в процесс приложения
  не загружается.
- Ядро лежит в APK как `libprizrak.so`: с Android 10 запускать файлы можно только
  из `nativeLibraryDir`.

## Сборка

```bash
tool/fetch-core.sh          # ядро из релиза, указанного в tool/core.env
flutter build apk --release
```

Все внешние подключения приложения идут только к провайдеру. Данных конкретного
сервиса (доменов, адресов, серверов) в коде нет.
