function StarbaseSite() as object
    return {
        id: "starbase"
        displayName: "Starbase, TX"
        shortName: "Starbase"
        latitude: 25.9972
        longitude: -97.1561
        nwsStationID: "KBRO"
        isStarbase: true
        timeZoneIdentifier: "America/Chicago"
    }
end function

function CapeCanaveralSite() as object
    return {
        id: "cape-canaveral"
        displayName: "Cape Canaveral, FL"
        shortName: "Cape Canaveral"
        latitude: 28.5619
        longitude: -80.5774
        nwsStationID: "KXMR"
        isStarbase: false
        timeZoneIdentifier: "America/New_York"
    }
end function

function KennedySite() as object
    return {
        id: "kennedy"
        displayName: "Kennedy Space Center, FL"
        shortName: "KSC"
        latitude: 28.6084
        longitude: -80.6043
        nwsStationID: "KTTS"
        isStarbase: false
        timeZoneIdentifier: "America/New_York"
    }
end function

function VandenbergSite() as object
    return {
        id: "vandenberg"
        displayName: "Vandenberg, CA"
        shortName: "Vandenberg"
        latitude: 34.6320
        longitude: -120.6110
        nwsStationID: "KVBG"
        isStarbase: false
        timeZoneIdentifier: "America/Los_Angeles"
    }
end function

function KnownLaunchSites() as object
    return [StarbaseSite(), CapeCanaveralSite(), KennedySite(), VandenbergSite()]
end function

function FormatCoord(value as dynamic) as string
    number = SafeFloat(value)
    if number = invalid then return "0.0000"
    negative = number < 0
    if negative then number = -number
    scaled = Int(number * 10000 + 0.5)
    whole = Int(scaled / 10000)
    frac = scaled mod 10000
    fracText = frac.ToStr()
    while Len(fracText) < 4
        fracText = "0" + fracText
    end while
    text = whole.ToStr() + "." + fracText
    if negative then return "-" + text
    return text
end function

function SiteTimeZone(site as object) as string
    if site = invalid then return "America/Chicago"
    if site.timeZoneIdentifier <> invalid and site.timeZoneIdentifier <> "" then return site.timeZoneIdentifier
    if site.isStarbase = true then return "America/Chicago"
    lon = SafeFloat(site.longitude)
    if lon <> invalid and lon <= -100 then return "America/Los_Angeles"
    if lon <> invalid and lon <= -85 then return "America/Chicago"
    return "America/New_York"
end function

function SiteTFRTerms(site as object) as object
    if site = invalid then return ["starbase", "boca chica", "brownsville", "south padre", "port isabel"]
    if site.id = "starbase" then return ["starbase", "boca chica", "brownsville", "south padre", "port isabel"]
    if site.id = "cape-canaveral" then return ["cape canaveral", "cocoa beach", "port canaveral", "cape canaveral sfs"]
    if site.id = "kennedy" then return ["kennedy", "merritt island", "titusville", "ksc", "lc-39"]
    if site.id = "vandenberg" then return ["vandenberg", "lompoc", "point arguello", "vandenberg sfb"]
    terms = []
    if SafeString(site.shortName) <> "" then terms.Push(LCase(site.shortName))
    if SafeString(site.displayName) <> "" then terms.Push(LCase(site.displayName))
    return terms
end function

function IsLikelyUnitedStates(latitude as dynamic, longitude as dynamic) as boolean
    lat = SafeFloat(latitude)
    lon = SafeFloat(longitude)
    if lat = invalid or lon = invalid then return false
    return lat >= 18.0 and lat <= 72.0 and lon >= -180.0 and lon <= -65.0
end function

function ResolveLaunchSite(launch as object) as object
    if launch = invalid then return StarbaseSite()
    named = MatchSiteByName(launch)
    if named <> invalid then return named
    lat = SafeFloat(launch.padLatitude)
    lon = SafeFloat(launch.padLongitude)
    if lat <> invalid and lon <> invalid
        nearest = NearestPresetSite(lat, lon)
        if nearest <> invalid then return nearest
        return GenericLaunchSite(launch, lat, lon)
    end if
    return StarbaseSite()
end function

function MatchSiteByName(launch as object) as object
    blob = LCase(SafeString(launch.pad) + " " + SafeString(launch.location))
    if blob.Trim() = "" then return invalid
    if Instr(1, blob, "starbase") > 0 or Instr(1, blob, "boca chica") > 0 then return StarbaseSite()
    if Instr(1, blob, "kennedy") > 0 or Instr(1, blob, "ksc") > 0 or Instr(1, blob, "lc-39") > 0 or Instr(1, blob, "39a") > 0 or Instr(1, blob, "39b") > 0 or Instr(1, blob, "launch complex 39") > 0
        return KennedySite()
    end if
    if Instr(1, blob, "cape canaveral") > 0 or Instr(1, blob, "slc-40") > 0 or Instr(1, blob, "slc-41") > 0 or Instr(1, blob, "space launch complex 40") > 0 or Instr(1, blob, "space launch complex 41") > 0
        return CapeCanaveralSite()
    end if
    if Instr(1, blob, "vandenberg") > 0 or Instr(1, blob, "slc-4") > 0 or Instr(1, blob, "space launch complex 4") > 0
        return VandenbergSite()
    end if
    return invalid
end function

function NearestPresetSite(latitude as float, longitude as float) as object
    best = invalid
    bestDistance = 999
    for each site in KnownLaunchSites()
        dLat = latitude - site.latitude
        dLon = longitude - site.longitude
        distance = Sqr(dLat * dLat + dLon * dLon)
        if distance < bestDistance
            bestDistance = distance
            best = site
        end if
    end for
    if best <> invalid and bestDistance <= 0.18 then return best
    return invalid
end function

function GenericLaunchSite(launch as object, latitude as float, longitude as float) as object
    display = "Launch site"
    if SafeString(launch.location).Trim() <> ""
        display = ShortenLocation(launch.location)
    else if SafeString(launch.pad).Trim() <> ""
        display = launch.pad
    end if
    shortName = display
    comma = Instr(1, display, ",")
    if comma > 1 then shortName = Left(display, comma - 1).Trim()
    tz = "America/New_York"
    if longitude <= -100
        tz = "America/Los_Angeles"
    else if longitude <= -85
        tz = "America/Chicago"
    end if
    return {
        id: "pad-" + FormatCoord(latitude) + "-" + FormatCoord(longitude)
        displayName: display
        shortName: shortName
        latitude: latitude
        longitude: longitude
        nwsStationID: ""
        isStarbase: false
        timeZoneIdentifier: tz
    }
end function

function ShortenLocation(location as string) as string
    text = location.Replace(", USA", "").Replace(" SFS", "").Replace(" SFB", "")
    return text.Trim()
end function

function ShortPadName(pad as dynamic) as dynamic
    text = SafeString(pad).Trim()
    if text = "" then return invalid
    lowered = LCase(text)
    if Instr(1, lowered, "space launch complex 40") > 0 or lowered = "slc-40" then return "SLC-40"
    if Instr(1, lowered, "space launch complex 41") > 0 or lowered = "slc-41" then return "SLC-41"
    if Instr(1, lowered, "space launch complex 4e") > 0 or Instr(1, lowered, "slc-4e") > 0 then return "SLC-4E"
    if Instr(1, lowered, "launch complex 39a") > 0 or Instr(1, lowered, "lc-39a") > 0 then return "LC-39A"
    if Instr(1, lowered, "launch complex 39b") > 0 or Instr(1, lowered, "lc-39b") > 0 then return "LC-39B"
    return text
end function

function NWSPointsURL(site as object) as string
    return "https://api.weather.gov/points/" + FormatCoord(site.latitude) + "," + FormatCoord(site.longitude)
end function

function NWSAlertsURL(site as object) as string
    return "https://api.weather.gov/alerts/active?point=" + FormatCoord(site.latitude) + "," + FormatCoord(site.longitude)
end function

function OpenMeteoURL(site as object) as string
    tz = SiteTimeZone(site).Replace("/", "%2F")
    return "https://api.open-meteo.com/v1/forecast?latitude=" + FormatCoord(site.latitude) + "&longitude=" + FormatCoord(site.longitude) + "&current=wind_speed_10m,wind_direction_10m,wind_gusts_10m,temperature_2m,visibility&hourly=wind_speed_1000hPa,wind_direction_1000hPa,wind_speed_850hPa,wind_direction_850hPa,wind_speed_700hPa,wind_direction_700hPa,wind_speed_500hPa,wind_direction_500hPa&wind_speed_unit=kn&forecast_days=1&timezone=" + tz
end function

function ConditionsHeading(site as object) as string
    if site = invalid then return "Launch Weather Conditions · Starbase, TX"
    return "Launch Weather Conditions · " + SafeString(site.displayName)
end function
