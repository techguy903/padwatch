' Liftoff TV Roku channel configuration.
' Support and privacy currently share the public repository URL.
' Swap SUPPORT_URL to https://liftofftv.alexraybeard.com/support
' and PRIVACY_URL to https://liftofftv.alexraybeard.com/privacy once those pages are live.
function LiftoffConfig() as object
    return {
        channelName: "Liftoff TV"
        userAgent: "LiftoffTV-Roku/1.0"
        catalogURL: "https://padwatch-catalog.alexbeard903.workers.dev/streams.json"
        nasaPlusCatalogURL: "https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json"
        launchLibraryURL: "https://ll.thespacedevs.com/2.3.0/launches/upcoming/?mode=detailed&limit=25&lsp__id=121"
        nwsPointsURL: "https://api.weather.gov/points/25.997,-97.157"
        nwsAlertsURL: "https://api.weather.gov/alerts/active?point=25.997,-97.157"
        nwsKBROURL: "https://api.weather.gov/stations/KBRO/observations/latest"
        openMeteoURL: "https://api.open-meteo.com/v1/forecast?latitude=25.997&longitude=-97.157&current=wind_speed_10m,wind_direction_10m,wind_gusts_10m&hourly=wind_speed_1000hPa,wind_direction_1000hPa,wind_speed_850hPa,wind_direction_850hPa,wind_speed_700hPa,wind_direction_700hPa,wind_speed_500hPa,wind_direction_500hPa&wind_speed_unit=kn&forecast_days=1&timezone=America%2FChicago"
        beachURL: "https://starbase.texas.gov/beach-road-access"
        tfrURL: "https://tfr.faa.gov/tfrapi/getTfrList"
        supportURL: "https://github.com/techguy903/padwatch"
        privacyURL: "https://github.com/techguy903/padwatch"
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
        launchBroadcastTitle: "Launch Broadcast"
        nasaPlusTitle: "NASA+"
        nasaPlusLinearHLS: "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"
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
