//
//  GeoTemporalItem.swift
//  GeoClusteringSDK
//

import Foundation

/// The input model for the SDK. Represents any timestamped, optionally geolocated item.
///
/// Can represent photos, deliveries, check-ins, sensor readings, fitness activities — anything
/// with a date and optional GPS coordinates.
///
/// **Example:**
/// ```swift
/// let item = GeoTemporalItem(
///     identifier: "photo-123",       // unique ID for this item
///     timestamp: Date(),             // when it happened
///     latitude: 53.55,               // GPS lat (nil if unknown)
///     longitude: 9.99,               // GPS lng (nil if unknown)
///     isExcludable: false            // true = can be filtered out (e.g., screenshots)
/// )
/// ```
public struct GeoTemporalItem: Sendable, Equatable {

    /// Unique identifier for this item. Used for deduplication and result mapping.
    /// For photos, this is typically the PHAsset localIdentifier.
    public let identifier: String

    /// When this item was created or captured. Items without timestamps are excluded from clustering.
    public let timestamp: Date?

    /// GPS latitude in decimal degrees (e.g., 53.55 for Hamburg). Nil if no location data.
    public let latitude: Double?

    /// GPS longitude in decimal degrees (e.g., 9.99 for Hamburg). Nil if no location data.
    public let longitude: Double?

    /// Generic filter flag. When the `excludeFilteredItems` parameter is true in chain expansion,
    /// items with `isExcludable = true` are excluded from results.
    /// For photos, this maps to "is screenshot." For other domains, use as needed.
    public let isExcludable: Bool

    /// - Parameters:
    ///   - identifier: Unique ID for this item (e.g., PHAsset localIdentifier, database ID).
    ///   - timestamp: When this item occurred. Nil items are excluded from clustering.
    ///   - latitude: GPS latitude in decimal degrees. Nil if no location.
    ///   - longitude: GPS longitude in decimal degrees. Nil if no location.
    ///   - isExcludable: If true, this item can be optionally filtered out. Defaults to false.
    public init(
        identifier: String,
        timestamp: Date?,
        latitude: Double?,
        longitude: Double?,
        isExcludable: Bool = false
    ) {
        self.identifier = identifier
        self.timestamp = timestamp
        self.latitude = latitude
        self.longitude = longitude
        self.isExcludable = isExcludable
    }

    /// Whether this item has GPS coordinates.
    public var hasLocation: Bool {
        latitude != nil && longitude != nil
    }
}
