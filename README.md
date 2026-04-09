# GeoClusteringSDK

An offline Swift SDK that clusters geo-temporal data into location-named groups. Works with any timestamped + geolocated items — photos, deliveries, check-ins, sensor readings, fitness activities, or anything with a date and optional GPS coordinates.

## The Problem

You have thousands of items with timestamps and GPS coordinates. You want to organize them into meaningful groups: "Hamburg, Germany — May 9-12" or "Vienna, Austria — Jun 16-18." Apple's `CLGeocoder` can resolve coordinates to city names, but it's rate-limited (50 requests/minute, 1.3s each) and requires network. For 8,000 items, that's nearly 3 hours of waiting.

## What This SDK Does

1. **Geocoding** — Converts GPS coordinates to city names instantly using an embedded database of 167,000 cities. No network. No API keys. No rate limits.

2. **Clustering** — Groups items into events by time and location. A 5-day trip becomes one cluster. A 6-hour gap or 50km jump starts a new one.

3. **Chain Expansion** — Given seed items from an existing group, finds all related items by chaining outward through time and location proximity.

## Requirements

- iOS 16+ / macOS 13+
- Swift 5.9+
- No external dependencies (KDTree is embedded internally)

## Installation

Copy the `GeoClusteringSDK` folder into your project and add it as a local Swift Package in Xcode.

---

## Quick Start

### Cluster items into groups

```swift
import GeoClusteringSDK

let items: [GeoTemporalItem] = [
    GeoTemporalItem(
        identifier: "item-1",
        timestamp: Date(),
        latitude: 53.55,
        longitude: 9.99
    ),
    // ... more items
]

let service = GeoClusteringService()
let clusters = await service.clusterItems(items) { phase in
    switch phase {
    case .preparing:          print("Preparing...")
    case .clustering:         print("Grouping items...")
    case .resolvingLocations(let p): print("Mapping cities: \(Int(p * 100))%")
    case .buildingClusters:   print("Finalizing...")
    }
}

for cluster in clusters {
    print("\(cluster.name) — \(cluster.itemCount) items")
    // "Hamburg, Germany — 220 items"
}
```

### Find related items (Chain Expansion)

```swift
let chainService = ChainExpansionService()

let related = chainService.findRelatedItems(
    allItems: allItems,
    seedDates: [existingItemDate],
    seedLocations: [(latitude: 53.55, longitude: 9.99)],
    excludeFilteredItems: true,
    existingIdentifiers: Set(alreadyUsedIds),
    existingTimestamps: Set(alreadyUsedDates)
)
```

### Geocode a single coordinate

```swift
let geo = GeoNamesService()
if let city = geo.nearestCity(latitude: 48.2082, longitude: 16.3738) {
    print(city.displayName) // "Vienna, Austria"
}
```

---

## Input & Output

### What you provide

`GeoTemporalItem` — one per item:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `identifier` | `String` | Yes | Unique ID |
| `timestamp` | `Date?` | Yes* | When this item occurred |
| `latitude` | `Double?` | No | GPS latitude (nil if no location) |
| `longitude` | `Double?` | No | GPS longitude |
| `isExcludable` | `Bool` | No | Generic filter flag (e.g., screenshots for photos) |

*Items without timestamps are excluded from clustering.

### What you get back

`GeoCluster` — one per discovered group:

| Field | Type | Description |
|-------|------|-------------|
| `name` | `String` | Location name (e.g., "Hamburg, Germany") |
| `itemCount` | `Int` | Number of items in this cluster |
| `dateRangeStart` | `Date?` | Earliest item timestamp |
| `dateRangeEnd` | `Date?` | Latest item timestamp |
| `dateRangeLabel` | `String` | Formatted range (e.g., "May 9-12, 2025") |
| `locationName` | `String?` | Same as `name` for location-based clusters |
| `itemIdentifiers` | `[String]` | All item identifiers |
| `previewIdentifiers` | `[String]` | First 3 identifiers (for previews) |

---

## Configuration

```swift
var config = ClusteringConfiguration()

// Clustering
config.splitTimeThreshold = 6 * 3600      // 6h gap splits a cluster
config.mergeTimeThreshold = 48 * 3600     // 48h merge window
config.distanceThresholdKm = 50           // 50km distance splits a cluster

// Chain expansion
config.chainGapSeconds = 24 * 3600        // 24h max gap in chain
config.locationThresholdKm = 50           // 50km radius

// Suburb detection & country detection
config.suburbRadiusKm = 30               // Search radius for parent cities and border vote
config.suburbPopulationRatio = 3          // Parent must have 3x population
config.metropolisThreshold = 100_000      // Only cities > 100K absorb suburbs

let service = GeoClusteringService(configuration: config)
```

---

## How It Works

### Geocoding

Embeds 167,000 cities from [GeoNames](https://geonames.org) in a ~6MB TSV file. A KDTree provides O(log N) nearest-neighbor lookup — geocoding 8,000 items takes ~1ms total.

**Country detection** uses a city-count vote within 30km to determine which country a coordinate belongs to. Population is the tiebreaker. This prevents border-area coordinates from resolving to the wrong country (e.g., a Kosovo mountain village resolving to a Montenegrin town because it's geographically closer).

**Suburb detection** ensures "Hamburg" instead of "Lurup" (a Hamburg district). Within the detected country, metropolises (> 100K population) absorb smaller cities within 30km if the ratio exceeds 3x. Small cities stay independent regardless of data quality.

### Clustering Pipeline

1. Sort items by timestamp
2. Split on 6h time gaps or 50km distance
3. Merge same-location clusters within 48h
4. Geocode each cluster (instant KDTree lookup)
5. Merge clusters with same city name within 48h
6. Pre-compute city names for all GPS items (O(1) lookups)
7. Chain rebuild per cluster from city center, verify city names
8. Sweep no-GPS items into established date ranges
9. Filter empty clusters

### Chain Expansion

Walks the sorted timeline forward and backward from seed timestamps. Any item within 24h of an already-included item joins the chain. A 5-day trip chains together from a single seed.

---

## Architecture

| Protocol | Purpose |
|----------|---------|
| `GeoClusteringServicing` | `clusterItems(_:onProgress:) async -> [GeoCluster]` |
| `ChainExpansionServicing` | `findRelatedItems(...) -> [GeoTemporalItem]` |
| `GeoNamesServicing` | `nearestCity(latitude:longitude:) -> GeoCity?` |

| Class | Thread Safety |
|-------|---------------|
| `GeoClusteringService` | `Sendable` — safe for concurrent use |
| `ChainExpansionService` | `Sendable` — stateless |
| `GeoNamesService` | `Sendable` — immutable tree + locked cache |

All services are protocol-backed for testability.

---

## Performance

| Operation | Complexity | Time (8K items, 167K cities) |
|-----------|-----------|-------------------------------|
| KDTree build | O(N log N) | ~100ms (once at init) |
| Single geocode | O(log N) | ~0.01ms |
| Pre-compute all city names | O(M log N) | ~100ms |
| Per-cluster chain filter | O(1) dict lookup | <1ms |
| Full pipeline | O(M log N + M*C) | 2-5 seconds |

---

## Updating the City Database

```bash
curl -O https://download.geonames.org/export/dump/cities1000.zip
unzip cities1000.zip
awk -F'\t' '{printf "%s\t%s\t%s\t%s\t%s\n", $2, $5, $6, $9, $15}' \
    cities1000.txt > geonames_cities.tsv
```

Replace `Sources/GeoClusteringSDK/Resources/geonames_cities.tsv` and rebuild.

---

## Debug Logging

The SDK logs via `os.log` in DEBUG builds only. Filter in Xcode console:

- **Subsystem**: `com.geoclusteringsdk`
- **Category `Geocoding`**: City loading, border vote decisions
- **Category `Clustering`**: Per-cluster results (GPS count, noGPS count, total)

No logs are emitted in release builds.

---

## License

- **GeoNames data**: [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/)
- **KDTree**: MIT License. Copyright (c) 2020 mathHeartCode UG.
