# Lumen — Especificación de Producto y Arquitectura (SPEC)

**Organización:** Everfolk Studio  
**Plataformas Fase 1 (MVP):** iPhone & iPad (`iOS 17.0+`, `TARGETED_DEVICE_FAMILY: "1,2"`)  
**Plataformas Fase 2+:** Apple TV (`tvOS 17.0+`)  
**Stack:** Swift 6.0 (`SWIFT_STRICT_CONCURRENCY: complete`), SwiftUI, `@Observable`, SwiftData, Keychain, `KSPlayer` (FFmpeg + Metal), `AVPlayer` + `MPNowPlayingInfoCenter`.

---

## 1. Visión del Producto
**Lumen** unifica servidores multimedia personales (**Plex**, **Jellyfin**, **Audiobookshelf** y **Xtream Codes** para TV en directo) en una sola aplicación nativa para iPhone y iPad, con reproducción directa (*Direct Play*) sin transcodificación para vídeo 4K/HDR, TV en directo con guía EPG y un reproductor dedicado de audiolibros y podcasts.

### Principios de Diseño (Apple HIG + OLED Cinema)
- **Estética OLED Cinema (`dark-mode-oled`):** Fondo negro profundo (`#000000`) y superficies elevadas (`#121212` / `#1C1C1E`) con acento cálido ámbar/oro (`#F59E0B`) inspirado en la luz de un proyector. Soporte nativo también de Modo Claro del sistema mediante tokens semánticos.
- **Anti-Genérico:** Sin tarjetas idénticas ni emojis como iconos. Jerarquía visual guiada por pósters/backdrops cinematográficos, tipografía SF Pro (`Dynamic Type`), materiales translúcidos (`.ultraThinMaterial`) en barra inferior/mini-player, y respuesta háptica (`.sensoryFeedback`).
- **iPad & iPhone Adaptativo:** `TabView` con barra flotante en iPhone y `NavigationSplitView` / barra lateral colapsable en iPad.
- **Privacidad Total:** Cero cuentas propias de Lumen, cero analíticas ni telemetría (`NSPrivacyTracking: false`). Credenciales y tokens almacenados exclusivamente en el **Keychain** del dispositivo.

---

## 2. Arquitectura Modular (Preparada para tvOS)

Separación estricta entre lógica de negocio/red (`LumenCore`, futuro Swift Package local compartido con `tvOS`) y UI (`LumenApp`):

1. **`LumenCore` (Capa de Dominio, Red y Caché):**
   - `MediaServerProvider` (protocolo `Sendable`): interfaz común para Plex, Jellyfin y Audiobookshelf.
   - Conectores independientes:
     - `PlexClient`: autenticación vía Plex PIN (`plex.tv/api/v2/pins`), descubrimiento de servidores (`resources`), bibliotecas, *On Deck / Continue Watching*, búsqueda, detalle, stream directo y reporte de progreso (`timeline`).
     - `JellyfinClient`: autenticación por URL + credenciales o *Quick Connect*, bibliotecas, *Resume*, búsqueda, detalle, stream directo (`static=true`) y reporte de progreso (`/Sessions/Playing/Progress`).
     - **`AudiobookshelfClient`:** autenticación por URL + login (`/login`), bibliotecas de audiolibros/podcasts, capítulos, marcadores y sincronización bidireccional (`/api/me/progress/{id}`).
     - **`XtreamClient`:** autenticación por `serverURL + username + password` (`player_api.php`), estado de cuenta, categorías y canales en directo (`get_live_categories`, `get_live_streams`), favoritos/recientes/ocultar categorías y guía EPG (`get_short_epg` / XMLTV con caché en disco).
   - **Motor de Unificación (`CatalogUnifier`):**
     - Normaliza ítems a modelos `Sendable` (`UnifiedMediaItem`, `MediaSourceCopy`).
     - Cruza `tmdbId` / `imdbId` (o título + año como fallback) para fusionar películas/series repetidas entre Plex y Jellyfin en una única ficha con múltiples fuentes seleccionables al reproducir.
   - **Almacenamiento Local:**
     - `SwiftData` para caché de catálogo, progreso offline y preferencias de servidor.
     - `KeychainService` para tokens de acceso y credenciales.

2. **`LumenPlayer` (Reproducción):**
   - **Vídeo (*Direct Play*):** Basado en **`KSPlayer`** (FFmpeg + Metal) para MKV, MP4, HEVC, 4K, HDR10, Dolby Vision, audio multicanal y subtítulos embebidos/externos (ASS, PGS, SRT) con personalización de tamaño/color/fuente.
   - **Audio (Audiolibros & Podcasts):** `AVPlayer` + `AVAudioSession` (`.playback`) + `MPNowPlayingInfoCenter` para reproducción en segundo plano, controles en pantalla bloqueada, velocidad (`0.75x`–`2.5x`), salto por capítulos y temporizador de apagado (*Sleep Timer* con *fade out*).

3. **`LumenUI` (Vistas SwiftUI + ViewModels `@MainActor @Observable`):**
   - **Home Unificado:** Hero destacado, fila *Seguir viendo* (Plex + Jellyfin), fila *Siguiendo escucha* (Audiobookshelf), *Añadidos recientemente* por biblioteca y mini-reproductor de audio persistente.
   - **Biblioteca:** Filtros por tipo (Películas, Series, Audiolibros, Podcasts), servidor y ordenación.
   - **Búsqueda Global:** Consulta simultánea en los servidores conectados y agrupación de resultados duplicados.
   - **Detalle de Vídeo:** Backdrop, metadatos, reparto, selector de versión/servidor (si hay más de una copia) y botón *Reproducir*.
   - **Reproductor de Audiolibro:** Portada grande, capítulo actual, barra de progreso de capítulo y total, marcadores, capítulos y temporizador.
   - **Servidores y Ajustes:** Alta/edición de servidores (Plex PIN, Jellyfin Quick Connect / URL, Audiobookshelf URL), estado de conexión y ajustes de reproducción.

---

## 3. Fases de Entrega

- **M1 — Base del Proyecto + Gestión de Servidores:** `project.yml` (XcodeGen), `PrivacyInfo.xcprivacy`, diseño base OLED Cinema, Keychain y onboarding/conexión de Plex, Jellyfin y Audiobookshelf.
- **M2 — Home Unificado, Biblioteca y Búsqueda:** Modelos `Sendable` + SwiftData, clientes API de lectura, unificador de catálogo y vistas adaptativas iPhone/iPad.
- **M3 — Reproductor Direct Play (Vídeo):** Integración de `KSPlayer` vía SPM, selector de copia/servidor, pistas de audio/subtítulos, *Stats for Nerds* y sincronización de progreso.
- **M4 — Reproductor de Audiolibros (Audiobookshelf):** Reproductor en segundo plano, capítulos, marcadores, *sleep timer*, mini-player y sincronización de progreso.
- **M5 — Pulido, Verificación Visual y Tests:** Swift Testing (`@Test`, `#expect`), verificación en Modo Claro/Oscuro y Dynamic Type en Simulador iPhone/iPad.
- **Futuro (Post-MVP):** Target `tvOS` (Apple TV con emparejamiento QR desde iPhone), descargas offline, panel Admin desde la app y soporte Navidrome.
