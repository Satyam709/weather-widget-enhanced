<div align="center">

# Weather Widget Enhanced

**Weather for KDE Plasma 6 that actually knows where you are.**<br>
A detailed meteogram, a 7-day forecast and a *current location* that follows you —
from your Wi-Fi, GPS or IP, accurate down to your street.

[![Plasma 6](https://img.shields.io/badge/KDE%20Plasma-6-1d99f3?logo=kde&logoColor=white)](https://kde.org/plasma-desktop/)
[![Latest release](https://img.shields.io/github/v/release/Satyam709/weather-widget-enhanced?color=7c5cff)](https://github.com/Satyam709/weather-widget-enhanced/releases/latest)
[![Tests](https://github.com/Satyam709/weather-widget-enhanced/actions/workflows/tests.yml/badge.svg)](https://github.com/Satyam709/weather-widget-enhanced/actions/workflows/tests.yml)
[![License: GPL v2+](https://img.shields.io/badge/license-GPL--2.0%2B-blue)](LICENSE.md)
[![No account needed](https://img.shields.io/badge/API%20key-not%20required-2ea44f)](#privacy)

[**Install**](#install-in-30-seconds) · [Features](#features) · [Screenshots](#screenshots) · [Location setup](docs/LOCATION.md) · [FAQ](#faq)

<img src="docs/screenshots/hero.png" alt="Weather Widget Enhanced: meteogram popup showing the automatically detected location 'Kreuzberg, Berlin – Wi-Fi ±20 m'" width="900">

</div>

## Why this one?

- 📍 **Your location, automatically — and right.** Combines saved Wi-Fi networks, GPS, Wi-Fi positioning and IP geolocation, picks the most accurate answer, and *tells you* how it knows ("Wi-Fi · ±20 m"). Wrong? One click fixes it for good.
- 📈 **The whole day at a glance.** Hour-by-hour meteogram with temperature, precipitation, pressure, wind and weather icons — plus a 7-day forecast.
- 🆓 **Free, no sign-up.** Uses [Open-Meteo](https://open-meteo.com) by default — no API key, no account. met.no and OpenWeather are available too.
- 🧘 **Robust.** Shows the last forecast instantly after login, survives network hiccups and suspend/resume, and explains problems instead of going blank.
- 🎨 **Fits any panel.** Panel, desktop or system tray; pixel-exact sizes, fonts, margins and layouts; follows your Plasma theme.

## Install in 30 seconds

**1. Download and install** (Plasma 6):

```sh
curl -LO https://github.com/Satyam709/weather-widget-enhanced/releases/latest/download/weather-widget-enhanced.plasmoid
kpackagetool6 -t Plasma/Applet -i weather-widget-enhanced.plasmoid   # use -u to upgrade
```

<details>
<summary>No terminal? Install from the file manager / widget explorer</summary>

Download [`weather-widget-enhanced.plasmoid`](https://github.com/Satyam709/weather-widget-enhanced/releases/latest/download/weather-widget-enhanced.plasmoid), then right-click your panel → **Add or Manage Widgets…** → **Get New…** → **Install Widget From Local File…** and pick the file.
</details>

<details>
<summary>From source</summary>

```sh
git clone https://github.com/Satyam709/weather-widget-enhanced
cd weather-widget-enhanced
scripts/install.sh          # installs for your user and reloads Plasma
```
</details>

**2. Add it:** right-click the panel → **Add or Manage Widgets…** → search **“Weather Widget Enhanced”** → drag it to your panel or desktop.

**3. That's it.** It detects your location and shows your weather. Add more places in its settings.

> Coming from *Weather Widget Plus*? This edition installs side by side under its own ID (`weather.widget.plus.enhanced`), so you can try it without losing your old setup.

## Features

### Automatic “current location”

| Source | Typical accuracy | How |
| --- | --- | --- |
| **Saved Wi-Fi locations** | exact | Places you confirmed for the Wi-Fi networks around you. Matched on your machine — no internet request. |
| **GPS / system location** | metres – km | GeoClue (GPS, mobile modem, Wi-Fi) when available. |
| **Wi-Fi positioning** | 10 – 500 m | Nearby access points looked up via [beaconDB](https://beacondb.net) (free) or — with your own key — Google's database, the one Chrome and Google Maps use. |
| **IP address** | 25 km – hundreds of km | Consensus of four providers; disagreement is detected and shown as *approximate*. |

- The place **name always matches the position** (neighbourhood level for precise fixes, town level for approximate ones).
- The popup shows **where the location came from, its accuracy and age**, and a **“How your location was determined”** report per source.
- **Not here?** Search your town and keep *Remember for this Wi-Fi network* — from then on it is recognised instantly whenever those networks are nearby.
- Re-checks every 15 minutes (configurable) and after resume — essentially free when you haven't moved.
- Full details: [docs/LOCATION.md](docs/LOCATION.md).

### Forecast & display

- Meteogram with temperature curve, precipitation bars, pressure, wind direction and speed; adjustable length (Open-Meteo), size and fonts.
- 7-day forecast in 6-hour periods; multiple places with quick previous/next switching.
- Providers: **Open-Meteo** (recommended, no key), **met.no**, **OpenWeather**.
- Units: °C/°F/K, hPa/inHg/mmHg, m/s, km/h, mph, mm/in; local, UTC or the place's own time zone.
- Panel, desktop and **system tray** modes; icon/text layouts, exact sizes, margins, drop shadow.
- Offline-friendly cache, clear error states with one-click retry, 20+ translations.

## Screenshots

<table>
<tr>
<td width="50%"><img src="docs/screenshots/location-picker.png" alt="'Where are you?' search with 'Remember for this Wi-Fi network'"><br><sub><b>Not here?</b> Search once, remember it for your Wi-Fi.</sub></td>
<td width="50%"><img src="docs/screenshots/location-report.png" alt="Report of how the location was determined"><br><sub><b>Transparent:</b> what every location source said.</sub></td>
</tr>
</table>

<img src="docs/screenshots/states.png" alt="Locating, error and empty states"><br>
<sub>Helpful states instead of a blank widget: locating, offline with retry, and first-run setup.</sub>

<details>
<summary>Settings and classic layouts</summary>

<img src="docs/screenshots/settings.png" alt="Location settings: sources, Google API key, saved Wi-Fi locations" width="700">

![Panel layouts](preview/collage-3.png)
![Panel popups](preview/popups-2.png)
![Configuration pages](preview/config-8.png)
</details>

## Privacy

On first run the widget detects your location so it can show your weather. Here is everything it sends, and where:

| What | Sent to | When |
| --- | --- | --- |
| Coordinates of your places | Your weather provider (Open-Meteo by default) | Every forecast refresh |
| Nearby Wi-Fi access point IDs (BSSIDs) | beaconDB, or Google if you set a key | Only when the visible networks change; never for networks ending in `_nomap` |
| Your IP address (implicitly) | ip-api.com, ipwho.is, ipinfo.io, freeipapi.com | Location refresh, if *IP address* is enabled |
| Coordinates | OpenStreetMap Nominatim / Photon / BigDataCloud | To name a new position (cached) |

Every source can be switched off in **Settings → Location**. Saved Wi-Fi locations never leave your machine.

## FAQ

<details>
<summary><b>The location is wrong / only approximate.</b></summary>

That happens when only your IP address is available — mobile and many home ISPs are geolocated tens or hundreds of km away. Click **Not here?** next to the place name, search your town and keep *Remember for this Wi-Fi network*. For automatic street-level accuracy everywhere, add a free Google Geolocation API key — see [docs/LOCATION.md](docs/LOCATION.md#google-level-accuracy).
</details>

<details>
<summary><b>Do I need an API key?</b></summary>

No. Weather comes from Open-Meteo without a key. A Google key is optional and only improves Wi-Fi positioning (free up to 10,000 lookups/month; the widget typically uses a few per day).
</details>

<details>
<summary><b>“Type OpenWeatherMap unavailable” / “module QtQml.XmlListModel is not installed”.</b></summary>

Install the XmlListModel QML module — Debian/Ubuntu: `sudo apt install qml6-module-qtqml-xmllistmodel`, Arch: `sudo pacman -S qt6-declarative`, Fedora: `sudo dnf install qt6-qtdeclarative` — then log out and back in.
</details>

<details>
<summary><b>The widget doesn't appear in the system tray / ignores location changes there.</b></summary>

Plasma only picks up new tray entries after a restart: log out and back in, or run `systemctl --user restart plasma-plasmashell`.
</details>

<details>
<summary><b>How do I uninstall?</b></summary>

`kpackagetool6 -t Plasma/Applet -r weather.widget.plus.enhanced`
</details>

## Contributing

Bug reports, ideas and translations are very welcome — [open an issue](https://github.com/Satyam709/weather-widget-enhanced/issues). Developers: see [CONTRIBUTING.md](CONTRIBUTING.md) (setup, tests, screenshots) and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (how it works). Translators: [translations/ReadMe.md](translations/ReadMe.md).

## Credits

Weather Widget Enhanced is a fork of [Weather Widget Plus](https://github.com/tully-t/weather-widget-plus) by Tully Turk and Kate Buckley, itself based on [weather-widget-2](https://store.kde.org/p/1683743/) and Martin Kotelnik's [plasma-applet-weather-widget](https://store.kde.org/p/998917). Weather icons by [Erik Flowers](https://erikflowers.github.io/weather-icons/). Forecast data: [Open-Meteo](https://open-meteo.com), [MET Norway](https://api.met.no), [OpenWeather](https://openweathermap.org). Location: [beaconDB](https://beacondb.net), [GeoClue](https://gitlab.freedesktop.org/geoclue/geoclue), [OpenStreetMap](https://www.openstreetmap.org/copyright).

Licensed under the [GNU GPL v2 or later](LICENSE.md).
