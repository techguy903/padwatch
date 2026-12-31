sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    site = m.top.site
    if site = invalid then site = StarbaseSite()
    key = "nws." + site.id
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    weather = fetchWeather(cfg, site)
    if weather <> invalid
        CacheWrite(key, weather)
        stored = CacheRead(key)
        m.top.result = {
            ok: true
            stale: false
            fetchedAt: stored.fetchedAt
            weather: weather
        }
        return
    end if

    if cached <> invalid
        m.top.result = snapshotFromCache(cached, true)
        return
    end if

    m.top.result = {
        ok: false
        stale: false
        fetchedAt: invalid
        weather: invalid
    }
end sub

function fetchWeather(cfg as object, site as object) as object
    if not IsLikelyUnitedStates(site.latitude, site.longitude) then return invalid
    identifiers = []
    points = HttpGetRetry(NWSPointsURL(site), NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
    if points.ok
        parsed = ParseJson(points.body)
        if parsed <> invalid and parsed.properties <> invalid and parsed.properties.observationStations <> invalid
            stations = HttpGetRetry(parsed.properties.observationStations, NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
            if stations.ok
                stationDoc = ParseJson(stations.body)
                if stationDoc <> invalid and stationDoc.features <> invalid
                    for each feature in stationDoc.features
                        if feature.properties <> invalid
                            identifier = SafeString(feature.properties.stationIdentifier)
                            if identifier <> "" then identifiers.Push(identifier)
                        end if
                    end for
                end if
            end if
        end if
    end if

    candidates = CandidateStationIDs(SafeString(site.nwsStationID), identifiers)
    if candidates.Count() = 0
        fallback = SafeString(site.nwsStationID)
        if fallback = "" then fallback = "KBRO"
        candidates.Push(fallback)
    end if

    merged = invalid
    for each stationID in candidates
        observationURL = "https://api.weather.gov/stations/" + stationID + "/observations/latest"
        observation = HttpGetRetry(observationURL, NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
        if observation.ok
            observationDoc = ParseJson(observation.body)
            if observationDoc <> invalid
                weather = ParseNWSObservation(stationID, observationDoc, invalid)
                if not ObservationIsStale(weather)
                    if merged = invalid
                        merged = weather
                    else
                        merged = FillSurfaceWeather(merged, weather)
                    end if
                    if SurfaceHasTempWindVis(merged) then exit for
                end if
            end if
        end if
    end for
    if merged = invalid then return invalid

    alertsDoc = invalid
    alerts = HttpGetRetry(NWSAlertsURL(site), NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
    if alerts.ok then alertsDoc = ParseJson(alerts.body)
    if alertsDoc <> invalid and alertsDoc.features <> invalid
        alertList = []
        for each feature in alertsDoc.features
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
        merged.alerts = alertList
    end if
    return merged
end function

function ObservationIsStale(weather as object) as boolean
    if weather = invalid or weather.observedAt = invalid then return false
    return (NowSeconds() - weather.observedAt) > 7200
end function

function snapshotFromCache(cached as object, stale as boolean) as object
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        weather: cached.payload
    }
end function
