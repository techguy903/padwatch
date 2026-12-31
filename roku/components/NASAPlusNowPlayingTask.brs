sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    cfg = LiftoffConfig()
    masterURL = m.top.masterURL
    if masterURL = invalid or masterURL = "" then masterURL = cfg.nasaPlusLinearHLS
    videoID = currentVideoID(masterURL, cfg)
    title = invalid
    if videoID <> invalid then title = titleForVideoID(videoID, cfg, m.top.force)
    m.top.result = {
        ok: title <> invalid
        videoID: videoID
        title: title
    }
end sub

function currentVideoID(masterURL as string, cfg as object) as dynamic
    playlist = fetchPlaylist(masterURL, cfg)
    if playlist = invalid then return invalid
    if Instr(1, playlist, "#EXT-X-STREAM-INF") > 0
        mediaURL = NASAPlusLowestMediaURL(playlist, masterURL)
        if mediaURL = invalid then return invalid
        media = fetchPlaylist(mediaURL, cfg)
        if media = invalid then return invalid
        return NASAPlusPreferredVideoID(media)
    end if
    return NASAPlusPreferredVideoID(playlist)
end function

function fetchPlaylist(url as string, cfg as object) as dynamic
    headers = {
        "User-Agent": cfg.userAgent
        "Accept": "*/*"
    }
    response = HttpGetRetry(url, headers, cfg.httpTimeoutMs, "nasa.plus.playlist")
    if response.ok then return response.body
    return invalid
end function

function titleForVideoID(videoID as string, cfg as object, force as boolean) as dynamic
    key = "nasa.plus.video.catalog.v1"
    cached = CacheRead(key)
    if not force and cached <> invalid and CacheIsFresh(cached, 86400)
        titles = invalid
        if cached.payload <> invalid then titles = cached.payload.titles
        if titles <> invalid and titles[videoID] <> invalid then return titles[videoID]
        if titles <> invalid then return invalid
    end if

    titles = fetchCatalogTitles(cfg)
    if titles <> invalid and titles.Count() > 0
        CacheWrite(key, { titles: titles })
        if titles[videoID] <> invalid then return titles[videoID]
        return invalid
    end if
    if cached <> invalid and cached.payload <> invalid and cached.payload.titles <> invalid
        return cached.payload.titles[videoID]
    end if
    return invalid
end function

function fetchCatalogTitles(cfg as object) as object
    titles = {}
    page = 1
    while page <= 20
        url = "https://plus.nasa.gov/wp-json/wp/v2/video?per_page=100&page=" + page.ToStr() + "&_fields=id,title,meta"
        response = HttpGetRetry(url, JsonHeaders(), cfg.httpTimeoutMs, "nasa.plus.video.catalog.v1")
        if not response.ok then exit while
        parsed = ParseJson(response.body)
        if parsed = invalid or type(parsed) <> "roArray" then exit while
        pageCount = 0
        for each post in parsed
            pageCount = pageCount + 1
            videoURL = ""
            if post.meta <> invalid then videoURL = SafeString(post.meta["video-url"])
            videoID = NASAPlusVideoIDFromSegment(videoURL)
            title = ""
            if post.title <> invalid then title = SafeString(post.title.rendered).Trim()
            title = title.Replace("&#8217;", "'").Replace("&amp;", "&").Replace("&#038;", "&")
            if videoID <> invalid and title <> "" then titles[videoID] = title
        end for
        if pageCount < 100 then exit while
        page = page + 1
    end while
    return titles
end function
