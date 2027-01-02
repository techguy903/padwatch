sub init()
    m.focus = "watch"
    m.top.focusable = true
    applyFocus()
end sub

sub onCountdown()
    if m.top.countdownLine <> invalid
        m.top.findNode("standbyCountdown").text = m.top.countdownLine
    end if
end sub

sub onNasaLive()
    if m.top.nasaLive
        m.top.findNode("nasaLine").text = "NASA+ is live"
        m.top.findNode("watchNasaLabel").text = "Watch NASA+"
        m.top.findNode("watchNasa").visible = true
        m.focus = "watch"
    else
        m.top.findNode("nasaLine").text = "NASA+ is standing by"
        m.top.findNode("watchNasa").visible = false
        m.focus = "back"
    end if
    applyFocus()
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back"
        m.top.choice = "back"
        return true
    else if key = "left" or key = "right"
        if m.top.nasaLive
            if m.focus = "watch"
                m.focus = "back"
            else
                m.focus = "watch"
            end if
            applyFocus()
        end if
        return true
    else if key = "OK"
        if m.focus = "watch" and m.top.nasaLive
            m.top.choice = "nasa"
        else
            m.top.choice = "back"
        end if
        return true
    end if
    return true
end function

sub applyFocus()
    style = HomeFocusStyle()
    watchBg = m.top.findNode("watchNasaBg")
    backBg = m.top.findNode("backBg")
    if m.focus = "watch" and m.top.nasaLive
        if watchBg <> invalid then watchBg.uri = style.pillFocus
        if backBg <> invalid then backBg.uri = style.pillIdle
    else
        if watchBg <> invalid then watchBg.uri = style.pillIdle
        if backBg <> invalid then backBg.uri = style.pillFocus
    end if
end sub
