# Architecture

Weather Widget Enhanced is a pure-QML Plasma 6 applet (no compiled code). This
document explains how the pieces fit together, so you can find your way around
before changing anything.

```
weather.widget.plus/              ← the installable package (metadata + contents/)
├── metadata.json                 ← id weather.widget.plus.enhanced, name, version
└── contents/
    ├── config/main.xml           ← every setting (KConfig XT schema)
    ├── config/config.qml         ← settings pages
    ├── code/*.js                 ← pure logic, unit-tested with Node
    └── ui/*.qml                  ← QML components
```

## Big picture

```mermaid
flowchart LR
    subgraph Plasma["plasmashell"]
        main["main.qml<br/>(PlasmoidItem: state, timers, cache)"]
        cr["CompactRepresentation*<br/>panel icon + temperature"]
        fr["FullRepresentation*<br/>popup"]
        loc["LocationService.qml"]
        prov["providers/<br/>OpenMeteo · MetNo · OpenWeatherMap"]
        cache["WeatherCache.qml<br/>~/.cache/…/cache.ini"]
    end
    main --> cr & fr
    main -- "detect()" --> loc
    loc -- "finished(fix, report)" --> main
    main -- "loadDataFromInternet()" --> prov
    prov -- "fills models, then success/failure callback" --> main
    main <--> cache
    fr --> hdr["LocationHeader"] & picker["LocationPicker"] & ph["StatusPlaceholder"] & mg["Meteogram"]
```

`main.qml` owns all state. Representations only *read* it (`main.currentPlace`,
`main.locationFix`, `meteogramModel`, …) and call a small set of actions
(`setNextPlace`, `redetectLocation`, `setManualLocation`, `retryNow`,
`addCurrentLocationPlace`). Child components reach `main`, its models and
helpers through the QML context chain, which is why components can be tested
by providing a mock object with the id `main` (see `tests/qml`).

## Places

The `places` setting is a JSON array:

```json
[{"providerId": "om", "placeIdentifier": "latitude=52.4986&longitude=13.403&altitude=40",
  "placeAlias": "Kreuzberg, Berlin", "timezoneID": 133, "isCurrentLocation": true}]
```

| Field | Meaning |
| --- | --- |
| `providerId` | `om` (Open-Meteo), `metno`, `owm` |
| `placeIdentifier` | provider-specific query: `latitude=…&longitude=…` (om), `lat=…&lon=…` (metno), city id (owm). Built by `LocationEngine.makePlaceIdentifier`. |
| `timezoneID` | index/id into `code/timezoneData.js` (ids equal indices; a test enforces it) |
| `isCurrentLocation` | the automatic place — its identifier, alias and timezone are rewritten by the widget |

`ConfigUtils.parsePlaces` normalises this and never throws, so a corrupt value
cannot blank the widget. The first-run default is one automatic place.

## Loading weather

```mermaid
sequenceDiagram
    participant M as main.qml
    participant C as cache
    participant P as provider
    M->>M: setNextPlace() → loadPlace(place)
    M->>M: abortLoading() (cancel in-flight XHRs, bump loadGeneration)
    M->>C: loadFromCache()
    alt cached
        C-->>M: models restored (config values win over cached ones)
    else not cached
        M->>P: loadDataFromInternet(success, failure)
    end
    P->>P: DataLoader.fetchJsonFromInternet (status / JSON checks)
    P-->>M: success → dataLoadedFromInternet → saveToCache
    P-->>M: failure(message) → reloadDataFailureCallback → retry with back-off
```

- **Generations:** callbacks are wrapped with the `loadGeneration` that started
  them, so a late answer for a previous place is ignored.
- **Failures** keep the last forecast on screen, show the reason in the footer
  (or `StatusPlaceholder` if there is nothing to show) and retry after
  30 s × attempts (max 5 min).
- **Watchdog:** the 10 s main timer aborts downloads that exceed 15 s, triggers
  scheduled reloads, and detects suspend/resume (a >2 min gap between ticks)
  to refresh weather and location once the network is back.
- **Cache:** per place (key = md5 of the identifier), the 12 most recent places,
  persisted through QtCore `Settings` in
  `~/.cache/weather.widget.plus.enhanced/cache.ini`.

## Automatic location

`LocationService.qml` orchestrates; `code/location-engine.js` holds all
decisions (parsing, ranking, naming) as pure functions.

```mermaid
flowchart TD
    A["detect()"] --> S["Wi-Fi scan<br/>nmcli via executable data engine"]
    S --> K{"matches a saved<br/>Wi-Fi location?"}
    K -- yes --> F["finish (no network requests)"]
    K -- no --> R{"same networks as last<br/>precise fix (< 6 h)?"}
    R -- yes --> F
    R -- no --> P["in parallel"]
    P --> G["GeoClue<br/>(GeoClueSource.qml via Loader)"]
    P --> W["Wi-Fi lookup<br/>Google (if key) → beaconDB / custom"]
    P --> I["IP: 4 providers → consensus"]
    G & W & I --> B["chooseBestFix()"]
    B --> N["reverse geocode<br/>Nominatim → Photon → BigDataCloud"]
    N --> F
    F --> M["main.onLocationDetected()<br/>shouldReplaceFix() → applyFixToPlace()"]
```

Key rules (all in `location-engine.js`, all unit-tested):

| Function | Rule |
| --- | --- |
| `chooseBestFix` | saved/manual > any fix ≤ 5 km (most accurate first) > coarse fixes by accuracy |
| `shouldReplaceFix` | follow real moves and accuracy gains; ignore jitter. Two coarse fixes must differ by > 150 km (IP services often disagree by 100+ km for the same connection) |
| `combineIpResults` | largest group of answers within 100 km; accuracy ≥ 25 km; flags disagreement |
| `matchKnownLocation` | BSSID matches (connected AP weighs more), SSID-only as a weak fallback |
| `rememberKnownLocation` | merge within 300 m; networks seen at a new place move there; max 12 BSSIDs / 50 places |
| `parseNominatimReverse` | neighbourhood + town for precise fixes, town/district for coarse ones |
| `buildGoogleGeolocateRequest` | strict field set Google accepts (channel instead of frequency) |

`GeoClueSource.qml` is loaded through a `Loader` so a system without
QtPositioning only loses that one source. It listens up to 6 s for improving
fixes and is destroyed afterwards (GeoClue is not kept running).

`main.qml` writes the result into the automatic place (identifier **and**
alias **and** timezone together), stores it as `lastLocationFix` for instant
start-up, and re-detects every `locationRefreshMin` minutes. A user-chosen
location is either saved for the visible networks (`source: "known"`) or
pinned (`source: "manual"`, `pinned: true`) until “Detect location again”.

## Settings (main.xml, group *Location*)

| Key | Default | Purpose |
| --- | --- | --- |
| `places`, `placeIndex` | one automatic place, 0 | places and the one on screen |
| `reloadIntervalMin` | 30 | forecast refresh (applied immediately when changed) |
| `locationUseGeoclue` / `locationUseWifi` / `locationUseIp` | true | enabled sources |
| `locationWifiServiceUrl` | empty = beaconDB | any Ichnaea-compatible geolocate endpoint |
| `locationGoogleApiKey` | empty | optional Google Geolocation API key |
| `locationRefreshMin` | 15 | location re-check interval (0 = start-up / on demand) |
| `knownLocations` | `[]` | saved Wi-Fi locations |
| `lastLocationFix` | empty | last fix, for instant start-up |

## UI components

| Component | Role |
| --- | --- |
| `LocationHeader.qml` | place name + timezone, “Wi-Fi · ±20 m · 5 min ago”, re-detect, **Set location… / Not here?**, place navigation |
| `LocationPicker.qml` | overlay: search (Open-Meteo geocoding), *remember for this Wi-Fi*, per-source report |
| `StatusPlaceholder.qml` | replaces an empty meteogram: no places, locating, no location, loading, error + actions |
| `config/ConfigLocation.qml` | places table, *Automatic location* section with live detection report, sources, Google key, saved networks |

## Testing

| Layer | Tool | Where |
| --- | --- | --- |
| Pure logic (`code/*.js`) | `node --test` with real API responses as fixtures | `tests/unit`, `tests/fixtures` |
| QML components | `qmltestrunner` (offscreen) with a mocked `main` | `tests/qml` |
| Whole widget | `plasmawindowed` in an invisible nested KWin session | `tests/e2e/smoke.sh` |
| Live sources | prints what every location source answers | `tests/manual/detect-location.sh` |

`tests/helpers/load-qml-js.js` strips `.pragma`/`.import` lines and evaluates a
QML JavaScript file in a Node `vm` context; `tests/helpers/fake-xhr.js` stands
in for `XMLHttpRequest` (and serves the bundled CSV databases).

## Extending

- **New location source:** add parsing/ranking to `location-engine.js` (+ tests),
  a `start…()` step in `LocationService.qml` using `begin()/end()` and
  `setReport()`, a priority in `SOURCE_PRIORITY`, and a toggle in `main.xml` /
  `ConfigLocation.qml`.
- **New weather provider:** implement `loadDataFromInternet(success, failure, place)`,
  `getCreditLabel`, `getCreditLink` like `providers/OpenMeteo.qml`, fill
  `currentWeatherModel`, `nextDaysModel` and `meteogramModel`, and register it in
  `main.setCurrentProviderAccordingId`.
