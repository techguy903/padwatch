# Liftoff TV Public App Store & MVP QA checklist

Locked checks before a TestFlight or App Store submission. A row is done only when it was exercised on an Apple TV, not only in the simulator.

## Trademark hygiene (Guideline 5.2.1)

- [ ] The product name on the home screen and in App Store Connect is Liftoff TV. The bundle id is `com.liftofftv.tvos`.
- [ ] The app icon, top shelf art, and in-app branding do not use SpaceX, Starship, Falcon, NASA, or SpaceX or NASA logos or trade dress.
- [ ] Settings → About shows the unofficial disclaimer: Liftoff TV is not affiliated with, endorsed by, or sponsored by SpaceX or NASA.
- [ ] Launch titles that contain a third-party vehicle name are shown as schedule data, not as the app's own brand.

## Stream rights (Guideline 5.2.3)

- [ ] Playback is in-app HLS only. There is no web view, no YouTube handoff, and no social-post scraping.
- [ ] YouTube and non-`https` URLs are rejected and never become the current item.
- [ ] `DefaultStreams.json` contains only URLs that were fetched in this change and returned HTTP 200 `#EXTM3U` with playable variant playlists. Empty slots stay `null`.
- [ ] The NASA+ slot is the verified NASA+ linear master. Launch Broadcast stays empty until a live direct HLS URL is discovered, a media key resolves, or `catalog/streams.json` publishes a rights-cleared `.m3u8`.
- [ ] A fresh install with no catalog override fetches `https://padwatch-catalog.alexbeard903.workers.dev/streams.json`. Offline, the app keeps the cached catalog or bundled `DefaultStreams.json`.
- [ ] An optional X API token stays in the Keychain and is sent only as an `Authorization` header for a configured media key.

## No-launch completeness (Guidelines 2.1 and 4.2)

- [ ] Cold launch with no upcoming orbital flight still shows the countdown shell, the status pill, Watch Live, the streams shelf, and all four condition tiles.
- [ ] Watch Live plays a live SpaceX direct HLS stream when one is discovered, otherwise the bundled NASA+ HLS stream, without any user-entered URL.
- [ ] A failed, ended, or 15-second stalled stream replaces the spinner with the fallback slate. Switch to NASA+ (or Switch Stream) is focused, with Back to Home beside it.
- [ ] Switching streams, pinning the mini HUD, and returning Home still works when the schedule is empty.

## Four feeds, cached independently

- [ ] Surface, upper winds, beach & road, and airspace each show their own value and `Last updated` line.
- [ ] Forcing one feed to fail leaves the other three on screen with their previous values.
- [ ] A stale tile is labeled as cached and does not blank a fresh sibling.
- [ ] Pulling the app forward again refreshes each feed on its own TTL. A failed refresh keeps the last good payload and its original timestamp.
- [ ] Leaving Liftoff TV on Home for more than 5 minutes updates Launch Weather Conditions and the launch schedule (including a NET slip) without relaunching. A quick trip to the Apple TV home screen does not stack extra refreshes.

## Siri Remote focus and Menu stack

- [ ] Cold launch focuses Watch Live. Select opens the player when SpaceX is live, or the SpaceX standby modal when SpaceX is standing by.
- [ ] Dismissing the player returns focus to the control that opened it: Watch Live, or the specific stream pill.
- [ ] About and Refresh sit at the top-right after the 24 pt Starbase readout as fixed circular buttons. Focusing either one shows an 18–20 pt caption below the circle and does not shift the top bar. At 1080p the Upcoming row and the four Launch Weather Conditions tiles sit inside the safe area with a uniform 36 pt gap and no dead space between those sections.
- [ ] Home shows the Pad 2 at Midnight standby background whenever SpaceX is not playing live, with a left readability scrim and a bottom fade into black. Focusing NASA+ shows the Now Playing preview with no technical stream badges. Focusing SpaceX shows a matching 540 pt preview: live titles as `Now playing: …`, or `Standing by` plus the next launch when the stream is offline. Both popovers stay inside the 1080p safe area.
- [ ] Focused Watch Live, SpaceX / NASA+ pills, Refresh / About, Upcoming, and Conditions cards use the monochrome Focused Liquid Glass treatment.
- [ ] Play/Pause toggles the current item. Menu closes an overlay first, then leaves the player, then leaves Home for the Apple TV home screen.
- [ ] Swipe up opens the horizontal stream shelf along the bottom. Swipe down opens the HUD, which dismisses itself after about 10 seconds. The gesture hint fades after about 5 seconds of playback.

## Pre-TestFlight Apple TV soak

Run on Apple TV 4K at 1080p, tvOS 17 or newer, for a full evening with the network left as the reviewer will have it.

- [ ] `swift test` in `Packages/PadWatchCore` is green, and the unsigned `appletvsimulator` build succeeds.
- [ ] Watch the bundled NASA+ stream for at least 15 minutes. The display stays awake while video is playing.
- [ ] Leave playback (Menu) and let a stream play to completion. The Apple TV is allowed to sleep again after end, stall fallback, or dismiss.
- [ ] Pull the network for more than 15 seconds during playback. The fallback slate appears with Switch to NASA+ or Switch Stream, not an endless spinner.
- [ ] Rejoin the network, switch streams from the slate, and confirm the shelf stays a single horizontal row with three or four feeds.
- [ ] Confirm About, the unofficial disclaimer, and the four condition tiles after the soak. No tile is blank because a sibling failed.
