sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    key = "ll2.v1"
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.launchTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    if BackoffActive(key) and cached <> invalid
        m.top.result = snapshotFromCache(cached, true)
        return
    end if

    response = HttpGetRetry(cfg.launchLibraryURL, JsonHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        launches = ParseLaunchLibrary(response.body)
        CacheWrite(key, { launches: launches })
        stored = CacheRead(key)
        m.top.result = {
            ok: true
            stale: false
            fetchedAt: stored.fetchedAt
            launches: launches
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
        launches: []
    }
end sub

function snapshotFromCache(cached as object, stale as boolean) as object
    launches = []
    if cached.payload <> invalid and cached.payload.launches <> invalid
        launches = cached.payload.launches
    end if
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        launches: launches
    }
end function
