# Liftoff TV

Liftoff TV is an unofficial tvOS 17+ app for watching a launch countdown and direct HLS video on Apple TV. The interface is a quiet 10-foot layout: a top-left 33-engine brand mark, SpaceX and NASA+ switcher pills, a single-line Starbase readout in mph, a low-left countdown hero with **Watch Live**, and a two-column Upcoming row. Full Starbase Conditions cards stay below the fold.

Playback stays inside the app. There is no web view, no YouTube handoff, and no scraping of social posts. Streams play only when a direct `https` HLS URL is configured, or when an optional X API bearer token resolves a media key that you configured.

Liftoff TV has no analytics, no tracking, no ads, and no account. The privacy policy is [docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md). App Store copy and review notes are [docs/APP_STORE_METADATA.md](docs/APP_STORE_METADATA.md).

## Architecture

```
PadWatch.xcodeproj          tvOS 17 app + UI tests (generated from project.yml)
PadWatch/                   SwiftUI + AVKit player, focus, settings
Packages/PadWatchCore/      Swift package, macOS 14 and tvOS 17
```

`PadWatchCore` holds the models and the network edge:

- Launch Library 2 v2.3.0 upcoming launches (`https://ll.thespacedevs.com/2.3.0/launches/upcoming/?mode=detailed`), filtered to SpaceX orbital flights. Explicit suborbital orbits are dropped. Webcast metadata (`vid_urls` / `vidURLs`, `webcast_live`) is parsed for a direct HTTPS `.m3u8` URL or an X broadcast id. YouTube and web-player URLs are ignored.
- Responses are fresh for 7 minutes, inside the 5–10 minute window, so a foreground app stays under the 15 request/hour free tier. A failed refresh keeps the previous payload and its original `lastUpdated` time.
- Four Starbase feeds, each cached on its own and unable to blank the others:
  1. NWS (`https://api.weather.gov`) for the KBRO / Starbase point `25.997,-97.157`: temperature, wind, gusts, alerts.
  2. Open-Meteo (`https://api.open-meteo.com/v1/forecast`) for the same point: surface wind and gusts plus 1000 / 850 / 700 / 500 hPa winds.
  3. Beach and road status parsed from `https://starbase.texas.gov/beach-road-access`. An office-closure banner is not treated as a beach closure. A page that does not parse does not replace a good cache.
  4. FAA TFR list (`https://tfr.faa.gov/tfrapi/getTfrList`), plus a GeoJSON shape, limited to Starbase, Boca Chica, Brownsville, and South Padre notices or geometry near that point.
- Starbase Conditions and the SpaceX launch schedule refresh on cold launch, on return to the foreground, and every 5 minutes while the app is active. All four Starbase Conditions feeds use a 5-minute cache TTL, and each 5-minute tick force-revalidates those feeds so a timer that fires a second or two before `fetchedAt + 300s` still updates `Last updated`. Launch Library stays on a 7-minute TTL and is not force-refreshed on automatic ticks. A quick app switch still honors cache TTLs and does not spam those APIs. Overlapping refreshes are dropped while one is already in flight.
- `StreamSource` and `StreamFallbackStateMachine`: `liveHLS` → `replayOrStandby` → `countdownSlate`.
- The built-in catalog has two slots: Launch Broadcast and NASA+. YouTube and non-https URLs are rejected. The NASA+ slot ships the verified NASA+ linear master (`NASAPrime` / `NASAPlus`). Launch Broadcast stays on standby until a live direct HLS URL is discovered, a media key resolves, or the hosted catalog publishes a direct `.m3u8`. `StreamProvider.publicPlaylist` remains for custom remote catalogs.
- Out of the box, every Apple TV fetches the hosted catalog at `https://padwatch-catalog.alexbeard903.workers.dev/streams.json` (same `entries` shape as `DefaultStreams.json`). That Cloudflare Worker auto-detects a live SpaceX X broadcast and still honors a manual override in `catalog/streams.json`. The Worker responds with `Cache-Control: no-store, max-age=0`. The app caches the catalog on disk for 60 seconds and refreshes on launch, on return to the foreground, every 75 seconds while the app is active, and immediately on manual Refresh, so a Home-screen SpaceX card can flip from `STANDBY` to `LIVE` when a live `.m3u8` is published. A direct HTTPS `.m3u8` on `launch-broadcast` plays without an X API bearer token. If the remote catalog is unreachable, Liftoff TV keeps the last cached catalog, then falls back to bundled `DefaultStreams.json`. A previously saved `https` JSON catalog override still replaces the hosted URL. Worker source and deploy notes are in [cloudflare/README.md](cloudflare/README.md).
- Native NASA+ live events are published separately at `catalog/nasa-plus.json` (hosted default `https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json`). `scripts/sync_nasa_plus_catalog.py` polls `https://plus.nasa.gov/wp-json/wp/v2/scheduled_video`, keeps `scheduled_video` posts linked on `plus.nasa.gov`, drops YouTube-only rows, and writes the same `entries` shape plus optional `scheduledStartISO8601` / `description` / `sourceURL`. Run it from a scheduled routine; this repo does not use GitHub Actions for the sync.
- Live SpaceX discovery checks the hero launch webcast metadata, then `https://www.spacex.com/launches/` and the public webcast JSON that page loads. A discovered X broadcast id is resolved through the official API when a Keychain token is saved. Watch Live prefers a live Launch Broadcast, then NASA+. With no live SpaceX HLS, Launch Broadcast stays on standby and Watch Live falls through to NASA+.
- Optional X API bearer token in the Keychain (`KeychainTokenStore`). It is sent only as an `Authorization` header to `https://api.x.com/1.1/live_video_stream/status/{mediaKey}.json` when a catalog entry has a media key or discovery finds an X broadcast id. The token is not logged. About no longer shows a token field.

The player is a full-screen `AVPlayerViewController` with system controls hidden. Live HLS uses `LivePlaybackTuning.default`: a 6-second forward buffer, stall waits kept on, and no paused live-segment fetch. Active playback sets `isIdleTimerDisabled`; playback ending, a stall timeout, and leaving the player clear it. The Siri Remote Play/Pause button toggles playback. The gesture hint fades after about 5 seconds. Swipe up opens a low horizontal stream shelf, swipe down opens the Starbase HUD (it hides after 10 seconds), and the HUD can pin a mini HUD. Menu closes an overlay first, then leaves the player, then leaves Home for the Apple TV home screen. Home restores focus to the Watch Live button or the stream card that opened the player. A dropped, stalled (15 seconds waiting), or not-yet-live stream shows a focused fallback slate with the countdown on one line, **Switch to NASA+** (or **Switch Stream**), and **Back to Home**.

Home content follows the Apple TV safe area and `HomeLayoutMetrics`, which scale the 90 pt / 60 pt overscan, type, buttons, and the Starbase Conditions grid from the live viewport. The countdown hero and Upcoming row stay above the fold at 1080p, and Starbase Conditions starts fully below that fold. Home scrolls vertically so the four Starbase Conditions cards remain available. While SpaceX is standing by, Home shows the Pad 2 at Midnight standby background; a live SpaceX HLS feed replaces that artwork. The player is full bleed.

## Build and test

The Xcode project is generated from `project.yml` with XcodeGen and checked in, so `xcodebuild` does not need a generate step. The project uses Xcode automatic signing and leaves the development team unset. Simulator command-line builds pass `CODE_SIGNING_ALLOWED=NO`.

```sh
python3 scripts/sync_nasa_plus_catalog.py

cd Packages/PadWatchCore
swift test

cd ../..
xcodebuild -project PadWatch.xcodeproj -scheme PadWatch -sdk appletvsimulator CODE_SIGNING_ALLOWED=NO build

xcodebuild -project PadWatch.xcodeproj -scheme PadWatch -sdk appletvsimulator \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation) (at 1080p),OS=27.2' \
  CODE_SIGNING_ALLOWED=NO test
```

Regenerate the project after adding files:

```sh
xcodegen generate
```

### This machine

`xcodebuild -version`

```
Xcode 27.2
Build version 27B52
```

`xcodebuild -showsdks` includes `appletvsimulator27.2`. On the first check, `xcrun simctl runtime list` had only iOS 26.5 and iOS 27.2 disk images, and `xcrun simctl list devices available` had no Apple TV. The tvOS 27.2 simulator runtime (24K150, arm64) was then installed with `xcodebuild -downloadPlatform tvOS -architectureVariant arm64`. After that, the available devices included:

- Apple TV 4K (4th generation)
- Apple TV 4K (4th generation) (at 1080p)

`swift test` in `Packages/PadWatchCore`: 67 tests, 0 failures.

`xcodebuild ... -sdk appletvsimulator CODE_SIGNING_ALLOWED=NO build`: `** BUILD SUCCEEDED **`.

`xcodebuild test` on Apple TV 4K (4th generation) at 1080p, tvOS 27.2: `PadWatchUITests` 4 tests, `** TEST SUCCEEDED **` (cold launch, default-focus fallback slate, backup switch plus Menu stack, swipe-down HUD, About disclaimer).

## Installing on Apple TV

The checked-in project uses Xcode automatic signing and does not set a development team, so each developer selects their own team in Xcode. Copy [docs/ExportOptions.plist.template](docs/ExportOptions.plist.template) and replace `YOUR_APPLE_TEAM_ID` before an App Store Connect export. The template sets `method` to `app-store-connect` and `signingStyle` to `automatic`.

### TestFlight

TestFlight needs a paid Apple Developer Program membership. The membership shows the Team ID.

1. Select the PadWatch target, choose that team, and allow automatic signing for the device archive. The installed app appears as Liftoff TV.
2. Archive for Any Apple TV Device (`generic/platform=tvOS`) with Product → Archive.
3. Distribute App → App Store Connect. The command-line equivalent, after the Team ID is filled in:

```sh
cp docs/ExportOptions.plist.template /tmp/ExportOptions.plist
xcodebuild -exportArchive \
  -archivePath build/PadWatch.xcarchive \
  -exportPath build/export \
  -exportOptionsPlist /tmp/ExportOptions.plist
```

4. In App Store Connect, add the build to TestFlight and invite testers.
5. On the Apple TV, open TestFlight, sign in with the tester Apple ID, and install Liftoff TV.

### Free 7-day Xcode sideload

Xcode can sign the PadWatch target with the Personal Team from a free Apple ID and copy Liftoff TV over Wi-Fi to an Apple TV paired with that Mac. There is no TestFlight and no App Store listing on this path. The free development profile lasts 7 days. When it expires, the Apple TV will not launch the app until you run it from Xcode again. The Mac and the Apple TV have to be on the same Wi-Fi network. If Xcode will not register the Apple TV on a Personal Team, use the paid membership above.

1. On the Apple TV, open Settings → Remotes and Devices → Remote App and Devices and leave that screen up.
2. On the Mac, open Xcode → Window → Devices and Simulators, select the Apple TV, and enter the pairing code shown on the TV.
3. Select the PadWatch scheme and the paired Apple TV as the run destination. Set the signing team to your Personal Team.
4. Product → Run. Xcode installs Liftoff TV over Wi-Fi.

## App Store review notes

- The product name is Liftoff TV and the bundle id is `com.padwatch.tvos`. The name, bundle id, and icon art do not use SpaceX, Starship, Falcon, NASA, or SpaceX or NASA logos. Guideline 5.2.1: About states that Liftoff TV is unofficial and is not affiliated with, endorsed by, or sponsored by SpaceX or NASA.
- Schedule names come from the public Launch Library feed and can contain third-party vehicle names. That text is data, not the app's brand.
- No `WKWebView`, no YouTube redirect, and no social-post scraping. HLS URLs are configured, discovered as direct `.m3u8` playlists, or resolved from a media key / X broadcast id with a user-supplied token.
- Launch Library 2, NWS, Open-Meteo, the Starbase beach-and-road page, the FAA TFR list, and SpaceX public launch webcast metadata are free public endpoints. The app does not call a paid API.
- The X API token is optional, stored in the Keychain, and used only for broadcast lookup.
