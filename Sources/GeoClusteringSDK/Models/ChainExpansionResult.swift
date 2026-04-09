//
//  ChainExpansionResult.swift
//  GeoClusteringSDK
//

import Foundation

/// Result of chain expansion containing matched items and probable duplicate identifiers.
public struct ChainExpansionResult: Sendable {

    /// All matched items sorted by timestamp.
    public let items: [GeoTemporalItem]

    /// Identifiers of items that matched an existing timestamp within 10ms.
    /// These are probable duplicates already uploaded via a different path.
    public let probableDuplicateIdentifiers: Set<String>
}
