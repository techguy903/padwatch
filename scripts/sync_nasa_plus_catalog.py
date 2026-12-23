#!/usr/bin/env python3
"""Poll the public NASA+ live schedule and write catalog/nasa-plus.json.

Zero third-party dependencies. Intended for a scheduled Grok Bot routine, not
GitHub Actions.

Endpoint (verified 2026-12-23 against https://www.nasa.gov/live/):
  https://www.nasa.gov/live/ is an HTML listing. Native NASA+ events on that
  page include a https://plus.nasa.gov/scheduled-video/... link and the label
  "NASA+". YouTube-only events list youtube.com and omit the NASA+ link.

  The machine-readable NASA+ schedule JSON is the WordPress collection:
    https://plus.nasa.gov/wp-json/wp/v2/scheduled_video?per_page=100&page=N
  Each item is type "scheduled_video" with:
    meta.video-url         native NASA HLS master (.m3u8) when published
    meta.youtube-url       optional YouTube simulcast or replay
    meta.first_aired_date  unix start
    meta.end_aired_date    unix end
    link                   https://plus.nasa.gov/scheduled-video/<slug>/

  Current-live helpers:
    https://plus.nasa.gov/wp-json/nasaplus/v1/live          JSON false when idle
    https://plus.nasa.gov/wp-json/nasaplus/v1/live-streams  linear/event masters

Filtering rule:
  Keep scheduled_video posts whose link host is plus.nasa.gov.
  Drop YouTube-only events: video-url is a YouTube host, or the only watch URL
  is youtube-url / a YouTube link and no native NASA HLS is present.
  A NASA+ event that also simulcasts on YouTube is kept; the catalog stores
  only a direct HTTPS .m3u8. youtube.com / youtu.be URLs are rejected to match
  StreamURLPolicy.
"""

from __future__ import annotations

import argparse
import html
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SCHEDULE_FEED = "https://plus.nasa.gov/wp-json/wp/v2/scheduled_video"
LIVE_STREAMS_FEED = "https://plus.nasa.gov/wp-json/nasaplus/v1/live-streams"
USER_AGENT = "PadWatch/1.0 (https://github.com/techguy903/padwatch; unofficial)"
YOUTUBE_HOSTS = (
    "youtube.com",
    "youtu.be",
    "youtube-nocookie.com",
    "m.youtube.com",
)
TAG_RE = re.compile(r"<[^>]+>")
WHITESPACE_RE = re.compile(r"\s+")


def repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def fetch_json(url: str) -> Any:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": USER_AGENT, "Accept": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        payload = response.read()
        headers = {key.lower(): value for key, value in response.headers.items()}
    return json.loads(payload.decode("utf-8")), headers


def fetch_scheduled_videos() -> list[dict[str, Any]]:
    items: list[dict[str, Any]] = []
    page = 1
    while True:
        query = urllib.parse.urlencode({"per_page": 100, "page": page})
        data, headers = fetch_json(f"{SCHEDULE_FEED}?{query}")
        if not isinstance(data, list):
            raise RuntimeError(f"scheduled_video page {page} was not a JSON array")
        items.extend(data)
        total_pages = int(headers.get("x-wp-totalpages") or "1")
        if page >= total_pages or not data:
            break
        page += 1
        if page > 20:
            break
    return items


def fetch_live_streams() -> list[dict[str, Any]]:
    try:
        data, _headers = fetch_json(LIVE_STREAMS_FEED)
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError):
        return []
    return data if isinstance(data, list) else []


def host_of(url: str | None) -> str:
    if not url:
        return ""
    return (urllib.parse.urlparse(url).hostname or "").lower()


def is_youtube_url(url: str | None) -> bool:
    host = host_of(url)
    return any(host == blocked or host.endswith("." + blocked) for blocked in YOUTUBE_HOSTS)


def discovered_hls(url: str | None) -> str | None:
    if not url:
        return None
    parsed = urllib.parse.urlparse(url.strip())
    if parsed.scheme.lower() != "https":
        return None
    if is_youtube_url(url):
        return None
    absolute = url.strip()
    path = (parsed.path or "").lower()
    if ".m3u8" not in path and ".m3u8" not in absolute.lower():
        return None
    return absolute


def meta_string(meta: dict[str, Any], key: str) -> str | None:
    value = meta.get(key)
    if value is False or value is None:
        return None
    text = str(value).strip()
    return text or None


def unix_date(raw: str | None) -> datetime | None:
    if not raw:
        return None
    try:
        value = float(raw)
    except ValueError:
        return None
    if value <= 0:
        return None
    return datetime.fromtimestamp(value, tz=timezone.utc)


def iso8601(moment: datetime) -> str:
    return moment.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def html_text(raw: str | None) -> str | None:
    if not raw:
        return None
    text = html.unescape(TAG_RE.sub(" ", raw))
    text = WHITESPACE_RE.sub(" ", text).strip()
    return text or None


def is_native_nasa_plus(post: dict[str, Any]) -> bool:
    if post.get("type") not in (None, "scheduled_video"):
        return False
    host = host_of(post.get("link"))
    return host == "plus.nasa.gov" or host.endswith(".plus.nasa.gov")


def is_youtube_only(post: dict[str, Any]) -> bool:
    meta = post.get("meta") or {}
    video = meta_string(meta, "video-url")
    youtube = meta_string(meta, "youtube-url")
    if is_youtube_url(video):
        return True
    if discovered_hls(video):
        return False
    if is_youtube_url(youtube):
        return True
    if is_youtube_url(post.get("link")):
        return True
    return False


def titles_match(event: str, stream: str) -> bool:
    if stream in event or event in stream:
        return True
    event_tokens = {token for token in re.split(r"[^a-z0-9]+", event) if len(token) > 2}
    stream_tokens = {token for token in re.split(r"[^a-z0-9]+", stream) if token}
    return bool(event_tokens) and event_tokens.issubset(stream_tokens)


def native_hls(post: dict[str, Any], live_streams: list[dict[str, Any]]) -> str | None:
    meta = post.get("meta") or {}
    hls = discovered_hls(meta_string(meta, "video-url"))
    if hls:
        return hls
    title = (html_text((post.get("title") or {}).get("rendered")) or "").lower()
    for stream in live_streams:
        stream_title = str(stream.get("title") or "").strip()
        if stream_title.lower() == "test":
            continue
        if not titles_match(title, stream_title.lower()):
            continue
        matched = discovered_hls(stream.get("live-stream-link"))
        if matched:
            return matched
    return None


def upcoming(post: dict[str, Any], now: datetime) -> bool:
    meta = post.get("meta") or {}
    start = unix_date(meta_string(meta, "first_aired_date"))
    end = unix_date(meta_string(meta, "end_aired_date"))
    if end is not None:
        return end >= now
    if start is not None:
        return start.timestamp() + 12 * 60 * 60 >= now.timestamp()
    return True


def normalize_entry(
    post: dict[str, Any],
    live_streams: list[dict[str, Any]],
    now: datetime,
) -> dict[str, Any] | None:
    if not is_native_nasa_plus(post) or is_youtube_only(post):
        return None
    if not upcoming(post, now):
        return None

    meta = post.get("meta") or {}
    start = unix_date(meta_string(meta, "first_aired_date"))
    end = unix_date(meta_string(meta, "end_aired_date"))
    hls = native_hls(post, live_streams)
    live_now = False
    if hls and start and end:
        live_now = start <= now <= end
    elif hls and start:
        live_now = start <= now <= datetime.fromtimestamp(start.timestamp() + 12 * 60 * 60, tz=timezone.utc)

    title = html_text((post.get("title") or {}).get("rendered")) or post.get("slug") or "NASA+"
    slug = post.get("slug") or str(post.get("id"))
    subtitle = f"NASA+ · {iso8601(start)}" if start else "NASA+"
    return {
        "id": f"nasa-plus-{slug}",
        "title": title,
        "subtitle": subtitle,
        "provider": "nasaPlus",
        "hlsURL": hls,
        "replayOrStandbyURL": None,
        "mediaKey": None,
        "initiallyLive": live_now,
        "scheduledStartISO8601": iso8601(start) if start else None,
        "scheduledEndISO8601": iso8601(end) if end else None,
        "description": html_text((post.get("content") or {}).get("rendered")),
        "sourceURL": post.get("link"),
    }


def build_catalog(now: datetime | None = None) -> dict[str, Any]:
    now = now or datetime.now(timezone.utc)
    posts = fetch_scheduled_videos()
    live_streams = fetch_live_streams()
    entries = []
    for post in posts:
        entry = normalize_entry(post, live_streams, now)
        if entry:
            entries.append(entry)
    entries.sort(key=lambda item: item.get("scheduledStartISO8601") or "")
    return {"entries": entries}


def write_catalog(catalog: dict[str, Any], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output",
        type=Path,
        default=repo_root() / "catalog" / "nasa-plus.json",
        help="Catalog path (default: catalog/nasa-plus.json)",
    )
    args = parser.parse_args(argv)
    try:
        catalog = build_catalog()
    except Exception as error:  # noqa: BLE001 - CLI surface
        print(f"sync_nasa_plus_catalog failed: {error}", file=sys.stderr)
        return 1
    write_catalog(catalog, args.output)
    print(f"Wrote {len(catalog['entries'])} native NASA+ event(s) to {args.output}")
    for entry in catalog["entries"]:
        print(f"  {entry['id']}: {entry['title']} hls={entry['hlsURL']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
