<p align="center">
  <img src="docs/banner.en.svg" alt="FixError — VPN client for Remnawave subscriptions, mihomo core" width="100%">
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test"><img alt="release" src="https://img.shields.io/github/v/release/3APA3A-3AHO3A/FixError-releases?include_prereleases&label=release&color=1f6feb"></a>
  <a href="https://github.com/3APA3A-3AHO3A/FixError-APP/actions/workflows/app.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/3APA3A-3AHO3A/FixError-APP/app.yml?branch=main&label=CI"></a>
  <img alt="platforms" src="https://img.shields.io/badge/platforms-Android%20%C2%B7%20Windows%20(soon)-3fb950">
  <a href="https://github.com/remnawave"><img alt="Remnawave" src="https://img.shields.io/badge/Remnawave-3.x-0e8a9e"></a>
  <a href="https://github.com/3APA3A-3AHO3A/FixError-core"><img alt="core" src="https://img.shields.io/badge/core-Prizrak--Core%20(mihomo)-8957e5"></a>
  <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-all%20rights%20reserved-6e7681"></a>
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test">⬇️ Download</a> &nbsp;·&nbsp; <a href="#features">✨ Features</a> &nbsp;·&nbsp; <a href="#for-providers">🧭 For providers</a> &nbsp;·&nbsp; <a href="#privacy">🙈 Privacy</a> &nbsp;·&nbsp; <a href="https://fixerror-2.gitbook.io/fixerror-docs/">📖 Docs</a> &nbsp;·&nbsp; <a href="README.md">🇷🇺 Русский</a>
</p>

**FixError** is a VPN client for subscriptions from [Remnawave](https://github.com/remnawave) panels and any other panel that serves a mihomo config. Paste the link, tap “Connect”, done. Name, traffic, expiry and announcements come from your provider.

> [!TIP]
> **Quick start.** Download an APK from the [test build](https://github.com/3APA3A-3AHO3A/FixError-releases/releases/tag/android-test) (`arm64` fits almost every phone), install it, paste your subscription link and tap “Connect”.

> [!IMPORTANT]
> **Early version.** This is a prototype for Android 7 and newer. Windows, quick settings tile, split tunnelling and provider notifications are in progress.

## How it looks

<p align="center">
  <img src="docs/demo.en.svg" alt="Subscription with name, traffic and expiry, a Disconnect button, connected status" width="100%">
</p>

## Features

- **One button.** Subscription link, “Connect”, pick a server. No manual protocol setup.
- **Modern core.** [Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core), a mihomo fork: VLESS REALITY, XHTTP, Hysteria2 and fresh browser TLS fingerprints.
- **Your provider’s subscription.** Name, traffic, expiry, announcements and support come from standard subscription headers.
- **Any provider.** Works with the standard Remnawave response rules; no app-specific rules needed.
- **Nothing extra leaves the device.** The app talks only to your provider.
- **Coming:** Windows, tile and widget, split tunnelling, expiry and traffic notifications, Android TV.

## For providers

FixError identifies itself as `mihomo/<core version> FixError/<version> (<OS>)`. The standard Remnawave rule for mihomo clients recognises it, and `FixError/` lets you single the client out in its own rule if you wish. If the panel still returns something other than mihomo, the app retries the subscription URL with `/mihomo` appended.

The app sends `x-hwid`, so the panel's device limit works as usual.

## Privacy

- The app connects only to your provider: the subscription and its servers. The app has no servers of its own.
- No analytics, ads or data collection.
- The core is controlled only from this device (`127.0.0.1`, with a random key).

## Core and license

The app's code is closed, all rights reserved (see [LICENSE](LICENSE)). The core is a separate GPL-3.0 program; its source, our patches and builds live in [FixError-core](https://github.com/3APA3A-3AHO3A/FixError-core).
