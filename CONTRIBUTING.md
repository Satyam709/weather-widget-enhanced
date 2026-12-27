# Contributing

Thanks for helping! Bug reports, feature ideas, translations and pull requests
are all welcome.

## Reporting bugs

Open an [issue](https://github.com/Satyam709/weather-widget-enhanced/issues) with:

- your Plasma and distribution version,
- what you expected and what happened,
- for location problems, the output of `tests/manual/detect-location.sh`
  (**remove coordinates or network names you don't want to share**),
- optionally, logs: enable *Debug* logging, then
  `journalctl --user -u plasma-plasmashell -f | grep weatherWidget`.

## Development setup

Requirements: Plasma 6, `kpackagetool6`, `plasmawindowed`, Node ≥ 22 (unit
tests). For UI/e2e tests and screenshots also `qmltestrunner` (Qt 6),
`kwin_wayland`, `spectacle` and Python 3 with Pillow.

```sh
git clone https://github.com/Satyam709/weather-widget-enhanced
cd weather-widget-enhanced

scripts/install.sh --dev                       # side-by-side copy: weather.widget.plus.enhanced.dev
plasmawindowed weather.widget.plus.enhanced.dev   # run it in a window, logs on stderr

scripts/install.sh                             # install for real and restart plasmashell
```

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first — it maps the code.

## Tests

```sh
tests/run-all.sh          # unit tests (Node) + QML UI tests (offscreen)
tests/run-all.sh --e2e    # + end-to-end smoke test in an invisible nested KWin session
```

- Put logic in `contents/code/*.js` as pure functions (`.pragma library`, no
  QML objects) and cover it in `tests/unit`. Use real API responses as fixtures
  in `tests/fixtures` — **scrub personal data** (IP addresses, your home
  location, network names) before committing.
- UI behaviour goes in `tests/qml/tst_*.qml` with a mocked `main`.
- Every bug fix should come with a test that fails without it.

CI (GitHub Actions) runs the unit tests and builds the package on every push.

## Screenshots

```sh
scripts/screenshots.sh    # regenerates docs/screenshots/*.png from demo data
```

Scenes live in `docs/screenshots/scenes`; they use the real components with
demo data, so screenshots never contain real locations, Wi-Fi names or keys.

## Translations

See [translations/ReadMe.md](translations/ReadMe.md). New strings use `i18n()`
in QML; untranslated strings fall back to English.

## Releasing

1. Bump `KPlugin.Version` in `weather.widget.plus/metadata.json` (and
   `X-KDE-PluginInfo-Version` in `metadata.desktop`), update `CHANGELOG.md`.
2. `tests/run-all.sh --e2e`
3. `scripts/package.sh` → `dist/weather-widget-enhanced-<version>.plasmoid`
4. Tag `v<version>`, create a GitHub release and attach both files from `dist/`
   (the un-versioned one keeps `releases/latest/download/…` links working).
5. Upload the same file to the KDE Store listing.
