# Automatic location

The **Current location** place follows you. This page explains where the
position comes from, how accurate each source is, and how to get street-level
accuracy.

<img src="screenshots/location-report.png" alt="How your location was determined" width="700">

## How it works

Every 15 minutes (configurable), after waking from sleep, and when you press
**Detect location again**, the widget:

1. **Scans Wi-Fi** (`nmcli`, NetworkManager). If the networks around you match a
   location you saved, that's the answer — instantly, with no internet request.
2. **Reuses** the previous precise position if the visible networks haven't
   changed (so a stationary laptop makes no lookups at all).
3. Otherwise asks, in parallel:
   - the **system location service** (GeoClue: GPS, mobile modem, Wi-Fi),
   - a **Wi-Fi positioning** service with the nearby access points,
   - four **IP geolocation** providers.
4. Picks the most accurate answer and names it via OpenStreetMap.

The popup header always shows the result's source, accuracy and age, e.g.
**Wi-Fi · ±20 m · 2 min ago** or **Approximate (IP address) · ±45 km**.

## Accuracy by source

| Source | Accuracy | Notes |
| --- | --- | --- |
| Saved Wi-Fi location | exact | You confirmed it once; recognised by the networks' hardware IDs (BSSIDs). |
| GPS (via GeoClue) | ~10 m | Only on machines with a GPS / WWAN modem. |
| Wi-Fi via Google | 10 – 50 m | Needs your own API key — see below. Same database as Chrome / Google Maps. |
| Wi-Fi via beaconDB | 10 – 500 m | Free and community run, but coverage varies a lot by region. |
| GeoClue (no GPS) | 1 – 25 km | Often falls back to IP geolocation. |
| IP address | 25 km – 500 km | Mobile and carrier-grade-NAT connections are frequently geolocated to a distant city. |

## If the location is wrong

Click **Not here?** (or the pin icon) next to the place name, search your town
or neighbourhood, and keep **Remember for this Wi-Fi network** checked.

<img src="screenshots/location-picker.png" alt="Search and remember for this Wi-Fi" width="700">

- **With Wi-Fi:** the place is saved for the networks around you and picked
  automatically whenever they are in range (home, office, family…). Manage
  saved places in **Settings → Location → Saved Wi-Fi locations**.
- **Without Wi-Fi:** the location stays fixed until you press
  **Detect location again**.

## Google-level accuracy

Public Wi-Fi databases often don't know home routers — especially ones using
virtual/private MAC addresses (common with ISP-provided routers and phone
hotspots). Google's database knows almost all of them. The widget can use it
with **your own** API key:

**With the Google Cloud console**

1. Open the [Geolocation API page](https://console.cloud.google.com/apis/library/geolocation.googleapis.com)
   and click **Enable** (pick or create a project; billing must be enabled).
2. Go to **APIs & Services → Credentials → Create credentials → API key**.
3. Edit the key → **API restrictions → Restrict key → Geolocation API** → Save.
4. Paste it in **Settings → Location → Google API key** and press **Detect now**.

**With `gcloud`**

```sh
gcloud services enable geolocation.googleapis.com apikeys.googleapis.com
gcloud services api-keys create --display-name=weather-widget \
    --api-target=service=geolocation.googleapis.com \
    --format='value(response.keyString)'
```

**Cost:** the Geolocation API is free up to 10,000 requests per month. The
widget only looks up when the visible networks change — typically a handful
of requests per day — so normal use stays far inside the free tier.

The key is stored in your Plasma configuration
(`~/.config/plasma-org.kde.plasma.desktop-appletsrc`). Restricting it to the
Geolocation API means it is useless for anything else if it ever leaks.

## Help improve free coverage

beaconDB is built from contributions. If your area is missing, map it with
[NeoStation](https://github.com/mjaakko/NeoStation) (Android) and upload to
beaconDB — afterwards everyone nearby gets precise positions without a key.

## Privacy

| Source | What leaves your machine |
| --- | --- |
| Saved Wi-Fi locations | nothing |
| GeoClue | handled by the system service (its own configuration applies) |
| Wi-Fi lookup | hardware IDs and signal strength of nearby access points (never for SSIDs ending in `_nomap`) |
| IP geolocation | your IP address (implicitly, by making the request) |
| Naming the place | the coordinates, to OpenStreetMap Nominatim / Photon / BigDataCloud (cached) |

Each source can be turned off in **Settings → Location → Sources**.

## Troubleshooting

Run the diagnostics from a source checkout — it prints what every source answered:

```sh
tests/manual/detect-location.sh            # add --google-key KEY to test a key
```

| Symptom | Fix |
| --- | --- |
| *Wi-Fi scan: nmcli not found* | NetworkManager isn't used; Wi-Fi sources are skipped. IP and GeoClue still work. |
| *System location service: not available* | Install/enable `geoclue` and the Qt Positioning QML module (`qt6-positioning`). |
| *The service does not know these networks* | Use **Not here?** once, or add a Google key. |
| *The API key is not valid / API not enabled / billing* | Re-check the steps above; the message names the exact problem. |
| Name flips between nearby towns | Expected only for IP-level fixes; the widget ignores jumps under 150 km between coarse fixes. Save your location to stop it entirely. |
