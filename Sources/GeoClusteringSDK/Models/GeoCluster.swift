//
//  GeoCluster.swift
//  GeoClusteringSDK
//

import Foundation

/// A group of temporally and spatially related items, identified by location name.
public struct GeoCluster: Identifiable, Equatable, Sendable {
    public let id: String
    /// Resolved location name (e.g., "Hamburg, Germany").
    public let name: String
    /// Number of items in this cluster.
    public let itemCount: Int
    /// Earliest item timestamp.
    public let dateRangeStart: Date?
    /// Latest item timestamp.
    public let dateRangeEnd: Date?
    /// Location name used for grouping (same as `name` for location-based clusters).
    public let locationName: String?
    /// Identifiers of all items in this cluster.
    public let itemIdentifiers: [String]
    /// First 3 identifiers (useful for preview thumbnails).
    public let previewIdentifiers: [String]

    public init(
        id: String,
        name: String,
        itemCount: Int,
        dateRangeStart: Date?,
        dateRangeEnd: Date?,
        locationName: String?,
        itemIdentifiers: [String],
        previewIdentifiers: [String]
    ) {
        self.id = id
        self.name = name
        self.itemCount = itemCount
        self.dateRangeStart = dateRangeStart
        self.dateRangeEnd = dateRangeEnd
        self.locationName = locationName
        self.itemIdentifiers = itemIdentifiers
        self.previewIdentifiers = previewIdentifiers
    }

    /// Formatted date range string (e.g., "May 9-12, 2025").
    public var dateRangeLabel: String {
        guard let start = dateRangeStart else { return "" }
        let calendar = Calendar.current

        let dayMonth = DateFormatter()
        dayMonth.dateFormat = "MMM d"

        let full = DateFormatter()
        full.dateFormat = "MMM d, yyyy"

        guard let end = dateRangeEnd, !calendar.isDate(start, inSameDayAs: end) else {
            return full.string(from: start)
        }

        if calendar.component(.year, from: start) == calendar.component(.year, from: end) {
            if calendar.component(.month, from: start) == calendar.component(.month, from: end) {
                let dayFormatter = DateFormatter()
                dayFormatter.dateFormat = "d"
                return "\(dayMonth.string(from: start))-\(dayFormatter.string(from: end)), \(calendar.component(.year, from: start))"
            }
            return "\(dayMonth.string(from: start)) - \(dayMonth.string(from: end)), \(calendar.component(.year, from: start))"
        }
        return "\(full.string(from: start)) - \(full.string(from: end))"
    }
}
