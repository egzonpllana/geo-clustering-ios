//
//  GeoClusteringService.swift
//  GeoClusteringSDK
//

import Foundation

/// Main SDK entry point. Clusters geo-temporal items into location-named groups.
///
/// Creates its own internal `GeoNamesService` — no external dependencies needed.
///
/// ```swift
/// let service = GeoClusteringService()
/// let clusters = await service.clusterItems(myItems) { phase in ... }
/// ```
public final class GeoClusteringService: GeoClusteringServicing, @unchecked Sendable {

    private let config: ClusteringConfiguration
    private let geoNamesService: GeoNamesService

    /// - Parameter configuration: Tunable parameters. Pass `.init()` for all defaults.
    public init(configuration: ClusteringConfiguration = .init()) {
        self.config = configuration
        self.geoNamesService = GeoNamesService(configuration: configuration)
    }

    public func clusterItems(
        _ items: [GeoTemporalItem],
        onProgress: @escaping @Sendable (ClusteringPhase) -> Void
    ) async -> [GeoCluster] {
        onProgress(.clustering)

        let dated = items
            .filter { $0.timestamp != nil }
            .sorted { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }

        guard !dated.isEmpty else { return [] }

        // Split into raw clusters
        var rawClusters: [[GeoTemporalItem]] = []
        var currentCluster: [GeoTemporalItem] = [dated[0]]

        for i in 1..<dated.count {
            let prev = dated[i - 1]
            let curr = dated[i]
            let timeDiff = (curr.timestamp ?? .distantPast).timeIntervalSince(prev.timestamp ?? .distantPast)
            var shouldSplit = timeDiff > config.splitTimeThreshold

            if !shouldSplit,
               let lat1 = prev.latitude, let lng1 = prev.longitude,
               let lat2 = curr.latitude, let lng2 = curr.longitude {
                if GeoUtils.distanceInKm(lat1: lat1, lng1: lng1, lat2: lat2, lng2: lng2) > config.distanceThresholdKm {
                    shouldSplit = true
                }
            }

            if shouldSplit {
                rawClusters.append(currentCluster)
                currentCluster = [curr]
            } else {
                currentCluster.append(curr)
            }
        }
        rawClusters.append(currentCluster)

        SDKLogger.logClustering("Phase 1: \(rawClusters.count) raw clusters from \(dated.count) items (splitTime=\(Int(config.splitTimeThreshold/3600))h, distKm=\(Int(config.distanceThresholdKm)))")

        // Assign location keys
        struct ClusterInfo {
            var items: [GeoTemporalItem]
            let locationKey: String?
            let repLat: Double?
            let repLng: Double?
            var startDate: Date? { items.first?.timestamp }
            var endDate: Date? { items.last?.timestamp }
        }

        let clusterInfos: [ClusterInfo] = rawClusters.map { cluster in
            let rep = cluster.first { $0.hasLocation }
            let key: String? = {
                guard let lat = rep?.latitude, let lng = rep?.longitude else { return nil }
                return "\(lat.rounded()),\(lng.rounded())"
            }()
            return ClusterInfo(items: cluster, locationKey: key, repLat: rep?.latitude, repLng: rep?.longitude)
        }

        // Merge same-location clusters within time window
        var merged: [ClusterInfo] = []
        guard !clusterInfos.isEmpty else { return [] }
        merged.append(clusterInfos[0])

        for i in 1..<clusterInfos.count {
            let current = clusterInfos[i]
            let lastIndex = merged.count - 1
            let sameLocation = merged[lastIndex].locationKey != nil && merged[lastIndex].locationKey == current.locationKey
            let withinWindow: Bool = {
                guard let prevEnd = merged[lastIndex].endDate, let currStart = current.startDate else { return false }
                return currStart.timeIntervalSince(prevEnd) <= config.mergeTimeThreshold
            }()
            if sameLocation && withinWindow {
                merged[lastIndex].items.append(contentsOf: current.items)
            } else {
                merged.append(current)
            }
        }

        SDKLogger.logClustering("Phase 2: \(merged.count) clusters after location-key merge")

        await Task.yield()
        guard !Task.isCancelled else { return [] }

        // Geocode clusters
        var geocodedNames: [Int: String] = [:]
        for (index, info) in merged.enumerated() {
            guard !Task.isCancelled else { return [] }
            guard let lat = info.repLat, let lng = info.repLng else { continue }
            if let city = geoNamesService.nearestCity(latitude: lat, longitude: lng) {
                geocodedNames[index] = city.displayName
            }
        }

        for (index, name) in geocodedNames {
            SDKLogger.logClustering("Phase 3: Cluster #\(index) -> '\(name)' (\(merged[index].items.count) items)")
        }

        // Post-geocoding merge by city name
        struct GeocodedGroup {
            var items: [GeoTemporalItem]
            let name: String
            var startDate: Date? { items.compactMap(\.timestamp).min() }
            var endDate: Date? { items.compactMap(\.timestamp).max() }
        }

        let geocodedGroups: [GeocodedGroup] = merged.enumerated().compactMap { index, info in
            guard let name = geocodedNames[index] else { return nil }
            return GeocodedGroup(items: info.items, name: name)
        }
        .sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }

        // Group all clusters by city name, then split each group by time gaps.
        // This merges non-consecutive same-city clusters (e.g., Pristina → Pejë → Pristina).
        var groupsByName: [String: [GeoTemporalItem]] = [:]
        var nameOrder: [String] = []
        for group in geocodedGroups {
            if groupsByName[group.name] == nil { nameOrder.append(group.name) }
            groupsByName[group.name, default: []].append(contentsOf: group.items)
        }

        var finalGroups: [GeocodedGroup] = []
        for name in nameOrder {
            guard var allItems = groupsByName[name] else { continue }
            allItems.sort { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }

            // Split by user-selected time threshold — respects the hour selector
            var current: [GeoTemporalItem] = [allItems[0]]
            for i in 1..<allItems.count {
                let gap = (allItems[i].timestamp ?? .distantPast).timeIntervalSince(allItems[i - 1].timestamp ?? .distantPast)
                if gap > config.splitTimeThreshold {
                    finalGroups.append(GeocodedGroup(items: current, name: name))
                    current = [allItems[i]]
                } else {
                    current.append(allItems[i])
                }
            }
            finalGroups.append(GeocodedGroup(items: current, name: name))
        }

        SDKLogger.logClustering("Phase 3b: \(finalGroups.count) clusters after city-name merge")
        for group in finalGroups {
            SDKLogger.logClustering("  '\(group.name)': \(group.items.count) items")
        }

        guard !Task.isCancelled else { return [] }

        // Pre-compute city names
        onProgress(.resolvingLocations(progress: 0))
        let gpsItems = items.filter { $0.hasLocation }
        let totalGps = gpsItems.count
        var itemCityNames: [String: String] = [:]
        itemCityNames.reserveCapacity(totalGps)

        for (index, item) in gpsItems.enumerated() {
            if index % 500 == 0 {
                await Task.yield()
                guard !Task.isCancelled else { return [] }
                if totalGps > 0 {
                    onProgress(.resolvingLocations(progress: Double(index) / Double(totalGps)))
                }
            }
            guard let lat = item.latitude, let lng = item.longitude else { continue }
            if let city = geoNamesService.nearestCity(latitude: lat, longitude: lng) {
                itemCityNames[item.identifier] = city.displayName
            }
        }
        onProgress(.resolvingLocations(progress: 1.0))

        let uniqueCities = Set(itemCityNames.values)
        SDKLogger.logClustering("Phase 4: \(uniqueCities.count) unique cities across \(totalGps) GPS items")
        for city in uniqueCities.sorted() {
            let count = itemCityNames.values.filter { $0 == city }.count
            SDKLogger.logClustering("  '\(city)': \(count) items")
        }

        await Task.yield()
        guard !Task.isCancelled else { return [] }

        // Chain rebuild
        onProgress(.buildingClusters)
        var rebuiltGroups: [GeocodedGroup] = []
        var globallyAssigned = Set<String>()

        let sortedGroupIndices = finalGroups.indices.sorted {
            finalGroups[$0].items.count > finalGroups[$1].items.count
        }

        for groupIdx in sortedGroupIndices {
            guard !Task.isCancelled else { return [] }
            let group = finalGroups[groupIdx]

            guard let repItem = group.items.first(where: { $0.hasLocation }),
                  let repLat = repItem.latitude, let repLng = repItem.longitude else {
                rebuiltGroups.append(group)
                continue
            }

            let cityCenter = geoNamesService.nearestCity(latitude: repLat, longitude: repLng)
            let anchorLat = cityCenter?.latitude ?? repLat
            let anchorLng = cityCenter?.longitude ?? repLng
            let groupCityName = group.name

            let nearbyGps = items.filter { item in
                guard let lat = item.latitude, let lng = item.longitude,
                      item.timestamp != nil,
                      !globallyAssigned.contains(item.identifier) else { return false }
                guard GeoUtils.distanceInKm(lat1: anchorLat, lng1: anchorLng, lat2: lat, lng2: lng) <= config.distanceThresholdKm else { return false }
                return itemCityNames[item.identifier] == groupCityName
            }
            .sorted { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }

            let anchorDates = Set(group.items.compactMap(\.timestamp))

            struct ChainEntry: Comparable {
                let date: Date
                let identifier: String?
                static func < (lhs: ChainEntry, rhs: ChainEntry) -> Bool { lhs.date < rhs.date }
            }

            var timeline: [ChainEntry] = []
            for date in anchorDates { timeline.append(ChainEntry(date: date, identifier: nil)) }
            for item in nearbyGps {
                guard let date = item.timestamp else { continue }
                timeline.append(ChainEntry(date: date, identifier: item.identifier))
            }
            timeline.sort()

            var included = [Bool](repeating: false, count: timeline.count)
            for (i, entry) in timeline.enumerated() { if entry.identifier == nil { included[i] = true } }
            for i in 1..<timeline.count where !included[i] {
                if included[i - 1] && timeline[i].date.timeIntervalSince(timeline[i - 1].date) <= config.chainGapSeconds { included[i] = true }
            }
            for i in stride(from: timeline.count - 2, through: 0, by: -1) where !included[i] {
                if included[i + 1] && timeline[i + 1].date.timeIntervalSince(timeline[i].date) <= config.chainGapSeconds { included[i] = true }
            }

            var chainIdentifiers = Set<String>()
            var chainDates: [Date] = []
            for (i, entry) in timeline.enumerated() where included[i] {
                chainDates.append(entry.date)
                if let id = entry.identifier { chainIdentifiers.insert(id) }
            }

            let chainItems = nearbyGps.filter { chainIdentifiers.contains($0.identifier) }

            guard let chainStart = chainDates.min(), let chainEnd = chainDates.max() else {
                rebuiltGroups.append(group)
                continue
            }

            let noGpsInRange = items.filter { item in
                guard let date = item.timestamp, !item.hasLocation,
                      !globallyAssigned.contains(item.identifier) else { return false }
                return date >= chainStart && date <= chainEnd
            }

            var finalItems = chainItems + noGpsInRange
            finalItems.sort { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }
            for item in finalItems { globallyAssigned.insert(item.identifier) }

            SDKLogger.logClustering("Phase 5: '\(group.name)' anchor=(\(String(format: "%.4f", anchorLat)),\(String(format: "%.4f", anchorLng))), candidates=\(nearbyGps.count), chained=\(chainItems.count), noGPS=\(noGpsInRange.count), total=\(finalItems.count)")
            rebuiltGroups.append(GeocodedGroup(items: finalItems, name: group.name))
        }

        // Phase 6: Rescue orphaned GPS items that were geocoded in Phase 4 but never assigned
        let allAssigned = globallyAssigned
        var orphanedByCityName: [String: [GeoTemporalItem]] = [:]
        for item in items {
            guard item.timestamp != nil, !allAssigned.contains(item.identifier) else { continue }
            guard let cityName = itemCityNames[item.identifier] else { continue }
            orphanedByCityName[cityName, default: []].append(item)
        }

        for (cityName, orphans) in orphanedByCityName {
            let sorted = orphans.sorted { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }

            // Split orphans by user-selected time threshold
            var subClusters: [[GeoTemporalItem]] = []
            var current: [GeoTemporalItem] = [sorted[0]]
            for i in 1..<sorted.count {
                let gap = (sorted[i].timestamp ?? .distantPast).timeIntervalSince(sorted[i - 1].timestamp ?? .distantPast)
                if gap > config.splitTimeThreshold {
                    subClusters.append(current)
                    current = [sorted[i]]
                } else {
                    current.append(sorted[i])
                }
            }
            subClusters.append(current)

            for sub in subClusters {
                SDKLogger.logClustering("Phase 6: Rescued '\(cityName)' orphans: \(sub.count) items")
                rebuiltGroups.append(GeocodedGroup(items: sub, name: cityName))
            }
        }

        // Build output
        return rebuiltGroups.compactMap { group -> GeoCluster? in
            guard !group.items.isEmpty else { return nil }
            let identifiers = group.items.map(\.identifier)
            return GeoCluster(
                id: "cluster-\(identifiers.hashValue)",
                name: group.name,
                itemCount: group.items.count,
                dateRangeStart: group.startDate,
                dateRangeEnd: group.endDate,
                locationName: group.name,
                itemIdentifiers: identifiers,
                previewIdentifiers: Array(identifiers.prefix(3))
            )
        }
        .sorted { ($0.dateRangeEnd ?? .distantPast) > ($1.dateRangeEnd ?? .distantPast) }
    }
}
