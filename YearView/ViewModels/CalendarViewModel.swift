import SwiftUI
import EventKit
import Observation

@Observable
final class CalendarViewModel {
    private let eventKitService = EventKitService()
    private let googleCalendarService = GoogleCalendarService()
    private let cacheService = CalendarCacheService()
    // Must be @ObservationIgnored: deinit calls stopObservingEventStoreChanges(), which
    // reads and writes this property. On an @Observable class that routes through the
    // observation registrar, and touching the registrar for an object that is mid-
    // deallocation is not safe. eventLoadTask is ignored for the same reason.
    @ObservationIgnored private var eventStoreObserver: NSObjectProtocol?
    @ObservationIgnored private var eventLoadTask: Task<Void, Never>?
    @ObservationIgnored private var eventsByDay: [Date: [CalendarEvent]] = [:]

    var calendars: [CalendarSource] = []
    var events: [CalendarEvent] = [] {
        didSet { rebuildEventIndex() }
    }
    var displayedYear: Int {
        didSet {
            guard displayedYear != oldValue else { return }
            cacheService.saveLastViewedYear(displayedYear)
            guard hasCalendarAccess else { return }
            scheduleEventReload()
        }
    }
    var selectedDate: Date?
    var isLoading = false
    var errorMessage: String?
    var hasCalendarAccess = false

    /// Incremented every time the user asks to jump to today. Layouts observe this and
    /// scroll today into view. A counter rather than a flag so that asking again while
    /// already on the current year still re-triggers the scroll.
    private(set) var scrollToTodayToken: Int = 0

    var enabledCalendarIDs: Set<String> {
        Set(calendars.filter { $0.isEnabled }.map { $0.id })
    }

    var filteredEvents: [CalendarEvent] {
        events.filter { enabledCalendarIDs.contains($0.calendarID) }
    }

    init() {
        // Default to the current year on launch (do not restore last viewed year)
        self.displayedYear = Calendar.current.component(.year, from: Date())
    }

    deinit {
        eventLoadTask?.cancel()
        stopObservingEventStoreChanges()
    }

    @MainActor
    func requestAccess() async {
        isLoading = true
        errorMessage = nil

        do {
            let granted = try await eventKitService.requestAccess()
            hasCalendarAccess = granted

            if granted {
                await loadCalendars()
                await loadEvents()
                startObservingEventStoreChanges()
            } else {
                errorMessage = "Calendar access denied. Please enable access in Settings."
            }
        } catch {
            errorMessage = "Failed to request calendar access: \(error.localizedDescription)"
        }

        isLoading = false
    }

    // MARK: - EventKit Change Observation

    private func startObservingEventStoreChanges() {
        // ContentView can reappear or open in multiple windows. Keep exactly one observer.
        stopObservingEventStoreChanges()
        // Observe changes to the event store (events added/modified/deleted in Calendar app)
        eventStoreObserver = eventKitService.startObservingChanges { [weak self] in
            guard let self = self else { return }
            Task { @MainActor in
                await self.loadCalendars()
                self.scheduleEventReload()
            }
        }
    }

    private func stopObservingEventStoreChanges() {
        if let observer = eventStoreObserver {
            eventKitService.stopObservingChanges(observer: observer)
            eventStoreObserver = nil
        }
    }

    @MainActor
    func loadCalendars() async {
        let ekCalendars = eventKitService.fetchCalendars()
        calendars = ekCalendars.map { CalendarSource(from: $0) }

        // Check for new "disabled" preference first
        if let disabledIDs = cacheService.loadDisabledCalendarIDs() {
            for index in calendars.indices {
                calendars[index].isEnabled = !disabledIDs.contains(calendars[index].id)
            }
        } else if cacheService.hasLegacyEnabledCalendars() {
            // Legacy fallback / Migration
            let savedEnabledIDs = cacheService.loadEnabledCalendarIDs()
            
            for index in calendars.indices {
                calendars[index].isEnabled = savedEnabledIDs.contains(calendars[index].id)
            }
            
            // Migrate to new system immediately
            saveCalendarPreferences()
            cacheService.removeEnabledCalendarIDs()
        }
    }

    @MainActor
    func loadEvents() async {
        guard hasCalendarAccess else { return }

        let requestedYear = displayedYear
        isLoading = true
        defer {
            if requestedYear == displayedYear {
                isLoading = false
            }
        }

        let calendar = Calendar.current
        var components = DateComponents()
        components.year = requestedYear
        components.month = 1
        components.day = 1

        guard let startOfYear = calendar.date(from: components) else {
            return
        }

        components.year = requestedYear + 1
        guard let endOfYear = calendar.date(from: components) else {
            return
        }

        let ekEvents = await eventKitService.fetchEvents(from: startOfYear, to: endOfYear)
        guard !Task.isCancelled, requestedYear == displayedYear else { return }
        events = ekEvents.map { CalendarEvent(from: $0) }
    }

    private func scheduleEventReload() {
        eventLoadTask?.cancel()
        eventLoadTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return
            }
            await self?.loadEvents()
        }
    }

    private func rebuildEventIndex() {
        let calendar = Calendar.current
        var index: [Date: [CalendarEvent]] = [:]

        for event in events {
            let interval = event.displayedDayInterval(calendar: calendar)
            var day = interval.start

            while day < interval.end {
                index[day, default: []].append(event)
                guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day),
                      nextDay > day else {
                    break
                }
                day = nextDay
            }
        }

        eventsByDay = index
    }

    func toggleCalendar(_ calendar: CalendarSource) {
        let updated = calendars.map { source in
            var copy = source
            if copy.id == calendar.id {
                copy.isEnabled.toggle()
            }
            return copy
        }
        calendars = updated
        saveCalendarPreferences()
    }

    func enableAllCalendars() {
        calendars = calendars.map { source in
            var copy = source
            copy.isEnabled = true
            return copy
        }
        saveCalendarPreferences()
    }

    func disableAllCalendars() {
        calendars = calendars.map { source in
            var copy = source
            copy.isEnabled = false
            return copy
        }
        saveCalendarPreferences()
    }

    /// Update enabled calendars in a single batch (avoids per-row UI churn).
    func setEnabledCalendarIDs(_ ids: Set<String>) {
        calendars = calendars.map { source in
            var copy = source
            copy.isEnabled = ids.contains(copy.id)
            return copy
        }
        saveCalendarPreferences()
    }

    private func saveCalendarPreferences() {
        let disabledIDs = calendars.filter { !$0.isEnabled }.map { $0.id }
        cacheService.saveDisabledCalendarIDs(disabledIDs)
    }

    func goToToday() {
        let currentYear = Calendar.current.component(.year, from: Date())
        if displayedYear != currentYear {
            displayedYear = currentYear
        }
        selectedDate = Date()
        // Changing the year alone doesn't move the viewport - the layouts scroll
        // themselves in response to this.
        scrollToTodayToken += 1
    }

    func goToPreviousYear() {
        displayedYear -= 1
    }

    func goToNextYear() {
        displayedYear += 1
    }

    func events(for date: Date) -> [CalendarEvent] {
        let calendar = Calendar.current
        let enabledIDs = enabledCalendarIDs
        return eventsByDay[calendar.startOfDay(for: date), default: []]
            .filter { enabledIDs.contains($0.calendarID) }
    }

    func eventColors(for date: Date) -> [Color] {
        let dayEvents = events(for: date)
        var colors: [Color] = []
        var seenCalendarIDs: Set<String> = []

        for event in dayEvents {
            if !seenCalendarIDs.contains(event.calendarID) && colors.count < 3 {
                colors.append(event.calendarColor)
                seenCalendarIDs.insert(event.calendarID)
            }
        }

        return colors
    }

    func hasEvents(on date: Date) -> Bool {
        !events(for: date).isEmpty
    }

    func search(query: String) -> [CalendarEvent] {
        guard !query.isEmpty else { return [] }
        let lowercasedQuery = query.lowercased()
        return filteredEvents.filter { event in
            event.title.lowercased().contains(lowercasedQuery) ||
            (event.location?.lowercased().contains(lowercasedQuery) ?? false) ||
            (event.notes?.lowercased().contains(lowercasedQuery) ?? false)
        }.sorted { $0.startDate < $1.startDate }
    }
    
    // MARK: - Power Law View Helpers
    
    /// Returns events for a specific date range (inclusive)
    func events(from startDate: Date, to endDate: Date) -> [CalendarEvent] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startDate)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) ?? endDate
        
        return filteredEvents.filter { event in
            // Event overlaps with the date range if:
            // - event starts before range ends AND
            // - event ends after range starts
            event.startDate < end && event.endDate > start
        }.sorted { $0.startDate < $1.startDate }
    }
    
    /// Returns events for the current week (excluding today)
    func eventsForUpcomingWeek(from date: Date = Date()) -> [CalendarEvent] {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
        let endOfWeek = calendar.date(byAdding: .day, value: 6, to: calendar.startOfDay(for: date)) ?? date
        return events(from: tomorrow, to: endOfWeek)
    }
    
    /// Returns events for the rest of the month (after the current week)
    func eventsForRestOfMonth(from date: Date = Date()) -> [CalendarEvent] {
        let calendar = Calendar.current
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: date)) ?? date

        // Get end of current month
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let endOfMonth = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: calendar.startOfDay(for: monthStart)) else {
            return []
        }

        guard weekEnd <= endOfMonth else { return [] }
        return events(from: weekEnd, to: endOfMonth)
    }
    
    /// Returns events grouped by date for a range
    func eventsGroupedByDate(from startDate: Date, to endDate: Date) -> [(date: Date, events: [CalendarEvent])] {
        let calendar = Calendar.current
        var current = calendar.startOfDay(for: startDate)
        let end = calendar.startOfDay(for: endDate)
        var result: [(date: Date, events: [CalendarEvent])] = []
        
        while current <= end {
            let dayEvents = events(for: current)
            if !dayEvents.isEmpty {
                result.append((date: current, events: dayEvents))
            }
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? current.addingTimeInterval(86400)
        }
        
        return result
    }
    
    /// Returns events for upcoming months (next 2-3 months)
    func eventsForUpcomingMonths(monthCount: Int = 2) -> [(month: Date, events: [CalendarEvent])] {
        let calendar = Calendar.current
        let now = Date()

        // Start from next month
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: now),
              let startOfNextMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: nextMonth)) else {
            return []
        }

        var result: [(month: Date, events: [CalendarEvent])] = []

        for i in 0..<monthCount {
            guard let monthStart = calendar.date(byAdding: .month, value: i, to: startOfNextMonth),
                  let monthEnd = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) else {
                continue
            }

            let monthEvents = events(from: monthStart, to: monthEnd)
            if !monthEvents.isEmpty {
                result.append((month: monthStart, events: monthEvents))
            }
        }

        return result
    }
}
