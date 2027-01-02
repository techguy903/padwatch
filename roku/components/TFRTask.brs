sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    site = m.top.site
    if site = invalid then site = StarbaseSite()
    key = "tfr." + site.id
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    response = HttpGetRetry(cfg.tfrURL, JsonHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        status = ParseTFRList(response.body, site)
        if status <> invalid
            CacheWrite(key, status)
            stored = CacheRead(key)
            m.top.result = {
                ok: true
                stale: false
                fetchedAt: stored.fetchedAt
                airspace: status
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
        airspace: invalid
    }
end sub

function snapshotFromCache(cached as object, stale as boolean) as object
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        airspace: cached.payload
    }
end function
