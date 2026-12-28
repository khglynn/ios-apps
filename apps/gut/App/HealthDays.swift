import HealthKit

/// What the page wants read from Health: its own name for each number, Apple's name for it, the unit, and how a day of it adds up.
struct Ask: Codable, Equatable {
    struct Line: Codable, Equatable { let metric: String, type: String, unit: String, by: String }
    let read: [Line], days: Int
    /// The hour his day turns: a walk at 1 AM belongs to the day before.
    let day_starts_at: Int
}

/// Apple Health, a day at a time. It only reads, and only what the page asked for.
@MainActor final class HealthDays {
    struct Day: Encodable { let date: String; var readings: [String: Double] }

    private let store = HKHealthStore()
    private var watched = Set<String>()

    /// Units this can read in. HealthKit closes the app over a unit it can't make out or that doesn't fit, so a new one is a line here.
    private static let units: [String: HKUnit] = ["min": .minute(), "count": .count(), "mi/hr": .mile().unitDivided(by: .hour())]

    /// What of a line this phone can do; nil for one from a newer page.
    private func readable(_ line: Ask.Line) -> (type: HKQuantityType, unit: HKUnit, sum: Bool)? {
        guard let type = HKQuantityType.quantityType(forIdentifier: .init(rawValue: line.type)), let unit = Self.units[line.unit], type.is(compatibleWith: unit) else { return nil }
        let adds = type.aggregationStyle == .cumulative
        return line.by == (adds ? "sum" : "average") ? (type, unit, adds) : nil
    }
    private func types(_ ask: Ask) -> Set<HKQuantityType> { Set(ask.read.compactMap { readable($0)?.type }) }

    func standing(_ ask: Ask) async -> String {
        guard HKHealthStore.isHealthDataAvailable(), !types(ask).isEmpty else { return "none" }
        return (try? await store.statusForAuthorizationRequest(toShare: [], read: types(ask))) == .unnecessary ? "asked" : "unasked"
    }

    /// Apple's own sheet. True once it has been answered, whatever the answer.
    func askFor(_ ask: Ask) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), !types(ask).isEmpty else { return false }
        #if DEBUG
        if ProcessInfo.processInfo.environment["GUT_STAIRS"] != nil { return await climbSome(types(ask)) }
        #endif
        return (try? await store.requestAuthorization(toShare: [], read: types(ask))) != nil
    }

    #if DEBUG
    /// The Simulator's Health is empty, so a check has stairs put in it: five flights at noon the day before yesterday and two at
    /// 2 AM that night, which are one day by a clock that turns at 4.
    private func climbSome(_ types: Set<HKQuantityType>) async -> Bool {
        let stairs = HKQuantityType(.flightsClimbed), night = Calendar.current.startOfDay(for: .now).addingTimeInterval(-86_400)
        guard (try? await store.requestAuthorization(toShare: [stairs], read: types)) != nil else { return false }
        let climbs = [(-12.0, 5.0), (2.0, 2.0)].map { hours, flights in
            HKQuantitySample(type: stairs, quantity: HKQuantity(unit: .count(), doubleValue: flights), start: night.addingTimeInterval(hours * 3600), end: night.addingTimeInterval(hours * 3600 + 60))
        }
        return (try? await store.save(climbs)) != nil
    }
    #endif

    /// iOS starts the app when there's something new, at most once an hour for each, and stops doing it for an app that doesn't say
    /// it's done.
    func watch(_ ask: Ask, heard: @escaping @MainActor () async -> Void) {
        for type in types(ask) where watched.insert(type.identifier).inserted {
            store.execute(HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, done, error in
                guard error == nil else {
                    // Not allowed yet, say. It's tried again the next time the page or a yes asks for it.
                    Task { @MainActor in self?.watched.remove(type.identifier) }
                    return done()
                }
                Task { await heard(); done() }
            })
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }

    /// Each day that's over and has something in it. The first time as far back as the page asks, then the last few again, for what
    /// a watch hands over late. Nil when Health can't be read just now, which is whenever the phone is locked.
    func days(_ ask: Ask, after last: Date?) async -> [Day]? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        func turn(_ date: Date, back days: Int) -> Date? {
            // Which day it is by his clock, then the hour that day began.
            calendar.date(byAdding: .hour, value: -ask.day_starts_at, to: date).flatMap { calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: $0)) }
                .flatMap { calendar.date(bySettingHour: ask.day_starts_at, minute: 0, second: 0, of: $0) }
        }
        guard let today = turn(.now, back: 0), let first = turn(.now, back: ask.days), let recent = turn(last ?? first, back: 2) else { return nil }
        let from = max(first, recent)

        var found: [String: Day] = [:]
        for line in ask.read {
            guard let (type, unit, sum) = readable(line) else { continue }
            let query = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: from, end: today)),
                options: sum ? .cumulativeSum : .discreteAverage, anchorDate: from, intervalComponents: DateComponents(day: 1))
            do {
                try await query.result(for: store).enumerateStatistics(from: from, to: today.addingTimeInterval(-1)) { day, _ in
                    guard let much = (sum ? day.sumQuantity() : day.averageQuantity())?.doubleValue(for: unit) else { return }
                    let its = calendar.dateComponents([.year, .month, .day], from: day.startDate)
                    let date = String(format: "%04d-%02d-%02d", its.year ?? 0, its.month ?? 0, its.day ?? 0)
                    found[date, default: Day(date: date, readings: [:])].readings[line.metric] = much
                }
            } catch HKError.errorDatabaseInaccessible {
                return nil
            } catch {
                continue            // a number with nothing in it, or one he hasn't been asked about yet
            }
        }
        return found.values.sorted { $0.date < $1.date }
    }
}
