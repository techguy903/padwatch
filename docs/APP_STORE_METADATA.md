# Liftoff TV App Store Connect metadata

Paste-ready copy for the tvOS listing. The product name is Liftoff TV. The bundle id is `com.liftofftv.tvos`. Liftoff TV is unofficial and is not affiliated with, endorsed by, or sponsored by SpaceX or NASA. Do not add SpaceX, Starship, Falcon, NASA, or a SpaceX or NASA logo to the name, subtitle, icon, or keywords.

Marketing URL: `https://liftoff.alexraybeard.com`

Support URL: `https://liftoff.alexraybeard.com/support`

Privacy Policy URL: `https://liftoff.alexraybeard.com/privacy`

The live privacy policy is published at the Privacy Policy URL. The repository README still links to `docs/PRIVACY_POLICY.md`.

## Listing

| Field | Limit | Copy |
| --- | --- | --- |
| Name | 30 | Liftoff TV |
| Subtitle | 30 | Countdown and direct video |
| Primary category | | Utilities |
| Secondary category | | Weather |
| Age rating | | 4+ |

Primary category matches `INFOPLIST_KEY_LSApplicationCategoryType` (`public.app-category.utilities`).

### Promotional text

170 characters maximum. This can be updated without a new binary.

```
Unofficial Apple TV countdown with direct HLS playback and public weather, beach, road, and airspace conditions. No account, no ads, and no tracking.
```

### Description

```
Liftoff TV is an unofficial Apple TV app for a launch countdown, direct video, and public conditions near Boca Chica.

Liftoff TV is not affiliated with, endorsed by, or sponsored by SpaceX or NASA. It does not use SpaceX or NASA logos. Names that appear on the countdown come from a public schedule and are shown as data, not as this app's brand.

Watch a large countdown and a GO, HOLD, or SCRUBBED status. Watch Live plays a live launch broadcast when a direct https HLS address is discovered, otherwise a bundled public NASA+ live HLS stream, so there is a picture between launches with no account and no setup.

Four condition tiles refresh on their own: surface weather, upper-level winds, beach and road status, and nearby airspace notices. A failed refresh keeps that tile's last good value and does not clear the others.

Video stays in the app. There is no web browser, no YouTube handoff, and no scraping of social posts. Only direct https HLS addresses play. NASA+ playback needs no account and no setup. Launch times and freshness stamps follow the time zone set on the Apple TV.

No account. No ads. No analytics and no tracking. Schedule, weather, beach, road, and airspace data come from free public sources.

Requires Apple TV HD or Apple TV 4K on tvOS 17 or later.
```

### Keywords

100 characters maximum, comma-separated. Trademarks are intentionally absent.

```
launch,countdown,hls,live,video,weather,beach,road,airspace,appletv,unofficial
```

## Age rating 4+

Answer the questionnaire for no objectionable content:

- No unrestricted web access. The app has no web view.
- No user-generated social feed and no social-post scraping.
- No ads, gambling, contests, or unrestricted mature themes.
- No account, so nothing is collected from children.

## App Review notes

Paste into App Review Information. The reviewer can exercise the app on first launch with no account and no token.

```
Liftoff TV is an unofficial tvOS app (bundle id com.liftofftv.tvos). It is not affiliated with, endorsed by, or sponsored by SpaceX or NASA. Settings → About states that on the device. The icon and top shelf art use an original Liftoff TV mark and do not use SpaceX or NASA logos.

No login is required. On launch, Watch Live is focused. Select plays video immediately.

Watch Live uses a public NASA+ HLS live playlist bundled in the app (Packages/PadWatchCore/Sources/PadWatchCore/Resources/DefaultStreams.json, entry id nasa-plus, initiallyLive true):

https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8

That stream is a free public HLS master. The reviewer does not need an account, a token, or a special network entitlement beyond ordinary https. On launch the app also fetches the hosted catalog at https://padwatch-catalog.alexbeard903.workers.dev/streams.json. Launch Broadcast ships with a null URL and stays on standby until that catalog, a discovered live direct https HLS address, or a media key provides a playable stream. A catalog entry with a direct https .m3u8 and initiallyLive true plays without a token. Watch Live then prefers that live launch stream; otherwise it plays NASA+.

About, beside Watch Live, shows the unofficial disclaimer and a short description of the Apple TV experience. A non-focusable Support & Feedback footer at the bottom of About shows a QR code for https://liftoff.alexraybeard.com/support. There is no token field and no stream catalog field on that screen. NASA+ playback needs no account.

Other network calls are free public feeds, each cached on its own: Launch Library 2 (ll.thespacedevs.com) for the countdown and webcast metadata, api.weather.gov, api.open-meteo.com, the beach and road page at starbase.texas.gov, the FAA TFR list at tfr.faa.gov, and SpaceX public launch webcast metadata. The app does not call a paid API.

There is no WKWebView, no YouTube redirect, and no scraping of social posts. YouTube and non-https URLs are rejected. There are no ads, no analytics, and no tracking. Encryption is standard HTTPS only. ITSAppUsesNonExemptEncryption is false (the app does not use non-exempt encryption).

Siri Remote: Select on Watch Live plays. Menu leaves the player, then leaves Home. Swipe up opens the stream shelf. Swipe down opens the conditions HUD. About, beside Watch Live, shows the unofficial disclaimer.
```

## Export

`docs/ExportOptions.plist.template` is the App Store Connect export plist (`method` = `app-store-connect`, `signingStyle` = `automatic`). Replace `YOUR_APPLE_TEAM_ID` with the paid Apple Developer Team ID before `xcodebuild -exportArchive`. The committed project uses automatic signing and leaves the development team unset so each developer selects their own team in Xcode.
