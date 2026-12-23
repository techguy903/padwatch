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

If nothing is live, `launch-broadcast` stays on standby and NASA+ remains the live linear stream.

## Secret

Set the X web guest bearer as a Worker secret named `X_WEB_BEARER`. The committed source reads `env?.X_WEB_BEARER` and does not include the token.

```sh
npx wrangler secret put X_WEB_BEARER --name padwatch-catalog
```

Deploy `cloudflare/padwatch-catalog-worker.js` as the `padwatch-catalog` Worker on the Workers Free plan. Do not commit the bearer value.
