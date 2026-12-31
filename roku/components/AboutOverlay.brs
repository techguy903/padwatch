sub init()
    cfg = LiftoffConfig()
    m.top.focusable = true
    m.top.findNode("disclaimer").text = "Unofficial. Liftoff TV is not affiliated with, endorsed by, or sponsored by SpaceX or NASA."
    m.top.findNode("summary").text = "Liftoff TV is built for the big screen. Live launch streams, real-time T-minus countdowns in your local time zone, and live Starbase pad and weather conditions come together in one clean Roku experience. No accounts, no analytics, and no tracking. Free public feeds only."
    m.top.findNode("privacy").text = "Privacy: no account, no advertising identifier, and no sale of data. Playback stays in the channel with native HLS. Support and the privacy policy are published at the URL below."
    ' Support and privacy currently share one config constant.
    ' Swap cfg.supportURL / cfg.privacyURL to https://liftofftv.alexraybeard.com/support
    ' and https://liftofftv.alexraybeard.com/privacy once those pages are live.
    m.top.findNode("support").text = "Support & Privacy Policy" + Chr(10) + cfg.supportURL + Chr(10) + cfg.privacyURL
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" or key = "OK"
        m.top.closed = true
        return true
    end if
    return true
end function
