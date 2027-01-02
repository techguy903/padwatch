sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    site = m.top.site
    if site = invalid then site = StarbaseSite()
    key = "openmeteo." + site.id
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    if BackoffActive(key) and cached <> invalid
        m.top.result = snapshotFromCache(cached, true)
        return
    end if

    response = HttpGetRetry(OpenMeteoURL(site), JsonHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        profile = ParseOpenMeteo(response.body)
        if profile <> invalid
            CacheWrite(key, profile)
            stored = CacheRead(key)
            m.top.result = {
                ok: true
                stale: false
                fetchedAt: stored.fetchedAt
                profile: profile
            }
            return
        end if
    end if

    if cached <> invalid
        m.top.result = snapshotFromCache(cached, true)
        return
    end if

    m.top.result = {
        ok: false
        stale: false
        fetchedAt: invalid
        profile: invalid
    }
end sub

function snapshotFromCache(cached as object, stale as boolean) as object
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        profile: cached.payload
    }
end function
