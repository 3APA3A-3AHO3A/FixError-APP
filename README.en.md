<div align="center">

<img src="docs/logo.png" width="112" alt="FixError">

# FixError

A VPN client for Remnawave subscriptions on the Prizrak-Core core. App source.

[Русский](README.md) · [Docs](https://fixerror-app.gitbook.io/docs/en) · [Core](https://github.com/3APA3A-3AHO3A/FixError-core)

<br>

<a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test"><img alt="Download for Android" src="https://img.shields.io/badge/Android-download%20APK-0FB37A?style=for-the-badge&logo=android&logoColor=white"></a>
&nbsp;
<a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/windows-test"><img alt="Windows: test build" src="https://img.shields.io/badge/Windows-test%20build-0FB37A?style=for-the-badge"></a>

<br><br>

<img src="docs/screens/home-dark.png" width="30%" alt="Home">
&nbsp;
<img src="docs/screens/servers-dark.png" width="30%" alt="Servers">
&nbsp;
<img src="docs/screens/settings-dark.png" width="30%" alt="Settings">

</div>

## Features

- **One button:** a subscription link, Connect, pick a server. No protocol setup.
- **Your provider's look:** name, logo, traffic, expiry, announcements and support buttons from the subscription headers.
- **Modern core** [Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core): VLESS REALITY, XHTTP, Hysteria2.
- **Servers with ping,** split tunneling, a quick settings tile, light and dark themes.
- **Windows:** the whole PC via TUN or the system proxy, tray, autostart, self-update.

## For providers

The app identifies itself as `mihomo/<core> FixError/<version> (<OS>)`, so the standard Remnawave rule for mihomo works unchanged. Devices are counted by `x-hwid`. All subscription headers are listed in the [docs](https://fixerror-app.gitbook.io/docs/en/for-providers/headers).

## Privacy

The app talks only to your provider. No analytics, no ads, no servers of our own. The core is controlled only through a local socket in the app's folder; there is no port on `127.0.0.1`.

## License

The app code is closed, all rights reserved ([LICENSE](LICENSE)). The core is distributed separately under GPL-3.0, source in [FixError-core](https://github.com/3APA3A-3AHO3A/FixError-core).

<details>
<summary>Build</summary>

```bash
tool/fetch-core.sh                      # core from a FixError-core release (tool/core.env)
flutter build apk --release --split-per-abi
```

</details>
