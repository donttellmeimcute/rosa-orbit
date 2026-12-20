import Foundation

struct Site: Codable, Equatable {
    let lat, lon, metres: Double
    var valid: Bool {
        (-90...90).contains(lat) && (-180...180).contains(lon) && (-500...10000).contains(metres)
    }
}
struct Orbit: Codable, Identifiable {
    let NORAD_CAT_ID: Int
    let OBJECT_NAME, EPOCH: String
    let MEAN_MOTION, ECCENTRICITY, INCLINATION, RA_OF_ASC_NODE: Double
    let ARG_OF_PERICENTER, MEAN_ANOMALY, BSTAR, MEAN_MOTION_DOT, MEAN_MOTION_DDOT: Double
    var id: Int { NORAD_CAT_ID }
    var name: String {
        switch id {
        case 20580: return "Hubble · HST"
        case 25544: return "ISS · Zarya"
        default: return OBJECT_NAME
        }
    }
    var epoch: Date? {
        let stamp = String(EPOCH.prefix(19)) + "Z"
        return ISO8601DateFormatter().date(from: stamp)
    }
    var outdated: Bool { abs(epoch?.timeIntervalSinceNow ?? .infinity) > 72 * 3600 }
    var elements: String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data:data,encoding:.utf8)
    }
}
struct Channel: Codable, Identifiable {
    let uuid, description: String
    let norad_cat_id: Int?
    let mode, uplink_mode, service, status: String?
    let uplink_low, uplink_high, downlink_low, downlink_high: Double?
    let alive, invert, unconfirmed: Bool?
    var id: String { uuid }
    var live: Bool { alive == true && status == "active" }
    var priority: Int {
        (live ? 0 : 8) + (uplink_low == nil ? 4 : 0) + (service == "Amateur" ? 0 : 2) + (mode == "FM" ? 0 : 1)
    }
    static func tuned(_ frequency: Double, rate: Double, tx: Bool) -> Double {
        let factor = 1 - rate / 299792.458
        return tx ? frequency / factor : frequency * factor
    }
    func display(tx: Bool, rate: Double) -> String {
        guard let low = tx ? uplink_low : downlink_low, low > 0 else { return "Sin publicar" }
        func mhz(_ f: Double) -> String {
            String(format:"%.6f", Self.tuned(f, rate:rate,tx:tx)/1e6)
        }
        if let hi = tx ? uplink_high : downlink_high, hi > low {
            return mhz(low) + " – " + mhz(hi) + " MHz"
        }
        return mhz(low) + " MHz"
    }
}
struct Fix: Codable {
    let az, el, km, lat, lon, alt, rate: Double
}
struct Pass: Codable, Identifiable {
    let start, stop, peak, rise, set: Double
    let open: Bool
    var id: Double { start }
}
struct Waypoint: Codable { let lat, lon, t: Double }
struct Forecast: Codable { let passes: [Pass]; let path: [Waypoint] }

struct Aim {
    let right, up, forward: Double
    var error: Double { acos(max(-1,min(1,forward))) * 180 / .pi }
    var arrow: Double { hypot(right,up) < 0.00001 ? 90 : atan2(right,up) * 180 / .pi }
    static func northWestUp(az: Double, el: Double) -> SIMD3<Double> {
        let a = az * .pi / 180, e = el * .pi / 180
        return SIMD3(cos(a)*cos(e), -sin(a)*cos(e), sin(e))
    }
}
