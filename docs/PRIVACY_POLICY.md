# PadWatch Privacy Policy

Last updated: December 21, 2026

PadWatch is an unofficial Apple TV app. It is not affiliated with, endorsed by, or sponsored by SpaceX.

## Summary

PadWatch includes no analytics, no tracking, and no advertising. It does not require an account. It does not sell personal information, and it does not share data with an advertising or analytics network.

## Optional X API bearer token

PadWatch can use an optional X API bearer token already stored in this Apple TV's Keychain. The item is limited to this device and is available after the first unlock. The token is not written into logs.

PadWatch sends that token only as an `Authorization: Bearer` header to `https://api.x.com`, and only to resolve a broadcast media key or an X broadcast id discovered from public launch webcast metadata (`/1.1/live_video_stream/status/{mediaKey}.json`). The token is not added to the video URL that comes back. If no token is saved, that request is never made. Deleting the app deletes the Keychain item as well.

The bundled NASA+ stream and the rest of the app work without a token.

## Stream catalog

On launch, PadWatch downloads the hosted stream catalog at `https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/streams.json`. If a custom https catalog address is already stored on this Apple TV, PadWatch downloads that JSON instead. The catalog request does not include an account, token, or advertising identifier. If the download fails, PadWatch uses the last cached catalog or the built-in stream list.

## Public data the app requests

PadWatch requests free public sources so it can show a countdown, conditions, and direct video:

- Launch Library 2 upcoming launches at `https://ll.thespacedevs.com`
- National Weather Service observations and alerts at `https://api.weather.gov`
- Open-Meteo forecast winds at `https://api.open-meteo.com`
- The public beach and road page at `https://starbase.texas.gov/beach-road-access`
- FAA temporary flight restriction notices at `https://tfr.faa.gov`
- SpaceX public launch and webcast metadata at `https://www.spacex.com/launches/`
- The hosted stream catalog at `https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/streams.json`
- Video from direct https HLS addresses, including the bundled public NASA+ live playlist

Responses are cached on the Apple TV so a failed refresh can keep the last good value. PadWatch does not run an account server and does not attach an advertising identifier. Requests identify the app with the user agent `PadWatch/1.0 (https://github.com/techguy903/padwatch; unofficial)`.

Playback uses Apple's player. Standard HTTPS is the only encryption. The app declares that it does not use non-exempt encryption.

## What this app does not do

- No analytics SDK, no tracking pixel, and no advertising
- No account, sign-in, or email collection
- No web view, no YouTube handoff, and no scraping of social posts
- No sale of data

## Children

PadWatch is rated 4+. It does not ask for an account and is not designed to collect personal information from children.

## Contact

This policy is published with the source at <https://github.com/techguy903/padwatch>. Questions can be opened as an issue on that repository.
