//
//  GeoClusteringServicing.swift
//  GeoClusteringSDK
//

import Foundation

/// Main SDK protocol. Clusters geo-temporal items into location-named groups.
///
/// **Usage:**
/// ```swift
/// let service = GeoClusteringService()
/// let clusters = await service.clusterItems(items) { phase in
///     // update UI with progress
/// }
/// ```
public protocol GeoClusteringServicing: Sendable {

    /// Clusters items into location-based groups using time+GPS proximity.
    ///
    /// - Parameters:
    ///   - items: All items to cluster. Each must have a `timestamp`. Items without timestamps are ignored.
    ///            Items with GPS coordinates are clustered by location. Items without GPS are swept into
    ///            clusters whose date range they fall within.
    ///   - onProgress: Called on each phase change. Use to update a loading UI.
    ///                 Phases: `.preparing` → `.clustering` → `.resolvingLocations(progress:)` → `.buildingClusters`
    /// - Returns: Array of `GeoCluster` sorted by most recent first. Each has a city name, item count,
    ///           date range, and the identifiers of all items in it.
    func clusterItems(
        _ items: [GeoTemporalItem],
        onProgress: @escaping @Sendable (ClusteringPhase) -> Void
    ) async -> [GeoCluster]
}
