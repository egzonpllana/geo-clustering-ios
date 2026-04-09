//
//  ClusteringPhase.swift
//  GeoClusteringSDK
//

import Foundation

/// Progress phases reported during clustering via the `onProgress` callback.
/// Use these to update a loading UI with contextual messages.
///
/// ```swift
/// service.clusterItems(items) { phase in
///     switch phase {
///     case .preparing:                      statusLabel.text = "Reading data..."
///     case .clustering:                     statusLabel.text = "Grouping items..."
///     case .resolvingLocations(let progress): progressBar.progress = progress
///     case .buildingClusters:               statusLabel.text = "Finalizing..."
///     }
/// }
/// ```
public enum ClusteringPhase: Equatable, Sendable {
    /// Initial setup — loading city database, preparing data.
    case preparing
    /// Splitting items into raw clusters by time and distance.
    case clustering
    /// Geocoding GPS coordinates to city names. `progress` is 0.0 to 1.0.
    case resolvingLocations(progress: Double)
    /// Building final clusters with chain expansion and no-GPS sweep.
    case buildingClusters
}
