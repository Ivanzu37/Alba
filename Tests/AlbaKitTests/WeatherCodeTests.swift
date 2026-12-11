import Testing
@testable import AlbaKit

@Test func clearSkyDependsOnTheHour() {
    #expect(WeatherCode.describe(0, isDay: true).symbol == "sun.max.fill")
    #expect(WeatherCode.describe(0, isDay: false).symbol == "moon.stars.fill")
    #expect(WeatherCode.describe(0).text == "Despejado")
}

@Test func everyFamilyHasWords() {
    #expect(WeatherCode.describe(3).text == "Nublado")
    #expect(WeatherCode.describe(63).text == "Lluvia")
    #expect(WeatherCode.describe(75).text == "Nieve")
    #expect(WeatherCode.describe(95).text == "Tormenta")
    #expect(WeatherCode.describe(1234).text == "Tiempo")
}
