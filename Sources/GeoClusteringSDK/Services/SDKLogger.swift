//
//  SDKLogger.swift
//  GeoClusteringSDK
//

import Foundation
import os.log

enum SDKLogger {

    private static let subsystem = "com.geoclusteringsdk"

    private static let geocoding = Logger(subsystem: subsystem, category: "Geocoding")
    private static let clustering = Logger(subsystem: subsystem, category: "Clustering")
    private static let chainExpansion = Logger(subsystem: subsystem, category: "ChainExpansion")

    static func logGeocoding(_ message: String) {
        #if DEBUG
        geocoding.debug("\(message)")
        #endif
    }

    static func logClustering(_ message: String) {
        #if DEBUG
        clustering.debug("\(message)")
        #endif
    }

    static func logChainExpansion(_ message: String) {
        #if DEBUG
        chainExpansion.debug("\(message)")
        #endif
    }
}
