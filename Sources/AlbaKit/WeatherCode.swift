/// WMO weather codes, as Open-Meteo reports them, in words and as an SF Symbol.
public enum WeatherCode {
    public static func describe(_ code: Int, isDay: Bool = true) -> (symbol: String, text: String) {
        switch code {
        case 0: (isDay ? "sun.max.fill" : "moon.stars.fill", "Despejado")
        case 1: (isDay ? "sun.max.fill" : "moon.fill", "Casi despejado")
        case 2: (isDay ? "cloud.sun.fill" : "cloud.moon.fill", "Parcialmente nublado")
        case 3: ("cloud.fill", "Nublado")
        case 45, 48: ("cloud.fog.fill", "Niebla")
        case 51, 53, 55, 56, 57: ("cloud.drizzle.fill", "Llovizna")
        case 61, 63, 66: ("cloud.rain.fill", "Lluvia")
        case 65, 67: ("cloud.heavyrain.fill", "Lluvia fuerte")
        case 80, 81, 82: (isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill", "Chubascos")
        case 71, 73, 75, 77, 85, 86: ("cloud.snow.fill", "Nieve")
        case 95, 96, 99: ("cloud.bolt.rain.fill", "Tormenta")
        default: ("thermometer.medium", "Tiempo")
        }
    }
}
