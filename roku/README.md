# Liftoff TV for Roku

Native BrightScript + SceneGraph channel for Liftoff TV. Target hardware is Roku Streaming Stick Plus (model 3830R) on Roku OS 16.0 with `ui_resolutions=fhd`.

Liftoff TV is unofficial and is not affiliated with, endorsed by, or sponsored by SpaceX or NASA. Stream pills use **SpaceX** and **NASA+**, matching the Apple TV Home switcher. The channel brand remains Liftoff TV. Playback stays inside the channel on the native `Video` node and accepts only direct `https` `.m3u8` URLs.

## Layout

```
roku/
  manifest
  source/           BrightScript entry point and shared parsers
  components/       SceneGraph screens and Task nodes
  images/           Runtime icons, splash, brand mark, Pad 2 backdrop
  store-assets/     Channel Store poster (excluded from the sideload zip)
  scripts/          Asset generation, packaging, verification
  tests/            Parser, manifest, and ZIP checks
```

The sideloadable ZIP contains `manifest`, `source/`, `components/`, and `images/` at the archive root.

## Feeds

- Stream catalog: `https://padwatch-catalog.alexbeard903.workers.dev/streams.json` (60s cache, 75s refresh)
- NASA+ events: `https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json`
- Launch Library 2: `https://ll.thespacedevs.com/2.3.0/launches/upcoming/?mode=detailed&limit=25&lsp__id=121` (7-minute cache, 429 backoff)
- NWS observations and alerts for the active launch site (`User-Agent: LiftoffTV-Roku/1.0`)
- Open-Meteo upper winds at 1000 / 850 / 700 / 500 hPa for the active launch site
- Beach and road: `https://starbase.texas.gov/beach-road-access` (Starbase only)
- FAA TFRs: `https://tfr.faa.gov/tfrapi/getTfrList`, filtered to the active launch site

The Home conditions header is **Launch Weather Conditions** and follows the next launch to Starbase, Cape Canaveral, KSC, Vandenberg, or a generic pad. Upcoming cards show a full local weekday, month, time, and timezone plus a concise mission-purpose subtitle. NWS walks up to five nearby stations, recovers METAR temperature from `rawMessage`, and falls back to Open-Meteo current conditions. Focusing SpaceX or NASA+ opens a now-playing popover.

Each feed keeps its last good value after a timeout, parse failure, or HTTP 429. The channel does not use X tokens, social posts, YouTube, or web views.

- Site: `https://liftoff.alexraybeard.com`
- Support: `https://liftoff.alexraybeard.com/support`
- Privacy Policy: `https://liftoff.alexraybeard.com/privacy`

## Build and verify

```sh
python3 roku/scripts/generate_assets.py
python3 roku/tests/test_channel.py
bash roku/scripts/package.sh
npx --yes brighterscript --project roku/bsconfig.json
```

`package.sh` writes `roku/dist/liftoff-tv-roku.zip` and, when the directory exists, `/opt/cursor/artifacts/liftoff-tv-roku.zip`.

## Sideload on Roku OS 16.0

1. On the Roku, open **Settings → System → Advanced system settings → Developer options** and enable developer mode. Note the device IP and the developer password you set.
2. From a browser on the same network, open `http://ROKU_IP` and sign in with user `rokudev` and that password.
3. Choose **Install**, upload `liftoff-tv-roku.zip`, and install.
4. Launch **Liftoff TV** from the home screen.

Developer mode sideloading is for hardware testing. Channel Store submission uses `roku/store-assets/channel-poster-540x405.png` plus the packaged runtime icons and splash screens.

## Hardware notes for 3830R / OS 16.0

- Confirm D-pad focus moves across the top bar, Watch Live, Upcoming cards, condition tiles, About, and Refresh with no trap.
- Confirm Back from the player restores the Home control that opened it.
- Confirm Up opens the stream switcher, Down opens the conditions HUD, and Play/Pause toggles native HLS playback.
- Confirm a standby SpaceX pill shows the Watch NASA+ / Back dialog instead of leaving the channel.
- Confirm Right from NASA+ reaches Refresh, then About, and that the now-playing popover draws above the Next Launch card.
- Confirm the top bar stays inside the FHD title-safe zone, pills show only the status dot plus SpaceX / NASA+, and LIVE/STANDBY appears in the popover.
- Confirm About is opaque, centered, and that support/privacy/website lines do not overlap.
- Confirm every focused card and pill uses the same sky-blue liquid-glass highlight, and that Surface alerts wrap as `Alert: Rip Current`.
- Confirm the Home layout sits inside the FHD safe zone, `*` opens Closed Captions during playback, and deep links for `nasa-plus` / `spacex` open the matching stream or standby dialog.
- Confirm beach status reads both `Boca Chica Beach is open.` and the older `currently open` / `currently closed` wording.
- Confirm a Cape or Vandenberg hero switches Launch Weather Conditions off Starbase beach/road and onto pad/airspace.
- Confirm About shows the live support QR and `https://liftoff.alexraybeard.com/support`.
