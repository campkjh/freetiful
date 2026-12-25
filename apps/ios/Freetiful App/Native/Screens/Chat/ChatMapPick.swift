import CoreLocation
import MapKit
import SwiftUI

/// 지도에서 고르기 — 가운데 핀은 그대로 있고 지도를 끌어 맞춘다
struct ChatMapPick: View {
    let seed: FTPlace?
    let sending: Bool
    let locator: ChatLocator
    let back: () -> Void
    let send: (FTPlace) -> Void
    @State private var camera: MapCameraPosition
    @State private var center: CLLocationCoordinate2D
    @State private var moving = false
    @State private var look = Look.asking
    @State private var info: ChatReverse.Info?
    @State private var locating = false

    private enum Look { case asking, ok, none, failed }

    init(lat: Double, lng: Double, seed: FTPlace?, sending: Bool, locator: ChatLocator, back: @escaping () -> Void, send: @escaping (FTPlace) -> Void) {
        self.seed = seed; self.sending = sending; self.locator = locator; self.back = back; self.send = send
        let c = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        _center = State(initialValue: c)
        _camera = State(initialValue: .region(MKCoordinateRegion(center: c, latitudinalMeters: 420, longitudinalMeters: 420)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button { FTHaptic.tap(); back() } label: { FTIcon("chat-ArrowBack", 20, .ftInk3).frame(width: 40, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel("장소 검색으로 돌아가기")
                Text("지도에서 고르기").ft(21, .bold)
            }
            .padding(.leading, 14).padding(.top, 26)
            Text("지도를 끌어서 핀을 보낼 곳에 맞춰 주세요").ft(14, .regular, .ftHint).padding(.horizontal, 24).padding(.top, 2).padding(.bottom, 12)
            map.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.horizontal, 16)
            HStack(spacing: 10) {
                FTIcon("lu-MapPin", 20, .ftBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lines.title).ft(15, .bold, look == .asking || moving ? .ftHint : .ftInk).lineLimit(1)
                    if !lines.sub.isEmpty { Text(lines.sub).ft(13, .regular, .ftHint).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .frame(height: 56).padding(.horizontal, 24).padding(.top, 6)
            .animation(.easeOut(duration: 0.15), value: moving)
            FTButton("이 위치 보내기", loading: sending, enabled: ready) { send(result) }.padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 12)
        }
        .task(id: "\(center.latitude),\(center.longitude)") { await ask() }
    }

    private var map: some View {
        Map(position: $camera, bounds: MapCameraBounds(minimumDistance: 120), interactionModes: [.pan, .zoom])
            .mapStyle(.standard(pointsOfInterest: .all))
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .onMapCameraChange(frequency: .continuous) { _ in if !moving { moving = true } }
            .onMapCameraChange(frequency: .onEnd) { c in moving = false; center = c.region.center }
            .overlay {
                Image(systemName: "mappin").font(.system(size: 38, weight: .semibold)).foregroundStyle(Color.ftBlue)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: moving ? 8 : 3)
                    .offset(y: moving ? -28 : -20)
                    .animation(.ftSnappy, value: moving)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                Button { FTHaptic.tap(); goHere() } label: {
                    ZStack { if locating { ProgressView().controlSize(.small) } else { FTIcon("lu-LocateFixed", 22, .ftInk) } }.frame(width: 44, height: 44).contentShape(Circle())
                }
                .ftGlass(Circle(), interactive: true).padding(12).accessibilityLabel("현재 위치로")
            }
    }

    /// 검색에서 고른 곳을 거의 안 움직였으면 그 이름 그대로
    private var nearSeed: Bool {
        guard let c = seed?.coordinate else { return false }
        return CLLocation(latitude: c.latitude, longitude: c.longitude).distance(from: CLLocation(latitude: center.latitude, longitude: center.longitude)) < 20
    }
    private var address: String { info.map { $0.address.isEmpty ? $0.short : $0.address } ?? "" }
    private var ready: Bool { !moving && ChatPlaceCard.inKorea(center.latitude, center.longitude) && (nearSeed || look != .asking) }
    private var result: FTPlace {
        if nearSeed, let seed { return FTPlace(name: seed.name, address: seed.address.isEmpty ? address : seed.address, lat: center.latitude, lng: center.longitude) }
        return FTPlace(name: info?.building ?? (address.isEmpty ? "지도에서 고른 위치" : ""), address: address, lat: center.latitude, lng: center.longitude)
    }
    private var lines: (title: String, sub: String) {
        if moving { return ("지도를 끌어서 핀을 맞춰 주세요", "") }
        if nearSeed, let seed { return (seed.name, seed.address) }
        let spot = String(format: "%.5f, %.5f", center.latitude, center.longitude)
        switch look {
        case .asking: return ("주소 찾는 중…", "")
        case .ok: return (info?.building ?? address, info?.building != nil ? address : info?.jibun ?? "")
        case .none: return ("주소가 없는 곳이에요", "\(spot) · 좌표로 보내요")
        case .failed: return ("주소를 불러오지 못했어요", "\(spot) · 좌표로 보내요")
        }
    }

    private func ask() async {
        look = .asking
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        var hit = await ChatReverse.look(center.latitude, center.longitude)
        if hit == nil, !Task.isCancelled { try? await Task.sleep(for: .seconds(2.5)); if !Task.isCancelled { hit = await ChatReverse.look(center.latitude, center.longitude) } }
        guard !Task.isCancelled else { return }
        info = hit
        look = hit == nil ? .failed : address.isEmpty ? .none : .ok
    }
    private func goHere() {
        guard !locating else { return }
        locating = true
        Task {
            defer { locating = false }
            do {
                let c = try await locator.find()
                guard ChatPlaceCard.inKorea(c.latitude, c.longitude) else { FTToast.show("지금 위치가 국내가 아니에요 · 지도를 끌어서 골라 주세요", error: true); return }
                withAnimation(.easeInOut(duration: 0.6)) { camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 420, longitudinalMeters: 420)) }
            } catch {
                FTToast.show((error as? ChatLocator.Problem) == .denied ? "위치 권한이 꺼져 있어요 · 지도를 끌어서 골라 주세요" : "현재 위치를 찾지 못했어요 · 지도를 끌어서 골라 주세요", error: true)
            }
        }
    }
}

/// 좌표 → 주소(건물 이름까지)
enum ChatReverse {
    struct Info { let address: String; let short: String; let building: String?; let jibun: String? }
    static func look(_ lat: Double, _ lng: Double) async -> Info? {
        guard let j = try? await FTAPI.send("GET", FTAPI.webBase + "/api/naver-map/reverse", query: ["lat": String(format: "%.5f", lat), "lng": String(format: "%.5f", lng)], auth: false), j.isObject else { return nil }
        let address = j.address.str, jibun = j.jibunAddress.text
        return Info(address: address, short: j.short.str, building: j.buildingName.text, jibun: jibun == address ? nil : jibun)
    }
}

/// 현재 위치 한 번 — 허락을 받은 뒤 9초 안에 답이 없으면 실패
@MainActor
final class ChatLocator: NSObject, @preconcurrency CLLocationManagerDelegate {
    enum Problem: Error { case denied, failed }
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocationCoordinate2D, Error>] = []
    private var timer: Timer?

    static var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(CLLocationManager().authorizationStatus) }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }
    func find() async throws -> CLLocationCoordinate2D {
        try await withCheckedThrowingContinuation { done in
            waiting.append(done)
            guard waiting.count == 1 else { return }
            step()
        }
    }
    private func step() {
        guard !waiting.isEmpty else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: finish(.failure(Problem.denied))
        default:
            manager.requestLocation()
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.finish(.failure(Problem.failed)) } }
        }
    }
    private func finish(_ result: Result<CLLocationCoordinate2D, Error>) {
        timer?.invalidate()
        timer = nil
        let list = waiting
        waiting = []
        list.forEach { $0.resume(with: result) }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { if manager.authorizationStatus != .notDetermined { step() } }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { if let c = locations.last?.coordinate { finish(.success(c)) } }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(.failure((error as? CLError)?.code == .denied ? Problem.denied : Problem.failed)) }
}
