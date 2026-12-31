sub init()
    m.focusIds = ["launchPill", "nasaPill", "refreshBtn", "aboutBtn", "watchLive", "upcoming0", "upcoming1", "cond0", "cond1", "cond2", "cond3"]
    m.focusIndex = 4
    m.top.focusable = true
    applyFocus()
end sub

sub onHomeData()
    data = m.top.homeData
    if data = invalid then return

    launch = FindStream(data.streams, LiftoffConfig().launchBroadcastID)
    nasa = FindStream(data.streams, LiftoffConfig().nasaPlusID)
    applyPill("launch", launch)
    applyPill("nasa", nasa)

    weather = data.weather
    beach = data.beach
    site = data.site
    if site = invalid then site = StarbaseSite()
    padName = invalid
    if data.hero <> invalid then padName = data.hero.pad
    airspaceOK = data.airspace <> invalid and data.airspaceState <> "loading" and data.airspaceState <> "unavailable"
    m.top.findNode("weatherPill").text = WeatherPillText(weather, beach, site, padName, data.airspace, airspaceOK)
    m.top.findNode("conditionsHeader").text = ConditionsHeading(site)
    updatePopovers(data)

    hero = data.hero
    if hero = invalid
        m.top.findNode("heroName").text = "No orbital launch in the schedule"
        m.top.findNode("heroMeta").text = "The schedule has not loaded."
        m.top.findNode("heroNet").text = ""
        m.top.findNode("heroStatus").text = "NEXT LAUNCH"
    else
        m.top.findNode("heroName").text = SafeString(hero.name)
        meta = []
        if SafeString(hero.vehicle) <> "" then meta.Push(hero.vehicle)
        if SafeString(hero.mission) <> "" then meta.Push(hero.mission)
        if SafeString(hero.pad) <> "" then meta.Push(hero.pad)
        if SafeString(hero.location) <> "" then meta.Push(hero.location)
        m.top.findNode("heroMeta").text = JoinParts(meta, " · ")
        m.top.findNode("heroNet").text = LocalTimeText(hero.net)
        if launch <> invalid and launch.badge = "LIVE"
            m.top.findNode("heroStatus").text = "LIVE"
        else
            m.top.findNode("heroStatus").text = "NEXT LAUNCH"
        end if
    end if

    upcoming = data.upcoming
    applyUpcoming(0, upcoming)
    applyUpcoming(1, upcoming)

    applySurface(data)
    applyWinds(data)
    applyBeach(data)
    applyAirspace(data)
end sub

sub onCountdown()
    if m.top.countdownLine <> invalid and m.top.countdownLine <> ""
        m.top.findNode("heroCountdown").text = m.top.countdownLine
    end if
end sub

sub applyPill(prefix as string, stream as object)
    live = stream <> invalid and stream.badge = "LIVE"
    if live
        m.top.findNode(prefix + "PillDot").color = "0x22C55EFF"
    else
        m.top.findNode(prefix + "PillDot").color = "0xEF4444FF"
    end if
end sub

sub applyUpcoming(index as integer, upcoming as object)
    prefix = "upcoming" + index.ToStr()
    if upcoming = invalid or index >= upcoming.Count()
        m.top.findNode(prefix + "Eyebrow").text = ""
        if index = 0
            m.top.findNode(prefix + "Title").text = "No follow-on events yet"
        else
            m.top.findNode(prefix + "Title").text = ""
        end if
        m.top.findNode(prefix + "Subtitle").text = ""
        return
    end if
    item = upcoming[index]
    m.top.findNode(prefix + "Eyebrow").text = SafeString(item.eyebrow)
    m.top.findNode(prefix + "Title").text = SafeString(item.title)
    m.top.findNode(prefix + "Subtitle").text = SafeString(item.subtitle)
end sub

sub applySurface(data as object)
    weather = data.weather
    m.top.findNode("cond0Value").text = SurfaceHeadline(weather)
    if weather = invalid
        m.top.findNode("cond0Line1").text = fallbackText(data.weatherState)
        m.top.findNode("cond0Line2").text = ""
        m.top.findNode("cond0Line3").text = ""
    else
        summary = SafeString(weather.summary)
        if summary = "" then summary = "Condition unavailable"
        m.top.findNode("cond0Line1").text = summary
        m.top.findNode("cond0Line2").text = SurfaceWindLine(weather)
        m.top.findNode("cond0Line3").text = ConciseAlertLabel(weather.alerts)
    end if
    m.top.findNode("cond0Fresh").text = freshnessLine(data.weatherUpdated, data.weatherStale)
end sub

sub applyWinds(data as object)
    profile = data.winds
    rows = UpperWindsRows(profile)
    m.top.findNode("cond1Value").text = rows[0]
    m.top.findNode("cond1Line1").text = rows[1]
    m.top.findNode("cond1Line2").text = "1000 / 850 / 700 / 500 hPa (kt)"
    m.top.findNode("cond1Fresh").text = freshnessLine(data.windsUpdated, data.windsStale)
end sub

sub applyBeach(data as object)
    site = data.site
    if site = invalid then site = StarbaseSite()
    beach = data.beach
    airspace = data.airspace
    if site.isStarbase = true
        m.top.findNode("cond2Title").text = "BEACH & ROAD"
        if beach = invalid
            m.top.findNode("cond2Value").text = fallbackText(data.beachState)
            m.top.findNode("cond2Line1").text = ""
            m.top.findNode("cond2Line2").text = ""
        else
            m.top.findNode("cond2Value").text = beach.summaryLine
            m.top.findNode("cond2Line1").text = beach.roadLine
            detail = SafeString(beach.headline)
            if beach.windows <> invalid and beach.windows.Count() > 0
                detail = beach.windows[0]
            end if
            m.top.findNode("cond2Line2").text = detail
        end if
        m.top.findNode("cond2Fresh").text = freshnessLine(data.beachUpdated, data.beachStale)
        return
    end if

    m.top.findNode("cond2Title").text = "AIRSPACE & PAD"
    pad = invalid
    if data.hero <> invalid then pad = ShortPadName(data.hero.pad)
    if pad <> invalid
        m.top.findNode("cond2Value").text = pad
    else if airspace <> invalid
        m.top.findNode("cond2Value").text = airspace.summary
    else
        m.top.findNode("cond2Value").text = fallbackText(data.airspaceState)
    end if
    if airspace = invalid
        m.top.findNode("cond2Line1").text = ""
        m.top.findNode("cond2Line2").text = ""
    else
        m.top.findNode("cond2Line1").text = airspace.summary
        detail = ""
        if airspace.notices <> invalid and airspace.notices.Count() > 0
            detail = SafeString(airspace.notices[0].detail)
        end if
        m.top.findNode("cond2Line2").text = detail
    end if
    m.top.findNode("cond2Fresh").text = freshnessLine(data.airspaceUpdated, data.airspaceStale)
end sub

sub applyAirspace(data as object)
    weather = data.weather
    airspace = data.airspace
    m.top.findNode("cond3Value").text = VisibilityHeadline(weather)
    station = "NWS"
    if data.site <> invalid and SafeString(data.site.nwsStationID) <> ""
        station = "NWS " + data.site.nwsStationID
    else if weather <> invalid and SafeString(weather.stationID) <> ""
        station = "NWS " + weather.stationID
    end if
    if weather = invalid
        m.top.findNode("cond3Line1").text = station
    else if weather.visibilityMiles = invalid
        m.top.findNode("cond3Line1").text = station
    else if weather.visibilityMiles >= 10
        m.top.findNode("cond3Line1").text = "Clear view"
    else if weather.visibilityMiles >= 6
        m.top.findNode("cond3Line1").text = "Good visibility"
    else if weather.visibilityMiles >= 3
        m.top.findNode("cond3Line1").text = "Reduced"
    else
        m.top.findNode("cond3Line1").text = "Low visibility"
    end if
    if airspace = invalid
        m.top.findNode("cond3Line2").text = fallbackText(data.airspaceState)
    else
        m.top.findNode("cond3Line2").text = airspace.summary
    end if
    stamp = data.weatherUpdated
    if data.airspaceUpdated <> invalid then stamp = data.airspaceUpdated
    m.top.findNode("cond3Fresh").text = freshnessLine(stamp, data.airspaceStale)
end sub

function fallbackText(state as dynamic) as string
    if state = "loading" then return "Loading"
    if state = "unavailable" then return "Unavailable"
    return "No report"
end function

function freshnessLine(stamp as dynamic, stale as dynamic) as string
    line = FreshnessText(stamp)
    if stale = true then line = line + " · cached"
    return line
end function

function JoinParts(parts as object, sep as string) as string
    if parts = invalid or parts.Count() = 0 then return ""
    line = parts[0]
    for i = 1 to parts.Count() - 1
        line = line + sep + parts[i]
    end for
    return line
end function

function handleRemoteKey(key as string) as boolean
    return onKeyEvent(key, true)
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if not m.top.hasFocus() then m.top.setFocus(true)
    if key = "left"
        moveFocus(-1, 0)
        return true
    else if key = "right"
        moveFocus(1, 0)
        return true
    else if key = "up"
        moveFocus(0, -1)
        return true
    else if key = "down"
        current = m.focusIds[m.focusIndex]
        if current = "refreshBtn" or current = "aboutBtn"
            setFocusId("watchLive")
        else
            moveFocus(0, 1)
        end if
        return true
    else if key = "OK"
        activateFocused()
        return true
    end if
    return false
end function

sub moveFocus(dx as integer, dy as integer)
    rows = focusRows()
    current = m.focusIds[m.focusIndex]
    row = 0
    col = 0
    for r = 0 to rows.Count() - 1
        for c = 0 to rows[r].Count() - 1
            if rows[r][c] = current
                row = r
                col = c
            end if
        end for
    end for

    if dx <> 0
        nextCol = col + dx
        if nextCol < 0 then nextCol = 0
        if nextCol > rows[row].Count() - 1 then nextCol = rows[row].Count() - 1
        setFocusId(rows[row][nextCol])
        return
    end if

    nextRow = row + dy
    if nextRow < 0 then nextRow = 0
    if nextRow > rows.Count() - 1 then nextRow = rows.Count() - 1
    nextCol = col
    if nextCol > rows[nextRow].Count() - 1 then nextCol = rows[nextRow].Count() - 1
    setFocusId(rows[nextRow][nextCol])
end sub

function focusRows() as object
    upcoming = ["upcoming0"]
    data = m.top.homeData
    if data <> invalid and data.upcoming <> invalid and data.upcoming.Count() > 1
        upcoming.Push("upcoming1")
    end if
    return [
        ["launchPill", "nasaPill", "refreshBtn", "aboutBtn"]
        ["watchLive"]
        upcoming
        ["cond0", "cond1", "cond2", "cond3"]
    ]
end function

sub setFocusId(id as string)
    for i = 0 to m.focusIds.Count() - 1
        if m.focusIds[i] = id
            m.focusIndex = i
            exit for
        end if
    end for
    m.top.restoreFocusId = id
    applyFocus()
    updatePopovers(m.top.homeData)
end sub

function restoreFocus() as boolean
    id = m.top.restoreFocusId
    if id = invalid or id = "" then id = "watchLive"
    setFocusId(id)
    m.top.setFocus(true)
    return true
end function

function ConciseAlertLabel(alerts as object) as string
    if alerts = invalid or alerts.Count() = 0 then return ""
    event = SafeString(alerts[0].event).Trim()
    lower = LCase(event)
    for each suffix in [" statement", " advisory"]
        if Len(event) > Len(suffix) and Right(lower, Len(suffix)) = suffix
            event = Left(event, Len(event) - Len(suffix)).Trim()
            exit for
        end if
    end for
    if event = "" then event = "Weather"
    line = "Alert: " + event
    if alerts.Count() > 1 then line = line + " +" + (alerts.Count() - 1).ToStr()
    return line
end function

sub applyFocus()
    current = m.focusIds[m.focusIndex]
    style = HomeFocusStyle()
    rings = {
        launchPill: "launchPillFocus"
        nasaPill: "nasaPillFocus"
        refreshBtn: "refreshFocus"
        aboutBtn: "aboutFocus"
        watchLive: "watchLiveFocus"
        upcoming0: "upcoming0Focus"
        upcoming1: "upcoming1Focus"
        cond0: "cond0Focus"
        cond1: "cond1Focus"
        cond2: "cond2Focus"
        cond3: "cond3Focus"
    }
    borders = {
        launchPill: "launchPillBorder"
        nasaPill: "nasaPillBorder"
        refreshBtn: "refreshBorder"
        aboutBtn: "aboutBorder"
        watchLive: "watchLiveBorder"
        upcoming0: "upcoming0Border"
        upcoming1: "upcoming1Border"
        cond0: "cond0Border"
        cond1: "cond1Border"
        cond2: "cond2Border"
        cond3: "cond3Border"
    }
    fills = {
        launchPill: "launchPillBg"
        nasaPill: "nasaPillBg"
        refreshBtn: "refreshBg"
        aboutBtn: "aboutBg"
        watchLive: "watchLiveBg"
        upcoming0: "upcoming0Bg"
        upcoming1: "upcoming1Bg"
        cond0: "cond0Bg"
        cond1: "cond1Bg"
        cond2: "cond2Bg"
        cond3: "cond3Bg"
    }
    idleFills = {
        launchPill: style.idleControlFill
        nasaPill: style.idleControlFill
        refreshBtn: style.idleControlFill
        aboutBtn: style.idleControlFill
        watchLive: style.idleControlFill
        upcoming0: style.idleCardFill
        upcoming1: style.idleCardFill
        cond0: style.idleCardFill
        cond1: style.idleCardFill
        cond2: style.idleCardFill
        cond3: style.idleCardFill
    }
    for each id in rings
        focused = (id = current)
        wash = m.top.findNode(rings[id])
        if wash <> invalid
            if focused
                wash.color = style.focusWash
            else
                wash.color = style.idleWash
            end if
        end if
        border = m.top.findNode(borders[id])
        if border <> invalid
            if focused
                border.color = style.focusBorder
            else
                border.color = style.idleBorder
            end if
        end if
        fill = m.top.findNode(fills[id])
        if fill <> invalid
            if focused
                fill.color = style.focusFill
            else
                fill.color = idleFills[id]
            end if
        end if
    end for

    heroFocused = (current = "watchLive")
    heroBorder = m.top.findNode("heroBorder")
    heroCard = m.top.findNode("heroCard")
    heroFocus = m.top.findNode("heroFocus")
    if heroBorder <> invalid
        if heroFocused
            heroBorder.color = style.focusBorder
        else
            heroBorder.color = style.idleBorder
        end if
    end if
    if heroCard <> invalid
        if heroFocused
            heroCard.color = style.focusFill
        else
            heroCard.color = style.idleCardFill
        end if
    end if
    if heroFocus <> invalid
        if heroFocused
            heroFocus.color = style.focusWash
        else
            heroFocus.color = style.idleWash
        end if
    end if
end sub

sub updatePopovers(data as object)
    popover = m.top.findNode("streamPopover")
    if popover = invalid then return
    current = m.focusIds[m.focusIndex]
    if data = invalid or (current <> "launchPill" and current <> "nasaPill")
        popover.visible = false
        return
    end if
    preview = invalid
    if current = "launchPill"
        stream = FindStream(data.streams, LiftoffConfig().launchBroadcastID)
        preview = LaunchBroadcastPreview(stream, data.hero)
        popover.translation = [388, 100]
    else
        stream = FindStream(data.streams, LiftoffConfig().nasaPlusID)
        preview = NASAPlusPreview(stream, data.nasaEvents, data.nasaNowPlayingTitle)
        popover.translation = [580, 100]
    end if
    status = "STANDBY"
    if preview.isLive = true then status = "LIVE"
    statusNode = m.top.findNode("popoverStatus")
    statusNode.text = status
    if status = "LIVE"
        statusNode.color = "0x22C55EFF"
    else
        statusNode.color = "0xEF4444FF"
    end if
    m.top.findNode("popoverHeadline").text = preview.headline
    m.top.findNode("popoverDetail").text = SafeString(preview.detail)
    m.top.findNode("popoverHint").text = preview.hint
    popover.visible = true
end sub

sub activateFocused()
    id = m.focusIds[m.focusIndex]
    action = { type: "none", focusId: id }
    if id = "watchLive"
        action = { type: "watchLive", focusId: id }
    else if id = "launchPill"
        action = { type: "stream", streamId: LiftoffConfig().launchBroadcastID, focusId: id }
    else if id = "nasaPill"
        action = { type: "stream", streamId: LiftoffConfig().nasaPlusID, focusId: id }
    else if id = "refreshBtn"
        action = { type: "refresh", focusId: id }
    else if id = "aboutBtn"
        action = { type: "about", focusId: id }
    else if id = "upcoming0" or id = "upcoming1"
        action = { type: "upcoming", focusId: id }
    end if
    m.top.selectedAction = action
end sub
