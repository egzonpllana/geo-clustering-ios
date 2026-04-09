//
//  GeoUtils.swift
//  GeoClusteringSDK
//

import Foundation

public enum GeoUtils {

    /// Haversine distance between two coordinates in kilometers.
    public static func distanceInKm(lat1: Double, lng1: Double, lat2: Double, lng2: Double) -> Double {
        let earthRadiusKm: Double = 6371
        let dLat = (lat2 - lat1) * .pi / 180
        let dLng = (lng2 - lng1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) +
                cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) *
                sin(dLng / 2) * sin(dLng / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusKm * c
    }
}
