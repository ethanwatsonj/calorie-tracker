import SwiftUI
import SwiftData
import WidgetKit
import Speech
import AVFoundation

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
    static let textPrimary = Color(hue: 0, saturation: 0, brightness: 0.15)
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
        Color(white: 0.97)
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
                    .strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5)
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
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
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
            .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5))
    }
}

// MARK: - View Mode

enum ViewMode: String, CaseIterable {
    case daily = "Daily"
    case plan = "Plan"
}

// MARK: - Content View

struct ContentView: View {
    @Query(sort: \FoodEntry.date) private var allEntries: [FoodEntry]
    @Query(sort: \SavedFood.name) private var savedFoods: [SavedFood]
    @Query private var allSettings: [UserSettings]
    @Query(sort: \WeightEntry.date) private var weightEntries: [WeightEntry]
    @Environment(\.modelContext) private var modelContext
    @State private var selectedDate = Date()
    @State private var showingGoalSheet = false
    @State private var showingAddSheet = false
    @State private var showingSpeechSheet = false
    @State private var entryToEdit: FoodEntry?
    @State private var showMealView = false
    @State private var viewMode: ViewMode = .daily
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

    private var weeklyLossRate: Double {
        allSettings.first?.weeklyLossRate ?? 1.0
    }

    private var currentWeight: Double {
        allSettings.first?.currentWeight ?? 0
    }

    private var goalWeight: Double {
        allSettings.first?.goalWeight ?? 0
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
        .sheet(isPresented: $showingGoalSheet) {
            GoalSheet()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddFoodSheet(date: selectedDate)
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
        .onAppear { updateWidgetData() }
        .onChange(of: todayIntakeSignature) { updateWidgetData() }
        .onChange(of: dailyGoal) { updateWidgetData() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { updateWidgetData() }
        }
        .onOpenURL { url in
            if url.scheme == "calorietracker" && url.host == "voice" {
                showingSpeechSheet = true
            }
        }
    }

    private func updateWidgetData() {
        let todayTotal = allEntries
            .filter { Calendar.current.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.calories }
        WidgetDataManager.update(consumed: todayTotal, goal: dailyGoal)
    }

    // MARK: - View Mode Picker (wide layout only)

    private var viewModePicker: some View {
        Picker("View", selection: $viewMode.animation(.easeInOut(duration: 0.2))) {
            ForEach(ViewMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 200)
        .padding(4)
        .glassInset(cornerRadius: 10)
    }

    // MARK: - Compact Layout (iPhone)

    private var compactLayout: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 16) {
                    ZStack {
                        Text(selectedDateLabel)
                            .font(.hostGrotesk(18, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)

                        HStack {
                            Spacer()
                            Button {
                                showingGoalSheet = true
                            } label: {
                                LucideIcon(type: .crosshair, size: 16, color: .textPrimary)
                                    .glassCircleButton(size: 36)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)

                    Group {
                        switch viewMode {
                        case .daily:
                            oneDaySummary
                        case .plan:
                            PlanningGlanceView(
                                days: last7Days,
                                allEntries: allEntries,
                                dailyGoal: dailyGoal,
                                weeklyLossRate: weeklyLossRate,
                                currentWeight: currentWeight,
                                goalWeight: goalWeight,
                                weightEntries: weightEntries
                            )
                            .padding(.horizontal)
                        }
                    }

                    if viewMode == .plan {
                        CalendarGridView(
                            selectedDate: $selectedDate,
                            allEntries: allEntries,
                            dailyGoal: dailyGoal
                        )
                        .padding(.horizontal)
                    }

                    foodListSection
                        .padding(.horizontal)
                        .padding(.bottom, 140)
                }
                .padding(.top, 12)
            }
            .glassBackground()

            bottomTabBar
        }
    }

    private static let tabBarActionSize: CGFloat = 52

    private var bottomTabBar: some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
                .allowsHitTesting(false)

            tabBarNavPill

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
                showingAddSheet = true
            } label: {
                LucideIcon(type: .plus, size: 22, strokeWidth: 2.5, color: .white)
                    .frame(width: Self.tabBarActionSize, height: Self.tabBarActionSize)
                    .background(Color.scarlet, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
                    .shadow(color: Color.scarlet.opacity(0.28), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [
                    Color(white: 0.97).opacity(0),
                    Color(white: 0.97).opacity(0.85),
                    Color(white: 0.97)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 88)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    private var tabBarNavPill: some View {
        HStack(spacing: 0) {
            tabBarItem(for: .plan)
            tabBarItem(for: .daily)
        }
        .padding(4)
        .frame(height: Self.tabBarActionSize)
        .background {
            Capsule(style: .continuous)
                .fill(.regularMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.5), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
        }
    }

    private func tabBarItem(for mode: ViewMode) -> some View {
        let isSelected = viewMode == mode

        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                viewMode = mode
            }
        } label: {
            HStack(spacing: 6) {
                Group {
                    if mode == .daily {
                        MiniCalorieRing(
                            consumed: todayTotal,
                            goal: dailyGoal,
                            size: 18,
                            lineWidth: 2.5,
                            dimmed: !isSelected
                        )
                    } else {
                        Image(systemName: "chart.bar")
                            .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.scarlet : Color.textPrimary.opacity(0.42))
                    }
                }
                .frame(width: 18, height: 18)

                Text(mode.rawValue)
                    .font(.hostGrotesk(13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.scarlet : Color.textPrimary.opacity(0.42))
            }
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(Color.scarlet.opacity(0.10))
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - One Day Summary

    private var oneDaySummary: some View {
        Group {
            if showMealView {
                MealCubesView(entries: todayEntries, goal: dailyGoal)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .transition(.opacity)
            } else {
                GeometryReader { geo in
                    let size = min(geo.size.width * 0.65, geo.size.height, 300)
                    CalorieRingView(consumed: todayTotal, goal: dailyGoal)
                        .frame(width: size, height: size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .transition(.opacity)
            }
        }
        .aspectRatio(1.15, contentMode: .fit)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.25)) {
                showMealView.toggle()
            }
        }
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
                        VStack(spacing: 0) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(selectedDateLabel)
                                        .font(.hostGrotesk(22, weight: .semibold))
                                    Text("\(todayTotal) of \(dailyGoal) cal")
                                        .font(.hostGrotesk(15))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                viewModePicker

                                Button {
                                    showingGoalSheet = true
                                } label: {
                                    LucideIcon(type: .crosshair, size: 14, color: .textPrimary)
                                        .glassCircleButton(size: 30)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(CalendarNavButtonStyle())
                                .help("Set daily goal")
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 10)

                            if viewMode == .daily {
                                Group {
                                    if showMealView {
                                        MealCubesView(entries: todayEntries, goal: dailyGoal)
                                            .padding(.horizontal, 20)
                                            .frame(maxWidth: .infinity)
                                            .transition(.opacity)
                                    } else {
                                        GeometryReader { geo in
                                            let size = min(geo.size.width * 0.55, geo.size.height, 260)
                                            CalorieRingView(consumed: todayTotal, goal: dailyGoal)
                                                .frame(width: size, height: size)
                                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        }
                                        .transition(.opacity)
                                    }
                                }
                                .aspectRatio(1.0, contentMode: .fit)
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        showMealView.toggle()
                                    }
                                }
                            } else {
                                PlanningGlanceView(
                                    days: last7Days,
                                    allEntries: allEntries,
                                    dailyGoal: dailyGoal,
                                    weeklyLossRate: weeklyLossRate,
                                    currentWeight: currentWeight,
                                    goalWeight: goalWeight,
                                    weightEntries: weightEntries
                                )
                                .padding(.horizontal, 12)
                                .padding(.bottom, 8)
                            }

                            foodListSection
                                .padding(.horizontal, 12)
                                .padding(.bottom, 12)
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
            .glassCard(cornerRadius: 16, shadow: false)
        } else {
            let rowHeight: CGFloat = 68
            List {
                ForEach(todayEntries) { entry in
                    FoodRowView(entry: entry)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.visible, edges: .bottom)
                        .listRowSeparatorTint(Color.primary.opacity(0.08))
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
            .glassCard(cornerRadius: 16, shadow: false)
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
                showingAddSheet = true
            } label: {
                LucideIcon(type: .plus, size: 24, strokeWidth: 2.5, color: .white)
                    .frame(width: 56, height: 56)
                    .background(Color.scarlet, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Food Row

struct FoodRowView: View {
    let entry: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.hostGrotesk(17))
                Text(entry.date, format: .dateTime.hour().minute())
                    .font(.hostGrotesk(12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("\(entry.calories) cal")
                .font(.hostGrotesk(17))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Custom Calendar Grid

struct CalendarGridView: View {
    @Binding var selectedDate: Date
    let allEntries: [FoodEntry]
    let dailyGoal: Int
    @State private var displayedMonth = Date()
    @State private var dragOffset: CGFloat = 0
    @State private var calendarWidth: CGFloat = 0

    private let calendar = Calendar.current
    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    private func totalCalories(for date: Date) -> Int {
        allEntries.filter { calendar.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.calories }
    }

    private var monthTitle: String {
        displayedMonth.formatted(.dateTime.month(.wide).year())
    }

    private var previousMonth: Date {
        calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
    }

    private var nextMonth: Date {
        calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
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

    @State private var isDragging = false

    @ViewBuilder
    private func dayGrid(for month: Date) -> some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(calendarDays(for: month)) { day in
                if let date = day.date {
                    let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                    let isToday = calendar.isDateInToday(date)
                    let calories = totalCalories(for: date)

                    CalendarDayCellContent(
                        date: date,
                        isSelected: isSelected,
                        isToday: isToday,
                        calories: calories,
                        goal: dailyGoal
                    )
                    .onTapGesture {
                        if !isDragging {
                            selectedDate = date
                        }
                    }
                } else {
                    Color.clear
                        .frame(height: 32)
                }
            }
        }
    }

    var body: some View {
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
                    withAnimation(.easeInOut(duration: 0.2)) {
                        displayedMonth = today
                    }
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

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.hostGrotesk(11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 20)
                }
            }

            GeometryReader { geo in
                let width = geo.size.width
                HStack(spacing: 0) {
                    dayGrid(for: previousMonth)
                        .frame(width: width)
                    dayGrid(for: displayedMonth)
                        .frame(width: width)
                    dayGrid(for: nextMonth)
                        .frame(width: width)
                }
                .offset(x: -width + dragOffset)
                .gesture(
                    DragGesture(minimumDistance: 10, coordinateSpace: .local)
                        .onChanged { value in
                            if abs(value.translation.width) > abs(value.translation.height) {
                                isDragging = true
                                dragOffset = value.translation.width
                            }
                        }
                        .onEnded { value in
                            let threshold = width * 0.25
                            let predicted = value.predictedEndTranslation.width

                            if value.translation.width < -threshold || predicted < -width * 0.5 {
                                completeMonthTransition(direction: 1, width: width)
                            } else if value.translation.width > threshold || predicted > width * 0.5 {
                                completeMonthTransition(direction: -1, width: width)
                            } else {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    dragOffset = 0
                                }
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                isDragging = false
                            }
                        }
                )
                .onAppear { calendarWidth = width }
                .onChange(of: geo.size.width) { _, newWidth in calendarWidth = newWidth }
            }
            .frame(height: 204)
            .clipped()
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
        }
        .contentShape(Rectangle())
        .onAppear {
            displayedMonth = selectedDate
        }
        .onChange(of: selectedDate) { _, newValue in
            if !calendar.isDate(newValue, equalTo: displayedMonth, toGranularity: .month) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    displayedMonth = newValue
                }
            }
        }
    }

    private func shiftMonth(by value: Int) {
        completeMonthTransition(direction: value, width: calendarWidth)
    }

    private func completeMonthTransition(direction: Int, width: CGFloat) {
        let target: CGFloat = direction > 0 ? -width : width
        withAnimation(.easeOut(duration: 0.25)) {
            dragOffset = target
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            if let newMonth = calendar.date(byAdding: .month, value: direction, to: displayedMonth) {
                displayedMonth = newMonth
            }
            dragOffset = 0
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
                    .font(.hostGrotesk(12, weight: isSelected ? .semibold : isToday ? .medium : .regular))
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
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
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
                                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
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
                                .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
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
                    // Custom section (top)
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
        .glassBackground()
        .presentationDetents([.large])
        .onAppear {
            focusedField = .name
        }
    }
}

// MARK: - Quick Add Coffee Card

struct QuickAddCoffeeCard: View {
    @State private var milkEnabled = true
    @State private var sweetEnabled = false
    let onAdd: (String, Int) -> Void

    private var totalCalories: Int {
        (milkEnabled ? 100 : 5) + (sweetEnabled ? 50 : 0)
    }

    private var coffeeName: String {
        var parts = ["Coffee"]
        if milkEnabled { parts.append("Milk") }
        if sweetEnabled { parts.append("Sweet") }
        return parts.count == 1 ? "Black Coffee" : parts.joined(separator: " + ")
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
                                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Milk")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        sweetEnabled.toggle()
                    }
                } label: {
                    LucideIcon(type: .droplet, size: 16,
                               color: sweetEnabled ? .white : .secondary)
                        .frame(width: 38, height: 38)
                        .background(
                            sweetEnabled ? AnyShapeStyle(Color.scarlet) : AnyShapeStyle(.regularMaterial),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay {
                            if !sweetEnabled {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Sweet")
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
        .glassBackground()
        .presentationDetents([.medium])
    }
}

// MARK: - Goal Sheet

struct GoalSheet: View {
    @Query private var settings: [UserSettings]
    @Query(sort: \WeightEntry.date) private var weightEntries: [WeightEntry]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var maintenanceText = ""
    @State private var weightText = ""
    @State private var goalWeightText = ""
    @State private var selectedLossRate: Double = 1.0

    private static let lossRates: [(label: String, value: Double)] = [
        ("0.5 lb", 0.5),
        ("1 lb", 1.0),
        ("1.5 lb", 1.5),
        ("2 lb", 2.0)
    ]

    private var currentSettings: UserSettings? { settings.first }

    private var maintenanceCals: Int {
        Int(maintenanceText) ?? 2400
    }

    private var computedGoal: Int {
        max(maintenanceCals - Int(selectedLossRate * 500), 1000)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Maintenance")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        HStack {
                            Text("Daily calories")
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

                        Text("Your total daily energy expenditure (TDEE)")
                            .font(.hostGrotesk(12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weekly Loss Goal")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            Picker("Lose per week", selection: $selectedLossRate) {
                                ForEach(Self.lossRates, id: \.value) { rate in
                                    Text(rate.label).tag(rate.value)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)

                            Divider().padding(.leading, 12)

                            HStack {
                                Text("Daily goal")
                                Spacer()
                                Text("\(computedGoal) cal")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Color.scarlet)
                                    .contentTransition(.numericText())
                                    .animation(.easeInOut(duration: 0.15), value: computedGoal)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                        }
                        .glassInset(cornerRadius: 14)

                        Text("\(maintenanceCals) − \(Int(selectedLossRate * 500)) deficit = \(computedGoal) cal/day")
                            .font(.hostGrotesk(12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weight")
                            .font(.hostGrotesk(15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            HStack {
                                Text("Current")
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

                            Divider().padding(.leading, 12)

                            HStack {
                                Text("Goal")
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
                    }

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
            .onAppear {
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
        }
        .glassBackground()
        .presentationDetents([.large])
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

// MARK: - Planning Glance View

struct PlanningGlanceView: View {
    let days: [Date]
    let allEntries: [FoodEntry]
    let dailyGoal: Int
    let weeklyLossRate: Double
    let currentWeight: Double
    let goalWeight: Double
    let weightEntries: [WeightEntry]

    private func totalCalories(for date: Date) -> Int {
        allEntries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.calories }
    }

    private var weeklyAverage: Int {
        let total = days.reduce(0) { $0 + totalCalories(for: $1) }
        return total / max(days.count, 1)
    }

    private var daysOnTrack: Int {
        days.filter {
            let cals = totalCalories(for: $0)
            return cals > 0 && cals <= dailyGoal
        }.count
    }

    private var dailyDeficit: Int {
        Int(weeklyLossRate * 500)
    }

    private var weeklyCalorieBalance: Int {
        let tdee = dailyGoal + dailyDeficit
        return days.reduce(0) { total, day in
            let cals = totalCalories(for: day)
            guard cals > 0 else { return total }
            return total + (cals - tdee)
        }
    }

    private var projectedWeeklyLoss: Double {
        Double(weeklyCalorieBalance) / 3500.0
    }

    private var hasWeightData: Bool {
        currentWeight > 0
    }

    var body: some View {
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
                    StatCard(value: "\(Int(weeklyLossRate * 500))", label: "deficit")
                }
            }

            if hasWeightData {
                weightProgressCard
            }

            VStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element.timeIntervalSince1970) { index, day in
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
                            .font(.hostGrotesk(11, weight: isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color.textPrimary : .secondary)
                            .frame(width: 14, alignment: .center)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(.regularMaterial)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(barColor)
                                    .frame(width: max(0, geo.size.width * min(progress, 1.0)))
                            }
                        }
                        .frame(height: 18)

                        if cals > 0 {
                            Text(surplus >= 0 ? "+\(surplus)" : "\(surplus)")
                                .font(.hostGrotesk(10))
                                .foregroundStyle(surplus > 0 ? Color.ringOver : Color.ringGood)
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        } else {
                            Text("–")
                                .font(.hostGrotesk(11))
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    if index < days.count - 1 {
                        Divider().padding(.leading, 34)
                    }
                }
            }
            .padding(.vertical, 4)
            .glassCard(cornerRadius: 16, shadow: false)
        }
    }

    private var weightProgressCard: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weekly Progress")
                        .font(.hostGrotesk(13, weight: .semibold))
                    Text("Goal: \(String(format: "%.1f", weeklyLossRate)) lb/week")
                        .font(.hostGrotesk(11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    let projectedSign = projectedWeeklyLoss >= 0 ? "+" : ""
                    Text("\(projectedSign)\(String(format: "%.1f", projectedWeeklyLoss)) lb")
                        .font(.hostGrotesk(15, weight: .bold))
                        .foregroundStyle(projectedWeeklyLoss > 0 ? Color.ringOver : Color.ringGood)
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

                HStack {
                    Text("\(String(format: "%.1f", currentWeight)) lbs")
                        .font(.hostGrotesk(10))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(String(format: "%.1f", goalWeight)) lbs")
                        .font(.hostGrotesk(10))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 16, shadow: false)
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
                                .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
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

// MARK: - Meal Cubes View

struct MealCubesView: View {
    let entries: [FoodEntry]
    let goal: Int

    private var totalCal: Int { entries.reduce(0) { $0 + $1.calories } }
    private var dailyProgress: Double {
        guard goal > 0 else { return 0 }
        return Double(totalCal) / Double(goal)
    }

    private func cubeFill(start: Double, size: Double) -> Double {
        let end = start + size
        guard dailyProgress > start else { return 0 }
        if dailyProgress >= end { return 1.0 }
        return (dailyProgress - start) / size
    }

    private func cubeColor(start: Double, size: Double) -> Color {
        let fill = cubeFill(start: start, size: size)
        guard fill > 0 else { return .clear }
        if fill >= 1.0 && dailyProgress > start + size { return .ringOver }
        if fill > 0.75 { return .ringWarning }
        return .ringGood
    }

    var body: some View {
        GeometryReader { geo in
            let available = (geo.size.height - 30) * 0.7
            HStack(alignment: .bottom, spacing: 16) {
                mealCube(icon: .cup, start: 0, size: 0.25, maxH: available * 0.5)
                mealCube(icon: .shoppingBag, start: 0.25, size: 0.35, maxH: available * 0.72)
                mealCube(icon: .utensils, start: 0.60, size: 0.40, maxH: available)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private func mealCube(icon: LucideIconType, start: Double, size: Double, maxH: CGFloat) -> some View {
        let fill = cubeFill(start: start, size: size)
        let color = cubeColor(start: start, size: size)

        VStack(spacing: 6) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.regularMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                    }

                if fill > 0 {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(color)
                        .frame(height: maxH * fill)
                        .animation(.easeInOut(duration: 0.4), value: fill)
                }
            }
            .frame(height: maxH)

            LucideIcon(type: icon, size: 15, color: .secondary)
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

                    Text(statusMessage)
                        .font(.hostGrotesk(15))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if !recognizer.transcript.isEmpty {
                        Text(recognizer.transcript)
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
                .padding(.vertical, 32)
                .padding(.horizontal, 24)
                .frame(maxWidth: 520)
                .background {
                    GlassCardBackground(cornerRadius: 28)
                        .shadow(color: .black.opacity(0.10), radius: 28, y: 14)
                }
                .padding(.horizontal, 20)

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
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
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

    private var statusMessage: String {
        if let entry = displayEntry {
            return isReviewing ? "Ready to log" : "Got it — \(entry.calories) cal"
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
        .modelContainer(for: [FoodEntry.self, SavedFood.self, UserSettings.self, WeightEntry.self], inMemory: true)
}
