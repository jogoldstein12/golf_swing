// Distances on a golf course from plain coordinates: how far, which way, what it plays
// like with elevation, and where to lay up. Great-circle maths only — no map service and
// no course database; the points come from the golfer's own GPS fix and pins they drop.
import Foundation

public struct GeoPoint: Codable, Equatable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude; self.longitude = longitude
    }
    public var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

public enum CourseGeometry {
    public static let earthRadiusMeters = 6_371_008.8
    public static let yardsPerMeter = 1.0936132983
    public static let feetPerMeter = 3.280839895

    private static func rad(_ deg: Double) -> Double { deg * .pi / 180 }
    private static func deg(_ rad: Double) -> Double { rad * 180 / .pi }

    /// Great-circle (haversine) distance in meters.
    public static func meters(from a: GeoPoint, to b: GeoPoint) -> Double {
        let (p1, p2) = (rad(a.latitude), rad(b.latitude))
        let (dp, dl) = (p2 - p1, rad(b.longitude - a.longitude))
        let h = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * earthRadiusMeters * asin(min(1, h.squareRoot()))
    }

    public static func yards(from a: GeoPoint, to b: GeoPoint) -> Double {
        meters(from: a, to: b) * yardsPerMeter
    }

    /// Initial compass bearing from `a` to `b`, degrees clockwise from north, 0..<360.
    public static func bearing(from a: GeoPoint, to b: GeoPoint) -> Double {
        let (p1, p2) = (rad(a.latitude), rad(b.latitude))
        let dl = rad(b.longitude - a.longitude)
        let y = sin(dl) * cos(p2)
        let x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
        let bearing = deg(atan2(y, x)).truncatingRemainder(dividingBy: 360)
        return bearing < 0 ? bearing + 360 : bearing
    }

    /// The point `yards` from `origin` along `bearing`.
    public static func destination(from origin: GeoPoint, bearing: Double, yards: Double) -> GeoPoint {
        let delta = yards / yardsPerMeter / earthRadiusMeters
        let (p1, l1, theta) = (rad(origin.latitude), rad(origin.longitude), rad(bearing))
        let p2 = asin(sin(p1) * cos(delta) + cos(p1) * sin(delta) * cos(theta))
        let l2 = l1 + atan2(sin(theta) * sin(delta) * cos(p1), cos(delta) - sin(p1) * sin(p2))
        var lon = deg(l2)
        if lon > 180 { lon -= 360 } else if lon < -180 { lon += 360 }
        return GeoPoint(latitude: deg(p2), longitude: lon)
    }

    /// Where to aim to leave `leaveYards` into `target` when playing from `origin`: the
    /// point on the line between them that far short of the target. nil when the golfer
    /// is already inside that distance.
    public static func layupPoint(from origin: GeoPoint, to target: GeoPoint, leaveYards: Double) -> GeoPoint? {
        let total = yards(from: origin, to: target)
        guard leaveYards >= 0, total > leaveYards else { return nil }
        return destination(from: origin, bearing: bearing(from: origin, to: target), yards: total - leaveYards)
    }

    /// The "plays like" distance for a shot that climbs or drops: the common rule of
    /// thumb of one yard per yard of elevation change (uphill plays longer). A rule of
    /// thumb, not a ball-flight model — it ignores wind, temperature and trajectory.
    public static func playsLikeYards(yards: Double, elevationChangeFeet: Double) -> Double {
        max(0, yards + elevationChangeFeet / 3)
    }

    /// "NNE"-style 16-point compass name for a bearing.
    public static func compassPoint(_ bearing: Double) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
                     "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let normalized = (bearing.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return names[Int((normalized / 22.5).rounded()) % 16]
    }
}
