sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    site = m.top.site
    if site = invalid then site = StarbaseSite()
    if site.isStarbase <> true
        m.top.result = {
            ok: true
            stale: false
            skipped: true
            fetchedAt: invalid
            access: invalid
        }
        return
    end if
    key = "beach.v1"
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    response = HttpGetRetry(cfg.beachURL, HtmlHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        access = ParseBeachAccess(response.body)
        if not access.empty
            CacheWrite(key, access)
            stored = CacheRead(key)
            m.top.result = {
                ok: true
                stale: false
                fetchedAt: stored.fetchedAt
                access: access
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
        access: invalid
    }
end sub

function snapshotFromCache(cached as object, stale as boolean) as object
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        access: cached.payload
    }
end function
