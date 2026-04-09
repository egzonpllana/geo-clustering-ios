//
//  ChainExpansionServicing.swift
//  GeoClusteringSDK
//

import Foundation

/// Finds items related to a set of seed items by chaining outward through time and location.
///
/// Starting from seed timestamps, expands forward and backward: any item within 24h of an
/// already-included item joins the chain. A 5-day trip chains together from a single seed.
///
/// **Usage:**
/// ```swift
/// let service = ChainExpansionService()
/// let related = service.findRelatedItems(
///     allItems: libraryItems,
///     seedDates: [existingItemDate],
///     seedLocations: [(latitude: 53.55, longitude: 9.99)],
///     excludeFilteredItems: true,
///     existingIdentifiers: Set(alreadyUsedIds),
///     existingTimestamps: Set(alreadyUsedDates)
/// )
/// ```
public protocol ChainExpansionServicing: Sendable {

    /// Finds items from `allItems` that are related to the seed items.
    ///
    /// - Parameters:
    ///   - allItems: The full dataset to search through (e.g., entire photo library).
    ///   - seedDates: Timestamps of the items you already have. The chain expands from these.
    ///                Must not be empty — returns [] if no seeds.
    ///   - seedLocations: GPS coordinates of the items you already have. Used to filter
    ///                    candidates by proximity (`locationThresholdKm`). Pass empty array
    ///                    to skip location filtering (time-only matching).
    ///   - excludeFilteredItems: When true, items with `isExcludable = true` are excluded.
    ///                           For photos, this filters out screenshots.
    ///   - existingIdentifiers: Identifiers of items to skip (already used / already in event).
    ///   - existingTimestamps: Timestamps of items to flag as probable duplicates.
    ///                         Items within 1 second of any timestamp here are marked
    ///                         as duplicates (shown but not pre-selected).
    /// - Returns: Result containing matching items sorted by timestamp and probable duplicate identifiers.
    func findRelatedItems(
        allItems: [GeoTemporalItem],
        seedDates: [Date],
        seedLocations: [(latitude: Double, longitude: Double)],
        excludeFilteredItems: Bool,
        existingIdentifiers: Set<String>,
        existingTimestamps: Set<Date>
    ) -> ChainExpansionResult
}
