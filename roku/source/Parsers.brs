function ValidHLS(raw as dynamic) as dynamic
    text = SafeString(raw).Trim()
    if text = "" then return invalid
    lower = LCase(text)
    if Left(lower, 8) <> "https://" then return invalid
    if Instr(1, lower, "youtube.com") > 0 then return invalid
    if Instr(1, lower, "youtu.be") > 0 then return invalid
    if Instr(1, lower, "youtube-nocookie.com") > 0 then return invalid
    if Instr(1, lower, ".m3u8") = 0 then return invalid
    return text
end function

function StreamIsLive(entry as object) as boolean
    if entry = invalid then return false
    hls = ValidHLS(entry.hlsURL)
    if hls = invalid then return false
    if entry.initiallyLive = true then return true
    if entry.badge = "LIVE" then return true
    return false
end function

function NormalizeCatalogEntry(raw as object) as object
    cfg = LiftoffConfig()
    id = SafeString(raw.id)
    title = DisplayStreamTitle(id, raw.title)
    hls = ValidHLS(raw.hlsURL)
    standby = ValidHLS(raw.replayOrStandbyURL)
    initiallyLive = (raw.initiallyLive = true)
    live = (hls <> invalid) and initiallyLive
    badge = "STANDBY"
    if live then badge = "LIVE"
    return {
        id: id
        title: title
        subtitle: raw.subtitle
        provider: SafeString(raw.provider)
        hlsURL: hls
        replayOrStandbyURL: standby
        initiallyLive: initiallyLive
        badge: badge
        description: raw.description
        scheduledStartISO8601: raw.scheduledStartISO8601
        scheduledEndISO8601: raw.scheduledEndISO8601
        sourceURL: raw.sourceURL
    }
end function

function ParseCatalog(body as string) as object
    parsed = ParseJson(body)
    entries = []
    if parsed <> invalid and parsed.entries <> invalid
        for each raw in parsed.entries
            if raw <> invalid and SafeString(raw.id) <> ""
                entries.Push(NormalizeCatalogEntry(raw))
            end if
        end for
    end if
    if entries.Count() = 0
        for each raw in DefaultCatalogEntries()
            entries.Push(NormalizeCatalogEntry(raw))
        end for
    end if
    return entries
end function

function FindStream(entries as object, id as string) as object
    if entries = invalid then return invalid
    for each entry in entries
        if entry.id = id then return entry
    end for
    return invalid
end function

function PlayableURL(entry as object) as dynamic
    if entry = invalid then return invalid
    live = ValidHLS(entry.hlsURL)
    if live <> invalid and (entry.badge = "LIVE" or entry.initiallyLive = true)
        return live
    end if
    return ValidHLS(entry.replayOrStandbyURL)
end function

function HtmlToText(html as string) as string
    text = html.Replace(Chr(10), " ").Replace(Chr(13), " ").Replace(Chr(9), " ")
    scriptRe = CreateObject("roRegex", "<script\b[^>]*>.*?</script>", "i")
    styleRe = CreateObject("roRegex", "<style\b[^>]*>.*?</style>", "i")
    tagRe = CreateObject("roRegex", "<[^>]+>", "")
    text = scriptRe.ReplaceAll(text, " ")
    text = styleRe.ReplaceAll(text, " ")
    text = tagRe.ReplaceAll(text, " ")
    text = text.Replace("&nbsp;", " ")
    text = text.Replace("&quot;", Chr(34))
    text = text.Replace("&apos;", "'")
    text = text.Replace("&#x27;", "'")
    text = text.Replace("&#39;", "'")
    text = text.Replace("&lt;", "<")
    text = text.Replace("&gt;", ">")
    text = text.Replace("&amp;", "&")
    spaceRe = CreateObject("roRegex", "\s+", "")
    return spaceRe.ReplaceAll(text, " ").Trim()
end function

function ParseBeachAccess(html as string) as object
    text = HtmlToText(html)
    lowered = LCase(text)
    beach = "unknown"
    headline = ""

    ' Live page wording is "Boca Chica Beach is open." / "closed".
    ' Older pages used "currently open/closed" and "temporarily closing".
    statusRe = CreateObject("roRegex", "boca chica beach is (?:currently |now )?(closed|open)", "i")
    match = statusRe.Match(text)
    if match.Count() >= 2
        status = LCase(match[1])
        if status = "closed"
            beach = "closed"
        else
            beach = "open"
        end if
        headline = match[0]
    else if Instr(1, lowered, "temporarily closing boca chica beach") > 0
        beach = "closed"
        headline = "Boca Chica Beach is temporarily closed"
    end if

    road = ParseRoadState(text)
    windows = ParseClosureWindows(text)
    detail = ParseOrderDetail(text)
    empty = (beach = "unknown" and road = "unknown" and windows.Count() = 0 and headline = "" and detail = invalid)
    return {
        beach: beach
        road: road
        headline: headline
        windows: windows
        detail: detail
        empty: empty
        summaryLine: "Beach " + AccessLabel(beach)
        roadLine: RoadLabel(road)
    }
end function

function AccessLabel(state as string) as string
    if state = "open" then return "Open"
    if state = "closed" then return "Closed"
    if state = "restricted" then return "Restricted"
    return "Unknown"
end function

function RoadLabel(state as string) as string
    if state = "open" then return "Hwy 4 Open"
    if state = "closed" then return "Hwy 4 Closed"
    if state = "restricted" then return "Hwy 4 Delayed"
    return "Hwy 4 Unknown"
end function

function ParseRoadState(text as string) as string
    lowered = LCase(text)
    marker = Instr(1, lowered, "road updates")
    if marker = 0
        if Instr(1, lowered, "no road delay") > 0 then return "open"
        return "unknown"
    end if
    slice = Mid(lowered, marker)
    if Len(slice) > 600 then slice = Left(slice, 600)
    if Instr(1, slice, "no road delay") > 0 then return "open"
    if Instr(1, slice, "highway 4") > 0 and Instr(1, slice, "clos") > 0 then return "closed"
    if Instr(1, slice, "road") > 0 and Instr(1, slice, "clos") > 0 then return "closed"
    if Instr(1, slice, "delay") > 0 then return "restricted"
    return "unknown"
end function

function ParseClosureWindows(text as string) as object
    windows = []
    re = CreateObject("roRegex", "Primary:\s*(.+?)(?=\s+Primary:|\s+Road Updates|$)", "i")
    matches = re.MatchAll(text)
    if matches = invalid then return windows
    for each match in matches
        if match.Count() >= 2
            window = match[1].Trim()
            if window <> "" then windows.Push(window)
        end if
    end for
    return windows
end function

function ParseOrderDetail(text as string) as dynamic
    re = CreateObject("roRegex", "Order No\.\s*[A-Za-z0-9-]+", "i")
    match = re.Match(text)
    if match.Count() >= 1 and match[0] <> ""
        return "City order " + match[0]
    end if
    return invalid
end function

function LaunchStatusFrom(status as object) as string
    if status = invalid then return "unknown"
    blob = LCase(SafeString(status.abbrev) + " " + SafeString(status.name))
    if Instr(1, blob, "scrub") > 0 then return "scrubbed"
    id = SafeInt(status.id, -1)
    if id = 1 then return "go"
    if id = 2 or id = 8 then return "tbd"
    if id = 3 then return "success"
    if id = 4 or id = 7 then return "failure"
    if id = 5 then return "hold"
    if id = 6 then return "inFlight"
    if Instr(1, blob, "hold") > 0 then return "hold"
    if Instr(1, blob, "in flight") > 0 or Instr(1, blob, "inflight") > 0 then return "inFlight"
    if Instr(1, blob, "success") > 0 then return "success"
    if Instr(1, blob, "fail") > 0 then return "failure"
    if Instr(1, blob, "go") > 0 then return "go"
    return "unknown"
end function

function IsOrbitalLaunch(launch as object) as boolean
    provider = LCase(SafeString(launch.provider).Trim())
    providerID = SafeInt(launch.providerID, -1)
    if provider <> "spacex" and providerID <> 121 then return false
    orbit = LCase(SafeString(launch.orbit).Trim())
    if orbit = "" then return true
    if orbit = "sub" or orbit = "so" or Instr(1, orbit, "suborbital") > 0 then return false
    return true
end function

function ParseLaunchLibrary(body as string) as object
    parsed = ParseJson(body)
    launches = []
    if parsed = invalid or parsed.results = invalid then return launches
    for each raw in parsed.results
        providerName = ""
        providerID = invalid
        if raw.launch_service_provider <> invalid
            providerName = SafeString(raw.launch_service_provider.name)
            providerID = raw.launch_service_provider.id
        end if
        vehicle = invalid
        if raw.rocket <> invalid and raw.rocket.configuration <> invalid
            vehicle = raw.rocket.configuration.name
        end if
        mission = invalid
        missionDescription = invalid
        missionType = invalid
        orbit = invalid
        if raw.mission <> invalid
            mission = raw.mission.name
            missionDescription = raw.mission.description
            missionType = raw.mission.type
            if raw.mission.orbit <> invalid
                if raw.mission.orbit.abbrev <> invalid
                    orbit = raw.mission.orbit.abbrev
                else
                    orbit = raw.mission.orbit.name
                end if
            end if
        end if
        pad = invalid
        location = invalid
        padLatitude = invalid
        padLongitude = invalid
        if raw.pad <> invalid
            pad = raw.pad.name
            padLatitude = FlexibleFloat(raw.pad.latitude)
            padLongitude = FlexibleFloat(raw.pad.longitude)
            if raw.pad.location <> invalid then location = raw.pad.location.name
        end if
        launch = {
            id: SafeString(raw.id)
            name: SafeString(raw.name)
            provider: providerName
            providerID: providerID
            vehicle: vehicle
            mission: mission
            missionDescription: missionDescription
            missionType: missionType
            orbit: orbit
            pad: pad
            location: location
            padLatitude: padLatitude
            padLongitude: padLongitude
            net: ParseISOSeconds(raw.net)
            windowStart: ParseISOSeconds(raw.window_start)
            windowEnd: ParseISOSeconds(raw.window_end)
            status: LaunchStatusFrom(raw.status)
            missionSummary: MissionPurposeSummary(missionDescription, missionType, orbit)
        }
        if IsOrbitalLaunch(launch) then launches.Push(launch)
    end for
    return SortLaunches(launches)
end function

function SortLaunches(launches as object) as object
    ' Insertion sort keeps BrightScript simple and the list is small.
    sorted = []
    for each launch in launches
        inserted = false
        nextList = []
        for each existing in sorted
            if not inserted and LaunchComesBefore(launch, existing)
                nextList.Push(launch)
                inserted = true
            end if
            nextList.Push(existing)
        end for
        if not inserted then nextList.Push(launch)
        sorted = nextList
    end for
    return sorted
end function

function LaunchComesBefore(left as object, right as object) as boolean
    if left.net <> invalid and right.net <> invalid
        if left.net <> right.net then return left.net < right.net
        return left.name < right.name
    end if
    if left.net = invalid and right.net <> invalid then return false
    if left.net <> invalid and right.net = invalid then return true
    return left.name < right.name
end function

function SelectHero(launches as object) as object
    if launches = invalid or launches.Count() = 0 then return invalid
    now = NowSeconds()
    inFlight = invalid
    for each launch in launches
        if launch.status = "inFlight"
            if inFlight = invalid or (launch.net <> invalid and (inFlight.net = invalid or launch.net > inFlight.net))
                inFlight = launch
            end if
        end if
    end for
    if inFlight <> invalid then return inFlight

    upcoming = invalid
    recent = invalid
    for each launch in launches
        if launch.net <> invalid
            if launch.net >= now
                if upcoming = invalid or launch.net < upcoming.net then upcoming = launch
            else
                if recent = invalid or launch.net > recent.net then recent = launch
            end if
        end if
    end for
    if upcoming <> invalid then return upcoming
    if recent <> invalid then return recent
    return launches[0]
end function

function FollowOnLaunches(launches as object, hero as object) as object
    now = NowSeconds()
    remaining = []
    if launches = invalid then return remaining
    for each launch in launches
        skip = false
        if hero <> invalid and launch.id = hero.id then skip = true
        if launch.status = "success" or launch.status = "failure" then skip = true
        if launch.status <> "inFlight" and launch.net <> invalid and launch.net < now then skip = true
        if not skip then remaining.Push(launch)
    end for
    return SortLaunches(remaining)
end function

function ParseNWSObservation(stationID as string, observation as object, alerts as object) as object
    props = observation
    if observation <> invalid and observation.properties <> invalid then props = observation.properties
    summary = ""
    tempF = invalid
    windMph = invalid
    gustMph = invalid
    windDir = invalid
    humidity = invalid
    visibility = invalid
    observedAt = invalid
    if props <> invalid
        summary = SafeString(props.textDescription).Trim()
        if props.temperature <> invalid then tempF = FahrenheitFromCelsius(props.temperature.value)
        if tempF = invalid and props.rawMessage <> invalid
            recovered = METARTemperatureCelsius(SafeString(props.rawMessage))
            if recovered <> invalid then tempF = FahrenheitFromCelsius(recovered)
        end if
        windMph = QuantityToMph(props.windSpeed)
        gustMph = QuantityToMph(props.windGust)
        if props.windDirection <> invalid then windDir = SafeFloat(props.windDirection.value)
        if props.relativeHumidity <> invalid then humidity = SafeFloat(props.relativeHumidity.value)
        visibility = QuantityToMiles(props.visibility)
        observedAt = ParseISOSeconds(props.timestamp)
    end if
    alertList = []
    if alerts <> invalid and alerts.features <> invalid
        for each feature in alerts.features
            if feature.properties <> invalid
                event = SafeString(feature.properties.event).Trim()
                if event <> ""
                    alertList.Push({
                        id: SafeString(feature.properties.id)
                        event: event
                        severity: feature.properties.severity
                        headline: feature.properties.headline
                    })
                end if
            end if
        end for
    end if
    return {
        stationID: stationID
        summary: summary
        temperatureFahrenheit: tempF
        windSpeedMPH: windMph
        windGustMPH: gustMph
        windDirectionDegrees: windDir
        humidityPercent: humidity
        visibilityMiles: visibility
        alerts: alertList
        observedAt: observedAt
    }
end function

function ParseOpenMeteo(body as string) as object
    parsed = ParseJson(body)
    if parsed = invalid then return invalid
    current = parsed.current
    hourly = parsed.hourly
    surfaceSpeed = invalid
    surfaceGust = invalid
    surfaceDir = invalid
    surfaceTempC = invalid
    surfaceVisM = invalid
    observed = invalid
    if current <> invalid
        surfaceSpeed = SafeFloat(current.wind_speed_10m)
        surfaceGust = SafeFloat(current.wind_gusts_10m)
        surfaceDir = SafeFloat(current.wind_direction_10m)
        surfaceTempC = SafeFloat(current.temperature_2m)
        surfaceVisM = SafeFloat(current.visibility)
        observed = current.time
    end if
    index = 0
    if hourly <> invalid and hourly.time <> invalid and hourly.time.Count() > 0 and observed <> invalid
        best = 0
        bestDelta = 999999
        for i = 0 to hourly.time.Count() - 1
            if hourly.time[i] = observed
                best = i
                exit for
            end if
            ' Prefer the first hour at or after the current stamp when exact match is missing.
            if hourly.time[i] <= observed then best = i
        end for
        index = best
        unused = bestDelta
    end if
    levels = []
    ids = ["1000", "850", "700", "500"]
    for each id in ids
        speedKey = "wind_speed_" + id + "hPa"
        dirKey = "wind_direction_" + id + "hPa"
        speed = invalid
        direction = invalid
        if hourly <> invalid and hourly[speedKey] <> invalid and index < hourly[speedKey].Count()
            speed = SafeFloat(hourly[speedKey][index])
        end if
        if hourly <> invalid and hourly[dirKey] <> invalid and index < hourly[dirKey].Count()
            direction = SafeFloat(hourly[dirKey][index])
        end if
        levels.Push({
            id: id
            label: id + " hPa"
            speedKnots: speed
            directionDegrees: direction
        })
    end for
    return {
        surfaceSpeedKnots: surfaceSpeed
        surfaceGustKnots: surfaceGust
        surfaceDirectionDegrees: surfaceDir
        surfaceTemperatureCelsius: surfaceTempC
        surfaceVisibilityMeters: surfaceVisM
        upperLevels: levels
        observedAt: observed
    }
end function

function MentionsStarbaseArea(text as string) as boolean
    return MentionsSiteArea(text, StarbaseSite())
end function

function MentionsSiteArea(text as string, site as object) as boolean
    lowered = LCase(text)
    terms = SiteTFRTerms(site)
    for each term in terms
        if Instr(1, lowered, term) > 0 then return true
    end for
    return false
end function

function TFRKind(typeName as dynamic) as string
    upper = UCase(SafeString(typeName).Trim())
    if upper = "SPACE OPERATIONS" then return "spaceOperations"
    if upper = "HAZARDS" then return "hazards"
    if upper = "SECURITY" then return "security"
    return "other"
end function

function ParseTFRList(body as string, site = invalid as object) as object
    if site = invalid then site = StarbaseSite()
    parsed = ParseJson(body)
    notices = []
    if parsed = invalid then return invalid
    if type(parsed) = "roArray"
        for each item in parsed
            description = SafeString(item.description)
            blob = description + " " + SafeString(item.state)
            if MentionsSiteArea(blob, site)
                id = SafeString(item.notam_id)
                if id = "" then id = SafeString(item.gid)
                if id = "" then id = description
                if id <> ""
                    notices.Push({
                        id: id
                        kind: TFRKind(item.type)
                        title: SafeString(item.type)
                        detail: description
                    })
                end if
            end if
        end for
    else if parsed.features <> invalid
        for each feature in parsed.features
            props = feature.properties
            description = ""
            state = ""
            title = ""
            typeName = ""
            id = ""
            if props <> invalid
                description = SafeString(props.description)
                if description = "" then description = SafeString(props.title)
                state = SafeString(props.state)
                title = SafeString(props.title)
                typeName = SafeString(props.type)
                id = SafeString(props.notam_id)
                if id = "" then id = SafeString(props.notamId)
                if id = "" then id = SafeString(props.gid)
            end if
            blob = description + " " + state + " " + title
            near = GeometryNearSite(feature.geometry, site)
            if near or MentionsSiteArea(blob, site)
                if id = "" then id = description
                if id <> ""
                    notices.Push({
                        id: id
                        kind: TFRKind(typeName)
                        title: typeName
                        detail: description
                    })
                end if
            end if
        end for
    else
        return invalid
    end if

    unique = []
    seen = {}
    for each notice in notices
        if seen[notice.id] = invalid
            seen[notice.id] = true
            unique.Push(notice)
        end if
    end for

    launchCount = 0
    for each notice in unique
        if notice.kind = "spaceOperations" or notice.kind = "hazards" then launchCount = launchCount + 1
    end for
    summary = "No " + SafeString(site.shortName) + "-area TFR"
    if launchCount = 1
        summary = "1 launch-area TFR"
    else if launchCount > 1
        summary = launchCount.ToStr() + " launch-area TFRs"
    else if unique.Count() = 1
        summary = "1 nearby TFR"
    else if unique.Count() > 1
        summary = unique.Count().ToStr() + " nearby TFRs"
    end if
    return {
        activeCount: unique.Count()
        launchHazardActive: launchCount > 0
        summary: summary
        notices: unique
    }
end function

function GeometryNearStarbase(geometry as object) as boolean
    return GeometryNearSite(geometry, StarbaseSite())
end function

function GeometryNearSite(geometry as object, site as object) as boolean
    if geometry = invalid or geometry.coordinates = invalid then return false
    if site = invalid then site = StarbaseSite()
    pairs = FlattenCoordinates(geometry.coordinates)
    for each pair in pairs
        if pair.Count() >= 2
            lon = SafeFloat(pair[0])
            lat = SafeFloat(pair[1])
            if lat <> invalid and lon <> invalid
                if Abs(lat - site.latitude) <= 1.2 and Abs(lon - site.longitude) <= 1.2 then return true
            end if
        end if
    end for
    return false
end function

function FlattenCoordinates(value as object) as object
    pairs = []
    if value = invalid then return pairs
    if type(value) <> "roArray" then return pairs
    if value.Count() >= 2 and type(value[0]) <> "roArray"
        pairs.Push(value)
        return pairs
    end if
    for each child in value
        nested = FlattenCoordinates(child)
        for each pair in nested
            pairs.Push(pair)
        end for
    end for
    return pairs
end function

function SurfaceHeadline(weather as object) as string
    if weather = invalid then return "Unavailable"
    tempF = RoundInt(weather.temperatureFahrenheit)
    if tempF = invalid then return "Temperature unavailable"
    tempC = RoundInt(CelsiusFromFahrenheit(weather.temperatureFahrenheit))
    line = tempF.ToStr() + "°F"
    if tempC <> invalid then line = line + " / " + tempC.ToStr() + "°C"
    return line
end function

function SurfaceWindLine(weather as object) as string
    if weather = invalid or weather.windSpeedMPH = invalid then return "Wind unavailable"
    direction = Cardinal(weather.windDirectionDegrees)
    speed = RoundInt(weather.windSpeedMPH)
    line = speed.ToStr() + " mph"
    if direction <> "" then line = direction + " " + line
    gust = RoundInt(weather.windGustMPH)
    if gust <> invalid then line = line + " gust " + gust.ToStr()
    return line
end function

function VisibilityHeadline(weather as object) as string
    if weather = invalid or weather.visibilityMiles = invalid then return "Unavailable"
    miles = weather.visibilityMiles
    if miles >= 10 then return RoundInt(miles).ToStr() + " mi"
    tenths = Int(miles * 10 + 0.5) / 10
    return tenths.ToStr() + " mi"
end function

function UpperWindsHeadline(profile as object) as string
    rows = UpperWindsRows(profile)
    if rows[1] = "" then return rows[0]
    return rows[0] + "  " + rows[1]
end function

function UpperWindsRows(profile as object) as object
    if profile = invalid or profile.upperLevels = invalid then return ["Unavailable", ""]
    parts = []
    for each level in profile.upperLevels
        knots = RoundInt(level.speedKnots)
        if knots = invalid
            parts.Push(level.id + " —")
        else
            parts.Push(level.id + " " + knots.ToStr() + " kt")
        end if
    end for
    if parts.Count() = 0 then return ["Unavailable", ""]
    first = parts[0]
    if parts.Count() > 1 then first = first + " · " + parts[1]
    second = ""
    if parts.Count() > 2 then second = parts[2]
    if parts.Count() > 3 then second = second + " · " + parts[3]
    return [first, second]
end function

function WeatherPillText(weather as object, beach as object, site = invalid as object, padName = invalid as dynamic, airspace = invalid as object, airspaceOK = false as boolean) as string
    parts = []
    if weather <> invalid
        tempF = RoundInt(weather.temperatureFahrenheit)
        if tempF <> invalid then parts.Push(tempF.ToStr() + "°F")
        if weather.windSpeedMPH <> invalid
            direction = Cardinal(weather.windDirectionDegrees)
            wind = RoundInt(weather.windSpeedMPH).ToStr() + " mph"
            if direction <> "" then wind = direction + " " + wind
            parts.Push(wind)
        end if
    end if
    if site = invalid or site.isStarbase = true
        if beach <> invalid then parts.Push(beach.roadLine)
    else
        pad = ShortPadName(padName)
        if pad = invalid then pad = SafeString(site.shortName)
        if pad <> "" then parts.Push(pad)
        if airspaceOK = true and airspace <> invalid
            if airspace.activeCount = 0
                parts.Push("No TFR")
            else
                parts.Push(airspace.activeCount.ToStr() + " TFR")
            end if
        end if
    end if
    if weather <> invalid and weather.visibilityMiles <> invalid
        parts.Push(VisibilityHeadline(weather) + " Vis")
    end if
    if parts.Count() = 0 then return "Launch weather conditions"
    line = parts[0]
    for i = 1 to parts.Count() - 1
        line = line + " · " + parts[i]
    end for
    return line
end function

function METARTemperatureCelsius(rawMessage as string) as dynamic
    raw = rawMessage.Trim()
    if raw = "" then return invalid
    precise = METARRemarkTenths(raw)
    if precise <> invalid then return precise
    return METARBodyWhole(raw)
end function

function METARRemarkTenths(raw as string) as dynamic
    haystack = raw
    rmk = Instr(1, raw, " RMK ")
    if rmk > 0 then haystack = Mid(raw, rmk + 5)
    re = CreateObject("roRegex", "T([01])(\d{3})(?:[01]\d{3})?", "")
    match = re.Match(haystack)
    if match.Count() < 3 then return invalid
    tenths = match[2].ToInt()
    magnitude = tenths / 10.0
    if match[1] = "1" then return -magnitude
    return magnitude
end function

function METARBodyWhole(raw as string) as dynamic
    body = raw
    rmk = Instr(1, raw, " RMK ")
    if rmk > 0 then body = Left(raw, rmk - 1)
    re = CreateObject("roRegex", "(?:^|\s)(M?\d{2})/(M?\d{2}|//)(?:\s|$)", "")
    match = re.Match(body)
    if match.Count() < 2 then return invalid
    token = match[1]
    if Left(token, 1) = "M" then return -Mid(token, 2).ToFloat()
    return token.ToFloat()
end function

function CandidateStationIDs(preferred as string, identifiers as object) as object
    result = []
    seen = {}
    preferredID = preferred.Trim()
    if IsValidStationID(preferredID)
        listed = preferredID
        for each identifier in identifiers
            if UCase(identifier) = UCase(preferredID) then listed = identifier
        end for
        result.Push(listed)
        seen[UCase(listed)] = true
    end if
    for each identifier in identifiers
        trimmed = SafeString(identifier).Trim()
        if IsValidStationID(trimmed) and seen[UCase(trimmed)] = invalid
            result.Push(trimmed)
            seen[UCase(trimmed)] = true
        end if
        if result.Count() >= 5 then exit for
    end for
    return result
end function

function IsValidStationID(value as string) as boolean
    trimmed = value.Trim()
    if Len(trimmed) < 3 or Len(trimmed) > 6 then return false
    re = CreateObject("roRegex", "^[A-Za-z0-9]+$", "")
    return re.IsMatch(trimmed)
end function

function FillSurfaceWeather(primary as object, nextWeather as object) as object
    if primary = invalid then return nextWeather
    if nextWeather = invalid then return primary
    merged = primary
    if merged.temperatureFahrenheit = invalid then merged.temperatureFahrenheit = nextWeather.temperatureFahrenheit
    if merged.windSpeedMPH = invalid and nextWeather.windSpeedMPH <> invalid
        merged.windSpeedMPH = nextWeather.windSpeedMPH
        merged.windDirectionDegrees = nextWeather.windDirectionDegrees
        merged.windGustMPH = nextWeather.windGustMPH
    end if
    if merged.visibilityMiles = invalid then merged.visibilityMiles = nextWeather.visibilityMiles
    if SafeString(merged.summary) = "" and SafeString(nextWeather.summary) <> "" then merged.summary = nextWeather.summary
    if merged.humidityPercent = invalid then merged.humidityPercent = nextWeather.humidityPercent
    if merged.observedAt = invalid then merged.observedAt = nextWeather.observedAt
    return merged
end function

function SurfaceHasTempWindVis(weather as object) as boolean
    if weather = invalid then return false
    return weather.temperatureFahrenheit <> invalid and weather.windSpeedMPH <> invalid and weather.visibilityMiles <> invalid
end function

function ApplyOpenMeteoBackstop(weather as object, profile as object) as object
    if profile = invalid then return weather
    filled = weather
    if filled = invalid
        if profile.surfaceTemperatureCelsius = invalid and profile.surfaceSpeedKnots = invalid and profile.surfaceVisibilityMeters = invalid
            return invalid
        end if
        filled = {
            stationID: "Open-Meteo"
            summary: ""
            temperatureFahrenheit: invalid
            windSpeedMPH: invalid
            windGustMPH: invalid
            windDirectionDegrees: invalid
            humidityPercent: invalid
            visibilityMiles: invalid
            alerts: []
            observedAt: invalid
        }
    end if
    if filled.temperatureFahrenheit = invalid and profile.surfaceTemperatureCelsius <> invalid
        filled.temperatureFahrenheit = FahrenheitFromCelsius(profile.surfaceTemperatureCelsius)
    end if
    if filled.windSpeedMPH = invalid and profile.surfaceSpeedKnots <> invalid
        filled.windSpeedMPH = MphFromKnots(profile.surfaceSpeedKnots)
        filled.windDirectionDegrees = profile.surfaceDirectionDegrees
        if profile.surfaceGustKnots <> invalid then filled.windGustMPH = MphFromKnots(profile.surfaceGustKnots)
    end if
    if filled.visibilityMiles = invalid and profile.surfaceVisibilityMeters <> invalid
        filled.visibilityMiles = MilesFromMeters(profile.surfaceVisibilityMeters)
    end if
    return filled
end function

function NASAPlusVideoIDFromSegment(uri as string) as dynamic
    re = CreateObject("roRegex", "output/(\d+)", "i")
    match = re.Match(uri)
    if match.Count() >= 2 and match[1] <> "" then return match[1]
    return invalid
end function

function NASAPlusPreferredVideoID(mediaPlaylist as string) as dynamic
    segments = []
    lines = mediaPlaylist.Tokenize(Chr(10))
    for each raw in lines
        line = raw.Trim()
        if line <> "" and Left(line, 1) <> "#" then segments.Push(line)
    end for
    if segments.Count() = 0 then return invalid
    newest = segments.Count() - 1
    preferred = newest - 2
    if preferred < 0 then preferred = 0
    id = NASAPlusVideoIDFromSegment(segments[preferred])
    if id <> invalid then return id
    i = preferred
    while i >= 0
        id = NASAPlusVideoIDFromSegment(segments[i])
        if id <> invalid then return id
        i = i - 1
    end while
    for i = preferred + 1 to segments.Count() - 1
        id = NASAPlusVideoIDFromSegment(segments[i])
        if id <> invalid then return id
    end for
    return invalid
end function

function NASAPlusLowestMediaURL(master as string, baseURL as string) as dynamic
    lines = master.Tokenize(Chr(10))
    bestVideo = invalid
    bestVideoBW = 999999999
    bestAny = invalid
    bestAnyBW = 999999999
    i = 0
    while i < lines.Count()
        line = lines[i].Trim()
        if Left(line, 18) = "#EXT-X-STREAM-INF:"
            bw = 999999999
            bwRe = CreateObject("roRegex", "BANDWIDTH=(\d+)", "i")
            bwMatch = bwRe.Match(line)
            if bwMatch.Count() >= 2 then bw = bwMatch[1].ToInt()
            hasRes = Instr(1, UCase(line), "RESOLUTION=") > 0
            uriIndex = i + 1
            while uriIndex < lines.Count()
                candidate = lines[uriIndex].Trim()
                if candidate <> "" and Left(candidate, 1) <> "#" then exit while
                uriIndex = uriIndex + 1
            end while
            if uriIndex < lines.Count()
                uri = lines[uriIndex].Trim()
                if bw < bestAnyBW
                    bestAnyBW = bw
                    bestAny = uri
                end if
                if hasRes and bw < bestVideoBW
                    bestVideoBW = bw
                    bestVideo = uri
                end if
                i = uriIndex
            end if
        end if
        i = i + 1
    end while
    chosen = bestVideo
    if chosen = invalid then chosen = bestAny
    if chosen = invalid then return invalid
    if Left(LCase(chosen), 8) = "https://" then return chosen
    slash = 0
    j = Len(baseURL)
    while j >= 1
        if Mid(baseURL, j, 1) = "/"
            slash = j
            exit while
        end if
        j = j - 1
    end while
    if slash = 0 then return chosen
    return Left(baseURL, slash) + chosen
end function

function LaunchBroadcastPreview(stream as object, launch as object) as object
    isLive = stream <> invalid and stream.badge = "LIVE"
    if isLive
        title = "Live SpaceX"
        if stream <> invalid and SafeString(stream.subtitle).Trim() <> ""
            title = stream.subtitle.Trim()
        else if launch <> invalid and SafeString(launch.name).Trim() <> ""
            title = launch.name.Trim()
        end if
        return {
            isLive: true
            status: "LIVE"
            headline: "Now playing: " + title
            detail: ""
            hint: "Press Select to watch live"
        }
    end if
    detail = ""
    if launch <> invalid and SafeString(launch.name).Trim() <> ""
        detail = "Next up: " + launch.name.Trim()
        if launch.net <> invalid then detail = detail + " · " + LocalWhenText(launch.net)
    end if
    return {
        isLive: false
        status: "STANDBY"
        headline: "Standing by"
        detail: detail
        hint: "Press Select for standby info"
    }
end function

function NASAPlusPreview(stream as object, events as object, linearTitle as dynamic) as object
    isLive = stream <> invalid and stream.badge = "LIVE"
    title = "NASA+"
    if stream <> invalid and SafeString(stream.subtitle).Trim() <> "" and LCase(stream.subtitle.Trim()) <> "nasa+"
        title = stream.subtitle.Trim()
    else if linearTitle <> invalid and SafeString(linearTitle).Trim() <> ""
        title = linearTitle.Trim()
    else if isLive
        title = "NASA+ 24/7 channel"
    else if stream <> invalid and SafeString(stream.title).Trim() <> ""
        title = stream.title.Trim()
    end if
    upNext = invalid
    now = NowSeconds()
    if events <> invalid
        bestStart = invalid
        bestTitle = ""
        for each event in events
            start = ParseISOSeconds(event.scheduledStartISO8601)
            if start <> invalid and start > now
                if bestStart = invalid or start < bestStart
                    bestStart = start
                    bestTitle = SafeString(event.title)
                end if
            end if
        end for
        if bestStart <> invalid
            if bestTitle = "" then bestTitle = "NASA+"
            upNext = "Up next: " + bestTitle + " · " + LocalWhenText(bestStart)
        end if
    end if
    headline = "Now playing: " + title
    status = "LIVE"
    if not isLive
        headline = "Standing by"
        status = "STANDBY"
    end if
    return {
        isLive: isLive
        status: status
        headline: headline
        detail: upNext
        hint: "Press Select to switch stream"
    }
end function

function BuildUpcomingItems(launches as object, nasaEntries as object, hero as object) as object
    now = NowSeconds()
    rows = []
    follow = FollowOnLaunches(launches, hero)
    for each launch in follow
        dateValue = launch.net
        if dateValue = invalid then dateValue = 2147483647
        rows.Push({
            sort: dateValue
            id: "launch-" + launch.id
            eyebrow: UpcomingEyebrow("Launch", launch.net)
            title: launch.name
            subtitle: launch.missionSummary
        })
    end for
    if nasaEntries <> invalid
        for each event in nasaEntries
            start = ParseISOSeconds(event.scheduledStartISO8601)
            finish = ParseISOSeconds(event.scheduledEndISO8601)
            if finish <> invalid and finish < now then
                ' skip ended events
            else if start = invalid and event.initiallyLive = true
                ' skip undated live linear rows
            else if start <> invalid and start < now and event.initiallyLive <> true
                ' skip started non-live rows
            else
                dateValue = start
                if dateValue = invalid then dateValue = 2147483647
                rows.Push({
                    sort: dateValue
                    id: SafeString(event.id)
                    eyebrow: UpcomingEyebrow("NASA+", start)
                    title: SafeString(event.title)
                    subtitle: NASASummary(event)
                })
            end if
        end for
    end if

    sorted = []
    for each row in rows
        inserted = false
        nextList = []
        for each existing in sorted
            if not inserted and (row.sort < existing.sort or (row.sort = existing.sort and row.id < existing.id))
                nextList.Push(row)
                inserted = true
            end if
            nextList.Push(existing)
        end for
        if not inserted then nextList.Push(row)
        sorted = nextList
    end for

    items = []
    limit = 2
    for i = 0 to sorted.Count() - 1
        if i >= limit then exit for
        items.Push(sorted[i])
    end for
    return items
end function

function UpcomingEyebrow(provider as string, net as dynamic) as string
    label = UCase(provider)
    if net = invalid then return label + " · TBD"
    return label + " · " + LocalWhenText(net)
end function

function FlexibleFloat(value as dynamic) as dynamic
    if value = invalid then return invalid
    if type(value) = "roString" or type(value) = "String"
        text = value.Trim()
        if text = "" then return invalid
        return text.ToFloat()
    end if
    return SafeFloat(value)
end function

function NASASummary(event as object) as dynamic
    if event = invalid then return invalid
    phrase = MissionPurposeConcise(event.description)
    if phrase <> invalid then return phrase
    subtitle = SafeString(event.subtitle).Trim()
    if subtitle = "" then return invalid
    if LCase(subtitle) = "nasa+" then return invalid
    if Instr(1, subtitle, "T") > 0 and Instr(1, subtitle, ":") > 0 then return invalid
    return MissionPurposeConcise(subtitle)
end function

function MissionPurposeSummary(description as dynamic, missionType as dynamic, orbit as dynamic) as dynamic
    phrase = MissionPurposeConcise(description)
    if phrase <> invalid then return phrase
    parts = []
    typeText = SafeString(missionType).Trim()
    orbitText = SafeString(orbit).Trim()
    if typeText <> "" then parts.Push(typeText)
    if orbitText <> "" then parts.Push(orbitText)
    if parts.Count() = 0 then return invalid
    if parts.Count() = 1 then return parts[0]
    return parts[0] + " · " + parts[1]
end function

function MissionPurposeConcise(raw as dynamic) as dynamic
    sentence = MissionPurposeFirstSentence(raw)
    if sentence = invalid then return invalid
    mapped = MissionPurposeMapped(sentence)
    if mapped <> invalid then return mapped
    stripped = MissionPurposeStripFillers(sentence)
    trimmed = MissionPurposeDropPunctuation(stripped)
    if trimmed = "" then return invalid
    return MissionPurposeClip(trimmed, 70)
end function

function MissionPurposeFirstSentence(raw as dynamic) as dynamic
    cleaned = MissionPurposeCleanedBody(raw)
    if cleaned = invalid then return invalid
    return MissionPurposeSentence(cleaned)
end function

function MissionPurposeCleanedBody(raw as dynamic) as dynamic
    text = SafeString(raw)
    if text.Trim() = "" then return invalid
    text = text.Replace(Chr(13), Chr(10))
    lines = text.Tokenize(Chr(10))
    kept = []
    started = false
    for each line in lines
        trimmed = line.Trim()
        if not started
            if trimmed = "" then
                ' skip leading blanks
            else if Left(LCase(trimmed), 5) = "note:"
                ' skip leading Note: lines
            else
                started = true
                kept.Push(trimmed)
            end if
        else
            kept.Push(trimmed)
        end if
    end for
    if kept.Count() = 0 then return invalid
    collapsed = kept[0]
    for i = 1 to kept.Count() - 1
        collapsed = collapsed + " " + kept[i]
    end for
    spaceRe = CreateObject("roRegex", "\s+", "")
    collapsed = spaceRe.ReplaceAll(collapsed, " ").Trim()
    if collapsed = "" then return invalid
    return collapsed
end function

function MissionPurposeSentence(text as string) as string
    length = Len(text)
    i = 1
    while i <= length
        ch = Mid(text, i, 1)
        if ch = "." or ch = "!" or ch = "?"
            if i = length then return Left(text, i).Trim()
            nextCh = Mid(text, i + 1, 1)
            if nextCh = " " or nextCh = Chr(9)
                if not MissionPurposeIsAbbreviation(text, i)
                    return Left(text, i).Trim()
                end if
            end if
        end if
        i = i + 1
    end while
    return text
end function

function MissionPurposeIsAbbreviation(text as string, periodIndex as integer) as boolean
    if periodIndex <= 1 then return false
    if Mid(text, periodIndex, 1) <> "." then return false
    start = periodIndex - 1
    while start >= 1
        ch = Mid(text, start, 1)
        if not MissionPurposeIsLetter(ch) then exit while
        start = start - 1
    end while
    token = Mid(text, start + 1, periodIndex - start - 1)
    if token = "" then return false
    if Len(token) = 1 then return true
    known = ["dr", "mr", "mrs", "ms", "prof", "sr", "jr", "st", "vs", "etc", "approx"]
    lowered = LCase(token)
    for each item in known
        if item = lowered then return true
    end for
    return false
end function

function MissionPurposeIsLetter(ch as string) as boolean
    if ch = "" then return false
    code = Asc(ch)
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
end function

function MissionPurposeMapped(sentence as string) as dynamic
    haystack = LCase(sentence)
    if Instr(1, haystack, "starshield") > 0 then return "Space Force Starshield satellites"
    if Instr(1, haystack, "amazon leo") > 0 or Instr(1, haystack, "project kuiper") > 0 or Instr(1, haystack, "kuiper systems") > 0
        return "Low Earth Orbit broadband internet satellites"
    end if
    if Instr(1, haystack, "starlink") > 0 then return "Starlink broadband satellites"
    if Instr(1, haystack, "national reconnaissance office") > 0 or Instr(1, haystack, "nrol") > 0
        return "NRO reconnaissance satellites"
    end if
    if Instr(1, haystack, "reconnaissance") > 0 and Instr(1, haystack, "satellite") > 0
        return "NRO reconnaissance satellites"
    end if
    return invalid
end function

function MissionPurposeStripFillers(sentence as string) as string
    text = sentence.Trim()
    prefixes = ["a mission to ", "launch of ", "this mission will ", "this launch will ", "the mission will ", "the launch will "]
    changed = true
    while changed
        changed = false
        lowered = LCase(text)
        if Left(lowered, 5) = "note:"
            dot = Instr(1, text, ".")
            if dot > 0
                text = Mid(text, dot + 1).Trim()
                changed = true
            end if
        end if
        if not changed
            for each prefix in prefixes
                if Left(LCase(text), Len(prefix)) = prefix
                    text = Mid(text, Len(prefix) + 1).Trim()
                    changed = true
                    exit for
                end if
            end for
        end if
    end while
    return MissionPurposeCapitalize(text)
end function

function MissionPurposeDropPunctuation(text as string) as string
    trimmed = text.Trim()
    while Len(trimmed) > 0
        last = Right(trimmed, 1)
        if last = "." or last = "!" or last = "?"
            trimmed = Left(trimmed, Len(trimmed) - 1).Trim()
        else
            exit while
        end if
    end while
    return trimmed
end function

function MissionPurposeClip(text as string, limit as integer) as string
    if Len(text) <= limit then return text
    window = Left(text, limit)
    clause = MissionPurposeLastBoundary(window)
    if clause <> invalid then return MissionPurposeDropPunctuation(clause)
    space = 0
    i = Len(window)
    while i >= 1
        if Mid(window, i, 1) = " "
            space = i
            exit while
        end if
        i = i - 1
    end while
    if space > 0
        clipped = Left(window, space - 1).Trim()
        if Len(clipped) >= 24 then return MissionPurposeDropPunctuation(clipped)
    end if
    return MissionPurposeDropPunctuation(window)
end function

function MissionPurposeLastBoundary(window as string) as dynamic
    i = Len(window)
    while i >= 1
        ch = Mid(window, i, 1)
        if ch = "," or ch = ";" or ch = "-"
            candidate = Left(window, i - 1).Trim()
            if Len(candidate) >= 24 then return candidate
        end if
        i = i - 1
    end while
    return invalid
end function

function MissionPurposeCapitalize(text as string) as string
    if text = "" then return text
    return UCase(Left(text, 1)) + Mid(text, 2)
end function
