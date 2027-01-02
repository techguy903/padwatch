sub init()
    m.video = m.top.findNode("video")
    m.video.observeField("state", "onVideoState")
    m.overlay = "none"
    m.slateFocus = "switch"
    m.switchIndex = 0
    m.usingStandby = false
    m.bufferingSince = 0
    m.miniPinned = false
    m.top.focusable = true
    m.stallTimer = CreateObject("roSGNode", "Timer")
    m.stallTimer.duration = 1
    m.stallTimer.repeat = true
    m.stallTimer.observeField("fire", "onStallTick")
    m.top.appendChild(m.stallTimer)
    m.hudTimer = CreateObject("roSGNode", "Timer")
    m.hudTimer.duration = LiftoffConfig().hudAutoHideSeconds
    m.hudTimer.repeat = false
    m.hudTimer.observeField("fire", "onHudTimeout")
    m.top.appendChild(m.hudTimer)
    m.hintTimer = CreateObject("roSGNode", "Timer")
    m.hintTimer.duration = 5
    m.hintTimer.repeat = false
    m.hintTimer.observeField("fire", "onHintTimeout")
    m.top.appendChild(m.hintTimer)
end sub

sub onCommand()
    command = m.top.command
    if command = "play"
        startActiveStream()
        m.hintTimer.control = "start"
        m.stallTimer.control = "start"
        m.top.findNode("hint").visible = true
    else if command = "stop"
        stopPlayback()
    end if
end sub

sub onStreams()
    refreshSwitcher()
end sub

sub onConditions()
    data = m.top.conditions
    if data = invalid then return
    weather = data.weather
    winds = data.winds
    beach = data.beach
    airspace = data.airspace
    surface = "Surface —"
    if weather <> invalid
        surface = "Surface  " + SurfaceHeadline(weather) + "  " + SurfaceWindLine(weather)
    end if
    windLine = "Upper winds —"
    if winds <> invalid then windLine = UpperWindsHeadline(winds)
    site = data.site
    if site = invalid then site = StarbaseSite()
    beachLine = "Beach —"
    if site.isStarbase = true
        if beach <> invalid then beachLine = beach.summaryLine + "  " + beach.roadLine
    else
        pad = ShortPadName(data.pad)
        if pad = invalid then pad = site.displayName
        beachLine = "Pad  " + pad
    end if
    airLine = "Airspace —"
    vis = VisibilityHeadline(weather)
    if airspace <> invalid
        airLine = vis + "  " + airspace.summary
    else
        airLine = vis
    end if
    m.top.findNode("hudSurface").text = surface
    m.top.findNode("hudWinds").text = windLine
    m.top.findNode("hudBeach").text = beachLine
    m.top.findNode("hudAir").text = airLine
    mini = SurfaceHeadline(weather) + "  ·  " + VisibilityHeadline(weather)
    if site.isStarbase = true
        if beach <> invalid then mini = mini + "  ·  " + beach.summaryLine
    else
        pad = ShortPadName(data.pad)
        if pad = invalid then pad = site.shortName
        mini = mini + "  ·  " + pad
    end if
    if airspace <> invalid then mini = mini + "  ·  " + airspace.summary
    m.top.findNode("miniHud").text = mini
end sub

sub onCountdown()
    if m.top.countdownLine <> invalid
        m.top.findNode("slateCountdown").text = m.top.countdownLine
    end if
end sub

sub startActiveStream()
    m.usingStandby = false
    stream = currentStream()
    url = invalid
    if stream <> invalid
        if stream.badge = "LIVE" then url = ValidHLS(stream.hlsURL)
        if url = invalid then url = ValidHLS(stream.replayOrStandbyURL)
        if url <> invalid and stream.badge <> "LIVE" then m.usingStandby = true
    end if
    if url = invalid
        showSlate("This stream is not live yet. The countdown stays on screen.")
        return
    end if
    hideSlate()
    playURL(url)
end sub

sub playURL(url as string)
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.streamFormat = "hls"
    m.video.content = content
    m.video.control = "play"
    m.bufferingSince = 0
end sub

sub stopPlayback()
    m.video.control = "stop"
    m.stallTimer.control = "stop"
    m.hudTimer.control = "stop"
    closeOverlays()
end sub

function currentStream() as object
    streams = m.top.streams
    if streams = invalid then return invalid
    id = m.top.activeStreamId
    found = FindStream(streams, id)
    if found <> invalid then return found
    if streams.Count() > 0 then return streams[0]
    return invalid
end function

sub onVideoState()
    state = m.video.state
    if state = "buffering"
        if m.bufferingSince = 0 then m.bufferingSince = NowSeconds()
    else
        m.bufferingSince = 0
    end if
    if state = "error"
        handleFailure("The stream dropped. Pick a backup or wait for the next source.")
    else if state = "finished"
        handleFailure("Playback ended. The countdown stays on screen.")
    end if
end sub

sub onStallTick()
    if m.bufferingSince > 0 and (NowSeconds() - m.bufferingSince) >= LiftoffConfig().stallTimeoutSeconds
        m.bufferingSince = 0
        handleFailure("The stream stalled. Pick a backup or wait for the next source.")
    end if
end sub

sub handleFailure(reason as string)
    stream = currentStream()
    standby = invalid
    if stream <> invalid then standby = ValidHLS(stream.replayOrStandbyURL)
    if standby <> invalid and not m.usingStandby
        m.usingStandby = true
        hideSlate()
        playURL(standby)
        return
    end if
    showSlate(reason)
end sub

sub showSlate(reason as string)
    m.video.control = "stop"
    m.top.findNode("slateScrim").visible = true
    m.top.findNode("slate").visible = true
    m.top.findNode("slateReason").text = reason
    m.slateFocus = "switch"
    applyPlayerFocus()
end sub

sub hideSlate()
    m.top.findNode("slateScrim").visible = false
    m.top.findNode("slate").visible = false
end sub

sub refreshSwitcher()
    streams = m.top.streams
    if streams = invalid then return
    for i = 0 to 1
        prefix = "switch" + i.ToStr()
        if i < streams.Count()
            stream = streams[i]
            m.top.findNode(prefix + "Title").text = stream.title
            m.top.findNode(prefix + "Badge").text = stream.badge
            if stream.badge = "LIVE"
                m.top.findNode(prefix + "Badge").color = "0x22C55EFF"
            else
                m.top.findNode(prefix + "Badge").color = "0xA1A1AAFF"
            end if
        end if
    end for
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false

    if key = "back"
        if m.overlay <> "none"
            closeOverlays()
            return true
        end if
        m.top.playerEvent = { type: "exit" }
        return true
    end if

    if key = "play" or key = "playonly" or key = "pause"
        togglePlayPause()
        return true
    end if

    if m.overlay = "switcher"
        return handleSwitcherKey(key)
    else if m.overlay = "hud"
        return handleHudKey(key)
    else if m.top.findNode("slate").visible
        return handleSlateKey(key)
    end if

    if key = "up"
        openSwitcher()
        return true
    else if key = "down"
        openHud()
        return true
    else if key = "OK"
        togglePlayPause()
        return true
    else if key = "left" or key = "right"
        return true
    end if
    ' Leave options (*) and replay for the Roku system Closed Captions / Instant Replay handlers.
    return false
end function

sub togglePlayPause()
    if m.top.findNode("slate").visible then return
    if m.video.state = "playing"
        m.video.control = "pause"
    else
        m.video.control = "resume"
        if m.video.state = "paused" then m.video.control = "resume"
        if m.video.content <> invalid and m.video.state <> "playing"
            m.video.control = "play"
        end if
    end if
end sub

function handleSwitcherKey(key as string) as boolean
    if key = "left" or key = "right"
        if m.switchIndex = 0
            m.switchIndex = 1
        else
            m.switchIndex = 0
        end if
        applyPlayerFocus()
        return true
    else if key = "OK"
        streams = m.top.streams
        if streams <> invalid and m.switchIndex < streams.Count()
            chosen = streams[m.switchIndex]
            m.top.activeStreamId = chosen.id
            closeOverlays()
            m.top.playerEvent = { type: "switch", streamId: chosen.id }
            startActiveStream()
        end if
        return true
    else if key = "down" or key = "up"
        closeOverlays()
        return true
    end if
    return false
end function

function handleHudKey(key as string) as boolean
    if key = "OK"
        m.miniPinned = not m.miniPinned
        if m.miniPinned
            m.top.findNode("pinLabel").text = "Unpin Mini HUD"
        else
            m.top.findNode("pinLabel").text = "Pin Mini HUD"
        end if
        m.top.findNode("miniHud").visible = m.miniPinned and m.overlay <> "hud"
        return true
    else if key = "up" or key = "down"
        closeOverlays()
        return true
    end if
    return false
end function

function handleSlateKey(key as string) as boolean
    if key = "left" or key = "right"
        if m.slateFocus = "switch"
            m.slateFocus = "home"
        else
            m.slateFocus = "switch"
        end if
        applyPlayerFocus()
        return true
    else if key = "OK"
        if m.slateFocus = "switch"
            openSwitcher()
        else
            m.top.playerEvent = { type: "exit" }
        end if
        return true
    else if key = "up"
        openSwitcher()
        return true
    else if key = "down"
        openHud()
        return true
    end if
    return false
end function

sub openSwitcher()
    m.overlay = "switcher"
    m.hudTimer.control = "stop"
    m.top.findNode("switcher").visible = true
    m.top.findNode("hud").visible = false
    m.top.findNode("hint").visible = false
    streams = m.top.streams
    m.switchIndex = 0
    if streams <> invalid
        for i = 0 to streams.Count() - 1
            if streams[i].id = m.top.activeStreamId then m.switchIndex = i
        end for
    end if
    applyPlayerFocus()
end sub

sub openHud()
    m.overlay = "hud"
    m.top.findNode("hud").visible = true
    m.top.findNode("switcher").visible = false
    m.top.findNode("hint").visible = false
    m.top.findNode("miniHud").visible = false
    m.hudTimer.control = "stop"
    m.hudTimer.control = "start"
    applyPlayerFocus()
end sub

sub closeOverlays()
    m.overlay = "none"
    m.hudTimer.control = "stop"
    m.top.findNode("switcher").visible = false
    m.top.findNode("hud").visible = false
    m.top.findNode("miniHud").visible = m.miniPinned
    applyPlayerFocus()
end sub

sub onHudTimeout()
    if m.overlay = "hud" then closeOverlays()
end sub

sub onHintTimeout()
    m.top.findNode("hint").visible = false
end sub

sub applyPlayerFocus()
    style = HomeFocusStyle()
    m.top.findNode("slateSwitchBg").uri = style.pillIdle
    m.top.findNode("slateHomeBg").uri = style.pillIdle
    m.top.findNode("switch0Bg").uri = style.cardIdle
    m.top.findNode("switch1Bg").uri = style.cardIdle
    m.top.findNode("pinBg").uri = style.pillIdle
    if m.overlay = "switcher"
        m.top.findNode("switch" + m.switchIndex.ToStr() + "Bg").uri = style.cardFocus
    else if m.overlay = "hud"
        m.top.findNode("pinBg").uri = style.pillFocus
    else if m.top.findNode("slate").visible
        if m.slateFocus = "switch"
            m.top.findNode("slateSwitchBg").uri = style.pillFocus
        else
            m.top.findNode("slateHomeBg").uri = style.pillFocus
        end if
    end if
end sub
