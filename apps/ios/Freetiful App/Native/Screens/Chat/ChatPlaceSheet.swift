import CoreLocation
import SwiftUI

/// 장소 보내기 — 검색 · 현재 위치 · 지도에서 고르기. 검색이 안 되면 쓴 그대로라도 보낼 수 있다
struct ChatPlaceSheet: View {
    /// 보낸 뒤 시트가 닫히면 true
    let onSend: (FTPlace) async -> Bool
    @State private var query = ""
    @State private var found: [FTPlace]?
    @State private var searching = false
    @State private var broken = false
    @State private var picked: FTPlace?
    @State private var pickedKey: String?
    @State private var geo = Geo.idle
    @State private var here: CLLocationCoordinate2D?
    @State private var sending = false
    @State private var map: MapStart?
    @State private var locator = ChatLocator()
    @FocusState private var typing: Bool

    private enum Geo { case idle, locating, denied, failed }
    private struct MapStart: Equatable { let id = UUID(); let place: FTPlace?; let lat: Double; let lng: Double }
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            if let map {
                ChatMapPick(lat: map.lat, lng: map.lng, seed: map.place, sending: sending, locator: locator) { typing = false; withAnimation(.ftSlide()) { self.map = nil } } send: { send($0) }
                    .transition(.move(edge: .trailing))
            } else { main.transition(.move(edge: .leading)) }
        }
        .background(Color.white.ignoresSafeArea())
        // 이미 허락한 기기면 열자마자 현재 위치를 잡아 둔다
        .task { if ChatLocator.allowed { locate(quiet: true) } }
        .task(id: query) { await search() }
    }

    private var main: some View {
        VStack(spacing: 0) {
            Text("장소 보내기").ft(21, .bold, lh: 1.42).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 12)
            FTSearchField("장소·건물 이름이나 주소 검색", text: $query).focused($typing).padding(.horizontal, 24).padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) {
                    row(tint: Color(ft: 0xE8F7EF), icon: "lu-LocateFixed", fg: 0x15B86C, "현재 위치 보내기", geoLine, bad: geo == .denied || geo == .failed, busy: geo == .locating, on: pickedKey == "here") { locate(quiet: false) }
                    row(tint: .ftBlueSoft, icon: "lu-MapPin", fg: 0x3182F6, "지도에서 직접 고르기", "지도에서 핀을 옮겨 정해요", arrow: true) { openMap(nil) }
                    Rectangle().fill(Color.ftFill).frame(height: 1).padding(.horizontal, 24).padding(.vertical, 6)
                    list
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.immediately)
            // 자판이 떠 있고 고른 곳이 없으면 누를 수 없는 단추 대신 결과를 더 보여 준다
            if !typing || picked != nil { footer.transition(.opacity) }
        }
        .animation(.ftSnappy, value: typing)
    }

    @ViewBuilder
    private var list: some View {
        if term.isEmpty {
            Text("가게·건물 이름이나 주소로 찾아보세요\n예) 강남역, 서울 중구 세종대로 110").ft(14, .regular, .ftHint, lh: 1.6).multilineTextAlignment(.center).padding(.vertical, 24)
        } else if let found, !found.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(found) { p in
                    Button { pick(p.id, p) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(p.name).ft(16, .bold).lineLimit(1)
                                    if let kind = p.category { Text(kind).ft(12, .regular, .ftMute).lineLimit(1).layoutPriority(-1) }
                                }
                                if !p.address.isEmpty { Text(p.address).ft(13, .regular, .ftHint).lineLimit(1) }
                            }
                            Spacer(minLength: 0)
                            if pickedKey == p.id { check }
                        }
                        .padding(.horizontal, 24).frame(minHeight: 60).background(pickedKey == p.id ? Color(ft: 0xEEF5FF) : .clear).contentShape(Rectangle())
                    }
                    .buttonStyle(FTRowPress(color: .ftFillSoft))
                }
            }
        } else if searching || found == nil {
            Text("찾는 중…").ft(14, .regular, .ftHint).padding(.vertical, 24)
        } else {
            VStack(spacing: 12) {
                Text(broken ? "장소 검색을 잠시 쓸 수 없어요" : "검색 결과가 없어요").ft(14, .regular, .ftHint)
                Button { pick("typed", FTPlace(name: term)) } label: {
                    HStack(spacing: 12) {
                        FTIcon("lu-MapPin", 18, .ftBlue)
                        Text("‘\(term)’ 그대로 보내기").ft(16, .semibold).lineLimit(1)
                        Spacer(minLength: 0)
                        if pickedKey == "typed" { check }
                    }
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(pickedKey == "typed" ? Color(ft: 0xEEF5FF) : .ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.985))
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
        }
    }
    private var check: some View { Image(systemName: "checkmark.circle.fill").font(.system(size: 19)).foregroundStyle(Color.ftBlue) }

    private func row(tint: Color, icon: String, fg: UInt32, _ title: String, _ sub: String, bad: Bool = false, busy: Bool = false, on: Bool = false, arrow: Bool = false, run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(tint)
                    if busy { ProgressView().tint(Color(ft: fg)).controlSize(.small) } else { FTIcon(icon, 20, Color(ft: fg)) }
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).ft(16, .bold)
                    Text(sub).ft(13, .regular, bad ? .ftRed : .ftHint).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if on { check } else if arrow { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute) }
            }
            .padding(.horizontal, 24).padding(.vertical, 10).background(on ? Color(ft: 0xEEF5FF) : .clear).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress(color: .ftFillSoft)).disabled(busy)
    }
    private var geoLine: String {
        switch geo {
        case .idle: "지금 있는 곳을 보내요"
        case .locating: "현재 위치 찾는 중…"
        case .denied: "위치 권한이 꺼져 있어요 · 장소를 검색해서 보내 주세요"
        case .failed: "현재 위치를 찾지 못했어요 · 다시 누르거나 장소를 검색해 주세요"
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if let picked {
                let mapped = Self.mapped(picked)
                HStack(spacing: 12) {
                    if mapped, let lat = picked.lat, let lng = picked.lng {
                        ChatMiniMap(lat: lat, lng: lng).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).onTapGesture { openMap(picked) }
                    } else { FTIcon("lu-MapPin", 18, .ftBlue) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(picked.name.isEmpty ? "현재 위치" : picked.name).ft(14, .bold).lineLimit(1)
                        Text(!picked.address.isEmpty ? picked.address : picked.coordinate.map { String(format: "%.5f, %.5f", $0.latitude, $0.longitude) } ?? "장소 이름만 보내요").ft(12, .regular, .ftHint).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if mapped { FTPill(title: "지도에서 조정", fg: .ftBlue, bg: .white, height: 34) { openMap(picked) } }
                }
                .padding(mapped ? 8 : 12)
                .background(Color(ft: 0xF2F8FF), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            FTButton("이 장소 보내기", loading: sending, enabled: picked != nil) { if let picked { send(picked) } }
        }
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 12)
        .animation(.ftSnappy, value: picked)
    }

    static func mapped(_ p: FTPlace) -> Bool { p.coordinate.map { ChatPlaceCard.inKorea($0.latitude, $0.longitude) } ?? false }

    // MARK: 하는 일

    private func pick(_ key: String, _ p: FTPlace) {
        FTHaptic.select()
        picked = p
        pickedKey = key
        typing = false
    }
    /// 고른 곳이 있으면 그 자리에서, 없으면 현재 위치 · 서울시청에서 시작
    private func openMap(_ p: FTPlace?) {
        typing = false
        let seed = p.flatMap { Self.mapped($0) ? $0 : nil }
        let at = seed?.coordinate ?? here.flatMap { ChatPlaceCard.inKorea($0.latitude, $0.longitude) ? $0 : nil }
        withAnimation(.ftSlide()) { map = MapStart(place: seed?.name.isEmpty == false ? seed : nil, lat: at?.latitude ?? 37.56668, lng: at?.longitude ?? 126.97843) }
    }
    private func locate(quiet: Bool) {
        guard geo != .locating else { return }
        geo = .locating
        Task {
            do {
                let c = try await locator.find()
                here = c
                geo = .idle
                guard !quiet || picked == nil else { return }
                // 건물 이름은 붙이지 않는다 — 위치 오차로 옆 건물 이름이 갈 수 있다
                picked = FTPlace(name: "", lat: c.latitude, lng: c.longitude)
                pickedKey = "here"
                if let hit = await ChatReverse.look(c.latitude, c.longitude), pickedKey == "here" { picked?.address = hit.address.isEmpty ? hit.short : hit.address }
            } catch { geo = (error as? ChatLocator.Problem) == .denied ? .denied : .failed }
        }
    }
    private func search() async {
        let q = String(term.prefix(60))
        guard !q.isEmpty else { found = nil; searching = false; broken = false; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let list = try await FTPlace.search(q, near: here)
            guard !Task.isCancelled else { return }
            found = list
            broken = false
        } catch {
            guard !Task.isCancelled else { return }
            found = []
            broken = true
        }
        searching = false
    }
    private func send(_ p: FTPlace) {
        guard !sending else { return }
        sending = true
        Task { _ = await onSend(p); sending = false }
    }
}

/// 작은 지도 그림
struct ChatMiniMap: View {
    let lat: Double, lng: Double
    @State private var shot: UIImage?
    var body: some View {
        ZStack { Color.ftFill; if let shot { Image(uiImage: shot).resizable().scaledToFill() } }
            .task(id: "\(lat),\(lng)") { shot = await ChatMapShot.load(lat, lng, CGSize(width: 260, height: 120)) }
    }
}
