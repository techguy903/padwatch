function CacheSection() as object
    return CreateObject("roRegistrySection", "LiftoffTV")
end function

function NowSeconds() as integer
    dt = CreateObject("roDateTime")
    return dt.AsSeconds()
end function

function CacheRead(key as string) as object
    section = CacheSection()
    if not section.Exists(key) then return invalid
    parsed = ParseJson(section.Read(key))
    if parsed = invalid then return invalid
    return parsed
end function

function CacheWrite(key as string, payload as object) as void
    section = CacheSection()
    envelope = {
        fetchedAt: NowSeconds()
        payload: payload
    }
    section.Write(key, FormatJson(envelope))
    section.Flush()
end function

function CacheAge(entry as object) as integer
    if entry = invalid or entry.fetchedAt = invalid then return 999999
    return NowSeconds() - entry.fetchedAt
end function

function CacheIsFresh(entry as object, ttl as integer) as boolean
    if entry = invalid then return false
    return CacheAge(entry) < ttl
end function

function BackoffRead(key as string) as integer
    section = CacheSection()
    flag = "backoff_" + key
    if not section.Exists(flag) then return 0
    value = section.Read(flag).ToInt()
    return value
end function

function BackoffWrite(key as string, untilSeconds as integer) as void
    section = CacheSection()
    section.Write("backoff_" + key, untilSeconds.ToStr())
    section.Flush()
end function

function BackoffActive(key as string) as boolean
    return BackoffRead(key) > NowSeconds()
end function

function RememberRateLimit(key as string, status as integer) as void
    if status = 429
        BackoffWrite(key, NowSeconds() + 90)
    end if
end function
