function HttpGet(url as string, headers as object, timeoutMs as integer) as object
    result = {
        ok: false
        status: 0
        body: ""
        timeout: false
    }
    if url = invalid or url = "" then return result

    xfer = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    xfer.SetMessagePort(port)
    xfer.SetUrl(url)
    xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    xfer.InitClientCertificates()
    xfer.EnableEncodings(true)
    xfer.RetainBodyOnError(true)
    xfer.EnablePeerVerification(true)
    xfer.EnableHostVerification(true)

    if headers <> invalid
        for each key in headers
            xfer.AddHeader(key, headers[key])
        end for
    end if

    if not xfer.AsyncGetToString()
        return result
    end if

    msg = wait(timeoutMs, port)
    if type(msg) = "roUrlEvent"
        result.status = msg.GetResponseCode()
        body = msg.GetString()
        if body <> invalid then result.body = body
        result.ok = (result.status >= 200 and result.status < 300 and result.body <> "")
        return result
    end if

    xfer.AsyncCancel()
    result.timeout = true
    return result
end function

function HttpGetRetry(url as string, headers as object, timeoutMs as integer, cacheKey as string) as object
    delays = [0, 1500, 3500]
    last = { ok: false, status: 0, body: "", timeout: false }
    for i = 0 to delays.Count() - 1
        if delays[i] > 0 then sleep(delays[i])
        last = HttpGet(url, headers, timeoutMs)
        if last.ok then return last
        if last.status <> 429 and last.status <> 0 and last.status < 500
            RememberRateLimit(cacheKey, last.status)
            return last
        end if
    end for
    RememberRateLimit(cacheKey, last.status)
    return last
end function

function JsonHeaders() as object
    cfg = LiftoffConfig()
    return {
        "User-Agent": cfg.userAgent
        "Accept": "application/json"
    }
end function

function NwsHeaders() as object
    cfg = LiftoffConfig()
    return {
        "User-Agent": cfg.userAgent
        "Accept": "application/geo+json, application/json"
    }
end function

function PlaylistHeaders() as object
    cfg = LiftoffConfig()
    return {
        "User-Agent": cfg.userAgent
        "Accept": "*/*"
    }
end function

function HtmlHeaders() as object
    cfg = LiftoffConfig()
    return {
        "User-Agent": cfg.userAgent
        "Accept": "text/html,application/xhtml+xml"
    }
end function
