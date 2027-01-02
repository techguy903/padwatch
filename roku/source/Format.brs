function SafeString(value as dynamic) as string
    if value = invalid then return ""
    if type(value) = "roString" or type(value) = "String" then return value
    return value.ToStr()
end function

function SafeInt(value as dynamic, fallback as integer) as integer
    if value = invalid then return fallback
    if type(value) = "roInt" or type(value) = "Integer" or type(value) = "roInteger" then return value
    if type(value) = "roFloat" or type(value) = "Float" or type(value) = "Double" or type(value) = "roDouble"
        return Int(value)
    end if
    text = SafeString(value)
    if text = "" then return fallback
    return text.ToInt()
end function

function SafeFloat(value as dynamic) as dynamic
    if value = invalid then return invalid
    if type(value) = "roFloat" or type(value) = "Float" or type(value) = "Double" or type(value) = "roDouble" then return value
    if type(value) = "roInt" or type(value) = "Integer" or type(value) = "roInteger" then return value * 1.0
    text = SafeString(value)
    if text = "" then return invalid
    return text.ToFloat()
end function

function RoundInt(value as dynamic) as dynamic
    number = SafeFloat(value)
    if number = invalid then return invalid
    if number >= 0 then return Int(number + 0.5)
    return Int(number - 0.5)
end function

function Pad2(value as integer) as string
    if value < 10 then return "0" + value.ToStr()
    return value.ToStr()
end function

function Cardinal(degrees as dynamic) as string
    number = SafeFloat(degrees)
    if number = invalid then return ""
    names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    normalized = number
    while normalized < 0
        normalized = normalized + 360
    end while
    while normalized >= 360
        normalized = normalized - 360
    end while
    index = Int((normalized + 22.5) / 45.0) mod 8
    return names[index]
end function

function FahrenheitFromCelsius(celsius as dynamic) as dynamic
    number = SafeFloat(celsius)
    if number = invalid then return invalid
    return number * 9.0 / 5.0 + 32.0
end function

function CelsiusFromFahrenheit(fahrenheit as dynamic) as dynamic
    number = SafeFloat(fahrenheit)
    if number = invalid then return invalid
    return (number - 32.0) * 5.0 / 9.0
end function

function MphFromKmh(kmh as dynamic) as dynamic
    number = SafeFloat(kmh)
    if number = invalid then return invalid
    return number * 0.62137119223733
end function

function MphFromMps(mps as dynamic) as dynamic
    number = SafeFloat(mps)
    if number = invalid then return invalid
    return number * 2.2369362920544
end function

function MphFromKnots(knots as dynamic) as dynamic
    number = SafeFloat(knots)
    if number = invalid then return invalid
    return number * 1.15078
end function

function MilesFromMeters(meters as dynamic) as dynamic
    number = SafeFloat(meters)
    if number = invalid then return invalid
    return number / 1609.344
end function

function QuantityToMph(quantity as object) as dynamic
    if quantity = invalid then return invalid
    value = SafeFloat(quantity.value)
    if value = invalid then return invalid
    unit = LCase(SafeString(quantity.unitCode))
    if Instr(1, unit, "km_h") > 0 or Instr(1, unit, "km/h") > 0 then return MphFromKmh(value)
    if Instr(1, unit, "m_s") > 0 or Instr(1, unit, "m/s") > 0 then return MphFromMps(value)
    if Instr(1, unit, "kn") > 0 or Instr(1, unit, "knot") > 0 then return MphFromKnots(value)
    if Instr(1, unit, "mph") > 0 or Instr(1, unit, "mi_h") > 0 then return value
    return invalid
end function

function QuantityToMiles(quantity as object) as dynamic
    if quantity = invalid then return invalid
    value = SafeFloat(quantity.value)
    if value = invalid then return invalid
    unit = LCase(SafeString(quantity.unitCode))
    if Instr(1, unit, "km") > 0 then return value * 0.62137119223733
    if Instr(1, unit, "mi") > 0 then return value
    return MilesFromMeters(value)
end function

function ParseISOSeconds(raw as dynamic) as dynamic
    text = SafeString(raw).Trim()
    if text = "" then return invalid
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(text)
    seconds = dt.AsSeconds()
    if seconds <= 0 then return invalid
    return seconds
end function

function LocalTimeText(seconds as dynamic) as string
    if seconds = invalid then return "NET TBD"
    dt = CreateObject("roDateTime")
    dt.FromSeconds(seconds)
    dt.ToLocalTime()
    hours = dt.GetHours()
    minutes = dt.GetMinutes()
    suffix = "AM"
    display = hours
    if hours >= 12 then suffix = "PM"
    if display = 0
        display = 12
    else if display > 12
        display = display - 12
    end if
    months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    month = months[dt.GetMonth() - 1]
    return month + " " + dt.GetDayOfMonth().ToStr() + "  " + display.ToStr() + ":" + Pad2(minutes) + " " + suffix
end function

function LocalWhenText(seconds as dynamic) as string
    if seconds = invalid then return "TBD"
    dt = CreateObject("roDateTime")
    dt.FromSeconds(seconds)
    dt.ToLocalTime()
    hours = dt.GetHours()
    minutes = dt.GetMinutes()
    suffix = "AM"
    display = hours
    if hours >= 12 then suffix = "PM"
    if display = 0
        display = 12
    else if display > 12
        display = display - 12
    end if
    weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    weekday = weekdays[dt.GetDayOfWeek()]
    month = months[dt.GetMonth() - 1]
    tz = LocalTZAbbrev(dt)
    clock = display.ToStr() + ":" + Pad2(minutes) + " " + suffix
    if tz <> "" then clock = clock + " " + tz
    return weekday + ", " + month + " " + dt.GetDayOfMonth().ToStr() + " · " + clock
end function

function LocalTZAbbrev(dt as object) as string
    info = CreateObject("roDeviceInfo")
    zone = ""
    if info <> invalid then zone = LCase(SafeString(info.GetTimeZone()))
    offset = 0
    if dt <> invalid then offset = dt.GetTimeZoneOffset()
    dst = false
    month = 1
    if dt <> invalid then month = dt.GetMonth()
    if month >= 3 and month <= 11 then dst = true
    if Instr(1, zone, "chicago") > 0 or Instr(1, zone, "central") > 0
        if dst or offset = -300 then return "CDT"
        return "CST"
    end if
    if Instr(1, zone, "new_york") > 0 or Instr(1, zone, "eastern") > 0
        if dst or offset = -240 then return "EDT"
        return "EST"
    end if
    if Instr(1, zone, "denver") > 0 or Instr(1, zone, "mountain") > 0
        if dst or offset = -360 then return "MDT"
        return "MST"
    end if
    if Instr(1, zone, "los_angeles") > 0 or Instr(1, zone, "pacific") > 0
        if dst or offset = -420 then return "PDT"
        return "PST"
    end if
    if offset = -300 then return "CST"
    if offset = -360 then return "CST"
    if offset = -240 then return "EDT"
    if offset = -420 then return "PDT"
    if offset = -480 then return "PST"
    return ""
end function

function FreshnessText(fetchedAt as dynamic) as string
    if fetchedAt = invalid then return "No cached update"
    return "Last updated " + LocalTimeText(fetchedAt)
end function

function CountdownText(netSeconds as dynamic, status as string) as object
    now = NowSeconds()
    result = {
        sign: "T-"
        digits: "--:--:--"
        line: "T- --:--:--"
        mode: "pending"
    }
    if status = "inFlight"
        result.sign = "LIVE"
        result.digits = ""
        result.line = "LIVE"
        result.mode = "live"
        return result
    end if
    if netSeconds = invalid then return result

    delta = netSeconds - now
    mode = "tMinus"
    sign = "T-"
    if delta < 0
        mode = "tPlus"
        sign = "T+"
        delta = -delta
    end if
    days = Int(delta / 86400)
    hours = Int((delta mod 86400) / 3600)
    minutes = Int((delta mod 3600) / 60)
    seconds = delta mod 60
    digits = Pad2(hours) + ":" + Pad2(minutes) + ":" + Pad2(seconds)
    if days > 0
        digits = days.ToStr() + "d " + digits
    end if
    result.sign = sign
    result.digits = digits
    result.line = sign + digits
    result.mode = mode
    return result
end function

function DisplayStreamTitle(id as string, fallback as dynamic) as string
    cfg = LiftoffConfig()
    if id = cfg.launchBroadcastID then return cfg.launchBroadcastTitle
    if id = cfg.nasaPlusID then return cfg.nasaPlusTitle
    title = SafeString(fallback).Trim()
    if title = "" then return "Stream"
    return title
end function
