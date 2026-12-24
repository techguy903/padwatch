// padwatch-catalog — zero-delay PadWatch stream catalog Worker (Cloudflare Workers, Free plan)
// Serves PadWatch's StreamCatalog JSON with Cache-Control: no-store, and auto-detects a live
// SpaceX X broadcast and active NASA+ scheduled live events (cached internally for 15s in
// caches.default; bypass with ?fresh=1). NASA+ falls back to the 24/7 linear channel.
// The X web guest bearer is read from env.X_WEB_BEARER. Do not hardcode that token in source.

const UPSTREAM_TIMEOUT_MS = 4000;
const INTERNAL_CACHE_SECONDS = 15;
const INTERNAL_CACHE_KEY = "https://padwatch-catalog.internal/resolved-live-v2";

const SPACEX_TILES_URL = "https://content.spacex.com/api/spacex-website/launches-page-tiles/upcoming";
const SPACEX_MISSION_URL = (id) =>
  "https://content.spacex.com/api/spacex-website/missions/" + encodeURIComponent(id);
const LL2_URL = "https://ll.thespacedevs.com/2.2.0/launch/upcoming/?lsp__ids=121&limit=3&mode=detailed";
const GITHUB_CATALOG_URL = "https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/streams.json";

const NASA_SCHEDULE_URL = "https://plus.nasa.gov/wp-json/wp/v2/scheduled_video?per_page=20";
const NASA_PRE_AIR_SECONDS = 15 * 60;
const NASA_OVERRUN_SECONDS = 15 * 60;
const NASA_MAX_VERIFY = 3;

const NASA_PLUS_HLS =
  "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8";

const BROWSER_UA =
  "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";

const RESPONSE_HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store, max-age=0",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
};

// ---------- helpers ----------

function xWebBearer(env) {
  const raw = typeof env?.X_WEB_BEARER === "string" ? env.X_WEB_BEARER.trim() : "";
  if (!raw) return null;
  return /^Bearer\s+/i.test(raw) ? raw : "Bearer " + raw;
}

async function fetchWithTimeout(url, init = {}, timeoutMs = UPSTREAM_TIMEOUT_MS) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function fetchJSON(url, init = {}) {
  try {
    const res = await fetchWithTimeout(url, init);
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  }
}

async function fetchText(url, init = {}) {
  try {
    const res = await fetchWithTimeout(url, init);
    if (!res.ok) return null;
    return await res.text();
  } catch {
    return null;
  }
}

const BROADCAST_RE = /(?:https?:\/\/)?(?:www\.)?(?:x|twitter)\.com\/i\/broadcasts\/([A-Za-z0-9]+)/gi;
const HLS_RE = /https:\/\/[^\s"'<>\\]+?\.m3u8(?:\?[^\s"'<>\\]*)?/gi;

function isYouTube(host) {
  const h = host.toLowerCase();
  return ["youtube.com", "youtu.be", "youtube-nocookie.com"].some((b) => h === b || h.endsWith("." + b));
}

// HTTPS, contains .m3u8, never YouTube, never an X replay playlist.
function validLiveHLS(raw) {
  if (typeof raw !== "string" || !raw.trim()) return null;
  let u;
  try {
    u = new URL(raw.trim());
  } catch {
    return null;
  }
  if (u.protocol !== "https:") return null;
  if (isYouTube(u.hostname)) return null;
  const s = u.toString();
  if (!s.toLowerCase().includes(".m3u8")) return null;
  if (/[?&]type=replay\b/i.test(s) || /periscope-replays/i.test(s)) return null;
  return s;
}

function broadcastIDsIn(text) {
  const out = [];
  if (typeof text !== "string") return out;
  for (const m of text.matchAll(BROADCAST_RE)) out.push(m[1]);
  return out;
}

function hlsIn(text) {
  const out = [];
  if (typeof text !== "string") return out;
  for (const m of text.matchAll(HLS_RE)) {
    const ok = validLiveHLS(m[0]);
    if (ok) out.push(ok);
  }
  return out;
}

function uniq(arr) {
  return [...new Set(arr.filter(Boolean))];
}

// ---------- candidate discovery ----------

// Returns { ids: string[], directHLS: string|null, titles: Record<id,string> }
async function discoverFromSpaceX() {
  const result = { ids: [], directHLS: null, titles: {} };
  const tiles = await fetchJSON(SPACEX_TILES_URL, {
    headers: { Accept: "application/json", "User-Agent": BROWSER_UA },
  });
  if (!Array.isArray(tiles)) return result;

  // Live tiles first; always include the first few upcoming tiles because the
  // webcast can start before SpaceX flips isLive.
  const live = tiles.filter((t) => t && t.isLive === true);
  const rest = tiles.filter((t) => t && t.isLive !== true).slice(0, 3);
  const chosen = [...live, ...rest].filter((t) => typeof t.link === "string" && t.link.trim());

  const missions = await Promise.all(
    chosen.slice(0, 6).map(async (t) => ({
      tile: t,
      text: await fetchText(SPACEX_MISSION_URL(t.link.trim()), {
        headers: { Accept: "application/json", "User-Agent": BROWSER_UA },
      }),
    }))
  );

  for (const { tile, text } of missions) {
    if (!text) continue;
    const ids = broadcastIDsIn(text);
    try {
      const mission = JSON.parse(text);
      for (const w of Array.isArray(mission.webcasts) ? mission.webcasts : []) {
        const vid = typeof w?.videoId === "string" ? w.videoId.trim() : "";
        const kind = String(w?.streamingVideoType || "").toLowerCase();
        if (vid && /^[A-Za-z0-9]+$/.test(vid) && (kind === "" || kind.includes("x"))) ids.push(vid);
      }
    } catch {}
    for (const id of ids) if (tile.title && !result.titles[id]) result.titles[id] = String(tile.title);
    result.ids.push(...ids);
    if (tile.isLive === true && !result.directHLS) {
      const hls = hlsIn(text)[0];
      if (hls) result.directHLS = hls;
    }
  }
  result.ids = uniq(result.ids);
  return result;
}

async function discoverFromLL2() {
  const result = { ids: [], liveHint: false, titles: {} };
  const data = await fetchJSON(LL2_URL, { headers: { Accept: "application/json" } });
  const launches = Array.isArray(data?.results) ? data.results : [];
  for (const launch of launches) {
    const vids = Array.isArray(launch?.vid_urls)
      ? launch.vid_urls
      : Array.isArray(launch?.vidURLs)
        ? launch.vidURLs
        : [];
    for (const v of vids) {
      const typeName = String(v?.type?.name || "").toLowerCase();
      const official = typeName.includes("official");
      const ids = broadcastIDsIn(String(v?.url || ""));
      // Only official X webcasts (SpaceX) — skip unofficial re-streams.
      if (!official) continue;
      for (const id of ids) {
        result.ids.push(id);
        if (!result.titles[id]) result.titles[id] = String(v?.title || launch?.name || "");
      }
    }
    if (launch?.webcast_live === true) result.liveHint = true;
  }
  result.ids = uniq(result.ids);
  return result;
}

async function githubOverride() {
  const text = await fetchText(GITHUB_CATALOG_URL + "?cb=" + Date.now(), {
    headers: { Accept: "application/json", "Cache-Control": "no-cache" },
    cf: { cacheTtl: 0 },
  });
  if (!text) return null;
  try {
    const doc = JSON.parse(text);
    const entry = (doc.entries || []).find((e) => e && e.id === "launch-broadcast");
    if (!entry || entry.initiallyLive !== true) return null;
    const hls = validLiveHLS(entry.hlsURL);
    if (!hls) return null;
    return { hlsURL: hls, mediaKey: typeof entry.mediaKey === "string" ? entry.mediaKey : null, subtitle: entry.subtitle ?? null };
  } catch {
    return null;
  }
}

// ---------- X broadcast resolution ----------

let cachedGuestToken = null;

async function guestToken(env, forceNew = false) {
  const bearer = xWebBearer(env);
  if (!bearer) return null;
  if (cachedGuestToken && !forceNew) return cachedGuestToken;
  try {
    const res = await fetchWithTimeout("https://api.twitter.com/1.1/guest/activate.json", {
      method: "POST",
      headers: { Authorization: bearer, "User-Agent": BROWSER_UA },
    });
    if (!res.ok) return null;
    const data = await res.json();
    cachedGuestToken = data?.guest_token ? String(data.guest_token) : null;
    return cachedGuestToken;
  } catch {
    return null;
  }
}

async function xGet(url, token, env) {
  const bearer = xWebBearer(env);
  if (!bearer) return new Response(null, { status: 401 });
  return fetchWithTimeout(url, {
    headers: {
      Authorization: bearer,
      "x-guest-token": token,
      Accept: "application/json",
      "User-Agent": BROWSER_UA,
    },
  });
}

async function runningBroadcasts(ids, env) {
  if (!ids.length) return [];
  let token = await guestToken(env);
  if (!token) return [];
  // X expects repeated ids= params (ids=a&ids=b); a comma-joined list is treated as one unknown id.
  const url =
    "https://api.x.com/1.1/broadcasts/show.json?" +
    ids.map((id) => "ids=" + encodeURIComponent(id)).join("&") +
    "&include_events=true";
  try {
    let res = await xGet(url, token, env);
    if (res.status === 401 || res.status === 403 || res.status === 429) {
      token = await guestToken(env, true);
      if (!token) return [];
      res = await xGet(url, token, env);
    }
    if (!res.ok) return [];
    const data = await res.json();
    const broadcasts = data?.broadcasts || {};
    return ids
      .map((id) => broadcasts[id])
      .filter((b) => b && String(b.state).toUpperCase() === "RUNNING" && b.media_key)
      .map((b) => ({ id: b.id, mediaKey: String(b.media_key), title: b.status || null, user: b.twitter_username || null }));
  } catch {
    return [];
  }
}

async function hlsForMediaKey(mediaKey, token, env) {
  try {
    const res = await xGet(
      "https://api.x.com/1.1/live_video_stream/status/" + encodeURIComponent(mediaKey),
      token,
      env
    );
    if (!res.ok) return null;
    const data = await res.json();
    const src = data?.source || {};
    return validLiveHLS(src.noRedirectPlaybackUrl) || validLiveHLS(src.location);
  } catch {
    return null;
  }
}


// ---------- NASA+ scheduled live events ----------

const NAMED_ENTITIES = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", ndash: "\u2013", mdash: "\u2014", rsquo: "\u2019", lsquo: "\u2018", rdquo: "\u201d", ldquo: "\u201c", hellip: "\u2026" };

function decodeEntities(input) {
  if (typeof input !== "string") return "";
  return input
    .replace(/&#x([0-9a-f]+);/gi, (m, hex) => safeCodePoint(parseInt(hex, 16), m))
    .replace(/&#(\d+);/g, (m, dec) => safeCodePoint(parseInt(dec, 10), m))
    .replace(/&([a-z]+);/gi, (m, name) => NAMED_ENTITIES[name.toLowerCase()] ?? m)
    .replace(/<[^>]*>/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

function safeCodePoint(n, fallback) {
  try {
    return Number.isFinite(n) && n > 0 ? String.fromCodePoint(n) : fallback;
  } catch {
    return fallback;
  }
}

function epochSeconds(v) {
  if (v === null || v === undefined || v === "") return null;
  const n = Number(String(v).trim());
  return Number.isFinite(n) && n > 0 ? n : null;
}

// plus.nasa.gov exposes the ACF fields under "meta" (and "acf" when present).
function eventField(post, name) {
  const a = post?.acf && typeof post.acf === "object" ? post.acf[name] : undefined;
  if (a !== undefined && a !== null && a !== "") return a;
  const m = post?.meta && typeof post.meta === "object" ? post.meta[name] : undefined;
  return m;
}

async function playlistIsLive(url) {
  try {
    // GET, not HEAD: some CDNs reject HEAD.
    const res = await fetchWithTimeout(url, { method: "GET", headers: { "User-Agent": BROWSER_UA, Accept: "*/*" } });
    if (!res.ok) return false;
    const body = await res.text();
    return body.replace(/^\uFEFF/, "").trimStart().startsWith("#EXTM3U");
  } catch {
    return false;
  }
}

const NASA_LINEAR = { live: false, source: "linear", hlsURL: NASA_PLUS_HLS, subtitle: null };

async function resolveNASAPlusLive(nowMs = Date.now()) {
  try {
    const posts = await fetchJSON(NASA_SCHEDULE_URL, { headers: { Accept: "application/json", "User-Agent": BROWSER_UA } });
    if (!Array.isArray(posts)) return { ...NASA_LINEAR };

    const now = nowMs / 1000;
    const candidates = [];
    for (const post of posts) {
      const hls = validLiveHLS(eventField(post, "video-url"));
      if (!hls) continue; // YouTube-only / missing / non-HLS
      const start = epochSeconds(eventField(post, "first_aired_date"));
      if (start === null) continue;
      const end = epochSeconds(eventField(post, "end_aired_date")) ?? start;
      if (now < start - NASA_PRE_AIR_SECONDS || now > end + NASA_OVERRUN_SECONDS) continue;
      const inWindow = now >= start && now <= end;
      const title = decodeEntities(post?.title?.rendered ?? post?.title ?? "");
      candidates.push({ hls, start, end, inWindow, title: title || null });
    }

    // In-window events first, then most recent start.
    candidates.sort((a, b) => (b.inWindow - a.inWindow) || (b.start - a.start));

    for (const c of candidates.slice(0, NASA_MAX_VERIFY)) {
      if (await playlistIsLive(c.hls)) {
        return { live: true, source: "scheduled-event", hlsURL: c.hls, subtitle: c.title };
      }
    }
    return { ...NASA_LINEAR };
  } catch {
    return { ...NASA_LINEAR };
  }
}

// ---------- resolution ----------

async function resolveSpaceXLive(env) {
  const standby = { live: false, source: "standby", hlsURL: null, mediaKey: null, subtitle: null };

  const [override, spacex, ll2] = await Promise.all([githubOverride(), discoverFromSpaceX(), discoverFromLL2()]);

  if (override) {
    return { live: true, source: "override", hlsURL: override.hlsURL, mediaKey: override.mediaKey, subtitle: override.subtitle };
  }

  // SpaceX-site candidates first, then Launch Library official webcasts.
  const ids = uniq([...spacex.ids, ...ll2.ids]).slice(0, 20);
  const running = await runningBroadcasts(ids, env);
  // Prefer broadcasts hosted by SpaceX when the username is known.
  running.sort((a, b) => (String(b.user).toLowerCase() === "spacex") - (String(a.user).toLowerCase() === "spacex"));

  const token = cachedGuestToken;
  for (const b of running) {
    const hls = token ? await hlsForMediaKey(b.mediaKey, token, env) : null;
    if (hls) {
      const subtitle = spacex.titles[b.id] || ll2.titles[b.id] || b.title || null;
      return { live: true, source: "auto", hlsURL: hls, mediaKey: b.mediaKey, subtitle };
    }
  }

  if (spacex.directHLS) {
    return { live: true, source: "auto", hlsURL: spacex.directHLS, mediaKey: null, subtitle: null };
  }

  return standby;
}

async function getResolved(fresh, env) {
  const cache = typeof caches !== "undefined" ? caches.default : null;
  const key = new Request(INTERNAL_CACHE_KEY, { method: "GET" });
  if (!fresh && cache) {
    try {
      const hit = await cache.match(key);
      if (hit) return { ...(await hit.json()), cached: true };
    } catch {}
  }
  const [spacex, nasa] = await Promise.all([
    resolveSpaceXLive(env).catch(() => ({ live: false, source: "standby", hlsURL: null, mediaKey: null, subtitle: null })),
    resolveNASAPlusLive().catch(() => ({ ...NASA_LINEAR })),
  ]);
  const resolved = { ...spacex, nasa };
  if (cache) {
    try {
      await cache.put(
        key,
        new Response(JSON.stringify(resolved), {
          headers: { "Content-Type": "application/json", "Cache-Control": "max-age=" + INTERNAL_CACHE_SECONDS },
        })
      );
    } catch {}
  }
  return { ...resolved, cached: false };
}

function catalogJSON(resolved) {
  const live = !!(resolved.live && resolved.hlsURL);
  const nasa = resolved.nasa && resolved.nasa.live && resolved.nasa.hlsURL ? resolved.nasa : null;
  return {
    entries: [
      {
        id: "launch-broadcast",
        title: "SpaceX",
        subtitle: null,
        provider: "xBroadcast",
        hlsURL: live ? resolved.hlsURL : null,
        replayOrStandbyURL: null,
        mediaKey: null,
        initiallyLive: live,
      },
      {
        id: "nasa-plus",
        title: "NASA+",
        subtitle: nasa ? nasa.subtitle ?? null : null,
        provider: "nasaPlus",
        hlsURL: nasa ? nasa.hlsURL : NASA_PLUS_HLS,
        replayOrStandbyURL: null,
        mediaKey: null,
        initiallyLive: true,
      },
    ],
  };
}

function json(body, status = 200, extra = {}) {
  return new Response(JSON.stringify(body, null, 2) + "\n", {
    status,
    headers: { ...RESPONSE_HEADERS, ...extra },
  });
}

export default {
  async fetch(request, env) {
    try {
      const url = new URL(request.url);
      if (request.method === "OPTIONS") {
        return new Response(null, { status: 204, headers: RESPONSE_HEADERS });
      }
      if (request.method !== "GET" && request.method !== "HEAD") {
        return json({ error: "method not allowed" }, 405);
      }
      const path = url.pathname.replace(/\/+$/, "") || "/";
      const fresh = url.searchParams.get("fresh") === "1";

      if (path === "/" || path === "/streams.json") {
        const resolved = await getResolved(fresh, env);
        return json(catalogJSON(resolved));
      }
      if (path === "/health") {
        const resolved = await getResolved(fresh, env);
        return json({
          ok: true,
          checkedAt: new Date().toISOString(),
          spacexLive: !!(resolved.live && resolved.hlsURL),
          source: resolved.source || "standby",
          subtitle: resolved.subtitle ?? null,
          cached: !!resolved.cached,
          nasaLiveEvent: !!(resolved.nasa && resolved.nasa.live && resolved.nasa.hlsURL),
          nasaSource: resolved.nasa && resolved.nasa.live ? "scheduled-event" : "linear",
          nasaSubtitle: resolved.nasa && resolved.nasa.live ? resolved.nasa.subtitle ?? null : null,
        });
      }
      return json({ error: "not found" }, 404);
    } catch {
      // Never 500: fall back to the static standby catalog.
      return json(catalogJSON({ live: false, hlsURL: null }));
    }
  },
};

export const __test = { resolveSpaceXLive, resolveNASAPlusLive, catalogJSON, validLiveHLS, broadcastIDsIn, decodeEntities, xWebBearer };
