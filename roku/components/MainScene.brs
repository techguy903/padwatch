sub init()
    m.home = m.top.findNode("home")
    m.player = m.top.findNode("player")
    m.standby = m.top.findNode("standby")
    m.about = m.top.findNode("about")
    m.catalogTask = m.top.findNode("catalogTask")
    m.launchTask = m.top.findNode("launchTask")
    m.nasaTask = m.top.findNode("nasaTask")
    m.nasaNowPlayingTask = m.top.findNode("nasaNowPlayingTask")
    m.nwsTask = m.top.findNode("nwsTask")
    m.meteoTask = m.top.findNode("meteoTask")
    m.beachTask = m.top.findNode("beachTask")
    m.tfrTask = m.top.findNode("tfrTask")

    m.streams = ParseCatalog("")
    m.nasaEvents = []
    m.nasaNowPlayingTitle = invalid
    m.launches = []
    m.hero = invalid
    m.launchSite = StarbaseSite()
    m.weather = invalid
    m.winds = invalid
    m.beach = invalid
    m.airspace = invalid
    m.weatherUpdated = invalid
    m.windsUpdated = invalid
    m.beachUpdated = invalid
    m.airspaceUpdated = invalid
    m.weatherStale = false
    m.windsStale = false
    m.beachStale = false
    m.airspaceStale = false
    m.weatherState = "loading"
    m.windsState = "loading"
    m.beachState = "loading"
    m.airspaceState = "loading"
    m.playerOrigin = "watchLive"
    m.countdownLine = "T- --:--:--"
    m.launchComplete = false
    m.pendingDeepLink = invalid

    m.home.observeField("selectedAction", "onHomeAction")
    m.player.observeField("playerEvent", "onPlayerEvent")
    m.standby.observeField("choice", "onStandbyChoice")
    m.about.observeField("closed", "onAboutClosed")
    m.catalogTask.observeField("result", "onCatalogResult")
    m.launchTask.observeField("result", "onLaunchResult")
    m.nasaTask.observeField("result", "onNasaResult")
    m.nasaNowPlayingTask.observeField("result", "onNasaNowPlayingResult")
    m.nwsTask.observeField("result", "onNwsResult")
    m.meteoTask.observeField("result", "onMeteoResult")
    m.beachTask.observeField("result", "onBeachResult")
    m.tfrTask.observeField("result", "onTfrResult")

    m.top.findNode("countdownTimer").observeField("fire", "onCountdownTick")
    m.top.findNode("catalogTimer").observeField("fire", "onCatalogTick")
    m.top.findNode("conditionsTimer").observeField("fire", "onConditionsTick")

    m.top.backgroundURI = "pkg:/images/pad2-midnight-fhd.jpg"
    m.top.backgroundColor = "0x000000FF"

    publishHome()
    m.home.setFocus(true)
    m.home.callFunc("restoreFocus")
    startTask(m.catalogTask, false)
    startTask(m.launchTask, false)
    startTask(m.nasaTask, false)
    startNASANowPlaying(false)
    startWeatherTasks(false)
    m.top.findNode("countdownTimer").control = "start"
    m.top.findNode("catalogTimer").control = "start"
    m.top.findNode("conditionsTimer").control = "start"
    signalLaunchComplete()
    if m.top.launchArgs <> invalid
        handleDeepLink(m.top.launchArgs)
    else if m.pendingDeepLink <> invalid
        handleDeepLink(m.pendingDeepLink)
    end if
end sub

sub signalLaunchComplete()
    if m.launchComplete = true then return
    m.top.signalBeacon("AppLaunchComplete")
    m.launchComplete = true
end sub

sub onLaunchArgs()
    if m.home = invalid
        m.pendingDeepLink = m.top.launchArgs
        return
    end if
    handleDeepLink(m.top.launchArgs)
end sub

function handleDeepLink(info as object) as boolean
    if info = invalid then return false
    contentId = LCase(SafeString(info.contentId).Trim())
    mediaType = LCase(SafeString(info.mediaType).Trim())
    if contentId = "" and mediaType = "" then return false

    if m.about.visible
        m.about.visible = false
        m.about.closed = false
    end if
    if m.standby.visible
        m.standby.visible = false
        m.standby.choice = ""
    end if
    if m.player.visible
        closePlayer()
    end if

    if contentId = "nasa-plus" or contentId = "nasa+"
        openDeepLinkStream(LiftoffConfig().nasaPlusID)
        return true
    else if contentId = "launch-broadcast" or contentId = "spacex"
        openDeepLinkStream(LiftoffConfig().launchBroadcastID)
        return true
    else if mediaType = "live"
        m.home.selectedAction = { type: "watchLive", focusId: "watchLive" }
        return true
    end if

    restoreHomeFocus()
    return false
end function

sub openDeepLinkStream(streamId as string)
    stream = FindStream(m.streams, streamId)
    if stream <> invalid and stream.badge = "LIVE" and PlayableURL(stream) <> invalid
        openPlayer(streamId)
    else
        showStandby()
    end if
end sub

sub startTask(task as object, force as boolean)
    if task.state = "run" then return
    task.force = force
    task.control = "RUN"
end sub

sub startWeatherTasks(force as boolean)
    m.nwsTask.site = m.launchSite
    m.meteoTask.site = m.launchSite
    m.beachTask.site = m.launchSite
    m.tfrTask.site = m.launchSite
    startTask(m.nwsTask, force)
    startTask(m.meteoTask, force)
    startTask(m.beachTask, force)
    startTask(m.tfrTask, force)
end sub

sub startNASANowPlaying(force as boolean)
    nasa = FindStream(m.streams, LiftoffConfig().nasaPlusID)
    master = LiftoffConfig().nasaPlusLinearHLS
    if nasa <> invalid and ValidHLS(nasa.hlsURL) <> invalid then master = nasa.hlsURL
    if m.nasaNowPlayingTask.state = "run" then return
    m.nasaNowPlayingTask.masterURL = master
    m.nasaNowPlayingTask.force = force
    m.nasaNowPlayingTask.control = "RUN"
end sub

sub onCatalogTick()
    startTask(m.catalogTask, true)
    startNASANowPlaying(false)
end sub

sub onConditionsTick()
    startTask(m.launchTask, false)
    startTask(m.nasaTask, true)
    startWeatherTasks(true)
end sub

sub onCountdownTick()
    status = ""
    net = invalid
    if m.hero <> invalid
        status = SafeString(m.hero.status)
        net = m.hero.net
    end if
    snap = CountdownText(net, status)
    m.countdownLine = snap.line
    m.home.countdownLine = m.countdownLine
    m.player.countdownLine = m.countdownLine
    m.standby.countdownLine = m.countdownLine
end sub

sub onCatalogResult()
    result = m.catalogTask.result
    if result = invalid then return
    if result.entries <> invalid and result.entries.Count() > 0
        m.streams = result.entries
    end if
    startNASANowPlaying(false)
    publishHome()
    if m.player.visible
        m.player.streams = m.streams
    end if
end sub

sub onLaunchResult()
    result = m.launchTask.result
    if result = invalid then return
    if result.launches <> invalid
        m.launches = result.launches
        m.hero = SelectHero(m.launches)
    end if
    nextSite = ResolveLaunchSite(m.hero)
    if nextSite.id <> m.launchSite.id
        m.launchSite = nextSite
        m.weather = invalid
        m.winds = invalid
        m.beach = invalid
        m.airspace = invalid
        m.weatherState = "loading"
        m.windsState = "loading"
        m.beachState = "loading"
        m.airspaceState = "loading"
        startWeatherTasks(true)
    else
        m.launchSite = nextSite
    end if
    publishHome()
    onCountdownTick()
end sub

sub onNasaResult()
    result = m.nasaTask.result
    if result = invalid then return
    if result.entries <> invalid then m.nasaEvents = result.entries
    publishHome()
end sub

sub onNasaNowPlayingResult()
    result = m.nasaNowPlayingTask.result
    if result = invalid then return
    if result.title <> invalid and SafeString(result.title) <> ""
        m.nasaNowPlayingTitle = result.title
    end if
    publishHome()
end sub

sub onNwsResult()
    result = m.nwsTask.result
    if result = invalid then return
    if result.weather <> invalid
        m.weather = result.weather
        m.weatherUpdated = result.fetchedAt
        m.weatherStale = (result.stale = true)
        m.weatherState = "fresh"
    else if m.weather = invalid
        m.weatherState = "unavailable"
    end if
    applyWeatherBackstop()
    publishHome()
end sub

sub onMeteoResult()
    result = m.meteoTask.result
    if result = invalid then return
    if result.profile <> invalid
        m.winds = result.profile
        m.windsUpdated = result.fetchedAt
        m.windsStale = (result.stale = true)
        m.windsState = "fresh"
    else if m.winds = invalid
        m.windsState = "unavailable"
    end if
    applyWeatherBackstop()
    publishHome()
end sub

sub onBeachResult()
    result = m.beachTask.result
    if result = invalid then return
    if result.skipped = true
        m.beach = invalid
        m.beachUpdated = invalid
        m.beachStale = false
        m.beachState = "fresh"
    else if result.access <> invalid
        m.beach = result.access
        m.beachUpdated = result.fetchedAt
        m.beachStale = (result.stale = true)
        m.beachState = "fresh"
    else if m.beach = invalid
        m.beachState = "unavailable"
    end if
    publishHome()
end sub

sub onTfrResult()
    result = m.tfrTask.result
    if result = invalid then return
    if result.airspace <> invalid
        m.airspace = result.airspace
        m.airspaceUpdated = result.fetchedAt
        m.airspaceStale = (result.stale = true)
        m.airspaceState = "fresh"
    else if m.airspace = invalid
        m.airspaceState = "unavailable"
    end if
    publishHome()
end sub

sub applyWeatherBackstop()
    filled = ApplyOpenMeteoBackstop(m.weather, m.winds)
    if filled <> invalid
        m.weather = filled
        if m.weatherState = "unavailable" or m.weatherState = "loading"
            m.weatherState = "fresh"
        end if
    end if
end sub

sub publishHome()
    upcoming = BuildUpcomingItems(m.launches, m.nasaEvents, m.hero)
    m.home.homeData = {
        streams: m.streams
        hero: m.hero
        site: m.launchSite
        upcoming: upcoming
        nasaEvents: m.nasaEvents
        nasaNowPlayingTitle: m.nasaNowPlayingTitle
        weather: m.weather
        winds: m.winds
        beach: m.beach
        airspace: m.airspace
        weatherUpdated: m.weatherUpdated
        windsUpdated: m.windsUpdated
        beachUpdated: m.beachUpdated
        airspaceUpdated: m.airspaceUpdated
        weatherStale: m.weatherStale
        windsStale: m.windsStale
        beachStale: m.beachStale
        airspaceStale: m.airspaceStale
        weatherState: m.weatherState
        windsState: m.windsState
        beachState: m.beachState
        airspaceState: m.airspaceState
    }
    m.player.streams = m.streams
    padName = invalid
    if m.hero <> invalid then padName = m.hero.pad
    m.player.conditions = {
        weather: m.weather
        winds: m.winds
        beach: m.beach
        airspace: m.airspace
        site: m.launchSite
        pad: padName
    }
end sub

sub onHomeAction()
    action = m.home.selectedAction
    if action = invalid then return
    if action.focusId <> invalid then m.playerOrigin = action.focusId
    if action.type = "watchLive"
        launch = FindStream(m.streams, LiftoffConfig().launchBroadcastID)
        if launch <> invalid and PlayableURL(launch) <> invalid and launch.badge = "LIVE"
            openPlayer(LiftoffConfig().launchBroadcastID)
        else
            nasa = FindStream(m.streams, LiftoffConfig().nasaPlusID)
            if nasa <> invalid and nasa.badge = "LIVE" and PlayableURL(nasa) <> invalid
                ' Watch Live prefers a live launch broadcast, then NASA+.
                openPlayer(LiftoffConfig().nasaPlusID)
            else
                showStandby()
            end if
        end if
    else if action.type = "stream"
        stream = FindStream(m.streams, action.streamId)
        if stream <> invalid and stream.badge = "LIVE" and PlayableURL(stream) <> invalid
            openPlayer(stream.id)
        else
            showStandby()
        end if
    else if action.type = "refresh"
        startTask(m.catalogTask, true)
        startTask(m.launchTask, true)
        startTask(m.nasaTask, true)
        startNASANowPlaying(true)
        startWeatherTasks(true)
    else if action.type = "about"
        m.about.visible = true
        m.about.setFocus(true)
    end if
end sub

sub showStandby()
    nasa = FindStream(m.streams, LiftoffConfig().nasaPlusID)
    live = false
    if nasa <> invalid and nasa.badge = "LIVE" and PlayableURL(nasa) <> invalid then live = true
    m.standby.nasaLive = live
    m.standby.countdownLine = m.countdownLine
    m.standby.choice = ""
    m.standby.visible = true
    m.standby.setFocus(true)
end sub

sub onStandbyChoice()
    choice = m.standby.choice
    if choice = invalid or choice = "" then return
    m.standby.visible = false
    if choice = "nasa"
        openPlayer(LiftoffConfig().nasaPlusID)
    else
        restoreHomeFocus()
    end if
end sub

sub openPlayer(streamId as string)
    m.home.visible = false
    m.player.visible = true
    m.player.streams = m.streams
    m.player.activeStreamId = streamId
    m.player.countdownLine = m.countdownLine
    m.player.command = "play"
    m.player.setFocus(true)
end sub

sub onPlayerEvent()
    event = m.player.playerEvent
    if event = invalid then return
    if event.type = "exit"
        closePlayer()
    else if event.type = "switch"
        stream = FindStream(m.streams, event.streamId)
        if stream = invalid or stream.badge <> "LIVE" or PlayableURL(stream) = invalid
            ' Stay in player; startActiveStream already ran and will show the slate.
        end if
    end if
end sub

sub closePlayer()
    m.player.command = "stop"
    m.player.visible = false
    m.home.visible = true
    restoreHomeFocus()
end sub

sub onAboutClosed()
    if m.about.closed
        m.about.visible = false
        m.about.closed = false
        restoreHomeFocus()
    end if
end sub

sub restoreHomeFocus()
    m.home.restoreFocusId = m.playerOrigin
    m.home.visible = true
    m.home.setFocus(true)
    m.home.callFunc("restoreFocus")
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if m.about.visible or m.standby.visible or m.player.visible then return false
    if key = "back"
        ' Let the Roku OS leave the channel from Home.
        return false
    end if
    if m.home.visible
        if not m.home.hasFocus() then m.home.setFocus(true)
        return m.home.callFunc("handleRemoteKey", key)
    end if
    return false
end function
