import XCTest
@testable import PadWatchCore

final class SurfaceWeatherSymbolTests: XCTestCase {
    func testSunnyAndClearUseSunByDayAndMoonAtNight() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Sunny", isDaytime: true), "sun.max.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Clear", isDaytime: true), "sun.max.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Clear", isDaytime: false), "moon.stars.fill")
        XCTAssertEqual(
            SurfaceWeather(stationID: "KBRO", summary: "Sunny").sfSymbolName(isDaytime: true),
            "sun.max.fill"
        )
    }

    func testPartlyCloudyAndMostlyClearUseCloudSunOrMoon() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Partly Cloudy", isDaytime: true), "cloud.sun.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Mostly Clear", isDaytime: true), "cloud.sun.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Partly Sunny", isDaytime: true), "cloud.sun.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Partly Cloudy", isDaytime: false), "cloud.moon.fill")
        XCTAssertEqual(
            SurfaceWeather(stationID: "KBRO", summary: "Partly Cloudy").sfSymbolName(isDaytime: true),
            "cloud.sun.fill"
        )
    }

    func testCloudyAndOvercastUseCloudFill() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Mostly Cloudy"), "cloud.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Cloudy"), "cloud.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Overcast"), "cloud.fill")
    }

    func testFogHazeAndMistUseFogSymbol() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Fog"), "cloud.fog.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Haze"), "cloud.fog.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Mist"), "cloud.fog.fill")
    }

    func testRainShowersDrizzleAndThunderstormsMapToRainSymbols() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Drizzle"), "cloud.drizzle.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Light Rain"), "cloud.drizzle.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Rain"), "cloud.rain.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Showers"), "cloud.rain.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Thunderstorm"), "cloud.bolt.rain.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Storms"), "cloud.bolt.rain.fill")
    }

    func testWindyUsesWindSymbolAndUnknownFallsBack() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Windy"), "wind")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Breezy"), "wind")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Dust", isDaytime: true), "cloud.sun.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Dust", isDaytime: false), "cloud.moon.fill")
    }

    func testUnavailableConditionOmitsTheIcon() {
        XCTAssertNil(SurfaceWeatherSymbol.name(for: nil))
        XCTAssertNil(SurfaceWeatherSymbol.name(for: "   "))
        XCTAssertNil(SurfaceWeatherSymbol.name(for: "Condition unavailable"))
        XCTAssertNil(SurfaceWeather(stationID: "KBRO", summary: "").sfSymbolName())
    }

    func testNightCueInConditionTextOverridesDaytime() {
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Clear Night", isDaytime: true), "moon.stars.fill")
        XCTAssertEqual(SurfaceWeatherSymbol.name(for: "Partly Cloudy Night", isDaytime: true), "cloud.moon.fill")
    }

    func testLocalHourDeterminesDaytimeWindow() {
        let chicago = TimeZone(identifier: "America/Chicago")!
        XCTAssertTrue(SurfaceWeatherSymbol.isDaytime(at: Fixture.date("2026-12-31T18:00:00Z"), timeZone: chicago))
        XCTAssertFalse(SurfaceWeatherSymbol.isDaytime(at: Fixture.date("2026-12-31T08:00:00Z"), timeZone: chicago))
    }
}
