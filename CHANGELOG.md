# Changelog

## 4.8.0 — 2026-12-27

First release of **Weather Widget Enhanced**.

### Added
- **Automatic current location from several sources**: saved Wi-Fi locations,
  GeoClue (GPS / modem / Wi-Fi), Wi-Fi positioning (beaconDB or Google with your
  own key) and a 4-provider IP consensus. The most accurate answer wins.
- Place names always match the coordinates (reverse geocoding via
  Nominatim → Photon → BigDataCloud, neighbourhood or town level by accuracy).
- Popup header showing where the location came from, its accuracy and age,
  with re-detect, **Not here? / Set location…** and place navigation.
- **Where are you?** picker: search a place and remember it for the Wi-Fi
  networks around you; report of what every location source answered.
- Settings: *Automatic location* section with live detection report, source
  toggles, Wi-Fi service URL, Google API key, re-check interval and saved
  Wi-Fi locations.
- Helpful states instead of a blank widget: locating, no location, loading,
  download error with retry, first-run setup.
- First run starts with an automatic *Current location* place.
- Persistent forecast cache — the last forecast shows instantly after login.
- Location and weather refresh after resume from suspend.
- Test suite: Node unit tests, QML UI tests, end-to-end smoke test; CI.

### Fixed
- Current location stuck on an old name: only coordinates were updated, so
  the label stayed wrong while the forecast moved elsewhere.
- Download failures never reached the widget (a nested function shadowed the
  failure callback), leaving it "loading" until a 15 s watchdog fired and then
  blanking the forecast.
- HTTP error responses (e.g. 429/500 with a JSON body) were parsed as weather
  data; invalid JSON/XML answers never reported a failure.
- Switching places during a download could show the previous place's weather
  under the new name.
- The cache never persisted (it relied on a C++ plugin that no longer exists)
  and could restore stale place names.
- Places without a known timezone, or an empty/corrupt places list, crashed
  the widget.
- Changing the update interval had no effect until Plasma restarted.
- Settings search: quick typing could leave the *Online* button disabled
  forever; local search answered "no matches" while still loading.
- Timezones matched by substring (e.g. partial names picked the wrong zone);
  the settings page re-ordered the shared timezone table in place.
- "-0°" shown for temperatures just below zero; wind direction 360° showed the
  "unknown" glyph and sectors were offset by 22.5°.
- Next-days forecast alignment parsed UTC timestamps as local time.
- Settings: credits overlapped content; font size warning in the places table;
  edit button crashed on the automatic place.

### Changed
- Display name is now **Weather Widget Enhanced** (plugin id unchanged:
  `weather.widget.plus.enhanced`), so it can be listed separately from the
  original Weather Widget Plus.

For the history of the original widget see
[tully-t/weather-widget-plus](https://github.com/tully-t/weather-widget-plus).
