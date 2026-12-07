import SwiftUI
import SwiftData
import WidgetKit
import Speech
import AVFoundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Host Grotesk Font Helpers

extension Font {
    static func hostGrotesk(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Host Grotesk", size: size).weight(weight)
    }
}

// MARK: - Theme Colors

extension Color {
    static let scarlet = Color(red: 1.0, green: 0.286, blue: 0.0)
    static let ringGood = Color(red: 0.318, green: 0.804, blue: 0.333)
    static let ringWarning = Color(red: 1.0, green: 0.471, blue: 0.259)
    static let ringOver = Color(red: 1.0, green: 0.259, blue: 0.259)

    /// Soft charcoal in light mode, soft white in dark mode.
    static let textPrimary = Color(lightWhite: 0.15, darkWhite: 0.93)
    /// Page fill. Light mode stays the previous off-white.
    static let appBackground = Color(lightWhite: 0.97, darkWhite: 0.11)
    /// Opaque cards, such as the calendar, that sit above the page.
    static let elevatedSurface = Color(lightWhite: 1, darkWhite: 0.17)

    /// Frosted-control hairline. Light mode keeps the white highlight; dark mode uses a quieter edge.
    static func glassStroke(opacity: Double) -> Color {
        Color(
            lightWhite: 1,
            lightAlpha: opacity,
            darkWhite: 1,
            darkAlpha: min(opacity * 0.45, 0.2)
        )
    }

    init(lightWhite: CGFloat, darkWhite: CGFloat) {
        self.init(lightWhite: lightWhite, lightAlpha: 1, darkWhite: darkWhite, darkAlpha: 1)
    }

    init(lightWhite: CGFloat, lightAlpha: CGFloat, darkWhite: CGFloat, darkAlpha: CGFloat) {
        #if os(macOS)
        let dynamic = NSColor(name: nil, dynamicProvider: { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let white = isDark ? darkWhite : lightWhite
            let alpha = isDark ? darkAlpha : lightAlpha
            return NSColor(srgbRed: white, green: white, blue: white, alpha: alpha)
        }) ?? NSColor(srgbRed: lightWhite, green: lightWhite, blue: lightWhite, alpha: lightAlpha)
        self.init(nsColor: dynamic)
        #else
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let white = isDark ? darkWhite : lightWhite
            let alpha = isDark ? darkAlpha : lightAlpha
            return UIColor(red: white, green: white, blue: white, alpha: alpha)
        })
        #endif
    }
}

// MARK: - Frosted Glass Styling

private enum GlassStyle {
    static let cardGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.65),
            Color.white.opacity(0.15),
            Color.scarlet.opacity(0.12)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let backgroundGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.22),
            Color.scarlet.opacity(0.05),
            Color.primary.opacity(0.04)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct GlassBackgroundView: View {
    var body: some View {
        Color.appBackground
            .ignoresSafeArea()
    }
}

struct GlassCardBackground: View {
    var cornerRadius: CGFloat = 16
    var material: Material = .thinMaterial
    var shadow: Bool = true

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(material)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.glassStroke(opacity: 0.3), lineWidth: 0.5)
            }
            .shadow(color: shadow ? .black.opacity(0.08) : .clear, radius: 16, y: 8)
    }
}

struct GlassInsetBackground: View {
    var cornerRadius: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.regularMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
            }
    }
}

extension View {
    func glassBackground() -> some View {
        background { GlassBackgroundView() }
    }

    func glassCard(cornerRadius: CGFloat = 16, material: Material = .thinMaterial, shadow: Bool = true) -> some View {
        background {
            GlassCardBackground(cornerRadius: cornerRadius, material: material, shadow: shadow)
        }
    }

    func glassInset(cornerRadius: CGFloat = 14) -> some View {
        background {
            GlassInsetBackground(cornerRadius: cornerRadius)
        }
    }

    func glassCircleButton(size: CGFloat = 36) -> some View {
        frame(width: size, height: size)
            .background(.regularMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Color.glassStroke(opacity: 0.45), lineWidth: 0.5))
    }

    /// Sheet chrome that follows light and dark appearance, including the navigation bar.
    func themedSheet() -> some View {
        modifier(ThemedSheetModifier())
    }
}

private struct ThemedSheetModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .glassBackground()
            .presentationBackground(Color.appBackground)
            .toolbarColorScheme(colorScheme == .dark ? .dark : .light, for: .navigationBar)
    }
}

// MARK: - Content View

struct ContentView: View {
    @Query(sort: \FoodEntry.date) private var allEntries: [FoodEntry]
    @Query(sort: \SavedFood.name) private var savedFoods: [SavedFood]
    @Query private var allSettings: [UserSettings]
    @Environment(\.modelContext) private var modelContext
    @State private var selectedDate = Date()
    @State private var showingSettingsSheet = false
    @State private var showingGlobalAdd = false
    @State private var showingAddFoodSheet = false
    @State private var showingSpeechSheet = false
    @State private var showingRoutineEditor = false
    @State private var editingRoutine: Routine?
    @State private var showingTagalog = false
    @State private var showingGratitude = false
    @State private var timerRoutine: Routine?
    @State private var showingDatePicker = false
    @State private var datePickerDrag: CGFloat = 0
    /// 0 undecided, 1 vertical dismiss, 2 horizontal month swipe.
    @State private var datePickerDragAxis = 0
    /// Layout height of the drawer, including the status-bar fill. Starts large so the closed drawer is fully offscreen before the first measurement.
    @State private var datePickerHeight: CGFloat = 1000
    @State private var datePickerTopInset: CGFloat = 0
    @State private var entryToEdit: FoodEntry?
    @State private var showsWeeklyChart = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    private var isCompact: Bool {
        horizontalSizeClass == .compact
    }

    /// Fingerprint of calendar-today intake so edits (not just add/delete) refresh widget + icon.
    private var todayIntakeSignature: Int {
        allEntries
            .filter { Calendar.current.isDateInToday($0.date) }
            .reduce(0) { $0 &+ $1.calories &* 31 &+ $1.persistentModelID.hashValue }
    }

    private var dailyGoal: Int {
        allSettings.first?.dailyGoal ?? 1900
    }

    private var todayEntries: [FoodEntry] {
        allEntries.filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    private var todayTotal: Int {
        todayEntries.reduce(0) { $0 + $1.calories }
    }

    private var last7Days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.reversed()
    }

    private var selectedDateLabel: String {
        if Calendar.current.isDateInToday(selectedDate) {
            return "Today"
        }
        return selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    var body: some View {
        Group {
            if isCompact {
                compactLayout
            } else {
                wideLayout
            }
        }
        .foregroundStyle(Color.textPrimary)
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsSheet()
        }
        .sheet(isPresented: $showingGlobalAdd) {
            GlobalAddSheet { action in
                handleGlobalAdd(action)
            }
        }
        .sheet(isPresented: $showingAddFoodSheet) {
            AddFoodSheet(date: selectedDate)
        }
        .sheet(isPresented: $showingRoutineEditor) {
            RoutineEditorSheet(routine: editingRoutine)
        }
        .sheet(isPresented: $showingGratitude) {
            NavigationStack {
                ScrollView {
                    GratitudeView(selectedDate: selectedDate, showsTitle: false)
                        .padding(.top, 8)
                }
                .navigationTitle("Gratitude")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingGratitude = false }
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.scarlet)
                    }
                }
            }
            .themedSheet()
        }
        .sheet(isPresented: $showingTagalog) {
            NavigationStack {
                ScrollView {
                    TagalogPracticeView(selectedDate: selectedDate)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                }
                .navigationTitle("Tagalog")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showingTagalog = false }
                    }
                }
            }
            .themedSheet()
            .presentationDetents([.large])
        }
        .fullScreenCover(isPresented: Binding(
            get: { timerRoutine != nil },
            set: { if !$0 { timerRoutine = nil } }
        )) {
            if let timerRoutine {
                RoutineTimerView(routine: timerRoutine, selectedDate: selectedDate)
            }
        }
        .sheet(item: $entryToEdit) { entry in
            EditFoodSheet(entry: entry)
        }
        .overlay {
            if showingSpeechSheet {
                VoiceEntryOverlay(date: selectedDate) {
                    showingSpeechSheet = false
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showingSpeechSheet)
        .onAppear {
            reconcileSyncedData()
        }
        // @Query updates from CloudKit also fire these, so the widget stays current after remote sync.
        .onChange(of: todayIntakeSignature) { updateWidgetData() }
        .onChange(of: dailyGoal) { updateWidgetData() }
        .onChange(of: allEntries.count) { updateWidgetData() }
        .onChange(of: allSettings.count) {
            reconcileSyncedData()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                RoutineTimerSession.shared.endBackgroundGrace()
                reconcileSyncedData()
            } else if phase == .background {
                RoutineTimerSession.shared.beginBackgroundGrace()
            }
        }
        .onOpenURL { url in
            if url.scheme == "calorietracker" && url.host == "voice" {
                showingSpeechSheet = true
            }
        }
    }

    private func reconcileSyncedData() {
        SettingsDeduplicator.deduplicateIfNeeded(in: modelContext)
        RoutineTimerSession.shared.reconcileIfNeeded(in: modelContext)
        updateWidgetData()
    }

    private func updateWidgetData() {
        let todayTotal = allEntries
            .filter { Calendar.current.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.calories }
        WidgetDataManager.update(consumed: todayTotal, goal: dailyGoal)
    }

    private func handleGlobalAdd(_ action: GlobalAddAction) {
        switch action {
        case .logFood:
            showingAddFoodSheet = true
        case .speakFood:
            showingSpeechSheet = true
        case .newRoutine:
            editingRoutine = nil
            showingRoutineEditor = true
        case .tagalog:
            showingTagalog = true
        case .gratitude:
            showingGratitude = true
        }
    }

    // MARK: - Compact Layout (iPhone)

    private var compactLayout: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        Button {
                            datePickerDrag = 0
                            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                                showingDatePicker.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(selectedDateLabel)
                                    .font(.hostGrotesk(18, weight: .semibold))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .bold))
                                    .rotationEffect(.degrees(showingDatePicker ? 180 : 0))
                            }
                            .foregroundStyle(Color.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Choose date")

                        HStack {
                            Spacer()
                            Button {
                                showingSettingsSheet = true
                            } label: {
                                Image(systemName: "gearshape")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Color.textPrimary)
                                    .glassCircleButton(size: 36)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Settings")
                        }
                    }
                    .padding(.horizontal, 20)

                    daySurfaceBody
                        .padding(.bottom, 140)
                }
                .padding(.top, 12)
            }
            .glassBackground()

            bottomTabBar
        }
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { setDatePickerTopInset(geo.safeAreaInsets.top) }
                    .onChange(of: geo.safeAreaInsets.top) { _, newValue in
                        setDatePickerTopInset(newValue)
                    }
            }
        }
        .overlay {
            GeometryReader { proxy in
                let topInset = max(proxy.safeAreaInsets.top, datePickerTopInset)
                ZStack(alignment: .top) {
                    if showingDatePicker {
                        Color.black.opacity(0.32)
                            .contentShape(Rectangle())
                            .onTapGesture { closeDatePicker() }
                            .transition(.opacity)
                    }

                    datePickerDrawer(topInset: topInset)
                        .geometryGroup()
                        .offset(y: datePickerOffset)
                        .zIndex(1)
                        .accessibilityHidden(!showingDatePicker)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                .clipped()
            }
            .ignoresSafeArea()
            .allowsHitTesting(showingDatePicker)
        }
    }

    /// Closed position sits above the screen by the drawer height plus the shadow, so nothing remains along the top edge.
    private var datePickerOffset: CGFloat {
        let hiddenBleed: CGFloat = 64
        if showingDatePicker {
            return min(datePickerDrag, 0)
        }
        return -(datePickerHeight + hiddenBleed)
    }

    private func datePickerDrawer(topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            CalendarGridView(
                selectedDate: $selectedDate,
                allEntries: allEntries,
                dailyGoal: dailyGoal,
                showsContainer: false,
                onDaySelected: { closeDatePicker() },
                onDismissDragChanged: { updateDatePickerDrag($0) },
                onDismissDragEnded: { endDatePickerDrag($0) }
            )
            .padding(.horizontal, 16)
            .padding(.top, topInset + 8)

            Capsule()
                .fill(Color.textPrimary.opacity(0.18))
                .frame(width: 36, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(datePickerDismissGesture)
        }
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(
                bottomLeadingRadius: 28,
                bottomTrailingRadius: 28,
                style: .continuous
            )
            .fill(Color.elevatedSurface)
            .shadow(color: .black.opacity(0.14), radius: 24, y: 10)
        }
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { setDatePickerHeight(geo.size.height) }
                    .onChange(of: geo.size.height) { _, newHeight in
                        setDatePickerHeight(newHeight)
                    }
            }
        }
    }

    private func setDatePickerHeight(_ newHeight: CGFloat) {
        guard newHeight > 1, abs(newHeight - datePickerHeight) > 0.5 else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            datePickerHeight = newHeight
        }
    }

    private func setDatePickerTopInset(_ newValue: CGFloat) {
        guard abs(newValue - datePickerTopInset) > 0.5 else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            datePickerTopInset = newValue
        }
    }

    private var datePickerDismissGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { updateDatePickerDrag($0) }
            .onEnded { endDatePickerDrag($0) }
    }

    private func updateDatePickerDrag(_ value: DragGesture.Value) {
        let vertical = value.translation.height
        let horizontal = value.translation.width
        if datePickerDragAxis == 0 {
            guard max(abs(vertical), abs(horizontal)) > 12 else { return }
            datePickerDragAxis = abs(vertical) > abs(horizontal) ? 1 : 2
        }
        guard datePickerDragAxis == 1, vertical < 0 else { return }
        datePickerDrag = vertical
    }

    private func endDatePickerDrag(_ value: DragGesture.Value) {
        let wasVertical = datePickerDragAxis == 1
        datePickerDragAxis = 0
        guard wasVertical else { return }
        let vertical = value.translation.height
        if vertical < -70 || value.predictedEndTranslation.height < -140 {
            closeDatePicker()
        } else if datePickerDrag != 0 {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                datePickerDrag = 0
            }
        }
    }

    private func closeDatePicker() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.9)) {
            showingDatePicker = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if !showingDatePicker {
                datePickerDrag = 0
            }
        }
    }

    @ViewBuilder
    private var daySurfaceBody: some View {
        VStack(alignment: .leading, spacing: 20) {
            oneDaySummary

            VStack(alignment: .leading, spacing: 10) {
                DaySectionHeader(title: "Calories")
                    .padding(.horizontal, 20)
                HomeCoffeeQuickAdd(selectedDate: selectedDate)
                    .padding(.horizontal, 20)
                foodListSection
                    .padding(.horizontal)
            }

            DayRoutinesSection(
                selectedDate: selectedDate,
                onOpenTagalog: { showingTagalog = true },
                onOpenTimer: { timerRoutine = $0 },
                onEditRoutine: {
                    editingRoutine = $0
                    showingRoutineEditor = true
                }
            )
            .padding(.horizontal, 20)

            DayGratitudeSection(selectedDate: selectedDate) {
                showingGratitude = true
            }
            .padding(.horizontal, 20)
        }
    }

    private static let tabBarActionSize: CGFloat = 52

    private var bottomTabBar: some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
                .allowsHitTesting(false)

            Button {
                showingSpeechSheet = true
            } label: {
                Image(systemName: "mic")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.textPrimary)
                    .glassCircleButton(size: Self.tabBarActionSize)
                    .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
            }
            .buttonStyle(.plain)

            Button {
                showingGlobalAdd = true
            } label: {
                LucideIcon(type: .plus, size: 22, strokeWidth: 2.5, color: .white)
                    .frame(width: Self.tabBarActionSize, height: Self.tabBarActionSize)
                    .background(Color.scarlet, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
                    .shadow(color: Color.scarlet.opacity(0.28), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to today")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [
                    Color(lightWhite: 0.97, lightAlpha: 0, darkWhite: 0.11, darkAlpha: 0),
                    Color(lightWhite: 0.97, lightAlpha: 0.85, darkWhite: 0.11, darkAlpha: 0.85),
                    Color.appBackground
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 88)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    // MARK: - One Day Summary

    private var oneDaySummary: some View {
        dailySummary(ringWidthFactor: 0.65, maxRingSize: 300, aspectRatio: 1.15)
    }

    private func dailySummary(ringWidthFactor: CGFloat, maxRingSize: CGFloat, aspectRatio: CGFloat) -> some View {
        GeometryReader { geo in
            let size = min(geo.size.width * ringWidthFactor, geo.size.height, maxRingSize)
            ZStack {
                if showsWeeklyChart {
                    Button {
                        withAnimation(.easeInOut(duration: 0.28)) {
                            showsWeeklyChart = false
                        }
                    } label: {
                        WeeklyBarChartView(
                            days: last7Days,
                            allEntries: allEntries,
                            dailyGoal: dailyGoal,
                            textSize: 14
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .accessibilityLabel("Weekly chart")
                    .accessibilityHint("Shows the daily ring")
                } else {
                    Button {
                        withAnimation(.easeInOut(duration: 0.28)) {
                            showsWeeklyChart = true
                        }
                    } label: {
                        CalorieRingView(consumed: todayTotal, goal: dailyGoal)
                            .frame(width: size, height: size)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .accessibilityLabel("Daily ring")
                    .accessibilityHint("Shows the weekly chart")
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .animation(.easeInOut(duration: 0.28), value: showsWeeklyChart)
    }

    // MARK: - Wide Layout (macOS / iPad)

    private var wideLayout: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    WeeklySummaryView(
                        days: last7Days,
                        allEntries: allEntries,
                        dailyGoal: dailyGoal,
                        selectedDate: $selectedDate
                    )

                    CalendarGridView(
                        selectedDate: $selectedDate,
                        allEntries: allEntries,
                        dailyGoal: dailyGoal
                    )
                }
                .padding(5)
            }
            .frame(minWidth: 280, idealWidth: 320, maxWidth: 360)
            .glassBackground()

            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(selectedDateLabel)
                                        .font(.hostGrotesk(22, weight: .semibold))
                                    Text("\(todayTotal) of \(dailyGoal) cal")
                                        .font(.hostGrotesk(15))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button {
                                    showingSettingsSheet = true
                                } label: {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(Color.textPrimary)
                                        .glassCircleButton(size: 30)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(CalendarNavButtonStyle())
                                .help("Settings")
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)

                            dailySummary(ringWidthFactor: 0.55, maxRingSize: 260, aspectRatio: 1.0)

                            VStack(alignment: .leading, spacing: 10) {
                                DaySectionHeader(title: "Calories")
                                    .padding(.horizontal, 16)
                                HomeCoffeeQuickAdd(selectedDate: selectedDate)
                                    .padding(.horizontal, 16)
                                foodListSection
                                    .padding(.horizontal, 12)
                            }

                            DayRoutinesSection(
                                selectedDate: selectedDate,
                                onOpenTagalog: { showingTagalog = true },
                                onOpenTimer: { timerRoutine = $0 },
                                onEditRoutine: {
                                    editingRoutine = $0
                                    showingRoutineEditor = true
                                }
                            )
                            .padding(.horizontal, 16)

                            DayGratitudeSection(selectedDate: selectedDate) {
                                showingGratitude = true
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                        .glassCard(cornerRadius: 20)
                    }
                    .padding(5)
                    .padding(.bottom, 80)
                }
                .glassBackground()

                addFAB
                    .padding(20)
            }
            .frame(minWidth: 320)
        }
        .padding(24)
        .glassBackground()
    }

    // MARK: - Shared Components

    @ViewBuilder
    private var foodListSection: some View {
        if todayEntries.isEmpty {
            VStack(spacing: 8) {
                LucideIcon(type: .utensils, size: 28, color: .primary.opacity(0.25))
                Text("No food logged")
                    .font(.hostGrotesk(15))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
        } else {
            let rowHeight: CGFloat = 48
            List {
                ForEach(todayEntries) { entry in
                    FoodRowView(entry: entry)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button {
                                entryToEdit = entry
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.orange)

                            Button {
                                modelContext.insert(FoodEntry(
                                    name: entry.name,
                                    calories: entry.calories,
                                    date: selectedDate
                                ))
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                            .tint(.blue)

                            Button(role: .destructive) {
                                withAnimation {
                                    modelContext.delete(entry)
                                }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .environment(\.defaultMinListRowHeight, rowHeight)
            .padding(.vertical, 6)
            .frame(height: CGFloat(todayEntries.count) * rowHeight + 12)
        }
    }

    private var addFAB: some View {
        HStack(spacing: 12) {
            Button {
                showingSpeechSheet = true
            } label: {
                Image(systemName: "mic")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color.textPrimary)
                    .glassCircleButton(size: 50)
                    .shadow(color: .black.opacity(0.10), radius: 6, x: 0, y: 3)
            }
            .buttonStyle(.plain)

            Button {
                showingGlobalAdd = true
            } label: {
                LucideIcon(type: .plus, size: 24, strokeWidth: 2.5, color: .white)
                    .frame(width: 56, height: 56)
                    .background(Color.scarlet, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to today")
        }
    }
}

// MARK: - Food Row

struct FoodRowView: View {
    let entry: FoodEntry

    var body: some View {
        HStack(spacing: 8) {
            Text(entry.name)
                .font(.hostGrotesk(17))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text("\(entry.calories) cal")
                .font(.hostGrotesk(17))
                .foregroundStyle(.secondary)
                .layoutPriority(1)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Custom Calendar Grid

struct CalendarGridView: View {
    @Binding var selectedDate: Date
    let allEntries: [FoodEntry]
    let dailyGoal: Int
    var showsContainer: Bool = true
    var onDaySelected: (() -> Void)? = nil
    var onDismissDragChanged: ((DragGesture.Value) -> Void)? = nil
    var onDismissDragEnded: ((DragGesture.Value) -> Void)? = nil
    @State private var displayedMonth: Date
    @State private var scrolledMonth: Date?
    @State private var caloriesByDay: [Date: Int] = [:]

    private let calendar = Calendar.current

    init(
        selectedDate: Binding<Date>,
        allEntries: [FoodEntry],
        dailyGoal: Int,
        showsContainer: Bool = true,
        onDaySelected: (() -> Void)? = nil,
        onDismissDragChanged: ((DragGesture.Value) -> Void)? = nil,
        onDismissDragEnded: ((DragGesture.Value) -> Void)? = nil
    ) {
        _selectedDate = selectedDate
        self.allEntries = allEntries
        self.dailyGoal = dailyGoal
        self.showsContainer = showsContainer
        self.onDaySelected = onDaySelected
        self.onDismissDragChanged = onDismissDragChanged
        self.onDismissDragEnded = onDismissDragEnded
        let month = Self.monthStart(for: selectedDate.wrappedValue)
        _displayedMonth = State(initialValue: month)
        _scrolledMonth = State(initialValue: month)
    }

    private static func monthStart(for date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }
    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    private func totalCalories(for date: Date) -> Int {
        caloriesByDay[calendar.startOfDay(for: date)] ?? 0
    }

    /// Changes when a logged calorie total or day changes, without scanning entries once per cell.
    private var entriesRevision: Int {
        var revision = allEntries.count
        for entry in allEntries {
            revision = revision &* 31 &+ entry.calories
            revision = revision &* 31 &+ Int(entry.date.timeIntervalSinceReferenceDate.rounded())
        }
        return revision
    }

    private func rebuildCalorieIndex() {
        var totals: [Date: Int] = [:]
        totals.reserveCapacity(allEntries.count)
        for entry in allEntries {
            let day = calendar.startOfDay(for: entry.date)
            totals[day, default: 0] += entry.calories
        }
        caloriesByDay = totals
    }

    private var monthTitle: String {
        displayedMonth.formatted(.dateTime.month(.wide).year())
    }

    private func calendarDays(for month: Date) -> [CalendarDay] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: month),
              let monthRange = calendar.range(of: .day, in: .month, for: month) else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: monthInterval.start)
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7

        var days: [CalendarDay] = []
        let monthId = calendar.component(.month, from: month) * 100 + calendar.component(.year, from: month)

        for i in 0..<leadingBlanks {
            days.append(CalendarDay(id: "\(monthId)-blank-\(i)", date: nil))
        }

        for day in monthRange {
            if let date = calendar.date(bySetting: .day, value: day, of: monthInterval.start) {
                days.append(CalendarDay(id: "\(monthId)-day-\(day)", date: date))
            }
        }

        let totalCells = 42
        let trailingBlanks = totalCells - days.count
        for i in 0..<trailingBlanks {
            days.append(CalendarDay(id: "\(monthId)-blank-trailing-\(i)", date: nil))
        }

        return days
    }

    @ViewBuilder
    private func dayGrid(for month: Date) -> some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(calendarDays(for: month)) { day in
                if let date = day.date {
                    let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                    let isToday = calendar.isDateInToday(date)
                    let calories = totalCalories(for: date)

                    Button {
                        selectedDate = date
                        onDaySelected?()
                    } label: {
                        CalendarDayCellContent(
                            date: date,
                            isSelected: isSelected,
                            isToday: isToday,
                            calories: calories,
                            goal: dailyGoal
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear
                        .frame(height: 32)
                }
            }
        }
        .transaction { $0.animation = nil }
    }

    private var pagingMonths: [Date] {
        let today = Self.monthStart(for: Date(), calendar: calendar)
        let selected = Self.monthStart(for: selectedDate, calendar: calendar)
        guard let earliest = calendar.date(byAdding: .month, value: -120, to: today),
              let latest = calendar.date(byAdding: .month, value: 36, to: today) else {
            return [today]
        }
        let lower = min(earliest, selected)
        let upper = max(latest, selected)
        var months: [Date] = []
        var cursor = lower
        while cursor <= upper {
            months.append(cursor)
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
        }
        return months
    }

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        LucideIcon(type: .chevronLeft, size: 14, strokeWidth: 2, color: .textPrimary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CalendarNavButtonStyle())

                    Spacer()

                    MonthTitleButton(title: monthTitle) {
                        let today = Date()
                        selectedDate = today
                        showMonth(Self.monthStart(for: today, calendar: calendar))
                        onDaySelected?()
                    }

                    Spacer()

                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        LucideIcon(type: .chevronRight, size: 14, strokeWidth: 2, color: .textPrimary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CalendarNavButtonStyle())
                }

                HStack(spacing: 2) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol)
                            .font(.hostGrotesk(14, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 22)
                    }
                }
                .transaction { $0.animation = nil }
            }
            .contentShape(Rectangle())
            .modifier(HeaderDismissGestureModifier(
                isEnabled: onDismissDragChanged != nil,
                onChanged: onDismissDragChanged,
                onEnded: onDismissDragEnded
            ))

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pagingMonths, id: \.self) { month in
                        dayGrid(for: month)
                            .containerRelativeFrame(.horizontal)
                            .id(month)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrolledMonth, anchor: .leading)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .contentMargins(.horizontal, 0, for: .scrollContent)
            .frame(height: 204)
        }
        .geometryGroup()
        .padding(showsContainer ? 12 : 0)
        .background {
            if showsContainer {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.elevatedSurface)
                    .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
            }
        }
        .contentShape(Rectangle())
        .onAppear {
            let month = Self.monthStart(for: selectedDate, calendar: calendar)
            if !calendar.isDate(month, equalTo: displayedMonth, toGranularity: .month) || scrolledMonth == nil {
                showMonth(month)
            }
            rebuildCalorieIndex()
        }
        .onChange(of: entriesRevision) { _, _ in
            rebuildCalorieIndex()
        }
        .onChange(of: scrolledMonth) { _, newValue in
            guard let newValue else { return }
            guard !calendar.isDate(newValue, equalTo: displayedMonth, toGranularity: .month) else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayedMonth = newValue
            }
        }
        .onChange(of: selectedDate) { _, newValue in
            let month = Self.monthStart(for: newValue, calendar: calendar)
            guard !calendar.isDate(month, equalTo: displayedMonth, toGranularity: .month) else { return }
            showMonth(month)
        }
    }

    private func shiftMonth(by value: Int) {
        guard let target = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        showMonth(Self.monthStart(for: target, calendar: calendar), animated: true)
    }

    private func showMonth(_ month: Date, animated: Bool = false) {
        let update = {
            scrolledMonth = month
            displayedMonth = month
        }
        if animated {
            withAnimation(.smooth(duration: 0.28), update)
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction, update)
        }
    }
}

private struct HeaderDismissGestureModifier: ViewModifier {
    let isEnabled: Bool
    let onChanged: ((DragGesture.Value) -> Void)?
    let onEnded: ((DragGesture.Value) -> Void)?

    func body(content: Content) -> some View {
        if isEnabled {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { onChanged?($0) }
                    .onEnded { onEnded?($0) }
            )
        } else {
            content
        }
    }
}

private struct CalendarDay: Identifiable {
    let id: String
    let date: Date?
}

// MARK: - Calendar Day Cell Content

private struct CalendarDayCellContent: View {
    let date: Date
    let isSelected: Bool
    let isToday: Bool
    let calories: Int
    let goal: Int

    @State private var isHovered = false

    private var progress: Double {
        guard goal > 0 else { return 0 }
        return min(Double(calories) / Double(goal), 1.0)
    }

    private var hasActivity: Bool {
        calories > 0
    }

    private var cellBackground: some ShapeStyle {
        if isSelected { return AnyShapeStyle(Color.scarlet) }
        if isHovered { return AnyShapeStyle(.thinMaterial) }
        return AnyShapeStyle(Color.clear)
    }

    var body: some View {
        let dayNumber = Calendar.current.component(.day, from: date)
        let isFuture = date > Date()
        let isUnderGoal = hasActivity && !isFuture && calories >= 1500 && calories <= goal
        let showDot = !isUnderGoal && ((hasActivity && !isFuture) || isToday)

        VStack(spacing: 1) {
            if isUnderGoal {
                ZStack {
                    Circle()
                        .fill(Color.ringGood)
                        .frame(width: 18, height: 18)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white)
                }
            } else {
                Text("\(dayNumber)")
                    .font(.hostGrotesk(14, weight: isSelected ? .semibold : isToday ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.white : isFuture ? Color.textPrimary.opacity(0.25) : Color.textPrimary)
            }

            Circle()
                .fill(showDot ? dotColor(isFuture: isFuture) : .clear)
                .frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(cellBackground)
                .overlay {
                    if isHovered && !isSelected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                    }
                }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private func dotColor(isFuture: Bool) -> Color {
        if isSelected {
            return .white
        }
        if isToday && !hasActivity {
            return Color.textPrimary.opacity(0.3)
        }
        if hasActivity && !isFuture {
            if calories > goal { return .ringOver }
            if progress > 0.75 { return .ringWarning }
            return .ringGood
        }
        return .clear
    }
}

// MARK: - Month Title Button

private struct MonthTitleButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.hostGrotesk(15, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color.clear))
                        .overlay {
                            if isHovered {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                            }
                        }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Calendar Button Styles

struct CalendarNavButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? .secondary : Color.textPrimary)
            .background {
                if configuration.isPressed || isHovered {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.regularMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                        }
                }
            }
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

// MARK: - Add Food Sheet

struct AddFoodSheet: View {
    @Query(sort: \SavedFood.name) private var savedFoods: [SavedFood]
    @Environment(\.modelContext) private var modelContext
    @State private var entryDate: Date
    @Environment(\.dismiss) private var dismiss
    @State private var foodName = ""
    @State private var calorieText = ""
    @State private var saveToMyFoods = false
    @FocusState private var focusedField: Field?

    init(date: Date) {
        self._entryDate = State(initialValue: date)
    }

    enum Field { case name, calories }

    private var isValid: Bool {
        !foodName.trimmingCharacters(in: .whitespaces).isEmpty &&
        (Int(calorieText) ?? 0) > 0
    }

    private var trimmedName: String {
        foodName.trimmingCharacters(in: .whitespaces)
    }

    private var isAlreadySaved: Bool {
        savedFoods.contains { $0.name.lowercased() == trimmedName.lowercased() }
    }

    private func addEntry(name: String, calories: Int) {
        let now = Date()
        let calendar = Calendar.current
        let timeComponents = calendar.dateComponents([.hour, .minute, .second], from: now)
        let finalDate = calendar.date(bySettingHour: timeComponents.hour ?? 0,
                                      minute: timeComponents.minute ?? 0,
                                      second: timeComponents.second ?? 0,
                                      of: entryDate) ?? entryDate
        modelContext.insert(FoodEntry(
            name: name,
            calories: calories,
            date: finalDate
        ))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Quick Add section
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quick Add")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        QuickAddCoffeeCard { name, calories in
                            addEntry(name: name, calories: calories)
                            dismiss()
                        }
                    }

                    // My Foods section
                    if !savedFoods.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("My Foods")
                                .font(.hostGrotesk(15, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                ForEach(savedFoods) { food in
                                    HStack {
                                        Button {
                                            foodName = food.name
                                            calorieText = "\(food.calories)"
                                        } label: {
                                            HStack {
                                                Text(food.name)
                                                    .foregroundStyle(Color.textPrimary)
                                                Spacer()
                                                Text("\(food.calories) cal")
                                                    .foregroundStyle(.secondary)
                                                    .monospacedDigit()
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            withAnimation {
                                                modelContext.delete(food)
                                            }
                                        } label: {
                                            LucideIcon(type: .x, size: 14, strokeWidth: 1.5, color: .secondary.opacity(0.5))
                                                .frame(width: 24, height: 24)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)

                                    if food.id != savedFoods.last?.id {
                                        Divider().padding(.leading, 12)
                                    }
                                }
                            }
                            .glassInset(cornerRadius: 14)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Custom")
                                .font(.hostGrotesk(15, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            DatePicker("", selection: $entryDate, displayedComponents: .date)
                                .datePickerStyle(.compact)
                                .labelsHidden()
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                TextField("Food name", text: $foodName)
                                    .focused($focusedField, equals: .name)
                                    .textFieldStyle(.plain)
                                    .submitLabel(.next)
                                    .onSubmit { focusedField = .calories }

                                Divider().frame(height: 20)
                                    .padding(.horizontal, 10)

                                TextField("Cal", text: $calorieText)
                                    .focused($focusedField, equals: .calories)
                                    .textFieldStyle(.plain)
                                    .frame(width: 60)
                                    #if os(iOS)
                                    .keyboardType(.numberPad)
                                    #endif
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)

                            Divider().padding(.leading, 12)

                            HStack {
                                Text("Save to My Foods")
                                    .foregroundStyle(isAlreadySaved ? Color.textPrimary.opacity(0.3) : Color.textPrimary)
                                Spacer()
                                Toggle("", isOn: $saveToMyFoods)
                                    .labelsHidden()
                                    .disabled(isAlreadySaved)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                        }
                        .glassInset(cornerRadius: 14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Add Food")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let calories = Int(calorieText), calories > 0 else { return }
                        addEntry(name: trimmedName, calories: calories)
                        if saveToMyFoods {
                            let alreadyExists = savedFoods.contains { $0.name.lowercased() == trimmedName.lowercased() }
                            if !alreadyExists {
                                modelContext.insert(SavedFood(name: trimmedName, calories: calories))
                            }
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(isValid ? Color.scarlet : Color.primary.opacity(0.2))
                    .disabled(!isValid)
                }
            }
        }
        .themedSheet()
        .presentationDetents([.large])
    }
}

// MARK: - Quick Add Coffee Card

struct QuickAddCoffeeCard: View {
    @AppStorage(CoffeeQuickAdd.milkDefaultsKey) private var milkEnabled = true
    @AppStorage(CoffeeQuickAdd.sugarDefaultsKey) private var sugarEnabled = false
    let onAdd: (String, Int) -> Void

    private var totalCalories: Int {
        CoffeeQuickAdd.calories(milk: milkEnabled, sugar: sugarEnabled)
    }

    private var coffeeName: String {
        CoffeeQuickAdd.name(milk: milkEnabled, sugar: sugarEnabled)
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                LucideIcon(type: .coffee, size: 16, color: .white)
                    .frame(width: 38, height: 38)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 10))
                    .help("Coffee")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        milkEnabled.toggle()
                    }
                } label: {
                    LucideIcon(type: .glass, size: 16,
                               color: milkEnabled ? .white : .secondary)
                        .frame(width: 38, height: 38)
                        .background(
                            milkEnabled ? AnyShapeStyle(Color.scarlet) : AnyShapeStyle(.regularMaterial),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay {
                            if !milkEnabled {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Milk")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        sugarEnabled.toggle()
                    }
                } label: {
                    LucideIcon(type: .droplet, size: 16,
                               color: sugarEnabled ? .white : .secondary)
                        .frame(width: 38, height: 38)
                        .background(
                            sugarEnabled ? AnyShapeStyle(Color.scarlet) : AnyShapeStyle(.regularMaterial),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay {
                            if !sugarEnabled {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Sugar")
            }

            Spacer()

            Text("\(totalCalories) cal")
                .font(.hostGrotesk(15))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.easeInOut(duration: 0.2), value: totalCalories)

            Button {
                onAdd(coffeeName, totalCalories)
            } label: {
                LucideIcon(type: .plus, size: 14, strokeWidth: 2.5, color: .white)
                    .frame(width: 38, height: 38)
                    .background(Color.scarlet, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .glassInset(cornerRadius: 14)
    }
}

// MARK: - Edit Food Sheet

struct EditFoodSheet: View {
    let entry: FoodEntry
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var foodName: String
    @State private var calorieText: String
    @State private var entryDate: Date

    init(entry: FoodEntry) {
        self.entry = entry
        self._foodName = State(initialValue: entry.name)
        self._calorieText = State(initialValue: "\(entry.calories)")
        self._entryDate = State(initialValue: entry.date)
    }

    private var isValid: Bool {
        !foodName.trimmingCharacters(in: .whitespaces).isEmpty &&
        (Int(calorieText) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Food")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            TextField("Food name", text: $foodName)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)

                            Divider().padding(.leading, 12)

                            TextField("Calories", text: $calorieText)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                        }
                        .glassInset(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Date")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        DatePicker("Date", selection: $entryDate, displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .glassInset(cornerRadius: 14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .navigationTitle("Edit Food")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let calories = Int(calorieText), calories > 0 else { return }
                        entry.name = foodName.trimmingCharacters(in: .whitespaces)
                        entry.calories = calories
                        entry.date = entryDate
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(isValid ? Color.scarlet : Color.primary.opacity(0.2))
                    .disabled(!isValid)
                }
            }
        }
        .themedSheet()
        .presentationDetents([.medium])
    }
}

// MARK: - Goal Sheet

struct GoalSheet: View {
    /// When true, used as a pushed Settings destination (no outer dismiss chrome / sheet chrome).
    var embedded: Bool = false

    @Query(sort: \FoodEntry.date) private var allEntries: [FoodEntry]
    @Query private var settings: [UserSettings]
    @Query(sort: \WeightEntry.date) private var weightEntries: [WeightEntry]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var maintenanceText = ""
    @State private var weightText = ""
    @State private var goalWeightText = ""
    @State private var selectedLossRate: Double = 1.0

    private static let lossRates: [(label: String, value: Double)] = [
        ("−0.5", 0.5),
        ("−1 lb", 1.0),
        ("−1.5", 1.5),
        ("−2 lb", 2.0)
    ]

    private var currentSettings: UserSettings? { settings.first }

    private var maintenanceCals: Int {
        Int(maintenanceText) ?? 2400
    }

    private var computedGoal: Int {
        max(maintenanceCals - Int(selectedLossRate * 500), 1000)
    }

    private var dailyGoal: Int {
        currentSettings?.dailyGoal ?? 1900
    }

    private var weeklyLossRate: Double {
        currentSettings?.weeklyLossRate ?? 1.0
    }

    private var currentWeight: Double {
        currentSettings?.currentWeight ?? 0
    }

    private var goalWeight: Double {
        currentSettings?.goalWeight ?? 0
    }

    private var last7Days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.reversed()
    }

    private func totalCalories(for date: Date) -> Int {
        allEntries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.calories }
    }

    private var weeklyAverage: Int {
        let total = last7Days.reduce(0) { $0 + totalCalories(for: $1) }
        return total / max(last7Days.count, 1)
    }

    private var daysOnTrack: Int {
        last7Days.filter {
            let cals = totalCalories(for: $0)
            return cals > 0 && cals <= dailyGoal
        }.count
    }

    private var dailyDeficit: Int {
        Int(weeklyLossRate * 500)
    }

    private var projectedWeeklyLoss: Double {
        let tdee = dailyGoal + dailyDeficit
        let balance = last7Days.reduce(0) { total, day in
            let cals = totalCalories(for: day)
            guard cals > 0 else { return total }
            return total + (cals - tdee)
        }
        return Double(balance) / 3500.0
    }

    private var hasWeightData: Bool {
        currentWeight > 0
    }

    var body: some View {
        Group {
            if embedded {
                goalForm
                    .navigationTitle("Calories & weight")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                saveSettings()
                                dismiss()
                            }
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.scarlet)
                        }
                    }
                    .onAppear(perform: loadFields)
            } else {
                NavigationStack {
                    goalForm
                        .navigationTitle("Goals")
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { dismiss() }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Save") {
                                    saveSettings()
                                    dismiss()
                                }
                                .fontWeight(.semibold)
                                .foregroundStyle(Color.scarlet)
                            }
                        }
                        .onAppear(perform: loadFields)
                }
                .themedSheet()
                .presentationDetents([.large])
            }
        }
    }

    private var goalForm: some View {
        ScrollView {
            VStack(spacing: 20) {
                goalSummary

                HStack {
                    Text("Daily calories (TDEE)")
                    Spacer()
                    TextField("cal", text: $maintenanceText)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .glassInset(cornerRadius: 14)

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 10) {
                        Text("Weekly goal")
                            .layoutPriority(1)
                        Picker("Weekly goal", selection: $selectedLossRate) {
                            ForEach(Self.lossRates, id: \.value) { rate in
                                Text(rate.label).tag(rate.value)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .glassInset(cornerRadius: 14)

                    HStack(spacing: 4) {
                        Text("Daily goal")
                            .foregroundStyle(.secondary)
                        Text("\(computedGoal)")
                            .foregroundStyle(Color.textPrimary)
                            .contentTransition(.numericText())
                        Text("cal")
                            .foregroundStyle(.secondary)
                    }
                    .font(.hostGrotesk(12))
                    .monospacedDigit()
                    .animation(.easeInOut(duration: 0.15), value: computedGoal)
                    .padding(.trailing, 4)
                }

                VStack(spacing: 0) {
                    HStack {
                        Text("Current weight")
                        Spacer()
                        TextField("lbs", text: $weightText)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)

                    HStack {
                        Text("Goal weight")
                        Spacer()
                        TextField("lbs", text: $goalWeightText)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                }
                .glassInset(cornerRadius: 14)

                if let latest = weightEntries.last {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last weigh-in: \(String(format: "%.1f", latest.weight)) lbs")
                            .foregroundStyle(.secondary)
                        Text(latest.date, format: .dateTime.month(.abbreviated).day())
                            .font(.hostGrotesk(12))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .glassCard(cornerRadius: 14, shadow: false)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
    }

    private func loadFields() {
        let s = currentSettings
        maintenanceText = "\(s?.maintenanceCalories ?? 2400)"
        selectedLossRate = s?.weeklyLossRate ?? 1.0
        if let w = s?.currentWeight, w > 0 {
            weightText = String(format: "%.1f", w)
        }
        if let g = s?.goalWeight, g > 0 {
            goalWeightText = String(format: "%.1f", g)
        }
    }

    private var goalSummary: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                StatCard(value: "\(weeklyAverage)", label: "avg/day")
                StatCard(value: "\(daysOnTrack)/7", label: "on track")
                if hasWeightData {
                    StatCard(
                        value: String(format: "%.1f", currentWeight),
                        label: "lbs"
                    )
                } else {
                    StatCard(value: "\(dailyDeficit)", label: "deficit")
                }
            }

            if hasWeightData {
                weightProgressCard
            }
        }
    }

    private var weightProgressCard: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Weekly Progress")
                    .font(.hostGrotesk(13, weight: .semibold))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    let projectedSign = projectedWeeklyLoss >= 0 ? "+" : ""
                    Text("\(projectedSign)\(String(format: "%.1f", projectedWeeklyLoss)) lb")
                        .font(.hostGrotesk(15, weight: .bold))
                        .foregroundStyle(Color.textPrimary)
                    Text("projected")
                        .font(.hostGrotesk(10))
                        .foregroundStyle(.secondary)
                }
            }

            if goalWeight > 0 {
                let toGoal = currentWeight - goalWeight
                GeometryReader { geo in
                    let totalRange = max(toGoal, 1.0)
                    let lost: Double = {
                        guard let first = weightEntries.first, let last = weightEntries.last else { return 0 }
                        return max(first.weight - last.weight, 0)
                    }()
                    let progressRatio = min(lost / totalRange, 1.0)

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(.regularMaterial)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.ringGood)
                            .frame(width: max(0, geo.size.width * progressRatio))
                    }
                }
                .frame(height: 8)
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 16, shadow: false)
    }

    private func saveSettings() {
        let maintenance = Int(maintenanceText) ?? 2400
        let weight = Double(weightText) ?? 0
        let goalWeight = Double(goalWeightText) ?? 0
        let goal = max(maintenance - Int(selectedLossRate * 500), 1000)

        if let existing = currentSettings {
            existing.maintenanceCalories = maintenance > 0 ? maintenance : existing.maintenanceCalories
            existing.dailyGoal = goal
            existing.weeklyLossRate = selectedLossRate
            if weight > 0 { existing.currentWeight = weight }
            if goalWeight > 0 { existing.goalWeight = goalWeight }
        } else {
            modelContext.insert(UserSettings(
                maintenanceCalories: maintenance > 0 ? maintenance : 2400,
                weeklyLossRate: selectedLossRate,
                currentWeight: weight,
                goalWeight: goalWeight
            ))
        }

        if weight > 0 {
            let cal = Calendar.current
            let today = Date()
            let alreadyLogged = weightEntries.contains { cal.isDate($0.date, inSameDayAs: today) }
            if !alreadyLogged {
                modelContext.insert(WeightEntry(weight: weight, date: today))
            } else if let todayEntry = weightEntries.last(where: { cal.isDate($0.date, inSameDayAs: today) }) {
                todayEntry.weight = weight
            }
        }
    }
}

// MARK: - Weekly Bar Chart

struct WeeklyBarChartView: View {
    let days: [Date]
    let allEntries: [FoodEntry]
    let dailyGoal: Int
    var textSize: CGFloat? = nil

    private var weekdaySize: CGFloat { textSize ?? 11 }
    private var valueSize: CGFloat { textSize ?? 10 }
    private var emptySize: CGFloat { textSize ?? 11 }
    private var labelWidth: CGFloat { textSize == nil ? 14 : 16 }
    private var valueWidth: CGFloat { textSize == nil ? 40 : 56 }

    private func totalCalories(for date: Date) -> Int {
        allEntries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.calories }
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach(days, id: \.timeIntervalSince1970) { day in
                let cals = totalCalories(for: day)
                let progress = dailyGoal > 0 ? min(Double(cals) / Double(dailyGoal), 1.2) : 0
                let surplus = cals - dailyGoal
                let barColor: Color = {
                    if cals > dailyGoal { return .ringOver }
                    if cals == 0 { return .primary.opacity(0.08) }
                    if Double(cals) / Double(max(dailyGoal, 1)) > 0.85 { return .ringWarning }
                    return .ringGood
                }()
                let isToday = Calendar.current.isDateInToday(day)

                HStack(spacing: 8) {
                    Text(day, format: .dateTime.weekday(.narrow))
                        .font(.hostGrotesk(weekdaySize, weight: isToday ? .bold : .medium))
                        .foregroundStyle(isToday ? Color.textPrimary : .secondary)
                        .frame(width: labelWidth, alignment: .center)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.10))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(barColor)
                                .frame(width: max(0, geo.size.width * min(progress, 1.0)))
                        }
                    }
                    .frame(height: 18)

                    if cals > 0 {
                        Text(surplus >= 0 ? "+\(surplus)" : "\(surplus)")
                            .font(.hostGrotesk(valueSize))
                            .foregroundStyle(surplus > 0 ? Color.ringOver : Color.ringGood)
                            .monospacedDigit()
                            .frame(width: valueWidth, alignment: .trailing)
                    } else {
                        Text("–")
                            .font(.hostGrotesk(emptySize))
                            .foregroundStyle(.secondary)
                            .frame(width: valueWidth, alignment: .trailing)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

private struct StatCard: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.hostGrotesk(22, weight: .bold))
                .foregroundStyle(Color.textPrimary)
            Text(label)
                .font(.hostGrotesk(11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 16, shadow: false)
    }
}

// MARK: - Weekly Summary

struct WeeklySummaryView: View {
    let days: [Date]
    let allEntries: [FoodEntry]
    let dailyGoal: Int
    @Binding var selectedDate: Date

    private func totalCalories(for date: Date) -> Int {
        allEntries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.calories }
    }

    private var weeklyTotal: Int {
        days.reduce(0) { $0 + totalCalories(for: $1) }
    }

    private var weeklyAverage: Int {
        weeklyTotal / max(days.count, 1)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Last 7 Days")
                    .font(.hostGrotesk(15, weight: .semibold))
                Spacer()
                Text("Avg \(weeklyAverage) cal/day")
                    .font(.hostGrotesk(12))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 4) {
                ForEach(days, id: \.timeIntervalSince1970) { day in
                    let total = totalCalories(for: day)
                    let progress = dailyGoal > 0
                        ? min(Double(total) / Double(dailyGoal), 1.0)
                        : 0
                    let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)

                    WeekDayButton(
                        day: day,
                        total: total,
                        progress: progress,
                        isSelected: isSelected,
                        dailyGoal: dailyGoal
                    ) {
                        selectedDate = day
                    }
                }
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 16)
    }
}

// MARK: - Week Day Button

private struct WeekDayButton: View {
    let day: Date
    let total: Int
    let progress: Double
    let isSelected: Bool
    let dailyGoal: Int
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 4.5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        total > dailyGoal ? Color.ringOver : total > 0 ? Color.ringGood : Color.clear,
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                Text(day, format: .dateTime.weekday(.narrow))
                    .font(.hostGrotesk(9, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.textPrimary : .secondary)
            }
            .frame(width: 28, height: 28)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background {
                if isSelected || isHovered {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.regularMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5)
                        }
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Speech Recognizer

@Observable
final class SpeechRecognizer {
    var transcript = ""
    var isRecording = false
    var didFinishListening = false

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var tapInstalled = false

    func reset() {
        stop()
        transcript = ""
        didFinishListening = false
    }

    func start() {
        guard !isRecording, let recognizer = speechRecognizer, recognizer.isAvailable else { return }

        didFinishListening = false
        recognitionTask?.cancel()
        recognitionTask = nil

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            return
        }
        #endif

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        if #available(iOS 13, macOS 10.15, *) {
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        }
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        if tapInstalled {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }
        tapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
            recognitionRequest = nil
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let result {
                    self.transcript = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.endAudioCapture()
                        self.didFinishListening = true
                        self.recognitionTask = nil
                    }
                } else if error != nil {
                    self.endAudioCapture()
                    self.didFinishListening = true
                    self.recognitionTask = nil
                }
            }
        }

        isRecording = true
    }

    /// Stops the mic but keeps the recognition task alive so the final transcript is preserved.
    func finishListening() {
        endAudioCapture()
        didFinishListening = true
    }

    func stop() {
        endAudioCapture()
        recognitionTask?.cancel()
        recognitionTask = nil
        didFinishListening = false
    }

    private func endAudioCapture() {
        guard isRecording || tapInstalled else { return }
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        isRecording = false
    }
}

// MARK: - Voice Entry Parsing

private let voiceSmallNumbers: [String: Int] = [
    "zero": 0, "oh": 0, "o": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
    "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
    "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
    "eighteen": 18, "nineteen": 19
]

private let voiceTens: [String: Int] = [
    "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
    "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90
]

private let voiceNumberTokens: Set<String> = {
    var tokens = Set(voiceSmallNumbers.keys)
    tokens.formUnion(voiceTens.keys)
    tokens.formUnion(["hundred", "thousand", "and", "a"])
    return tokens
}()

private func parseVoiceEntry(_ text: String) -> (name: String, calories: Int)? {
    var work = normalizeVoiceText(text)
    guard !work.isEmpty else { return nil }

    work = stripCalorieWords(from: work)
    work = collapseWhitespace(work)
    guard !work.isEmpty else { return nil }

    if let groups = firstCaptureGroups(
        pattern: #"(?:subtract|minus|remove|less)\s+(\d+)\s+from\s+(.+)"#,
        in: work
    ), let delta = Int(groups[0]), let base = parseCaloriesFromFragment(groups[1]) {
        let calories = base.calories - delta
        guard calories > 0 else { return nil }
        return (resolvedFoodName(base.name), calories)
    }

    if let groups = firstCaptureGroups(
        pattern: #"(?:add|plus|more)\s+(\d+)\s+to\s+(.+)"#,
        in: work
    ), let delta = Int(groups[0]), let base = parseCaloriesFromFragment(groups[1]) {
        return (resolvedFoodName(base.name), base.calories + delta)
    }

    guard let fragment = parseCaloriesFromFragment(work), fragment.calories > 0 else { return nil }
    return (resolvedFoodName(fragment.name), fragment.calories)
}

private struct VoiceCalorieFragment {
    let name: String
    let calories: Int
}

private func parseCaloriesFromFragment(_ text: String) -> VoiceCalorieFragment? {
    let work = collapseWhitespace(text)
    guard !work.isEmpty else { return nil }

    if let arithmetic = extractArithmeticCalories(from: work) {
        let name = extractRemainingFoodName(from: arithmetic.remainder)
        return VoiceCalorieFragment(name: name, calories: arithmetic.total)
    }

    if let (rawName, calories) = extractNameAndCalories(from: work) {
        return VoiceCalorieFragment(name: rawName, calories: calories)
    }

    let numbers = allIntegers(in: work)
    if numbers.count == 1 {
        let name = extractRemainingFoodName(from: work)
        return VoiceCalorieFragment(name: name, calories: numbers[0])
    }

    return nil
}

private func normalizeVoiceText(_ text: String) -> String {
    var s = text.lowercased()
    s = s.replacingOccurrences(of: ",", with: "")
    s = s.replacingOccurrences(of: #"\s*\+\s*"#, with: " plus ", options: .regularExpression)
    s = s.replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
    s = collapseWhitespace(s)
    s = convertSpokenNumbersToDigits(in: s)
    return collapseWhitespace(s)
}

private func convertSpokenNumbersToDigits(in text: String) -> String {
    let tokens = text.split(separator: " ").map(String.init)
    guard !tokens.isEmpty else { return text }

    var result: [String] = []
    var index = 0
    while index < tokens.count {
        if tokens[index] == "a", index + 1 < tokens.count, voiceNumberTokens.contains(tokens[index + 1]) {
            index += 1
            continue
        }
        if let (value, consumed) = readSpokenNumberPhrase(tokens: tokens, start: index) {
            result.append(String(value))
            index += consumed
        } else {
            result.append(tokens[index])
            index += 1
        }
    }
    return result.joined(separator: " ")
}

private func readSpokenNumberPhrase(tokens: [String], start: Int) -> (value: Int, consumed: Int)? {
    guard start < tokens.count, voiceNumberTokens.contains(tokens[start]) || tokens[start] == "and" else {
        return nil
    }

    var phrase: [String] = []
    var index = start
    while index < tokens.count {
        let token = tokens[index]
        if token == "and" {
            let prevIsNumber = index > start && voiceNumberTokens.contains(tokens[index - 1])
            let nextIsNumber = index + 1 < tokens.count && voiceNumberTokens.contains(tokens[index + 1])
            if prevIsNumber && nextIsNumber {
                index += 1
                continue
            }
            break
        }
        if token == "a" {
            index += 1
            continue
        }
        guard voiceNumberTokens.contains(token) else { break }
        phrase.append(token)
        index += 1
    }

    guard let value = parseEnglishNumberWords(phrase), index > start else { return nil }

    // Avoid turning "one banana" into "1 banana" — only lone 10+ or tens/hundred phrases.
    if phrase.count == 1, value < 10,
       voiceTens[phrase[0]] == nil,
       phrase[0] != "hundred", phrase[0] != "thousand" {
        return nil
    }

    return (value, index - start)
}

private func parseEnglishNumberWords(_ words: [String]) -> Int? {
    guard !words.isEmpty else { return nil }

    var total = 0
    var current = 0
    var found = false

    for word in words {
        if word == "and" || word == "a" { continue }
        if let value = voiceSmallNumbers[word] {
            current += value
            found = true
        } else if let value = voiceTens[word] {
            current += value
            found = true
        } else if word == "hundred" {
            current = max(1, current) * 100
            found = true
        } else if word == "thousand" {
            total += max(1, current) * 1000
            current = 0
            found = true
        } else {
            return nil
        }
    }

    guard found else { return nil }
    return total + current
}

private func extractArithmeticCalories(from text: String) -> (total: Int, remainder: String)? {
    if let groups = firstCaptureGroups(
        pattern: #"^(.*?)(\d+)\s*(?:plus|add|more)\s*(\d+)\s*(.*)$"#,
        in: text
    ), let left = Int(groups[1]), let right = Int(groups[2]) {
        let remainder = collapseWhitespace("\(groups[0]) \(groups[3])")
        return (left + right, remainder)
    }

    if let groups = firstCaptureGroups(
        pattern: #"^(.*?)(\d+)\s*(?:minus|subtract|less)\s*(\d+)\s*(.*)$"#,
        in: text
    ), let left = Int(groups[1]), let right = Int(groups[2]) {
        let total = left - right
        guard total > 0 else { return nil }
        let remainder = collapseWhitespace("\(groups[0]) \(groups[3])")
        return (total, remainder)
    }

    return nil
}

private func stripCalorieWords(from text: String) -> String {
    text.replacingOccurrences(
        of: #"\b(?:kcal|calories|calorie|cals|cal)\b"#,
        with: " ",
        options: .regularExpression
    )
}

private func extractNameAndCalories(from text: String) -> (String, Int)? {
    let trimmed = collapseWhitespace(text)
    guard !trimmed.isEmpty else { return nil }

    let numbers = allIntegers(in: trimmed)
    guard numbers.count == 1, let calories = numbers.first, calories > 0 else { return nil }

    let name = extractRemainingFoodName(from: trimmed)
    return (name, calories)
}

private func extractRemainingFoodName(from text: String) -> String {
    var cleaned = text
    cleaned = cleaned.replacingOccurrences(of: #"\d+"#, with: " ", options: .regularExpression)
    cleaned = stripCalorieWords(from: cleaned)
    cleaned = cleaned.replacingOccurrences(
        of: #"\b(?:plus|add|more|minus|subtract|less|remove|from|to|and)\b"#,
        with: " ",
        options: .regularExpression
    )
    return cleanFoodName(cleaned)
}

private func allIntegers(in text: String) -> [Int] {
    guard let regex = try? NSRegularExpression(pattern: #"\d+"#) else { return [] }
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        guard let r = Range(match.range, in: text) else { return nil }
        return Int(text[r])
    }
}

private func cleanFoodName(_ name: String) -> String {
    var cleaned = collapseWhitespace(name)
    cleaned = cleaned.replacingOccurrences(
        of: #"\b(?:add|plus|more|subtract|minus|remove|less|from|to|and)\b"#,
        with: " ",
        options: .regularExpression
    )
    return collapseWhitespace(cleaned)
}

private func resolvedFoodName(_ name: String) -> String {
    let trimmed = cleanFoodName(name)
    guard !trimmed.isEmpty else { return "Food" }
    return titleCaseFoodName(trimmed)
}

private func titleCaseFoodName(_ name: String) -> String {
    let trimmed = cleanFoodName(name)
    guard let first = trimmed.first else { return trimmed }
    return String(first).uppercased() + trimmed.dropFirst()
}

private func collapseWhitespace(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
}

private func firstCaptureGroups(pattern: String, in text: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
          match.numberOfRanges > 1 else { return nil }

    var groups: [String] = []
    for index in 1..<match.numberOfRanges {
        guard let range = Range(match.range(at: index), in: text) else { return nil }
        groups.append(String(text[range]))
    }
    return groups
}

// MARK: - Voice Entry Overlay

struct VoiceEntryOverlay: View {
    @State private var recognizer = SpeechRecognizer()
    @Environment(\.modelContext) private var modelContext
    let date: Date
    let onDismiss: () -> Void
    @State private var isPulsing = false
    @State private var lockedEntry: (name: String, calories: Int)?

    private var liveParsed: (name: String, calories: Int)? {
        parseVoiceEntry(recognizer.transcript)
    }

    private var displayEntry: (name: String, calories: Int)? {
        lockedEntry ?? liveParsed
    }

    private var isReviewing: Bool {
        recognizer.didFinishListening
    }

    var body: some View {
        ZStack {
            GlassBackgroundView()

            VStack(spacing: 28) {
                HStack {
                    Spacer()
                    Button {
                        recognizer.stop()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.textPrimary.opacity(0.55))
                            .glassCircleButton(size: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 20) {
                    if recognizer.isRecording {
                        ZStack {
                            Circle()
                                .fill(.thinMaterial)
                                .frame(width: isPulsing ? 96 : 76, height: isPulsing ? 96 : 76)
                                .overlay(Circle().strokeBorder(Color.scarlet.opacity(0.25), lineWidth: 1))
                                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isPulsing)
                            Circle()
                                .fill(Color.scarlet.opacity(0.14))
                                .frame(width: 56, height: 56)
                            Image(systemName: "mic.fill")
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(Color.scarlet)
                        }
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.hostGrotesk(15))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    if !recognizer.transcript.isEmpty {
                        Text("“\(recognizer.transcript)”")
                            .font(.hostGrotesk(22, weight: .medium))
                            .foregroundStyle(Color.textPrimary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                    }

                    if let entry = displayEntry {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.name)
                                    .font(.hostGrotesk(17, weight: .medium))
                                Text("\(entry.calories) calories")
                                    .font(.hostGrotesk(13))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.ringGood)
                                .font(.system(size: 22))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background {
                            GlassInsetBackground(cornerRadius: 12)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Color.ringGood.opacity(0.28), lineWidth: 1)
                                }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .frame(maxWidth: 520)

                Spacer()

                if isReviewing {
                    HStack(spacing: 12) {
                        Button {
                            lockedEntry = nil
                            recognizer.reset()
                            beginListening()
                        } label: {
                            Text("Repeat")
                                .font(.hostGrotesk(16, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .glassInset(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)

                        Button {
                            if let entry = displayEntry { saveEntry(entry) }
                            recognizer.stop()
                            onDismiss()
                        } label: {
                            Text("Submit")
                                .font(.hostGrotesk(16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(displayEntry != nil ? Color.scarlet : Color.primary.opacity(0.2))
                                        .overlay {
                                            if displayEntry != nil {
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5)
                                            }
                                        }
                                }
                        }
                        .buttonStyle(.plain)
                        .disabled(displayEntry == nil)
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 36)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if recognizer.isRecording {
                    Button("Done speaking") {
                        recognizer.finishListening()
                    }
                    .font(.hostGrotesk(14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.glassStroke(opacity: 0.35), lineWidth: 0.5))
                    .padding(.bottom, 36)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: recognizer.transcript)
        .animation(.easeInOut(duration: 0.2), value: isReviewing)
        .onAppear {
            beginListening()
        }
        .onDisappear { recognizer.stop() }
        .onChange(of: recognizer.isRecording) { _, recording in
            withAnimation { isPulsing = recording }
        }
        .onChange(of: recognizer.transcript) { _, transcript in
            if let entry = parseVoiceEntry(transcript) {
                lockedEntry = entry
            }
        }
        .onChange(of: recognizer.didFinishListening) { _, finished in
            if finished, lockedEntry == nil, let entry = parseVoiceEntry(recognizer.transcript) {
                lockedEntry = entry
            }
        }
    }

    private var statusMessage: String? {
        if displayEntry != nil {
            return isReviewing ? "Ready to log" : nil
        }
        if isReviewing {
            return "Tap Repeat to say it again"
        }
        return "Say a food and calories — order doesn't matter"
    }

    private func saveEntry(_ entry: (name: String, calories: Int)) {
        let now = Date()
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute, .second], from: now)
        let finalDate = cal.date(bySettingHour: comps.hour ?? 0,
                                 minute: comps.minute ?? 0,
                                 second: comps.second ?? 0,
                                 of: date) ?? date
        modelContext.insert(FoodEntry(name: entry.name, calories: entry.calories, date: finalDate))
    }

    private func beginListening() {
        Task {
            let speechStatus = await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
            }
            guard speechStatus == .authorized else {
                await MainActor.run { onDismiss() }
                return
            }
            let micGranted = await AVAudioApplication.requestRecordPermission()
            guard micGranted else {
                await MainActor.run { onDismiss() }
                return
            }
            await MainActor.run { recognizer.start() }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [
            FoodEntry.self, SavedFood.self, UserSettings.self, WeightEntry.self,
            Routine.self, RoutineCheck.self,
            GratitudeSettings.self, GratitudeEntry.self,
            TagalogSettings.self, TagalogAttempt.self, TagalogSkillSignal.self, TagalogProficiency.self
        ], inMemory: true)
}
