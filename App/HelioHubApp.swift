import LocalAuthentication
import SwiftUI
import WidgetKit

@main
struct HelioHubApp: App {
    @UIApplicationDelegateAdaptor(Orientation.self) private var orientation
    @State private var model = DashboardViewModel()
    @State private var live = LiveHeartMonitor()
    @State private var strap: StrapSync

    init() {
        Shared.migrate()  // trước khi StrapSync đọc tệp
        Onboarding.prepare()
        Season.refresh()
        _strap = State(initialValue: StrapSync())
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).environment(live).environment(strap)
        }
    }
}

struct RootView: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(StrapSync.self) private var strap
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = Appearance.light
    @AppStorage(Season.key, store: Shared.defaults) private var festive = true
    @State private var isFestive = Season.isOn
    @AppStorage("showsBeasts") private var showsBeasts = true
    @AppStorage("showsGreeting") private var showsGreeting = true
    @AppStorage("appLock") private var appLock = false
    @AppStorage(Onboarding.key) private var needsOnboarding = false
    @AppStorage(Reminders.Kind.bed.key) private var remindsBed = false
    @AppStorage(Reminders.Kind.journal.key) private var remindsJournal = false
    @AppStorage(Reminders.Kind.expiry.key) private var remindsExpiry = false
    @AppStorage(Reminders.Kind.backup.key) private var remindsBackup = false
    @AppStorage(LocalBackup.lastKey) private var lastBackup = 0.0
    @State private var tab = Tab.home
    @State private var isUnlocked = false
    @State private var isWidgetStale = false
    @State private var lockError: String?
    @State private var greetingBeast: Beast? = Beast.allCases.randomElement()

    var body: some View {
        content
            .id(isFestive)  // màu đổi cả bộ nên dựng lại mọi màn hình
            .ignoresSafeArea(.keyboard)  // bàn phím phủ lên thanh tab thay vì đẩy nó lên
            .background { Theme.paper.ignoresSafeArea() }  // mỗi tab đã có nền và tuyết riêng
            .overlay { greetingOverlay }
            .overlay { evolutionOverlay }
            .overlay { privacyOverlay }
            .animation(.easeOut(duration: 0.35), value: greetingBeast)
            .animation(.easeOut(duration: 0.3), value: model.evolutions.first)
            .environment(\.showsBeasts, showsBeasts)
            .environment(\.looks, model.looks)
            .tint(Theme.ink)
            .preferredColorScheme(appearance.scheme)
            .onChange(of: appLock) { _, enabled in
                if enabled { isUnlocked = true }
            }
            .onChange(of: scenePhase, initial: true) { handleScenePhase() }
            .onChange(of: festive) {
                changeOutfit()
                WidgetCenter.shared.reloadAllTimelines()
            }
            .onChange(of: model.widget) { _, widget in
                guard let widget else { return }
                widget.save()  // màn hình chính chỉ thấy lại khi rời app, nên lúc đó mới dựng widget
                isWidgetStale = true
            }
            // Hẹn lại khi kế hoạch đổi, khi vừa ghi nhật ký, vừa sao lưu và khi bật tắt từng loại nhắc.
            .task(id: ReminderKey(bed: model.plan?.bed, hasLogged: model.habits(on: model.today) != nil, on: [remindsBed, remindsJournal, remindsExpiry, remindsBackup], lastBackup: lastBackup, active: scenePhase == .active)) {
                guard scenePhase == .active, !model.reports.isEmpty else { return }
                Reminders.schedule(bed: model.plan?.bed, hasLoggedToday: model.habits(on: model.today) != nil)
            }
            // Tải khi mở app, khi quay lại từ nền và khi đổi nguồn dữ liệu.
            .task(id: Reload(source: model.source, active: scenePhase == .active, isReady: !needsOnboarding)) {
                await reloadLoop()
            }
    }

    @ViewBuilder private var content: some View {
        if needsOnboarding {
            OnboardingView {
                greetingBeast = nil  // vừa được chào xong
                tab = .home
                needsOnboarding = false
                if model.source == .live { live.resume() }
            }
        } else {
            tabs
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            TabView(selection: $tab) {
                HomeView { tab = $0 }.tag(Tab.home).toolbar(.hidden, for: .tabBar)
                SleepTab().tag(Tab.sleep).toolbar(.hidden, for: .tabBar)
                HeartTab().tag(Tab.heart).toolbar(.hidden, for: .tabBar)
                TrainingView().tag(Tab.training).toolbar(.hidden, for: .tabBar)
                JournalView().tag(Tab.journal).toolbar(.hidden, for: .tabBar)
            }
            TabBar(selection: $tab)
        }
    }

    @ViewBuilder private var greetingOverlay: some View {
        if !needsOnboarding, showsBeasts, showsGreeting, scenePhase == .active, (!appLock || isUnlocked), let beast = greetingBeast {
            BeastGreetingView(beast: beast, look: model.looks[beast] ?? Look()) {
                withAnimation(.easeOut(duration: 0.35)) { greetingBeast = nil }
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder private var evolutionOverlay: some View {
        if !needsOnboarding, showsBeasts, let next = model.evolutions.first {
            EvolutionScene(evolution: next) { model.evolutions.removeFirst() }.id(next.id).transition(.opacity)
        }
    }

    @ViewBuilder private var privacyOverlay: some View {
        if scenePhase != .active {
            privacyCover
        } else if appLock && !isUnlocked {
            lockOverlay
        }
    }

    private func handleScenePhase() {
        if scenePhase == .active {
            changeOutfit()
            live.onMinute = { LiveLog.add($0) }
            if !needsOnboarding { live.resume() }  // iPhone hỏi Bluetooth ở đây, nên đợi hướng dẫn xong
            if appLock && !isUnlocked { authenticate() }
        } else if scenePhase == .background {
            live.suspend()
            strap.cancel()
            if isWidgetStale { WidgetCenter.shared.reloadAllTimelines() }
            isWidgetStale = false
            if appLock { isUnlocked = false }
        }
    }

    private func changeOutfit() {
        Season.refresh()
        isFestive = Season.isOn
    }

    private func reloadLoop() async {
        guard scenePhase == .active, !needsOnboarding else { return }
        // Lặp mỗi 3 phút khi app đang mở; mỗi lần đọc lại 14 ngày từ Apple Health nên không làm dày hơn. Kéo xuống để tải ngay.
        while !Task.isCancelled {
            await model.refresh()
            if model.source == .live, await strap.syncIfDue() { await model.refresh() }
            try? await Task.sleep(for: .seconds(180))
        }
    }

    private var privacyCover: some View {
        ZStack {
            Theme.background
            VStack(spacing: 10) {
                HandSketch(kind: .lockBook, size: 74)
                Text("HELIO HUB").font(.heading(.title3, weight: .bold).monospacedDigit())
                Text("Dữ liệu được che khi rời app").font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(24)
            .doubleFrame()
        }
        .accessibilityHidden(true)
    }

    private var lockOverlay: some View {
        ZStack {
            Theme.background
            VStack(spacing: 16) {
                HandSketch(kind: .lockBook, size: 74)
                Text("Helio Hub đang khóa").font(.system(.headline, weight: .bold))
                if let lockError {
                    Text(lockError).font(.footnote).foregroundStyle(Theme.strain).multilineTextAlignment(.center)
                }
                Button(action: authenticate) { Text("Mở khóa").frame(maxWidth: 200).boxed(true) }.buttonStyle(.plain)
            }
            .padding(28)
            .doubleFrame()
            .padding(24)
        }
    }

    private func authenticate() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isUnlocked = true
            return
        }
        lockError = nil
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Mở khóa dữ liệu sức khỏe Helio Hub")) { success, err in
            Task { @MainActor in
                if success {
                    isUnlocked = true
                } else {
                    lockError = err?.localizedDescription
                }
            }
        }
    }

    private struct ReminderKey: Equatable {
        let bed: Double?
        let hasLogged: Bool
        let on: [Bool]
        let lastBackup: Double
        let active: Bool
    }

    private struct Reload: Equatable {
        let source: DataSource
        let active: Bool
        let isReady: Bool
    }
}

enum Tab: CaseIterable {
    case home, sleep, heart, training, journal
    var label: String {
        switch self {
        case .home: String(localized: "Hôm nay")
        case .sleep: String(localized: "Ngủ")
        case .heart: String(localized: "Tim")
        case .training: String(localized: "Tập")
        case .journal: String(localized: "Nhật ký")
        }
    }
    var icon: String {
        switch self {
        case .home: "house"
        case .sleep: "moon"
        case .heart: "heart"
        case .training: "figure.run"
        case .journal: "square.and.pencil"
        }
    }
}

/// Thanh tab góc vuông; tab đang mở có nét đôi ở mép trên.
private struct TabBar: View {
    @Binding var selection: Tab

    var body: some View {
        VStack(spacing: 0) {
            if Season.isOn { LightString() }
            HStack(spacing: 0) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    let isOn = tab == selection
                    Button { selection = tab } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon).font(.body.weight(isOn ? .bold : .regular)).frame(height: 22)
                            Text(tab.label).font(.caption.weight(isOn ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                            .foregroundStyle(isOn ? Theme.ink : Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .overlay(alignment: .top) {
                                if isOn {
                                    VStack(spacing: 2) { ForEach(0..<2, id: \.self) { _ in Rectangle().frame(height: 1) } }.foregroundStyle(Theme.ink)
                                }
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .background(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .background { Theme.paper.padding(.bottom, -100) }  // phủ cả vùng vuốt về màn hình chính
        .sensoryFeedback(.selection, trigger: selection)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)  // như thanh tab của iOS, không phình theo cỡ chữ lớn
    }
}
