//
//  ChainExpansionService.swift
//  GeoClusteringSDK
//

import Foundation

/// Finds items related to seed items by chaining outward through time and location proximity.
///
/// Stateless — safe to create per-use or keep as a singleton.
///
/// ```swift
/// let service = ChainExpansionService()
/// let related = service.findRelatedItems(allItems: library, seedDates: [date], ...)
/// ```
public final class ChainExpansionService: ChainExpansionServicing, @unchecked Sendable {

    private let config: ClusteringConfiguration

    /// - Parameter configuration: Tunable parameters. Pass `.init()` for all defaults.
    public init(configuration: ClusteringConfiguration = .init()) {
        self.config = configuration
    }

    public func findRelatedItems(
        allItems: [GeoTemporalItem],
        seedDates: [Date],
        seedLocations: [(latitude: Double, longitude: Double)],
        excludeFilteredItems: Bool,
        existingIdentifiers: Set<String>,
        existingTimestamps: Set<Date>
    ) -> ChainExpansionResult {
        guard !seedDates.isEmpty else { return ChainExpansionResult(items: [], probableDuplicateIdentifiers: []) }

        let hasLocations = !seedLocations.isEmpty

        SDKLogger.logChainExpansion("Input: \(allItems.count) items, \(seedDates.count) seeds, \(seedLocations.count) locations, chainGap=\(Int(config.chainGapSeconds/3600))h")
        SDKLogger.logChainExpansion("Existing identifiers: \(existingIdentifiers.count), existing timestamps: \(existingTimestamps.count)")
        for date in seedDates {
            SDKLogger.logChainExpansion("Seed date: \(date)")
        }

        var excludedById = 0
        var excludedByTimestamp = 0
        var excludedByLocation = 0
        var excludedByFilter = 0
        var probableDuplicates = Set<String>()

        let candidates: [(date: Date, item: GeoTemporalItem)] = allItems.compactMap { item in
            guard let date = item.timestamp else { return nil }
            if existingIdentifiers.contains(item.identifier) {
                excludedById += 1
                return nil
            }
            if existingTimestamps.contains(where: { abs($0.timeIntervalSince(date)) < 1.0 }) {
                SDKLogger.logChainExpansion("Excluded by timestamp: \(item.identifier), date=\(date)")
                probableDuplicates.insert(item.identifier)
                excludedByTimestamp += 1
                return nil
            }

            if hasLocations {
                guard let lat = item.latitude, let lng = item.longitude else {
                    excludedByLocation += 1
                    return nil
                }
                let isNear = seedLocations.contains { loc in
                    GeoUtils.distanceInKm(lat1: loc.latitude, lng1: loc.longitude, lat2: lat, lng2: lng) <= config.locationThresholdKm
                }
                if !isNear {
                    excludedByLocation += 1
                    return nil
                }
            }

            if excludeFilteredItems && item.isExcludable {
                excludedByFilter += 1
                return nil
            }

            return (date, item)
        }

        SDKLogger.logChainExpansion("Candidates: \(candidates.count), excluded: id=\(excludedById), timestamp=\(excludedByTimestamp), location=\(excludedByLocation), filter=\(excludedByFilter)")

        let sortedCandidates = candidates.sorted { $0.date < $1.date }

        struct TimelineEntry: Comparable {
            let date: Date
            let candidateIndex: Int?
            static func < (lhs: TimelineEntry, rhs: TimelineEntry) -> Bool { lhs.date < rhs.date }
        }

        var timeline: [TimelineEntry] = []
        timeline.reserveCapacity(seedDates.count + sortedCandidates.count)
        for date in seedDates { timeline.append(TimelineEntry(date: date, candidateIndex: nil)) }
        for (index, candidate) in sortedCandidates.enumerated() {
            timeline.append(TimelineEntry(date: candidate.date, candidateIndex: index))
        }
        timeline.sort()

        var included = [Bool](repeating: false, count: timeline.count)
        for (i, entry) in timeline.enumerated() { if entry.candidateIndex == nil { included[i] = true } }
        for i in 1..<timeline.count where !included[i] {
            if included[i - 1] && timeline[i].date.timeIntervalSince(timeline[i - 1].date) <= config.chainGapSeconds { included[i] = true }
        }
        for i in stride(from: timeline.count - 2, through: 0, by: -1) where !included[i] {
            if included[i + 1] && timeline[i + 1].date.timeIntervalSince(timeline[i].date) <= config.chainGapSeconds { included[i] = true }
        }

        var includedIndices = Set<Int>()
        var chainStartDate: Date?
        var chainEndDate: Date?
        for (i, entry) in timeline.enumerated() where included[i] {
            if chainStartDate == nil || entry.date < chainStartDate! { chainStartDate = entry.date }
            if chainEndDate == nil || entry.date > chainEndDate! { chainEndDate = entry.date }
            if let idx = entry.candidateIndex { includedIndices.insert(idx) }
        }

        var results = includedIndices.sorted().map { sortedCandidates[$0].item }

        SDKLogger.logChainExpansion("Chain result: \(results.count) items chained from \(candidates.count) candidates (timeline=\(timeline.count) entries)")

        if let rangeStart = chainStartDate, let rangeEnd = chainEndDate, hasLocations {
            let existingIds = Set(results.map(\.identifier))
            let noGpsItems: [GeoTemporalItem] = allItems.filter { item in
                guard let date = item.timestamp else { return false }
                guard date >= rangeStart && date <= rangeEnd else { return false }
                guard !item.hasLocation else { return false }
                guard !existingIdentifiers.contains(item.identifier) else { return false }
                guard !existingIds.contains(item.identifier) else { return false }
                if existingTimestamps.contains(where: { abs($0.timeIntervalSince(date)) < 1.0 }) { return false }
                if excludeFilteredItems && item.isExcludable { return false }
                return true
            }
            results.append(contentsOf: noGpsItems)
            results.sort { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }
        }

        return ChainExpansionResult(items: results, probableDuplicateIdentifiers: probableDuplicates)
    }
}
