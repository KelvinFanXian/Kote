import CoreLocation
import Foundation

struct PageWeather: Codable, Equatable, Sendable {
    struct DailyTemperatures: Codable, Equatable, Sendable {
        let low: Double
        let high: Double
    }

    let celsius: Double
    let code: Int
    let observedAt: Date
    let dailyTemperatures: DailyTemperatures?

    static let sourceURL = URL(string: "https://open-meteo.com/en/licence")!

    var temperatureRange: String? {
        guard let dailyTemperatures, dailyTemperatures.low <= dailyTemperatures.high else { return nil }
        return "\(wholeDegrees(dailyTemperatures.low))–\(wholeDegrees(dailyTemperatures.high))°C"
    }

    private func wholeDegrees(_ celsius: Double) -> String {
        let rounded = celsius.rounded()
        return (rounded == 0 ? 0 : rounded).formatted(.number.precision(.fractionLength(0)))
    }

    var condition: String {
        switch code {
        case 0, 1: "晴"
        case 2: "多云"
        case 3: "阴"
        case 45, 48: "雾"
        case 51, 53, 55: "细雨"
        case 56, 57, 66, 67: "冻雨"
        case 61: "小雨"
        case 63: "中雨"
        case 65: "大雨"
        case 71, 73, 75, 77: "雪"
        case 80, 81, 82: "阵雨"
        case 85, 86: "阵雪"
        case 95, 97: "雷雨"
        case 96, 99: "雷雹"
        default: "未知"
        }
    }
}

enum OpenMeteo {
    static func snapshot(
        at coordinate: CLLocationCoordinate2D,
        near createdAt: Date,
        session: URLSession = .shared
    ) async -> PageWeather? {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.open-meteo.com"
        endpoint.path = "/v1/forecast"
        endpoint.queryItems = [
            URLQueryItem(name: "latitude", value: String((coordinate.latitude * 100).rounded() / 100)),
            URLQueryItem(name: "longitude", value: String((coordinate.longitude * 100).rounded() / 100)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_min,temperature_2m_max"),
            URLQueryItem(name: "temperature_unit", value: "celsius"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "past_days", value: "1"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        guard let url = endpoint.url else { return nil }

        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                return nil
            }
            let forecast = try JSONDecoder().decode(Response.self, from: data)
            let current = forecast.current
            let observedAt = Date(timeIntervalSince1970: current.time)
            guard current.celsius.isFinite, abs(observedAt.timeIntervalSince(createdAt)) <= 3600 else { return nil }
            return PageWeather(
                celsius: current.celsius,
                code: current.weatherCode,
                observedAt: observedAt,
                dailyTemperatures: forecast.temperatures(on: createdAt)
            )
        } catch {
            return nil
        }
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let time: Double
            let celsius: Double
            let weatherCode: Int

            enum CodingKeys: String, CodingKey {
                case time
                case celsius = "temperature_2m"
                case weatherCode = "weather_code"
            }
        }

        struct Daily: Decodable {
            let time: [Double]
            let lows: [Double?]
            let highs: [Double?]

            enum CodingKeys: String, CodingKey {
                case time
                case lows = "temperature_2m_min"
                case highs = "temperature_2m_max"
            }
        }

        let current: Current
        let daily: Daily?
        let utcOffset: Int

        enum CodingKeys: String, CodingKey {
            case current, daily
            case utcOffset = "utc_offset_seconds"
        }

        func temperatures(on date: Date) -> PageWeather.DailyTemperatures? {
            guard let daily, let timeZone = TimeZone(secondsFromGMT: utcOffset) else { return nil }
            // Open-Meteo uses the same UTC offset for the whole daily response.
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let midnight = calendar.startOfDay(for: date).timeIntervalSince1970
            guard let index = daily.time.firstIndex(of: midnight),
                  daily.lows.indices.contains(index), daily.highs.indices.contains(index),
                  let low = daily.lows[index], let high = daily.highs[index],
                  low.isFinite, high.isFinite, low <= high else { return nil }
            return PageWeather.DailyTemperatures(low: low, high: high)
        }
    }
}

@MainActor
final class PageWeatherService {
    static let shared = PageWeatherService()
    private lazy var location = WeatherLocation()

    func snapshot(near createdAt: Date) async -> PageWeather? {
        guard let coordinate = await location.coordinate() else { return nil }
        return await OpenMeteo.snapshot(at: coordinate, near: createdAt)
    }
}

@MainActor
private final class WeatherLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<CLLocationCoordinate2D?, Never>] = []
    private var timeout: Task<Void, Never>?
    private var isLocating = false

    override init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.delegate = self
    }

    func coordinate() async -> CLLocationCoordinate2D? {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return nil }
        return await withCheckedContinuation { waiter in
            waiters.append(waiter)
            guard waiters.count == 1 else { return }
            if status == .notDetermined {
                setTimeout(seconds: 45)
                manager.requestWhenInUseAuthorization()
            } else {
                updateAuthorization(status)
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updateAuthorization(manager.authorizationStatus)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 300 }
        finish(with: location?.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        finish(with: nil)
    }

    private func updateAuthorization(_ status: CLAuthorizationStatus) {
        guard !waiters.isEmpty else { return }
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            guard !isLocating else { return }
            isLocating = true
            setTimeout(seconds: 12)
            manager.requestLocation()
        case .notDetermined:
            break
        default:
            finish(with: nil)
        }
    }

    private func setTimeout(seconds: Int) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(seconds))
                self?.finish(with: nil)
            } catch {}
        }
    }

    private func finish(with coordinate: CLLocationCoordinate2D?) {
        timeout?.cancel()
        timeout = nil
        if isLocating { manager.stopUpdatingLocation() }
        isLocating = false
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume(returning: coordinate) }
    }
}
