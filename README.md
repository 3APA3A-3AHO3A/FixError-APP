<p align="center">
  <img src="docs/banner.svg" alt="FixError — VPN-клиент для подписок Remnawave на ядре mihomo" width="100%">
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test"><img alt="release" src="https://img.shields.io/github/v/release/3APA3A-3AHO3A/FixError-releases?include_prereleases&label=release&color=1f6feb"></a>
  <a href="https://github.com/3APA3A-3AHO3A/FixError-APP/actions/workflows/app.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/3APA3A-3AHO3A/FixError-APP/app.yml?branch=main&label=CI"></a>
  <img alt="platforms" src="https://img.shields.io/badge/platforms-Android%20%C2%B7%20Windows%20(скоро)-3fb950">
  <a href="https://github.com/remnawave"><img alt="Remnawave" src="https://img.shields.io/badge/Remnawave-3.x-0e8a9e"></a>
  <a href="https://github.com/3APA3A-3AHO3A/FixError-core"><img alt="core" src="https://img.shields.io/badge/core-Prizrak--Core%20(mihomo)-8957e5"></a>
  <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-all%20rights%20reserved-6e7681"></a>
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test">⬇️ Скачать</a> &nbsp;·&nbsp; <a href="#возможности">✨ Возможности</a> &nbsp;·&nbsp; <a href="#провайдерам">🧭 Провайдерам</a> &nbsp;·&nbsp; <a href="#приватность">🙈 Приватность</a> &nbsp;·&nbsp; <a href="https://fixerror-2.gitbook.io/fixerror-docs/">📖 Документация</a> &nbsp;·&nbsp; <a href="README.en.md">🇬🇧 English</a>
</p>

**FixError** — VPN-клиент для подписок на панелях [Remnawave](https://github.com/remnawave) и любых других, что отдают конфиг mihomo. Вставили ссылку, нажали «Подключить», всё. Название, трафик, срок подписки и объявления приходят от вашего провайдера.

> [!TIP]
> **Быстрый старт.** Скачайте APK из [тестовой сборки](https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test) (`arm64` подходит почти всем телефонам), установите, вставьте ссылку на подписку и нажмите «Подключить».

> [!IMPORTANT]
> **Ранняя версия.** Сейчас это прототип для Android 7 и новее. Версия для Windows, плитка в шторке, раздельное туннелирование и уведомления провайдера в работе.

## Как это выглядит

<p align="center">
  <img src="docs/demo.svg" alt="Подписка с названием, трафиком и сроком, кнопка «Отключить», статус «подключено»" width="100%">
</p>

## Возможности

- **Одна кнопка.** Ссылка на подписку, «Подключить» и выбор сервера. Без ручной настройки протоколов.
- **Современное ядро.** [Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core), форк mihomo: VLESS REALITY, XHTTP, Hysteria2 и свежие TLS-отпечатки браузеров.
- **Подписка как у провайдера.** Название, трафик, срок, объявления и поддержка берутся из стандартных заголовков подписки.
- **Любой провайдер.** Работает с обычными правилами ответа Remnawave, отдельные правила под приложение не нужны.
- **Ничего лишнего наружу.** Приложение обращается только к вашему провайдеру.
- **Скоро:** Windows, плитка и виджет, раздельное туннелирование, уведомления о сроке и трафике, Android TV.

## Провайдерам

FixError представляется панели так: `mihomo/<версия ядра> FixError/<версия> (<ОС>)`. Стандартное правило Remnawave для mihomo-клиентов его узнаёт, а слово `FixError/` позволяет выделить клиент в отдельное правило, если захотите. Если панель всё же отдаст не mihomo, приложение само попробует адрес подписки с `/mihomo` на конце.

Приложение отправляет `x-hwid`, поэтому лимит устройств в панели работает как обычно.

## Приватность

- Все подключения приложения идут только к вашему провайдеру: подписка и серверы. Своих серверов у приложения нет.
- Нет аналитики, рекламы и сбора данных.
- Ядро управляется только с этого устройства (`127.0.0.1`, по случайному ключу).

## Ядро и лицензия

Код приложения закрыт, все права защищены (см. [LICENSE](LICENSE)). Ядро — отдельная программа под GPL-3.0. Его исходники, наши правки и сборки лежат в [FixError-core](https://github.com/3APA3A-3AHO3A/FixError-core).

<details>
<summary><b>Для разработчиков</b></summary>

```bash
tool/fetch-core.sh                      # ядро из релиза FixError-core (tool/core.env)
flutter build apk --release --split-per-abi
```

Ядро в APK лежит как `libprizrak.so` и запускается отдельным процессом. VPN-туннель передаётся ему дескриптором (`tun.file-descriptor`). Подробная документация появится отдельным сайтом.

</details>
