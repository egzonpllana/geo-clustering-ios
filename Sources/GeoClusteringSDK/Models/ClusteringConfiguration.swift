//
//  ClusteringConfiguration.swift
//  GeoClusteringSDK
//

import Foundation

/// All tunable parameters for the SDK. Every parameter has a sensible default.
/// Override only what you need.
///
/// **Example — using defaults:**
/// ```swift
/// let service = GeoClusteringService() // uses ClusteringConfiguration()
/// ```
///
/// **Example — custom config:**
/// ```swift
/// var config = ClusteringConfiguration()
/// config.splitTimeThreshold = 12 * 3600  // split clusters on 12h gaps instead of 6h
/// config.suburbRadiusKm = 40             // wider search for parent cities
/// let service = GeoClusteringService(configuration: config)
/// ```
public struct ClusteringConfiguration: Sendable {

    // MARK: - Clustering

    /// How long a time gap between consecutive items triggers a new cluster.
    /// Items within this gap stay in the same cluster.
    /// - Default: 6 hours (21600 seconds)
    /// - Lower = more granular clusters (every outing is separate)
    /// - Higher = fewer clusters (whole days merge together)
    public var splitTimeThreshold: TimeInterval

    /// Maximum time gap between two clusters at the same location to merge them into one.
    /// Handles multi-day stays: Day 1 photos + sleep gap + Day 2 photos = one cluster.
    /// - Default: 48 hours (172800 seconds)
    public var mergeTimeThreshold: TimeInterval

    /// Distance in kilometers between consecutive items that triggers a new cluster.
    /// Items farther apart than this are in different clusters even if taken minutes apart.
    /// - Default: 50 km
    public var distanceThresholdKm: Double

    // MARK: - Chain Expansion

    /// Maximum time gap between consecutive items in a chain expansion.
    /// The chain algorithm walks through sorted items — if the next item is within this gap,
    /// it joins the chain. A 5-day trip chains together if there's at least one item per day.
    /// - Default: 24 hours (86400 seconds)
    public var chainGapSeconds: TimeInterval

    /// Maximum distance from the anchor location to include a candidate item in chain expansion.
    /// Items farther than this are excluded even if they're within the time chain.
    /// - Default: 50 km
    public var locationThresholdKm: Double

    // MARK: - Geocoding: Suburb Detection

    /// How far (km) to search for a larger parent city that should absorb the nearest small city.
    /// Also used as the radius for country detection (border vote).
    /// - Default: 30 km
    /// - Example: A photo in Lurup (8km from Hamburg center) → Hamburg absorbs Lurup within 30km.
    /// - Increase if border-area cities are misassigned to the wrong country.
    public var suburbRadiusKm: Double

    /// Minimum population ratio (parent / nearest) required for suburb absorption.
    /// Only applies when the parent city exceeds `metropolisThreshold`.
    /// - Default: 3.0 (parent must be 3x bigger)
    /// - Example: Hamburg (1.8M) / Lurup (36K) = 50x > 3x → absorbed.
    public var suburbPopulationRatio: Double

    /// Minimum population for a city to absorb smaller neighbors.
    /// Prevents small cities from incorrectly merging with each other.
    /// - Default: 100,000
    /// - Example: Vranje (56K) < 100K → cannot absorb Bujanovac. Hamburg (1.8M) > 100K → can absorb Lurup.
    public var metropolisThreshold: Int

    // MARK: - Initialization

    /// Creates a configuration with all defaults. Override individual properties as needed.
    ///
    /// - Parameters:
    ///   - splitTimeThreshold: Time gap to split clusters. Default: 6 hours.
    ///   - mergeTimeThreshold: Time gap to merge same-location clusters. Default: 48 hours.
    ///   - distanceThresholdKm: Distance to split clusters. Default: 50 km.
    ///   - chainGapSeconds: Max gap in chain expansion. Default: 24 hours.
    ///   - locationThresholdKm: Max distance for chain candidates. Default: 50 km.
    ///   - suburbRadiusKm: Search radius for parent cities and country detection. Default: 30 km.
    ///   - suburbPopulationRatio: Min population ratio for suburb absorption. Default: 3x.
    ///   - metropolisThreshold: Min population to absorb neighbors. Default: 100,000.
    public init(
        splitTimeThreshold: TimeInterval = 6 * 3600,
        mergeTimeThreshold: TimeInterval = 48 * 3600,
        distanceThresholdKm: Double = 50,
        chainGapSeconds: TimeInterval = 24 * 3600,
        locationThresholdKm: Double = 50,
        suburbRadiusKm: Double = 30,
        suburbPopulationRatio: Double = 3,
        metropolisThreshold: Int = 100_000
    ) {
        self.splitTimeThreshold = splitTimeThreshold
        self.mergeTimeThreshold = mergeTimeThreshold
        self.distanceThresholdKm = distanceThresholdKm
        self.chainGapSeconds = chainGapSeconds
        self.locationThresholdKm = locationThresholdKm
        self.suburbRadiusKm = suburbRadiusKm
        self.suburbPopulationRatio = suburbPopulationRatio
        self.metropolisThreshold = metropolisThreshold
    }
}
