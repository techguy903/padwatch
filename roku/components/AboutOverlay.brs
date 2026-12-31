sub init()
    cfg = LiftoffConfig()
    m.top.focusable = true
    m.top.findNode("disclaimer").text = "Unofficial. Liftoff TV is not affiliated with, endorsed by, or sponsored by SpaceX or NASA."
    m.top.findNode("summary").text = "Liftoff TV is built for the big screen. Live launch streams, real-time T-minus countdowns in your local time zone, and live launch weather conditions come together in one clean Roku experience. No accounts, no analytics, and no tracking. Free public feeds only."
    m.top.findNode("privacy").text = "Privacy: no account, no advertising identifier, and no sale of data. Playback stays in the channel with native HLS." + Chr(10) + "Privacy Policy: " + cfg.privacyURL + Chr(10) + "Site: " + cfg.siteURL
    m.top.findNode("support").text = "Support & Privacy Policy" + Chr(10) + cfg.supportURL + Chr(10) + cfg.privacyURL
    m.top.findNode("supportCaption").text = "Scan or visit liftoff.alexraybeard.com/support"
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" or key = "OK"
        m.top.closed = true
        return true
    end if
    return true
end function
