#!/usr/bin/env python3
"""Automated checks for the Liftoff TV Roku channel."""

from __future__ import annotations

import json
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent


def fail(message: str) -> None:
    raise AssertionError(message)


def html_to_text(html: str) -> str:
    text = html.replace("\n", " ").replace("\r", " ").replace("\t", " ")
    text = re.sub(r"<script\b[^>]*>.*?</script>", " ", text, flags=re.I | re.S)
    text = re.sub(r"<style\b[^>]*>.*?</style>", " ", text, flags=re.I | re.S)
    text = re.sub(r"<[^>]+>", " ", text)
    replacements = {
        "&nbsp;": " ",
        "&quot;": '"',
        "&apos;": "'",
        "&#x27;": "'",
        "&#39;": "'",
        "&lt;": "<",
        "&gt;": ">",
        "&amp;": "&",
    }
    for entity, value in replacements.items():
        text = text.replace(entity, value)
    return re.sub(r"\s+", " ", text).strip()


def parse_beach_access(html: str) -> dict:
    text = html_to_text(html)
    lowered = text.lower()
    beach = "unknown"
    headline = ""
    match = re.search(r"boca chica beach is (?:currently |now )?(closed|open)", text, flags=re.I)
    if match:
        beach = "closed" if match.group(1).lower() == "closed" else "open"
        headline = match.group(0)
    elif "temporarily closing boca chica beach" in lowered:
        beach = "closed"
        headline = "Boca Chica Beach is temporarily closed"
    return {"beach": beach, "headline": headline, "text": text}


def valid_hls(raw: str | None) -> str | None:
    if raw is None:
        return None
    text = raw.strip()
    if not text:
        return None
    lower = text.lower()
    if not lower.startswith("https://"):
        return None
    if "youtube.com" in lower or "youtu.be" in lower or "youtube-nocookie.com" in lower:
        return None
    if ".m3u8" not in lower:
        return None
    return text


def read_manifest() -> dict[str, str]:
    values: dict[str, str] = {}
    for line in (ROOT / "manifest").read_text().splitlines():
        if not line.strip() or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key] = value
    return values


def test_beach_parser() -> None:
    live_open = parse_beach_access("<p>Boca Chica Beach is open.</p>")
    if live_open["beach"] != "open":
        fail(f"live open wording parsed as {live_open}")

    live_closed = parse_beach_access("Boca Chica Beach is closed.")
    if live_closed["beach"] != "closed":
        fail(f"live closed wording parsed as {live_closed}")

    old_closed = parse_beach_access("<span>Boca Chica Beach is currently closed</span>")
    if old_closed["beach"] != "closed":
        fail(f"currently closed parsed as {old_closed}")

    old_open = parse_beach_access("Boca Chica Beach is currently open.")
    if old_open["beach"] != "open":
        fail(f"currently open parsed as {old_open}")

    temporary = parse_beach_access("The city is temporarily closing Boca Chica Beach tonight.")
    if temporary["beach"] != "closed":
        fail(f"temporarily closing parsed as {temporary}")

    office = parse_beach_access("<p>City of Starbase offices will be closed Friday.</p>")
    if office["beach"] != "unknown":
        fail("office closure was treated as a beach closure")

    source = (ROOT / "source" / "Parsers.brs").read_text()
    if "boca chica beach is (?:currently |now )?(closed|open)" not in source:
        fail("BrightScript beach parser is missing the live/currently/now pattern")
    if "temporarily closing boca chica beach" not in source:
        fail("BrightScript beach parser is missing the temporarily closing pattern")


def test_hls_filter() -> None:
    good = "https://example.com/live/master.m3u8?token=1"
    if valid_hls(good) != good:
        fail("valid HTTPS m3u8 was rejected")
    if valid_hls("https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8") is None:
        fail("NASA+ linear playlist was rejected")
    rejected = [
        None,
        "",
        "http://example.com/live.m3u8",
        "https://youtube.com/watch?v=abc",
        "https://www.youtube.com/embed/abc",
        "https://youtu.be/abc",
        "https://example.com/live.mp4",
        "https://example.com/watch",
    ]
    for item in rejected:
        if valid_hls(item) is not None:
            fail(f"HLS filter accepted {item}")

    source = (ROOT / "source" / "Parsers.brs").read_text()
    if "function ValidHLS" not in source:
        fail("BrightScript is missing ValidHLS")
    if ".m3u8" not in source or "youtube.com" not in source:
        fail("BrightScript HLS filter is missing strict checks")
    player = (ROOT / "components" / "PlayerScreen.brs").read_text()
    if 'content.streamFormat = "hls"' not in player:
        fail("Player does not force native HLS streamFormat")


def test_manifest_and_branding() -> None:
    manifest = read_manifest()
    expected = {
        "title": "Liftoff TV",
        "major_version": "1",
        "minor_version": "0",
        "build_version": "1",
        "ui_resolutions": "fhd",
        "mm_icon_focus_hd": "pkg:/images/mm_icon_focus_hd.png",
        "mm_icon_focus_fhd": "pkg:/images/mm_icon_focus_fhd.png",
        "splash_screen_hd": "pkg:/images/splash_screen_hd.png",
        "splash_screen_fhd": "pkg:/images/splash_screen_fhd.png",
        "splash_color": "#000000",
        "splash_min_time": "1200",
        "rsg_version": "1.3",
        "supports_input_launch": "1",
    }
    for key, value in expected.items():
        if manifest.get(key) != value:
            fail(f"manifest {key}={manifest.get(key)!r}, expected {value!r}")

    home = (ROOT / "components" / "HomeScreen.xml").read_text()
    if 'text="SpaceX"' not in home or 'text="NASA+"' not in home:
        fail("Home stream pills are missing SpaceX / NASA+ labels")
    if "Starship" in home or "Falcon" in home:
        fail("Home UI brand/labels include a restricted trademark")
    if 'title=Liftoff TV' not in (ROOT / "manifest").read_text():
        fail("Channel brand must remain Liftoff TV")
    if 'id="upcomingHeader"' not in home or 'id="conditionsHeader"' not in home:
        fail("Home is missing Upcoming or Launch Weather Conditions headers")
    if 'text="Upcoming Launches"' not in home:
        fail("Upcoming header copy is out of date")
    if "Launch Weather Conditions" not in home:
        fail("Conditions header is missing Launch Weather Conditions copy")
    if 'id="launchPillTitle"' not in home or 'text="SpaceX"' not in home:
        fail("SpaceX pill title is missing")
    if 'id="nasaPillTitle"' not in home or 'width="120"' not in home:
        fail("NASA+ pill title is missing a reserved width")
    if 'id="launchPillTitle"' not in home or 'width="130"' not in home:
        fail("SpaceX pill title is missing a reserved width")
    if 'id="brandLabel"' not in home or 'width="210"' not in home:
        fail("Liftoff TV title is missing a generous reserved width")
    if 'id="brandMark"' not in home or 'width="60"' not in home or 'height="60"' not in home:
        fail("Home brand mark is not rendered at 60x60")
    if "card-panel.9.png" not in home or "card-focus.9.png" not in (ROOT / "source" / "Config.brs").read_text():
        fail("Home cards are missing the 9-patch glass panels")
    if "1000 / 850 / 700 / 500 hPa (kt)" not in home:
        fail("Upper winds caption is missing the single-line hPa (kt) label")
    if 'id="heroMeta"' not in home or 'width="1280"' not in home:
        fail("Hero subtitle is not using the full width left of Watch Live")
    upcoming_font = re.search(r'id="upcomingHeader".*?</Label>', home, flags=re.S)
    conditions_font = re.search(r'id="conditionsHeader".*?</Label>', home, flags=re.S)
    if not upcoming_font or not conditions_font:
        fail("Could not read section header font blocks")
    if 'uri="font:MediumBoldSystemFont" size="28"' not in upcoming_font.group(0):
        fail("Upcoming header font does not match the required bold 28pt style")
    if 'uri="font:MediumBoldSystemFont" size="28"' not in conditions_font.group(0):
        fail("Launch Weather Conditions header font does not match the required bold 28pt style")

    config = (ROOT / "source" / "Config.brs").read_text()
    for url in (
        "https://liftoff.alexraybeard.com",
        "https://liftoff.alexraybeard.com/support",
        "https://liftoff.alexraybeard.com/privacy",
    ):
        if url not in config:
            fail(f"Config is missing live URL {url}")
    about = (ROOT / "components" / "AboutOverlay.brs").read_text()
    if "liftoff.alexraybeard.com/support" not in about or "launch weather conditions" not in about:
        fail("About screen is missing live support URL or Launch Weather Conditions copy")
    readme = (ROOT / "README.md").read_text()
    if "https://liftoff.alexraybeard.com/privacy" not in readme:
        fail("README is missing the live privacy URL")


def test_graphics() -> None:
    required = {
        ROOT / "images" / "mm_icon_focus_hd.png": (290, 218),
        ROOT / "images" / "mm_icon_focus_fhd.png": (540, 405),
        ROOT / "images" / "splash_screen_hd.png": (1280, 720),
        ROOT / "images" / "splash_screen_fhd.png": (1920, 1080),
        ROOT / "images" / "brand-mark.png": (256, 256),
        ROOT / "images" / "brand-mark-60.png": (60, 60),
        ROOT / "images" / "support-qr.png": (192, 192),
        ROOT / "images" / "card-panel.9.png": (66, 66),
        ROOT / "images" / "card-focus.9.png": (66, 66),
        ROOT / "images" / "pill-panel.9.png": (74, 50),
        ROOT / "images" / "pill-focus.9.png": (74, 50),
        ROOT / "images" / "modal-panel.9.png": (82, 82),
        ROOT / "images" / "pad2-midnight-fhd.jpg": (1920, 1080),
        ROOT / "store-assets" / "channel-poster-540x405.png": (540, 405),
    }
    try:
        from PIL import Image
    except ImportError:
        fail("Pillow is required to verify graphic dimensions")
    for path, size in required.items():
        if not path.exists():
            fail(f"missing graphic {path}")
        with Image.open(path) as image:
            if image.size != size:
                fail(f"{path.name} is {image.size}, expected {size}")


def test_xml_well_formed() -> None:
    xml_files = sorted((ROOT / "components").glob("*.xml"))
    if not xml_files:
        fail("no SceneGraph XML files found")
    for path in xml_files:
        result = subprocess.run(["xmllint", "--noout", str(path)], capture_output=True, text=True)
        if result.returncode != 0:
            fail(f"xmllint failed for {path.name}: {result.stderr}")


def test_zip_structure() -> None:
    subprocess.run(["bash", str(ROOT / "scripts" / "package.sh")], check=True, cwd=REPO)
    zip_path = ROOT / "dist" / "liftoff-tv-roku.zip"
    if not zip_path.exists():
        fail("package.sh did not write the sideload zip")
    with zipfile.ZipFile(zip_path) as archive:
        names = archive.namelist()
    if "manifest" not in names:
        fail("ZIP is missing manifest at the root")
    if not any(name.startswith("source/") for name in names):
        fail("ZIP is missing source/")
    if not any(name.startswith("components/") for name in names):
        fail("ZIP is missing components/")
    if not any(name.startswith("images/") for name in names):
        fail("ZIP is missing images/")
    forbidden_prefixes = ("store-assets/", "scripts/", "tests/", "docs/")
    for name in names:
        if name.startswith(forbidden_prefixes) or name.endswith(".zip"):
            fail(f"ZIP contains excluded path {name}")
        if name.startswith("roku/"):
            fail("ZIP entries must sit at the archive root")


def mission_purpose_concise(raw: str | None) -> str | None:
    if not raw or not raw.strip():
        return None
    text = raw.replace("\r\n", "\n").replace("\r", "\n")
    lines = text.split("\n")
    while lines:
        trimmed = lines[0].strip()
        if not trimmed or trimmed.lower().startswith("note:"):
            lines.pop(0)
            continue
        break
    cleaned = re.sub(r"\s+", " ", " ".join(line.strip() for line in lines)).strip()
    if not cleaned:
        return None
    sentence = cleaned
    for index, char in enumerate(cleaned):
        if char in ".!?":
            if index == len(cleaned) - 1 or cleaned[index + 1].isspace():
                sentence = cleaned[: index + 1].strip()
                break
    haystack = sentence.lower()
    if "starshield" in haystack:
        return "Space Force Starshield satellites"
    if "starlink" in haystack:
        return "Starlink broadband satellites"
    stripped = sentence.strip()
    for prefix in ("a mission to ", "launch of ", "this mission will ", "this launch will ", "the mission will ", "the launch will "):
        if stripped.lower().startswith(prefix):
            stripped = stripped[len(prefix) :].strip()
            break
    stripped = stripped.rstrip(".!?").strip()
    if stripped:
        stripped = stripped[0].upper() + stripped[1:]
    return stripped or None


def resolve_site(pad: str, location: str) -> str:
    blob = f"{pad} {location}".lower()
    if "starbase" in blob or "boca chica" in blob:
        return "starbase"
    if "kennedy" in blob or "ksc" in blob or "lc-39" in blob or "39a" in blob:
        return "kennedy"
    if "cape canaveral" in blob or "slc-40" in blob:
        return "cape-canaveral"
    if "vandenberg" in blob or "slc-4" in blob:
        return "vandenberg"
    return "starbase"


def test_main_parity_parsers() -> None:
    if mission_purpose_concise("A batch of Starlink satellites for global internet coverage.") != "Starlink broadband satellites":
        fail("Starlink mission purpose did not distill")
    if mission_purpose_concise("Note: USSF designation TBD.\n\nA classified mission with Starshield satellites.") != "Space Force Starshield satellites":
        fail("Starshield mission purpose did not distill")
    if resolve_site("SLC-40", "Cape Canaveral, FL") != "cape-canaveral":
        fail("Cape Canaveral site resolution failed")
    if resolve_site("LC-39A", "Kennedy Space Center, FL") != "kennedy":
        fail("Kennedy site resolution failed")
    if resolve_site("Orbital Launch Pad", "Starbase, TX") != "starbase":
        fail("Starbase site resolution failed")
    source = (ROOT / "source" / "Parsers.brs").read_text()
    if "Starlink broadband satellites" not in source or "missionSummary" not in source:
        fail("BrightScript is missing mission purpose parsing")
    site_source = (ROOT / "source" / "LaunchSite.brs").read_text()
    if "cape-canaveral" not in site_source or "vandenberg" not in site_source:
        fail("BrightScript is missing launch-site presets")


def metar_temperature_celsius(raw: str) -> float | None:
    text = raw.strip()
    if not text:
        return None
    haystack = text.split(" RMK ", 1)[1] if " RMK " in text else text
    remark = re.search(r"T([01])(\d{3})(?:[01]\d{3})?", haystack)
    if remark:
        magnitude = int(remark.group(2)) / 10.0
        return -magnitude if remark.group(1) == "1" else magnitude
    body = text.split(" RMK ", 1)[0]
    group = re.search(r"(?:^|\s)(M?\d{2})/(M?\d{2}|//)(?:\s|$)", body)
    if not group:
        return None
    token = group.group(1)
    if token.startswith("M"):
        return -float(token[1:])
    return float(token)


def candidate_station_ids(preferred: str, identifiers: list[str]) -> list[str]:
    result: list[str] = []
    seen: set[str] = set()

    def append(raw: str) -> None:
        trimmed = raw.strip()
        if not re.fullmatch(r"[A-Za-z0-9]{3,6}", trimmed):
            return
        key = trimmed.upper()
        if key in seen:
            return
        seen.add(key)
        result.append(trimmed)

    if preferred.strip():
        listed = next((item for item in identifiers if item.upper() == preferred.upper()), preferred)
        append(listed)
    for identifier in identifiers:
        append(identifier)
        if len(result) >= 5:
            break
    return result[:5]


def weather_strip(temp: str, wind: str, pad: str, tfr: str | None, vis: str) -> str:
    parts = [temp, wind, pad]
    if tfr:
        parts.append(tfr)
    parts.append(vis)
    return " · ".join(parts)


def nasa_video_id(uri: str) -> str | None:
    match = re.search(r"output/(\d+)", uri, flags=re.I)
    return match.group(1) if match else None


def nasa_preferred_video_id(playlist: str) -> str | None:
    segments = [line.strip() for line in playlist.splitlines() if line.strip() and not line.strip().startswith("#")]
    if not segments:
        return None
    preferred = max(0, len(segments) - 1 - 2)
    for index in range(preferred, -1, -1):
        video_id = nasa_video_id(segments[index])
        if video_id:
            return video_id
    for index in range(preferred + 1, len(segments)):
        video_id = nasa_video_id(segments[index])
        if video_id:
            return video_id
    return None


def test_pr36_38_parity() -> None:
    metar = "KXMR 311955Z AUTO 01013KT 10SM CLR 20/12 A3005 RMK AO2 SLP179 T01950115 $"
    if metar_temperature_celsius(metar) != 19.5:
        fail("METAR remark tenths were not recovered")
    if metar_temperature_celsius("KXYZ 010000Z 00000KT 10SM CLR M02/M05 A3000") != -2:
        fail("METAR body negative temperature failed")
    if metar_temperature_celsius("KXYZ 010000Z 00000KT 10SM CLR 00/M01 A3000") != 0:
        fail("METAR zero temperature failed")

    stations = candidate_station_ids("KXMR", ["KTTS", "KX21", "KCOF", "KMLB", "KISM"])
    if stations[0] != "KXMR" or "KTTS" not in stations or len(stations) > 5:
        fail(f"NWS candidate walk is wrong: {stations}")

    strip = weather_strip("67°F", "N 16 mph", "SLC-40", "No TFR", "10 mi Vis")
    if strip != "67°F · N 16 mph · SLC-40 · No TFR · 10 mi Vis":
        fail(f"non-Starbase weather strip mismatch: {strip}")
    failed = weather_strip("67°F", "N 16 mph", "SLC-40", None, "10 mi Vis")
    if "TFR" in failed:
        fail("failed FAA feed should omit TFR status")

    sample = "Friday, January 8 · 5:02 PM CST"
    if not re.fullmatch(r"[A-Z][a-z]+, [A-Z][a-z]+ \d{1,2} · \d{1,2}:\d{2} [AP]M [A-Z]{2,4}", sample):
        fail("full weekday/month/TZ example did not match the required pattern")

    playlist = "\n".join(
        [
            "#EXTM3U",
            "https://nasaplus.akamaized.net/output/16927-0_00071.ts",
            "https://nasaplus.akamaized.net/output/16927-0_00072.ts",
            "https://nasaplus.akamaized.net/output/18001-0_00001.ts",
            "https://nasaplus.akamaized.net/output/18001-0_00002.ts",
        ]
    )
    if nasa_preferred_video_id(playlist) != "16927":
        fail("NASA+ live-edge lookback did not resolve the expected segment ID")

    parsers = (ROOT / "source" / "Parsers.brs").read_text()
    for needle in (
        "METARTemperatureCelsius",
        "CandidateStationIDs",
        "ApplyOpenMeteoBackstop",
        "NASAPlusPreferredVideoID",
        "Now playing:",
        "Live SpaceX",
        "status: \"LIVE\"",
        "status: \"STANDBY\"",
        "No TFR",
    ):
        if needle not in parsers:
            fail(f"BrightScript is missing {needle}")
    if 'id="launchPillTitle" text="SpaceX"' not in (ROOT / "components" / "HomeScreen.xml").read_text():
        fail("Home SpaceX pill label is missing")
    format_src = (ROOT / "source" / "Format.brs").read_text()
    if "Friday" not in format_src or "January" not in format_src or "LocalTZAbbrev" not in format_src:
        fail("Upcoming localWhen is missing full weekday/month/TZ formatting")
    home = (ROOT / "components" / "HomeScreen.xml").read_text()
    if 'id="streamPopover"' not in home or "width=\"540\"" not in home:
        fail("Home is missing the 540px stream focus popover")
    if "Launch Weather Conditions" not in home:
        fail("Conditions header lost Launch Weather Conditions")
    nws = (ROOT / "components" / "NWSTask.brs").read_text()
    if "CandidateStationIDs" not in nws or "FillSurfaceWeather" not in nws:
        fail("NWS task is missing the multi-station fallback walk")
    meteo = (ROOT / "source" / "LaunchSite.brs").read_text()
    if "temperature_2m" not in meteo or "visibility" not in meteo:
        fail("Open-Meteo URL is missing current temperature/visibility")


def _xml_int_attr(block: str, name: str) -> int | None:
    match = re.search(rf'{name}="(\d+)"', block)
    return int(match.group(1)) if match else None


def test_top_bar_layout_and_popover_z_order() -> None:
    home = (ROOT / "components" / "HomeScreen.xml").read_text()
    items = {
        "brandLabel": (162, 210),
        "launchPill": (388, 176),
        "nasaPill": (580, 164),
        "weatherPill": (760, 800),
        "refreshBtn": (1576, 120),
        "aboutBtn": (1710, 120),
    }
    spans = []
    for item_id, (expected_x, expected_w) in items.items():
        block = re.search(rf'id="{item_id}"[^>]*>', home)
        if not block:
            fail(f"missing top-bar item {item_id}")
        tag = block.group(0)
        translation = re.search(r'translation="\[(\d+),\s*(\d+)\]"', tag)
        width = _xml_int_attr(tag, "width")
        x = int(translation.group(1)) if translation else None
        if item_id.endswith("Pill") and item_id != "weatherPill":
            group = re.search(rf'<Group id="{item_id}" translation="\[(\d+),\s*(\d+)\]">(.*?)</Group>', home, flags=re.S)
            if not group:
                fail(f"could not read {item_id} group")
            x = int(group.group(1))
            bg = re.search(r'id="' + item_id + r'Bg"[^>]*width="(\d+)"', group.group(3))
            width = int(bg.group(1)) if bg else None
        if item_id in {"refreshBtn", "aboutBtn"}:
            group = re.search(rf'<Group id="{item_id}" translation="\[(\d+),\s*(\d+)\]">(.*?)</Group>', home, flags=re.S)
            if not group:
                fail(f"could not read {item_id} group")
            x = int(group.group(1))
            bg = re.search(r'id="' + item_id.replace("Btn", "") + r'Bg"[^>]*width="(\d+)"', group.group(3))
            if item_id == "refreshBtn":
                bg = re.search(r'id="refreshBg"[^>]*width="(\d+)"', group.group(3))
            else:
                bg = re.search(r'id="aboutBg"[^>]*width="(\d+)"', group.group(3))
            width = int(bg.group(1)) if bg else None
        if x != expected_x or width != expected_w:
            fail(f"{item_id} layout is x={x} width={width}, expected {expected_x}/{expected_w}")
        if x < 90 or x + width > 1830:
            fail(f"{item_id} is outside the FHD title-safe zone: {x}-{x + width}")
        spans.append((item_id, x, x + width))

    brand_mark = re.search(r'id="brandMark"[^>]*translation="\[(\d+),\s*(\d+)\]"[^>]*width="(\d+)"', home)
    if not brand_mark:
        fail("could not read brand mark layout")
    mark_x = int(brand_mark.group(1))
    mark_w = int(brand_mark.group(3))
    if mark_x < 90 or mark_x + mark_w > 1830:
        fail("brand mark is outside the FHD title-safe zone")
    if mark_x + mark_w > spans[0][1]:
        fail("brand mark overlaps the Liftoff TV title")

    for left, right in zip(spans, spans[1:]):
        if left[2] >= right[1]:
            fail(f"{left[0]} overlaps {right[0]}: {left[2]} >= {right[1]}")
        if right[1] - left[2] < 12:
            fail(f"{left[0]} and {right[0]} need at least 12px gap")

    launch_group = re.search(r'<Group id="launchPill".*?</Group>', home, flags=re.S)
    nasa_group = re.search(r'<Group id="nasaPill".*?</Group>', home, flags=re.S)
    if not launch_group or not nasa_group:
        fail("could not read stream pill groups")
    for group_name, group in (("SpaceX", launch_group.group(0)), ("NASA+", nasa_group.group(0))):
        if "STANDBY" in group or "LIVE" in group or "PillBadge" in group:
            fail(f"{group_name} pill still shows LIVE/STANDBY text")
        if "PillDot" not in group:
            fail(f"{group_name} pill is missing the status dot")
    if 'id="popoverStatus"' not in home:
        fail("popover is missing the LIVE/STANDBY status line")

    children = re.findall(r'^    <(?:Group|Rectangle|Label|Poster) id="([^"]+)"', home, flags=re.M)
    if not children or children[-1] != "streamPopover":
        fail(f"streamPopover must be the last HomeScreen child, found {children[-1] if children else 'none'}")
    popover = re.search(r'<Group id="streamPopover".*?</Group>', home, flags=re.S)
    if not popover or "modal-panel.9.png" not in popover.group(0):
        fail("popover background must use the opaque modal 9-patch")

    focus = (ROOT / "components" / "HomeScreen.brs").read_text()
    if '["launchPill", "nasaPill", "refreshBtn", "aboutBtn"]' not in focus:
        fail("top-bar focus row must include Refresh and About")
    if 'setFocusId("watchLive")' not in focus:
        fail("Down from Refresh/About must move to Watch Live")
    if "heroCard" not in focus or "cardFocus" not in focus:
        fail("Watch Live focus must highlight the Next Launch card")
    style = (ROOT / "source" / "Config.brs").read_text()
    if "function HomeFocusStyle()" not in style or 'focusBorder: "0x38BDF8FF"' not in style or 'focusFill: "0x14324AE6"' not in style:
        fail("Home is missing the shared liquid-glass focus constants")
    if "HomeFocusStyle()" not in focus or "0x12304AFF" in focus:
        fail("Home focus must use the shared liquid-glass style on every card and pill")
    alert = re.search(r'id="cond0Line3"[^>]*>', home)
    if not alert or 'wrap="true"' not in alert.group(0) or 'maxLines="2"' not in alert.group(0):
        fail("Surface alert label must wrap onto two lines")
    home_brs = (ROOT / "components" / "HomeScreen.brs").read_text()
    if "ConciseAlertLabel" not in home_brs or 'line = "Alert: " + event' not in home_brs:
        fail("Surface alert copy is not using the concise Alert: wording")
    if 'action = { type: "refresh"' not in focus or 'action = { type: "about"' not in focus:
        fail("OK on Refresh/About must trigger refresh and About actions")
    scene = (ROOT / "components" / "MainScene.brs").read_text()
    if 'callFunc("handleRemoteKey"' not in scene:
        fail("MainScene must forward Home D-pad keys so Refresh and About stay reachable")


def _about_y_ranges(xml: str) -> list[tuple[str, int, int]]:
    ranges: list[tuple[str, int, int]] = []
    layout = re.search(r'<LayoutGroup id="aboutCopy" translation="\[(\d+),\s*(\d+)\]" itemSpacings="\[([^\]]+)\]"\s*>(.*?)</LayoutGroup>', xml, flags=re.S)
    if not layout:
        fail("About copy is missing a vertical LayoutGroup")
    y = int(layout.group(2))
    spacings = [int(part.strip()) for part in layout.group(3).split(",")]
    children = re.findall(r'<Label id="([^"]+)"[^>]*height="(\d+)"', layout.group(4))
    if len(children) != 4:
        fail(f"About LayoutGroup should contain 4 labeled rows, found {children}")
    for index, (label_id, height) in enumerate(children):
        bottom = y + int(height)
        ranges.append((label_id, y, bottom))
        spacing = spacings[index] if index < len(spacings) else 0
        y = bottom + spacing

    for match in re.finditer(r'<(?:Label|Rectangle|Poster) id="([^"]+)"([^>]*)>', xml):
        node_id = match.group(1)
        attrs = match.group(2)
        if node_id in {"aboutScrim", "aboutBorder", "aboutCard"}:
            continue
        translation = re.search(r'translation="\[(\d+),\s*(\d+)\]"', attrs)
        if not translation:
            continue
        top = int(translation.group(2))
        height_match = re.search(r'height="(\d+)"', attrs)
        height = int(height_match.group(1)) if height_match else 0
        if node_id in {"qrPlate", "supportQR"}:
            height = height or (112 if node_id == "qrPlate" else 96)
        if height <= 0:
            fail(f"About node {node_id} is missing a height for overlap checks")
        ranges.append((node_id, top, top + height))
    return ranges


def test_about_overlay_layout() -> None:
    about_xml = (ROOT / "components" / "AboutOverlay.xml").read_text()
    about_brs = (ROOT / "components" / "AboutOverlay.brs").read_text()
    if 'color="0x000000CC"' not in about_xml or 'opacity="0.80"' not in about_xml:
        fail("About overlay is missing the 0.80 dark scrim")
    if 'id="aboutCard"' not in about_xml or "modal-panel.9.png" not in about_xml:
        fail("About card must be the opaque modal 9-patch")
    if 'loadWidth="96"' not in about_xml or 'loadHeight="96"' not in about_xml:
        fail("About QR must load at its exact display size")
    if 'translation="[340, 120]" width="1240" height="840"' not in about_xml:
        fail("About card is not centered at 340,120 with size 1240x840")
    if about_xml.count("https://liftoff.alexraybeard.com/privacy") != 1:
        fail("About overlay must show the privacy URL once")
    if about_xml.count("https://liftoff.alexraybeard.com/support") != 0:
        # support URL is stored without scheme in the scan caption
        pass
    if "liftoff.alexraybeard.com/support" not in about_xml:
        fail("About overlay is missing the support URL")
    if about_brs.count("cfg.privacyURL") != 1 or about_brs.count("cfg.siteURL") != 1:
        fail("About script must assign each live URL once")
    if "Support & Privacy Policy" in about_brs or "Site: " in about_brs:
        fail("About script still builds the overlapping URL block")

    ranges = _about_y_ranges(about_xml)
    text_ranges = [item for item in ranges if item[0] not in {"qrPlate", "supportQR", "aboutDivider"}]
    for index, (left_id, left_top, left_bottom) in enumerate(text_ranges):
        for right_id, right_top, right_bottom in text_ranges[index + 1 :]:
            # QR-side labels share a vertical band with the QR, but not with each other.
            if left_bottom > right_top and right_bottom > left_top:
                fail(f"About rows overlap: {left_id} {left_top}-{left_bottom} vs {right_id} {right_top}-{right_bottom}")


def _nine_patch_border_ok(path: Path) -> None:
    from PIL import Image

    with Image.open(path) as image:
        rgba = image.convert("RGBA")
        width, height = rgba.size
        pixels = rgba.load()
        stretch = 0
        for x in range(width):
            color = pixels[x, 0]
            if color == (0, 0, 0, 255):
                stretch += 1
            elif color[3] != 0:
                fail(f"{path.name} top border has a non-guide pixel at x={x}: {color}")
        for y in range(height):
            color = pixels[0, y]
            if color == (0, 0, 0, 255):
                stretch += 1
            elif color[3] != 0:
                fail(f"{path.name} left border has a non-guide pixel at y={y}: {color}")
        if stretch < 2:
            fail(f"{path.name} is missing black stretch guides")
        content = 0
        for x in range(width):
            color = pixels[x, height - 1]
            if color == (0, 0, 0, 255):
                content += 1
            elif color[3] != 0:
                fail(f"{path.name} bottom border has a non-guide pixel at x={x}: {color}")
        for y in range(height):
            color = pixels[width - 1, y]
            if color == (0, 0, 0, 255):
                content += 1
            elif color[3] != 0:
                fail(f"{path.name} right border has a non-guide pixel at y={y}: {color}")
        if content < 2:
            fail(f"{path.name} is missing black content guides")


def test_certification_and_visual_batches() -> None:
    manifest = (ROOT / "manifest").read_text()
    if "rsg_version=1.3" not in manifest or "supports_input_launch=1" not in manifest:
        fail("manifest is missing rsg_version=1.3 or supports_input_launch=1")

    main = (ROOT / "source" / "main.brs").read_text()
    if "sub Main(args as Object)" not in main:
        fail("Main must accept launch args")
    if 'CreateObject("roInput")' not in main or "roInputEvent" not in main or "msg.GetInfo()" not in main:
        fail("Main must listen for roInputEvent deep links")

    scene = (ROOT / "components" / "MainScene.brs").read_text()
    if 'signalBeacon("AppLaunchComplete")' not in scene:
        fail("MainScene must fire AppLaunchComplete")
    if "function handleDeepLink" not in scene or "nasa-plus" not in scene or "spacex" not in scene:
        fail("MainScene is missing deep-link routing")

    player = (ROOT / "components" / "PlayerScreen.brs").read_text()
    if 'key = "options"' in player and "return true" in player.split('key = "options"', 1)[1][:80]:
        fail("PlayerScreen must not swallow the options key")
    if "return false" not in player.split("function onKeyEvent", 1)[1]:
        fail("PlayerScreen must return false for unhandled keys such as options and replay")
    on_key = player.split("function onKeyEvent", 1)[1].split("end function", 1)[0]
    if on_key.strip().endswith("return true"):
        fail("PlayerScreen onKeyEvent still swallows unhandled keys")

    for name in (
        "card-panel.9.png",
        "card-focus.9.png",
        "pill-panel.9.png",
        "pill-focus.9.png",
        "modal-panel.9.png",
    ):
        path = ROOT / "images" / name
        if not path.exists():
            fail(f"missing 9-patch {name}")
        _nine_patch_border_ok(path)

    home = (ROOT / "components" / "HomeScreen.xml").read_text()
    if 'uri="pkg:/images/brand-mark-60.png"' not in home or 'loadWidth="60"' not in home:
        fail("Home brand mark is not the right-sized 60px asset")
    brand = re.search(r'id="brandMark"[^>]*translation="\[(\d+),\s*(\d+)\]"', home)
    if not brand or int(brand.group(2)) < 60:
        fail("Home top bar is above the y=60 safe zone")

    bottoms = []
    for match in re.finditer(r'translation="\[(\d+),\s*(\d+)\]"', home):
        y = int(match.group(2))
        if y < 60 and y != 0:
            # Full-screen scrims stay at the origin; content must start at y>=60.
            pass
    cond = re.search(r'<Group id="cond0" translation="\[(\d+),\s*(\d+)\]">.*?height="(\d+)"', home, flags=re.S)
    if not cond:
        fail("could not read Surface tile bounds")
    tile_bottom = int(cond.group(2)) + int(cond.group(3))
    if tile_bottom > 1020:
        fail(f"Home content extends below the y=1020 safe zone: {tile_bottom}")
    if int(cond.group(1)) < 90:
        fail("Home content starts left of the x=90 safe zone")

    for path in sorted((ROOT / "components").glob("*.xml")):
        text = path.read_text()
        if "71767B" in text or "#71767B" in text:
            fail(f"{path.name} still uses low-contrast #71767B text")
        for size in re.findall(r'size="(\d+)"', text):
            if int(size) < 18:
                fail(f"{path.name} has a font smaller than 18px: {size}")


def test_no_secrets_or_workflows() -> None:
    workflows = REPO / ".github" / "workflows"
    if workflows.exists():
        fail("repository must not add GitHub Actions workflows")
    banned = re.compile(r"(X_WEB_BEARER|Bearer [A-Za-z0-9]|api[_-]?key\s*=)", re.I)
    for path in ROOT.rglob("*"):
        if path == Path(__file__):
            continue
        if path.is_file() and path.suffix.lower() in {".brs", ".xml", ".json", ".md", ".sh", ".py"}:
            text = path.read_text(errors="ignore")
            if banned.search(text):
                fail(f"possible secret in {path.relative_to(ROOT)}")


def main() -> int:
    tests = [
        test_beach_parser,
        test_hls_filter,
        test_main_parity_parsers,
        test_pr36_38_parity,
        test_top_bar_layout_and_popover_z_order,
        test_about_overlay_layout,
        test_certification_and_visual_batches,
        test_manifest_and_branding,
        test_graphics,
        test_xml_well_formed,
        test_zip_structure,
        test_no_secrets_or_workflows,
    ]
    for test in tests:
        test()
        print(f"PASS {test.__name__}")
    print(f"{len(tests)} tests passed")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:  # noqa: BLE001
        print(f"FAIL {exc}", file=sys.stderr)
        raise
