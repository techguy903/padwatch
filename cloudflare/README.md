# PadWatch catalog Worker

Free-tier Cloudflare Worker that serves PadWatch's hosted stream catalog with zero client-facing cache delay.

## Endpoints

- Live catalog: `https://padwatch-catalog.alexbeard903.workers.dev/streams.json`
- Health check: `https://padwatch-catalog.alexbeard903.workers.dev/health`

`GET /health?fresh=1` bypasses the Worker's 15-second internal edge cache. Catalog and health responses send `Cache-Control: no-store, max-age=0` so Apple TVs and intermediaries do not keep a stale copy.

PadWatch still keeps its own 60-second on-device catalog cache. Manual Refresh force-revalidates that disk cache and fetches this Worker URL again.

## Live SpaceX detection

On each uncached resolve the Worker:

1. Reads SpaceX upcoming launch tiles and mission JSON for X broadcast ids and any live direct HLS.
2. Falls back to Launch Library 2 official SpaceX webcast URLs.
3. Asks X for broadcast status with repeated `ids=` query parameters (`ids=a&ids=b`).
4. Keeps only `RUNNING` broadcasts and rejects ended broadcasts plus HLS URLs with `?type=replay`.
5. Honors a manual override in this repo's `catalog/streams.json` when `launch-broadcast` has `initiallyLive: true` and a rights-cleared HTTPS `.m3u8`.

If nothing is live, `launch-broadcast` stays on standby.

## NASA+ live scheduled-event detection

The `nasa-plus` entry is resolved automatically on each uncached resolve, alongside SpaceX:

1. Fetches NASA+'s scheduled-video list from `https://plus.nasa.gov/wp-json/wp/v2/scheduled_video?per_page=20`.
2. Reads each post's `video-url`, `first_aired_date`, and `end_aired_date` from `acf` or, when `acf` is absent, from `meta`.
3. Keeps events whose broadcast window contains now, allowing 15 minutes before the scheduled start (pre-air) and 15 minutes after the scheduled end (overrun grace). Events without an end time use the start time as the end.
4. Rejects YouTube URLs, non-HTTPS URLs, and anything that is not an `.m3u8` (via `validLiveHLS`), so YouTube-only listings never replace the stream.
5. Verifies up to 3 candidates with a `GET` (not `HEAD`, which some CDNs reject) and requires the body to start with `#EXTM3U`. Events currently inside their scheduled window are checked before pre-air or overrun candidates, then the most recent start.
6. If a candidate is live, `nasa-plus` uses that event's HLS URL and the event title (HTML entities decoded) as its `subtitle`.

When no scheduled event is live, or the NASA+ schedule cannot be fetched, `nasa-plus` falls back to the 24/7 NASA+ linear channel (`NASAPrime/NASAPlus.m3u8`) with `subtitle: null`.

## Health fields

`/health` returns the SpaceX fields (`spacexLive`, `source`, `subtitle`, `cached`) plus:

- `nasaLiveEvent`: `true` when a NASA+ scheduled live event is being served.
- `nasaSource`: `scheduled-event` or `linear`.
- `nasaSubtitle`: the live event title, or `null` on the linear channel.

## Secret

Set the X web guest bearer as a Worker secret named `X_WEB_BEARER`. The committed source reads `env?.X_WEB_BEARER` and does not include the token.

```sh
npx wrangler secret put X_WEB_BEARER --name padwatch-catalog
```

Deploy `cloudflare/padwatch-catalog-worker.js` as the `padwatch-catalog` Worker on the Workers Free plan. Do not commit the bearer value.
