sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    key = "nws.v1"
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    weather = fetchWeather(cfg)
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

function fetchWeather(cfg as object) as object
    stationID = "KBRO"
    points = HttpGetRetry(cfg.nwsPointsURL, NwsHeaders(), cfg.httpTimeoutMs, "nws.v1")
    if points.ok
        parsed = ParseJson(points.body)
        if parsed <> invalid and parsed.properties <> invalid and parsed.properties.observationStations <> invalid
            stations = HttpGetRetry(parsed.properties.observationStations, NwsHeaders(), cfg.httpTimeoutMs, "nws.v1")
            if stations.ok
                stationDoc = ParseJson(stations.body)
                if stationDoc <> invalid and stationDoc.features <> invalid
                    first = ""
                    for each feature in stationDoc.features
                        if feature.properties <> invalid
                            identifier = SafeString(feature.properties.stationIdentifier)
                            if first = "" then first = identifier
                            if UCase(identifier) = "KBRO"
                                stationID = "KBRO"
                                first = "KBRO"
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
    observation = HttpGetRetry(observationURL, NwsHeaders(), cfg.httpTimeoutMs, "nws.v1")
    if not observation.ok then return invalid
    observationDoc = ParseJson(observation.body)
    if observationDoc = invalid then return invalid

    alertsDoc = invalid
    alerts = HttpGetRetry(cfg.nwsAlertsURL, NwsHeaders(), cfg.httpTimeoutMs, "nws.v1")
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
