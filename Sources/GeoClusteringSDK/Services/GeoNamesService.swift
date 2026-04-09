//
//  GeoNamesService.swift
//  GeoClusteringSDK
//

import Foundation
import KDTreeInternal

public final class GeoNamesService: GeoNamesServicing, @unchecked Sendable {

    // MARK: - Properties

    private let tree: KDTree<GeoCityPoint>
    private let config: ClusteringConfiguration
    private var resolvedCityCache: [String: GeoCity] = [:]
    private let cacheLock = NSLock()

    // MARK: - Initialization

    public init(configuration: ClusteringConfiguration = .init()) {
        self.config = configuration
        self.tree = Self.loadTree()
    }

    // MARK: - GeoNamesServicing

    public func nearestCity(latitude: Double, longitude: Double) -> GeoCity? {
        let cacheKey = "\(Int(latitude * 1000)),\(Int(longitude * 1000))"

        cacheLock.lock()
        if let cached = resolvedCityCache[cacheKey] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let query = GeoCityPoint(name: "", countryCode: "", latitude: latitude, longitude: longitude, population: 0)

        let candidates = tree.nearestK(100, to: query)
        guard let nearest = candidates.first else { return nil }

        // Step 1: Determine which country this coordinate belongs to.
        // City count vote with population tiebreaker.
        // More cities from a country = that country wins.
        // On tie: the country with higher total population wins.
        let candidatesInRadius = candidates.filter { candidate in
            GeoUtils.distanceInKm(
                lat1: latitude, lng1: longitude,
                lat2: candidate.latitude, lng2: candidate.longitude
            ) <= config.suburbRadiusKm
        }

        var countryCounts: [String: Int] = [:]
        var countryPopulations: [String: Int] = [:]
        for c in candidatesInRadius {
            countryCounts[c.countryCode, default: 0] += 1
            countryPopulations[c.countryCode, default: 0] += max(c.population, 1)
        }

        let detectedCountry = countryCounts.max { a, b in
            if a.value != b.value { return a.value < b.value }
            return (countryPopulations[a.key] ?? 0) < (countryPopulations[b.key] ?? 0)
        }?.key ?? nearest.countryCode

        if nearest.countryCode != detectedCountry || countryCounts.count > 1 {
            let voteSummary = countryCounts.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
            SDKLogger.logGeocoding("Border vote at (\(latitude), \(longitude)): nearest=\(nearest.name)(\(nearest.countryCode)), votes=[\(voteSummary)], detected=\(detectedCountry)")
        }

        // Step 2: Find the nearest city in the detected country.
        // nearestK returns candidates sorted by distance, so .first is the closest.
        let sameCountryCandidates = candidates.filter { $0.countryCode == detectedCountry }

        var chosen: GeoCityPoint
        if let nearestInCountry = sameCountryCandidates.first {
            chosen = nearestInCountry
        } else {
            chosen = nearest
        }

        // Step 3: Suburb absorption — if a much larger city in the same country
        // is nearby, promote to it. Only for metropolises (> 100K).
        // Two-pass: first by ratio threshold, then by largest-metropolis-wins
        // for cases like Pest/Budapest where both are metropolises but ratio < 3x.
        for candidate in candidates {
            guard candidate.countryCode == detectedCountry else { continue }
            let distKm = GeoUtils.distanceInKm(
                lat1: latitude, lng1: longitude,
                lat2: candidate.latitude, lng2: candidate.longitude
            )
            guard distKm <= config.suburbRadiusKm else { continue }
            guard candidate.population > chosen.population else { continue }
            guard candidate.population >= config.metropolisThreshold else { continue }
            let ratio = Double(candidate.population) / max(Double(chosen.population), 1)
            if ratio >= config.suburbPopulationRatio {
                SDKLogger.logGeocoding("Suburb '\(chosen.name)' -> '\(candidate.name)' (ratio: \(String(format: "%.1f", ratio))x, dist: \(String(format: "%.1f", distKm))km)")
                chosen = candidate
            } else if chosen.population >= config.metropolisThreshold {
                // Both are metropolises nearby — largest wins (e.g., Pest → Budapest)
                SDKLogger.logGeocoding("Metro merge '\(chosen.name)' -> '\(candidate.name)' (both >100K, dist: \(String(format: "%.1f", distKm))km)")
                chosen = candidate
            }
        }

        let result = GeoCity(
            name: chosen.name,
            countryCode: chosen.countryCode,
            latitude: chosen.latitude,
            longitude: chosen.longitude,
            population: chosen.population
        )

        cacheLock.lock()
        resolvedCityCache[cacheKey] = result
        cacheLock.unlock()

        return result
    }

    public func nearestCityRaw(latitude: Double, longitude: Double) -> GeoCity? {
        let query = GeoCityPoint(name: "", countryCode: "", latitude: latitude, longitude: longitude, population: 0)
        guard let nearest = tree.nearest(to: query) else { return nil }
        return GeoCity(
            name: nearest.name,
            countryCode: nearest.countryCode,
            latitude: nearest.latitude,
            longitude: nearest.longitude,
            population: nearest.population
        )
    }

    // MARK: - Private

    private static func loadTree() -> KDTree<GeoCityPoint> {
        guard let url = Bundle.module.url(forResource: "geonames_cities", withExtension: "tsv"),
              let data = try? String(contentsOf: url, encoding: .utf8) else {
            SDKLogger.logGeocoding("FATAL: Failed to load geonames_cities.tsv from Bundle.module")
            return KDTree(values: [])
        }

        var points: [GeoCityPoint] = []
        points.reserveCapacity(170_000)

        let lines = data.split(separator: "\n")
        SDKLogger.logGeocoding("Loaded \(lines.count) cities from geonames_cities.tsv")

        for line in lines {
            let fields = line.split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false)
            guard fields.count >= 5,
                  let lat = Double(fields[1]),
                  let lng = Double(fields[2]) else { continue }

            points.append(GeoCityPoint(
                name: String(fields[0]),
                countryCode: String(fields[3]),
                latitude: lat,
                longitude: lng,
                population: Int(fields[4]) ?? 0
            ))
        }

        return KDTree(values: points)
    }
}

// MARK: - GeoCityPoint

struct GeoCityPoint: KDTreePoint {

    let name: String
    let countryCode: String
    let latitude: Double
    let longitude: Double
    let population: Int

    static let dimensions = 2

    func kdDimension(_ dimension: Int) -> Double {
        dimension == 0 ? latitude : longitude
    }

    func squaredDistance(to otherPoint: GeoCityPoint) -> Double {
        let dist = GeoUtils.distanceInKm(
            lat1: latitude, lng1: longitude,
            lat2: otherPoint.latitude, lng2: otherPoint.longitude
        )
        return dist * dist
    }

    static func == (lhs: GeoCityPoint, rhs: GeoCityPoint) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}
