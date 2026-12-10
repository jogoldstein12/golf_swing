// Shot distance: mark where the ball was played, walk to where it finished, read the
// gap. The number carries its GPS ± and is withheld when the position is too loose
// (ShotMeasure — pure, tested). Location is read only while this sheet is open and is
// never stored, on a round or anywhere else.
import CoreLocation
import Observation
import SwiftUI
import SwingKit

/// A thin CoreLocation wrapper. Created and used on the main thread, where
/// CLLocationManager delivers its delegate callbacks.
@Observable
final class LocationFeed: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus = .notDetermined
    private(set) var current: LocationFix?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        status = manager.authorizationStatus
    }

    var isAuthorized: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func requestAccess() { manager.requestWhenInUseAuthorization() }

    func start() {
        if isAuthorized { manager.startUpdatingLocation() }
    }

    func stop() {
        manager.stopUpdatingLocation()
        current = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        start()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        current = LocationFix(
            point: GeoPoint(latitude: latest.coordinate.latitude, longitude: latest.coordinate.longitude),
            accuracyMeters: latest.horizontalAccuracy)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // A transient failure just means no fix yet; the reading says so in words.
    }
}

struct ShotMeasureSheet: View {
    /// Dev/screenshot hook: show this reading instead of using the phone's location.
    var preview: (start: LocationFix?, current: LocationFix?)? = nil

    @State private var feed: LocationFeed?
    @State private var start: LocationFix?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var reading: ShotReading {
        if let preview { return ShotMeasure.reading(start: preview.start, current: preview.current) }
        return ShotMeasure.reading(start: start, current: feed?.current)
    }

    private var canUseLocation: Bool { preview != nil || feed?.isAuthorized == true }

    var body: some View {
        ZStack {
            Color.bone.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MicroLabel("Shot distance")
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        CrossGlyph().stroke(Color.ink45, style: .init(lineWidth: 1.6, lineCap: .round))
                            .frame(width: 11, height: 11)
                            .frame(width: 34, height: 34)
                            .background(Circle().strokeBorder(Color.ink08, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityLabel("Close")
                }

                if canUseLocation {
                    measuring
                } else if feed?.status == .denied || feed?.status == .restricted {
                    explain("Location is off for Swing Through.",
                            "Turn it on in Settings to measure a shot. Everything else in the app works without it.",
                            button: "Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } else {
                    explain("Walk it off.",
                            "Mark the spot you played from, walk to the ball, and read how far it went. This uses your location while this screen is open.",
                            button: "Use my location") {
                        feed?.requestAccess()
                    }
                }

                Spacer(minLength: 20)

                Text("Your position is used on this screen only. It is never saved, and never attached to a swing or a round.")
                    .font(Type.ui(11.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shotMeasure")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard preview == nil, feed == nil else { return }
            let feed = LocationFeed()
            self.feed = feed
            feed.start()
        }
        .onDisappear { feed?.stop() }
    }

    // MARK: - Pieces

    private var measuring: some View {
        let reading = self.reading
        let words = ShotMeasure.words(reading)
        let hasMark = preview?.start != nil || start != nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(words.headline)
                    .font(Type.display(words.unit == nil ? 44 : 104))
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("shotHeadline")
                if let unit = words.unit {
                    Text(unit)
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink45)
                }
            }
            .padding(.top, 44)

            Text(words.caption)
                .font(Type.ui(14))
                .lineSpacing(4)
                .foregroundStyle(Color.ink70)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .accessibilityIdentifier("shotCaption")

            PrimaryButton(hasMark ? "Mark again from here" : "Mark the ball here") {
                if let fix = feed?.current, ShotMeasure.isUsable(fix) { start = fix }
            }
            .disabled(!canMark(reading))
            .opacity(canMark(reading) ? 1 : 0.35)
            .accessibilityIdentifier("markBall")
            .padding(.top, 32)

            if hasMark {
                Button {
                    start = nil
                } label: {
                    MicroLabel("Clear the mark", color: .ink70)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }

    /// The ball can only be marked from a position good enough to measure from.
    private func canMark(_ reading: ShotReading) -> Bool {
        switch reading {
        case .readyToMark, .distance: true
        case .waitingForFix, .tooUncertain: false
        }
    }

    private func explain(_ title: String, _ body: String, button: String,
                         action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(Type.display(30))
                .foregroundStyle(Color.ink)
                .padding(.top, 44)
            Text(body)
                .font(Type.ui(14))
                .lineSpacing(4)
                .foregroundStyle(Color.ink70)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            PrimaryButton(button, action: action)
                .accessibilityIdentifier("locationAction")
                .padding(.top, 32)
        }
    }
}
