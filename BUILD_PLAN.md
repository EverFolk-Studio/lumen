# Lumen — BUILD_PLAN

## Estado Actual
**M5 + Refactor Arquitectónico completados y verificados** en Simulador (`iPhone Duo`, `Swift 6.0` strict concurrency, **55/55 tests pasados en 9 suites**, **0 errores**). Arquitectura profundizada con `MediaCatalogRepository` + `MediaProvider`, `ServerSessionStore` y paquete local multiplataforma `Packages/LumenCore` (iOS 17 + tvOS 17 + macOS 14). Módulo legal/privacidad con datos de **EverFolk Studio** listo.

## Mapa de Archivos Clave
- `SPEC.md` — Especificación de producto, arquitectura y fases de Lumen (Everfolk Studio).
- `BUILD_PLAN.md` — Estado vivo, mapa de archivos y checklist de tareas.
- `project.yml` — Definición XcodeGen (`Lumen` + `LumenTests`, iOS 17+, iPhone & iPad, Swift 6). Dependencias SPM: `KSPlayer` + `FFmpegKit`, background audio activo.
- `Local.xcconfig.example` — Plantilla de configuración local (Team ID y Bundle ID).
- `Resources/PrivacyInfo.xcprivacy` — Privacy Manifest (`NSPrivacyTracking: false`, `UserDefaults` `CA92.1`).
- `Resources/Assets.xcassets` — Colores semánticos *OLED Cinema* e icono universal `1024x1024`.
- `Sources/App/LumenApp.swift` — Entry point SwiftUI con `ModelContainer` de SwiftData.
- `Sources/App/RootView.swift` — Navegación principal adaptativa (`TabView` en iPhone / `NavigationSplitView` en iPad).
- `Sources/Core/Theme/LumenTheme.swift` — Tokens de diseño *OLED Cinema* (negro profundo + ámbar `#F59E0B`).
- `Sources/Core/Security/KeychainService.swift` — Almacenamiento seguro `Sendable` de tokens en Keychain.
- `Packages/LumenCore/` — Swift Package local multiplataforma (`iOS 17`, `tvOS 17`, `macOS 14`) con modelos `Sendable`, clientes API (Plex, Jellyfin, Audiobookshelf, Xtream), `KeychainService`, `ServerSessionStore`, `MediaCatalogRepository`, `CatalogUnifier`, `DiskEPGCache` y `UserDataComplianceService`.
- `Sources/Features/Catalog/CatalogViewModel.swift` — ViewModel ligero (~165 líneas) conectado a `MediaCatalogRepository`.
- `Sources/Features/Legal/LegalInfoViews.swift` — Privacidad, Términos, canal DMCA (`copyright@everfolkstudio.es`), contacto (`contact@everfolkstudio.es`) y licencias OSS.
- `Sources/Core/Models/UnifiedMediaModels.swift` — Modelos `Sendable` (`UnifiedMediaItem`, `MediaSourceCopy`, `AudiobookItem`, `MediaLibrary`).
- `Sources/Core/Services/CatalogUnifier.swift` — Deduplicación por `tmdbID`, `imdbID` y fallback `título + año`.
- `Sources/Core/Networking/ServerURL.swift` — Normalización y validación de URLs de servidores.
- `Sources/Core/Networking/MediaServerSupport.swift` — Errores y utilidades compartidas de red.
- `Sources/Core/Networking/PlexAuthClient.swift` & `PlexMediaClient.swift` — Auth PIN + lectura de bibliotecas, Continue Watching y búsqueda.
- `Sources/Core/Networking/JellyfinAuthClient.swift` & `JellyfinMediaClient.swift` — Auth/Quick Connect + lectura de Resume, Latest y búsqueda.
- `Sources/Core/Networking/AudiobookshelfAuthClient.swift` & `AudiobookshelfMediaClient.swift` — Auth JWT + lectura de bibliotecas, en progreso y búsqueda.
- `Sources/Features/Catalog/CatalogViewModel.swift` & `MediaCards.swift` — Orquestación concurrente (`withTaskGroup`) y tarjetas reutilizables.
- `Sources/Features/Home/HomeView.swift` — Hero destacado, *Seguir viendo*, *Escuchando* y *Añadidos recientemente*.
- `Sources/Features/Library/LibraryView.swift` — Biblioteca filtrable por tipo/servidor y ordenación.
- `Sources/Features/Search/SearchView.swift` — Búsqueda unificada entre servidores.
- `Sources/Features/Detail/MediaDetailView.swift` & `AudiobookDetailView.swift` — Ficha de detalle con selector de copia/servidor y ficha de audiolibro.
- `Sources/Features/Servers/ServersViewModel.swift`, `ServersView.swift`, `AddServerSheet.swift` — Gestión de servidores (Plex, Jellyfin, Audiobookshelf, Xtream Codes).
- `Sources/Core/Networking/XtreamModels.swift`, `XtreamAuthClient.swift`, `XtreamLiveClient.swift` — Auth, canales, categorías, EPG y URLs HLS/TS.
- `Sources/Core/Services/DiskEPGCache.swift` — Caché JSON en disco para EPG (TTL 25 min).
- `Sources/Features/LiveTV/LiveTVPreferencesStore.swift`, `LiveTVViewModel.swift`, `LiveTVView.swift`, `EPGGuideView.swift` — Pestaña `En Directo`, favoritos, recientes, ocultar categorías y guía EPG.
- `Sources/Core/Models/PlaybackModels.swift` — `PlaybackRequest` (VOD/live), pistas normalizadas, `PlayerStatsSnapshot` y `SubtitleAppearance`.
- `Sources/Core/Networking/PlaybackSyncClient.swift` — Builders testables de timeline Plex y `Sessions/Playing` Jellyfin.
- `Sources/Features/Player/LumenPlayerController.swift` — Sesión `KSPlayer` (`KSComplexPlayerLayer`), audio session, zapping con fallback, stats y sync.
- `Sources/Features/Player/KSPlayerView.swift` — `UIViewRepresentable` del surface + `AirPlayRoutePicker`.
- `Sources/Features/Player/VideoPlayerView.swift` — HUD full-screen, zapping rápido, selector de copia y velocidad.
- `Sources/Features/Player/StatsForNerdsOverlay.swift` / `SubtitleAppearanceSheet.swift` — Diagnóstico técnico y personalización de subtítulos.
- `Tests/LumenTests/LumenM1Tests.swift`, `LumenM2Tests.swift`, `LumenLiveTVTests.swift`, `LumenPlayerTests.swift`, `LumenAudiobookTests.swift` — Tests Swift Testing (`@Test`, `#expect`).
- `Sources/Core/Models/AudiobookPlaybackModels.swift` & `Sources/Core/Networking/AudiobookshelfPlaybackClient.swift` — Sesiones `/api/items/{id}/play`, capítulos, pistas, marcadores y sync.
- `Sources/Features/Audiobooks/AudiobookPlayerManager.swift`, `AudiobookPlayerView.swift`, `AudiobookMiniPlayerBar.swift` — Reproductor `AVPlayer` en segundo plano, pantalla bloqueada, *Sleep Timer* y mini-player.

## Tareas

### M1: Base del Proyecto & Conexión de Servidores
- [x] Crear `project.yml`, `Local.xcconfig.example`, `.gitignore` y `Resources/PrivacyInfo.xcprivacy` (XcodeGen, Swift 6, iOS 17+, iPhone & iPad).
- [x] Configurar tema OLED Cinema (`LumenTheme`), `KeychainService` y esquema `SwiftData` (`ServerConnection`).
- [x] Implementar autenticación **Plex** (PIN flow + listado de servidores).
- [x] Implementar autenticación **Jellyfin** (URL + credenciales y Quick Connect).
- [x] Implementar autenticación **Audiobookshelf** (URL + credenciales).
- [x] Crear pantalla de gestión de servidores y flujo inicial de onboarding.

### M2: Home Unificado, Biblioteca y Búsqueda
- [x] Definir modelos `Sendable` (`UnifiedMediaItem`, `MediaSourceCopy`, `AudiobookItem`) y `CatalogUnifier` (deduplicación por TMDB/IMDb).
- [x] Implementar endpoints de lectura (`Continue Watching`, bibliotecas, detalle, búsqueda) en `PlexClient`, `JellyfinClient` y `AudiobookshelfClient`.
- [x] Construir `HomeView`, `LibraryView`, `SearchView` y `MediaDetailView` adaptadas a iPhone y iPad (`NavigationSplitView` / `TabView`).

### M2.5: Live TV & Xtream Codes (desde Estadio TV)
- [x] Añadir `xtream` a `ServerKind` + `XtreamAuthClient` (`player_api.php`, estado de cuenta) y formulario en `AddServerSheet`.
- [x] Implementar `XtreamLiveClient` (categorías, canales, URLs HLS/TS), `DiskEPGCache` (XMLTV/`get_short_epg`) y gestión de favoritos/recientes/categorías ocultas.
- [x] Añadir pestaña `En Directo` (`LiveTVView` + `EPGGuideView` con *Ahora y Siguiente*) en `RootView` para iPhone e iPad.

### M3: Reproductor de Vídeo Direct Play
- [x] Integrar `KSPlayer` vía SPM en `project.yml` y crear `VideoPlayerView` con controles personalizados.
- [x] Añadir selector de copia/servidor, selector de pistas de audio/subtítulos (ASS/PGS/SRT) y `Stats for Nerds`.
- [x] Sincronizar progreso de reproducción con Plex y Jellyfin.
- [x] Live TV a pantalla completa con zapping (anterior/siguiente + drawer), EPG *Ahora* y fallback HLS → TS.
- [x] PiP, AirPlay, velocidad 0.5–2× y ajuste *aspect fill*.

### M4: Reproductor de Audiolibros (Audiobookshelf)
- [x] Implementar `AudiobookPlayerManager` (`AVPlayer` + `AVAudioSession` + `MPNowPlayingInfoCenter`).
- [x] Crear `AudiobookPlayerView` y `MiniPlayerBar` con capítulos, velocidad, marcadores y *Sleep Timer*.
- [x] Sincronizar progreso bidireccional con Audiobookshelf.

### M5: Tests & Verificación Local
- [x] Suite Swift Testing (`LumenM1Tests`, `LumenM2Tests`, `LumenLiveTVTests`, `LumenPlayerTests`, `LumenAudiobookTests`) — **52/52 tests pasados** en 8 suites.
- [x] Verificar build limpio (`0 warnings`, `0 errors`) y QA visual en Simulador (Modo Oscuro normal + Modo Claro *Dynamic Type* grande).
