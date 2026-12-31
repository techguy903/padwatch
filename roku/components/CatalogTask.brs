sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    key = "catalog.v1"
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.catalogTTL)
        m.top.result = {
            ok: true
            stale: false
            fetchedAt: cached.fetchedAt
            entries: cached.payload.entries
        }
        return
    end if

    if BackoffActive(key) and cached <> invalid
        m.top.result = {
            ok: true
            stale: true
            fetchedAt: cached.fetchedAt
            entries: cached.payload.entries
        }
        return
    end if

    response = HttpGetRetry(cfg.catalogURL, JsonHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        entries = ParseCatalog(response.body)
        CacheWrite(key, { entries: entries })
        stored = CacheRead(key)
        m.top.result = {
            ok: true
            stale: false
            fetchedAt: stored.fetchedAt
            entries: entries
        }
        return
    end if

    if cached <> invalid
        m.top.result = {
            ok: true
            stale: true
            fetchedAt: cached.fetchedAt
            entries: cached.payload.entries
        }
        return
    end if

    entries = ParseCatalog("")
    m.top.result = {
        ok: false
        stale: false
        fetchedAt: invalid
        entries: entries
    }
end sub
