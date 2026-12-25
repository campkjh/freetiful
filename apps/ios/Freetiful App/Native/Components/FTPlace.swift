import MapKit
import SwiftUI

/// 장소 하나(가게 이름 · 주소 · 좌표)
struct FTPlace: Identifiable, Hashable {
    var name: String
    var address = ""
    var category: String?
    var lat: Double?
    var lng: Double?
    var id: String { "\(name)|\(address)|\(lat ?? 0),\(lng ?? 0)" }
    var coordinate: CLLocationCoordinate2D? {
        guard let lat, let lng, abs(lat) <= 90, abs(lng) <= 180, lat != 0 || lng != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    /// 가게 이름 · 주소 검색(웹 채팅의 장소 보내기와 같은 서버 길)
    static func search(_ query: String, near: CLLocationCoordinate2D? = nil) async throws -> [FTPlace] {
        let q = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !q.isEmpty else { return [] }
        var ask: FTAPI.Query = ["q": q]
        if let near { ask["lat"] = String(format: "%.4f", near.latitude); ask["lng"] = String(format: "%.4f", near.longitude) }
        let j = try await FTAPI.send("GET", FTAPI.webBase + "/chat/place-search", query: ask, auth: false)
        return j.places.arr.compactMap { p in
            guard let name = p["name"].text else { return nil }
            return FTPlace(name: name, address: p.roadAddress.text ?? p.address.str, category: p.category.text, lat: p.lat.d, lng: p.lng.d)
        }
    }
    /// 좌표 → 주소
    static func address(_ c: CLLocationCoordinate2D) async -> (address: String, short: String)? {
        guard let j = try? await FTAPI.send("GET", FTAPI.webBase + "/api/naver-map/reverse",
                                            query: ["lat": String(format: "%.5f", c.latitude), "lng": String(format: "%.5f", c.longitude)], auth: false),
              j.found.bool else { return nil }
        return (j.address.str, j.short.str)
    }

    // MARK: 지도 앱으로

    /// 네이버 지도에서 보기(앱이 있으면 앱, 없으면 웹 — 웹 lib/naver-map-links 와 같은 주소)
    var naverURL: String {
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        if let c = coordinate {
            return "https://m.map.naver.com/map.naver?lat=\(String(format: "%.6f", c.latitude))&lng=\(String(format: "%.6f", c.longitude))&dlevel=12&pinType=site&pinTitle=\(enc(clean))"
        }
        return "https://m.map.naver.com/search2/search.naver?query=\(enc(clean.isEmpty ? address : clean))"
    }
    var routeURL: String {
        guard let c = coordinate else { return naverURL }
        let name = (clean.isEmpty ? "도착지" : clean).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return "https://map.naver.com/p/directions/-/\(String(format: "%.6f", c.longitude)),\(String(format: "%.6f", c.latitude)),\(name),,/-/transit"
    }
    private var clean: String {
        String(name.replacingOccurrences(of: #"[,/\\\n\r\t]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(60))
    }

    /// '네이버 지도 | 카카오맵 | 애플 지도 | 주소 복사' 를 묻고 연다
    @MainActor
    func open(route: Bool = false) {
        FTDialog.present { close in
            FTSheet(route ? "어떤 지도로 길을 찾을까요?" : "어떤 지도로 볼까요?", desc: address.isEmpty ? nil : address, inset: 0) {
                VStack(spacing: 0) {
                    FTSheetRow("네이버 지도", symbol: "map") { close { FTNav.shared.openExternal(route ? routeURL : naverURL) } }
                    if let c = coordinate {
                        FTSheetRow("카카오맵", symbol: "mappin.and.ellipse") {
                            let label = clean.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                            close { FTNav.shared.openExternal("https://map.kakao.com/link/\(route ? "to" : "map")/\(label),\(c.latitude),\(c.longitude)") }
                        }
                        FTSheetRow("애플 지도", symbol: "location") {
                            close {
                                let item = MKMapItem(placemark: MKPlacemark(coordinate: c))
                                item.name = name
                                item.openInMaps(launchOptions: route ? [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault] : nil)
                            }
                        }
                    }
                    if !address.isEmpty {
                        FTSheetRow("주소 복사", icon: "chat-Copy") { UIPasteboard.general.string = address; close { FTToast.show("주소를 복사했어요") } }
                    }
                }
            }
        }
    }
}

/// 지도 — 핀을 꽂아 보여 준다(기본은 만질 수 없는 그림처럼, interactive 면 움직인다)
struct FTMapView: View {
    let places: [FTPlace]
    var interactive = false
    var span: Double = 0.006
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera, interactionModes: interactive ? [.pan, .zoom] : []) {
            ForEach(places.filter { $0.coordinate != nil }) { p in
                if let c = p.coordinate { Marker(p.name, coordinate: c).tint(Color.ftBlue) }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .all))
        .mapControlVisibility(interactive ? .automatic : .hidden)
        .environment(\.locale, Locale(identifier: "ko_KR"))
        .onAppear(perform: aim)
        .onChange(of: places) { _, _ in withAnimation(.ftOut(0.5)) { aim() } }
    }
    private func aim() {
        let list = places.compactMap(\.coordinate)
        guard let first = list.first else { return }
        if list.count == 1 {
            camera = .region(MKCoordinateRegion(center: first, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)))
        } else {
            let lat = list.map(\.latitude), lng = list.map(\.longitude)
            let center = CLLocationCoordinate2D(latitude: (lat.min()! + lat.max()!) / 2, longitude: (lng.min()! + lng.max()!) / 2)
            camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: max(span, (lat.max()! - lat.min()!) * 1.5), longitudeDelta: max(span, (lng.max()! - lng.min()!) * 1.5))))
        }
    }
}

/// 장소 고르기 시트 — 검색하고 고른다. 목록에 없으면 쓴 그대로도 쓸 수 있다
struct FTPlaceSheet: View {
    let title: String
    var placeholder = "장소나 주소를 검색해 주세요"
    var allowsText = true
    let onPick: (FTPlace) -> Void
    @Environment(\.ftDismissSheet) private var close
    @State private var query: String
    @State private var list: [FTPlace] = []
    @State private var phase = Phase.idle
    private enum Phase: Equatable { case idle, loading, done, failed }

    init(_ title: String, query: String = "", placeholder: String = "장소나 주소를 검색해 주세요", allowsText: Bool = true, onPick: @escaping (FTPlace) -> Void) {
        self.title = title; self.placeholder = placeholder; self.allowsText = allowsText; self.onPick = onPick
        _query = State(initialValue: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).ft(21, .bold, .ftInk, lh: 1.42, ls: -0.4).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 14)
            FTSearchField(placeholder, text: $query, autofocus: true).padding(.horizontal, 24).padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 0) {
                    let q = query.trimmingCharacters(in: .whitespaces)
                    if allowsText, !q.isEmpty {
                        FTSheetRow("‘\(q)’ 그대로 쓰기", symbol: "pencil") { onPick(FTPlace(name: q)); close() }
                    }
                    ForEach(list) { p in
                        FTSheetRow(p.name, sub: p.address, icon: "ic-PinLocation") { onPick(p); close() }
                    }
                    switch phase {
                    case .loading where list.isEmpty: ProgressView().padding(.top, 40)
                    case .done where list.isEmpty: FTEmpty("검색 결과가 없어요", "다른 이름이나 주소로 찾아보세요").padding(.top, 40)
                    case .failed: FTEmpty("장소를 찾지 못했어요", "잠시 후 다시 검색해 주세요").padding(.top, 40)
                    default: EmptyView()
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Color.white.ignoresSafeArea())
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            guard !q.isEmpty else { list = []; phase = .idle; return }
            phase = .loading
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            do {
                let found = try await FTPlace.search(q)
                guard !Task.isCancelled else { return }
                list = found
                phase = .done
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed
            }
        }
    }
}
