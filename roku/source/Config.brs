' Liftoff TV Roku channel configuration.
' Live site, support, and privacy URLs published by Maya.
function LiftoffConfig() as object
    return {
        channelName: "Liftoff TV"
        userAgent: "LiftoffTV-Roku/1.0"
        catalogURL: "https://padwatch-catalog.alexbeard903.workers.dev/streams.json"
        nasaPlusCatalogURL: "https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json"
        launchLibraryURL: "https://ll.thespacedevs.com/2.3.0/launches/upcoming/?mode=detailed&limit=25&lsp__id=121"
        nwsPointsURL: "https://api.weather.gov/points/25.9972,-97.1561"
        nwsAlertsURL: "https://api.weather.gov/alerts/active?point=25.9972,-97.1561"
        nwsKBROURL: "https://api.weather.gov/stations/KBRO/observations/latest"
        openMeteoURL: "https://api.open-meteo.com/v1/forecast?latitude=25.9972&longitude=-97.1561&current=wind_speed_10m,wind_direction_10m,wind_gusts_10m&hourly=wind_speed_1000hPa,wind_direction_1000hPa,wind_speed_850hPa,wind_direction_850hPa,wind_speed_700hPa,wind_direction_700hPa,wind_speed_500hPa,wind_direction_500hPa&wind_speed_unit=kn&forecast_days=1&timezone=America%2FChicago"
        beachURL: "https://starbase.texas.gov/beach-road-access"
        tfrURL: "https://tfr.faa.gov/tfrapi/getTfrList"
        siteURL: "https://liftoff.alexraybeard.com"
        supportURL: "https://liftoff.alexraybeard.com/support"
        privacyURL: "https://liftoff.alexraybeard.com/privacy"
        catalogTTL: 60
        catalogRefreshSeconds: 75
        launchTTL: 420
        conditionsTTL: 300
        conditionsRefreshSeconds: 300
        stallTimeoutSeconds: 15
        hudAutoHideSeconds: 8
        httpTimeoutMs: 12000
        launchBroadcastID: "launch-broadcast"
        nasaPlusID: "nasa-plus"
        launchBroadcastTitle: "SpaceX"
        nasaPlusTitle: "NASA+"
        nasaPlusLinearHLS: "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"
    }
end function

' Shared Home liquid-glass focus treatment for every card, pill, and button.
function HomeFocusStyle() as object
    return {
        idleBorder: "0xFFFFFF2E"
        focusBorder: "0x38BDF8FF"
        idleCardFill: "0x0B1220D6"
        idleControlFill: "0x0A0F1AD6"
        focusFill: "0x14324AE6"
        idleWash: "0x00000000"
        focusWash: "0x38BDF840"
        cardIdle: "pkg:/images/card-panel.9.png"
        cardFocus: "pkg:/images/card-focus.9.png"
        pillIdle: "pkg:/images/pill-panel.9.png"
        pillFocus: "pkg:/images/pill-focus.9.png"
        modal: "pkg:/images/modal-panel.9.png"
    }
end function

function DefaultCatalogEntries() as object
    cfg = LiftoffConfig()
    return [
        {
            id: cfg.launchBroadcastID
            title: cfg.launchBroadcastTitle
            subtitle: invalid
            provider: "xBroadcast"
            hlsURL: invalid
            replayOrStandbyURL: invalid
            initiallyLive: false
        }
        {
            id: cfg.nasaPlusID
            title: cfg.nasaPlusTitle
            subtitle: invalid
            provider: "nasaPlus"
            hlsURL: cfg.nasaPlusLinearHLS
            replayOrStandbyURL: invalid
            initiallyLive: true
        }
    ]
end function
