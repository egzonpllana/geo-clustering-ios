//
//  GeoNamesServicing.swift
//  GeoClusteringSDK
//

import Foundation

/// Geocoding service that converts GPS coordinates to city names using an embedded database.
///
/// **Usage:**
/// ```swift
/// let geo = GeoNamesService()
/// if let city = geo.nearestCity(latitude: 48.2082, longitude: 16.3738) {
///     print(city.displayName) // "Vienna, Austria"
/// }
/// ```
public protocol GeoNamesServicing: Sendable {

    /// Returns the nearest city with suburb detection and country-aware border handling.
    /// Use for display-facing geocoding (event names, UI labels).
    ///
    /// The algorithm:
    /// 1. Detects which country the coordinate is in (city count vote within `suburbRadiusKm`)
    /// 2. Finds the nearest city in that country
    /// 3. Checks if a metropolis (> `metropolisThreshold`) should absorb it
    ///
    /// - Parameters:
    ///   - latitude: GPS latitude in decimal degrees (e.g., 53.55).
    ///   - longitude: GPS longitude in decimal degrees (e.g., 9.99).
    /// - Returns: The resolved city, or nil if the database is empty.
    func nearestCity(latitude: Double, longitude: Double) -> GeoCity?

    /// Returns the raw geographically nearest city without any suburb detection or country logic.
    /// Fast — single KDTree lookup. Use for bulk operations where speed matters more than accuracy.
    ///
    /// - Parameters:
    ///   - latitude: GPS latitude in decimal degrees.
    ///   - longitude: GPS longitude in decimal degrees.
    /// - Returns: The nearest city by pure coordinate distance, or nil.
    func nearestCityRaw(latitude: Double, longitude: Double) -> GeoCity?
}
