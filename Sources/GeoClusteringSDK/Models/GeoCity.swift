//
//  GeoCity.swift
//  GeoClusteringSDK
//

import Foundation

public struct GeoCity: Sendable, Equatable {
    public let name: String
    public let countryCode: String
    public let latitude: Double
    public let longitude: Double
    public let population: Int

    public init(name: String, countryCode: String, latitude: Double, longitude: Double, population: Int) {
        self.name = name
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.population = population
    }

    public var fullCountryName: String? {
        Locale.current.localizedString(forRegionCode: countryCode)
    }

    public var displayName: String {
        if let country = fullCountryName {
            return "\(name), \(country)"
        }
        return "\(name), \(countryCode)"
    }
}
