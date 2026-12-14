# BUILD PLAN — Lumen

## Current State
- Parallel library loading implemented in `MediaCatalogRepository.swift` (`withTaskGroup` across servers)
- `DiskCatalogCache` actor created with stale-while-revalidate pattern
- `MediaPerson` and `MediaDetailMetadata` models added to `UnifiedMediaModels.swift`
- `fetchItemDetail` added to both `JellyfinMediaClient` and `PlexMediaClient`
- `MediaDetailView.swift` redesigned with Infuse-style UI

## Pending
- [ ] Verify `xcodebuild` passes with 0 errors
- [ ] Verify all tests pass

## Key Files Map
- `Packages/LumenCore/Sources/LumenCore/Models/UnifiedMediaModels.swift` — Core data models
- `Packages/LumenCore/Sources/LumenCore/Services/MediaCatalogRepository.swift` — Parallel loading + cache integration
- `Packages/LumenCore/Sources/LumenCore/Services/DiskCatalogCache.swift` — New: disk cache actor
- `Sources/Features/Catalog/CatalogViewModel.swift` — Cache on init/load
- `Packages/LumenCore/Sources/LumenCore/Networking/JellyfinMediaClient.swift` — `fetchItemDetail`
- `Packages/LumenCore/Sources/LumenCore/Networking/PlexMediaClient.swift` — `fetchItemDetail`
- `Sources/Features/Detail/MediaDetailView.swift` — Full UI redesign

## Todo Checklist
- [x] Add `MediaPerson` struct to `UnifiedMediaModels.swift`
- [x] Add `MediaDetailMetadata` struct to `UnifiedMediaModels.swift`
- [x] Add `fetchItemDetail` to `JellyfinMediaClient.swift`
- [x] Add `fetchItemDetail` to `PlexMediaClient.swift`
- [x] Redesign `MediaDetailView.swift` with Infuse-style UI
- [x] Parallelize library loading with `withTaskGroup` in `MediaCatalogRepository.swift`
- [x] Create `DiskCatalogCache` actor
- [x] Update `CatalogViewModel.swift` to use disk cache on load
- [ ] Build and verify 0 errors
- [ ] Run tests and verify pass