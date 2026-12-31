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
    stationID = SafeString(site.nwsStationID)
    if stationID = "" then stationID = "KBRO"
    points = HttpGetRetry(NWSPointsURL(site), NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
    if points.ok
        parsed = ParseJson(points.body)
        if parsed <> invalid and parsed.properties <> invalid and parsed.properties.observationStations <> invalid
            stations = HttpGetRetry(parsed.properties.observationStations, NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
            if stations.ok
                stationDoc = ParseJson(stations.body)
                if stationDoc <> invalid and stationDoc.features <> invalid
                    first = ""
                    preferred = UCase(SafeString(site.nwsStationID))
                    for each feature in stationDoc.features
                        if feature.properties <> invalid
                            identifier = SafeString(feature.properties.stationIdentifier)
                            if first = "" then first = identifier
                            if preferred <> "" and UCase(identifier) = preferred
                                first = identifier
                                exit for
                            end if
                        end if
                    end for
                    if first <> "" then stationID = first
                end if
            end if
        end if
    end if

    observationURL = "https://api.weather.gov/stations/" + stationID + "/observations/latest"
    observation = HttpGetRetry(observationURL, NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
    if not observation.ok then return invalid
    observationDoc = ParseJson(observation.body)
    if observationDoc = invalid then return invalid

    alertsDoc = invalid
    alerts = HttpGetRetry(NWSAlertsURL(site), NwsHeaders(), cfg.httpTimeoutMs, "nws." + site.id)
    if alerts.ok then alertsDoc = ParseJson(alerts.body)

    return ParseNWSObservation(stationID, observationDoc, alertsDoc)
end function

function snapshotFromCache(cached as object, stale as boolean) as object
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        weather: cached.payload
    }
end function
