sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    key = "nasaplus.v1"
    cached = CacheRead(key)
    if not m.top.force and CacheIsFresh(cached, cfg.conditionsTTL)
        m.top.result = snapshotFromCache(cached, false)
        return
    end if

    response = HttpGetRetry(cfg.nasaPlusCatalogURL, JsonHeaders(), cfg.httpTimeoutMs, key)
    if response.ok
        filtered = []
        parsed = ParseJson(response.body)
        if parsed <> invalid and parsed.entries <> invalid
            for each raw in parsed.entries
                if raw <> invalid and SafeString(raw.id) <> ""
                    filtered.Push(NormalizeCatalogEntry(raw))
                end if
            end for
        end if
        CacheWrite(key, { entries: filtered })
        stored = CacheRead(key)
        m.top.result = {
            ok: true
            stale: false
            fetchedAt: stored.fetchedAt
            entries: filtered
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
        entries: []
    }
end sub

function snapshotFromCache(cached as object, stale as boolean) as object
    entries = []
    if cached.payload <> invalid and cached.payload.entries <> invalid
        entries = cached.payload.entries
    end if
    return {
        ok: true
        stale: stale
        fetchedAt: cached.fetchedAt
        entries: entries
    }
end function
