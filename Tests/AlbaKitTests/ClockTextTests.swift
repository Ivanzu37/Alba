import Foundation
import Testing
@testable import AlbaKit

private let madrid = TimeZone(identifier: "Europe/Madrid")!
private let spanish = Locale(identifier: "es_ES")

private func date(_ text: String) -> Date {
    try! Date(text, strategy: .iso8601)
}

@Test func spanishEvening() {
    let text = ClockText(date: date("2026-12-11T20:31:00Z"), locale: spanish, timeZone: madrid)
    #expect(text.time == "21:31")
    #expect(text.weekday == "VIERNES")
    #expect(text.day == "11 de diciembre")
}

@Test func earlyHourHasNoLeadingZero() {
    let text = ClockText(date: date("2026-09-30T07:05:00Z"), locale: spanish, timeZone: madrid)
    #expect(text.time == "9:05")
    #expect(text.weekday == "MIÉRCOLES")
    #expect(text.day == "30 de septiembre")
}

@Test func midnightIsZero() {
    #expect(ClockText(date: date("2026-12-11T23:00:00Z"), locale: spanish, timeZone: madrid).time == "0:00")
}

@Test func hexRoundTrip() {
    let rgb = Hex.rgb("#F4F0E8")!
    #expect(Hex.string(red: rgb.red, green: rgb.green, blue: rgb.blue) == "#F4F0E8")
    #expect(Hex.rgb("nope") == nil)
    #expect(Hex.rgb("e9e3d9") != nil)
}
