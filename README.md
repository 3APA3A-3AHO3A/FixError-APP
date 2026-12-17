<div align="center">

<img src="docs/logo.png" width="112" alt="FixError">

# FixError

VPN-клиент для подписок Remnawave на ядре Prizrak-Core. Исходники приложения.

[English](README.en.md) · [Документация](https://fixerror-app.gitbook.io/docs) · [Ядро](https://github.com/3APA3A-3AHO3A/FixError-core)

<br>

<a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/latest"><img alt="Скачать для Android" src="https://img.shields.io/badge/Android-скачать%20APK-0FB37A?style=for-the-badge&logo=android&logoColor=white"></a>
&nbsp;
<a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/windows-test"><img alt="Windows: тестовая сборка" src="https://img.shields.io/badge/Windows-тестовая%20сборка-0FB37A?style=for-the-badge"></a>

<br><br>

<img src="docs/screens/home-dark.png" width="30%" alt="Главный экран">
&nbsp;
<img src="docs/screens/servers-dark.png" width="30%" alt="Выбор сервера">
&nbsp;
<img src="docs/screens/settings-dark.png" width="30%" alt="Настройки">

</div>

## Возможности

- **Одна кнопка:** ссылка на подписку, «Подключить», выбор сервера. Протоколы настраивать не нужно.
- **Подписка как у провайдера:** название, логотип, трафик, срок, объявления и кнопки поддержки из заголовков подписки.
- **Современное ядро** [Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core): VLESS REALITY, XHTTP, Hysteria2.
- **Серверы с пингом,** раздельный туннель, плитка в шторке, светлая и тёмная тема.
- **Windows:** весь компьютер через TUN или системный прокси, трей, автозапуск, автообновление.

## Провайдерам

Приложение представляется панели как `mihomo/<ядро> FixError/<версия> (<ОС>)`, поэтому стандартное правило Remnawave для mihomo подходит без изменений. Устройства считаются по `x-hwid`. Все заголовки подписки описаны в [документации](https://fixerror-app.gitbook.io/docs/provaideram/headers).

## Приватность

Приложение обращается только к вашему провайдеру. Аналитики, рекламы и своих серверов нет. Ядро управляется только через локальный сокет в папке приложения, порта на `127.0.0.1` нет.

## Лицензия

Код приложения закрыт, все права защищены ([LICENSE](LICENSE)). Ядро распространяется отдельно под GPL-3.0, исходники в [FixError-core](https://github.com/3APA3A-3AHO3A/FixError-core).

Карта на странице «Сеть»: контуры стран — [Natural Earth](https://www.naturalearthdata.com) (общественное достояние), страны по IP — IP Geolocation by [DB-IP](https://db-ip.com) (CC BY 4.0), база скачивается с ветки `geoip` в FixError-releases.

<details>
<summary>Сборка</summary>

```bash
tool/fetch-core.sh                      # ядро из релиза FixError-core (tool/core.env)
flutter build apk --release --split-per-abi
```

</details>
