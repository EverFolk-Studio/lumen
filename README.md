<p align="center">
  <img src="assets/banner.png" alt="Lumen — EverFolk Studio" width="100%" />
</p>

# Lumen

Cliente multimedia nativo para **iPhone** e **iPad** (iOS 17+, Swift 6, SwiftUI) que unifica **Plex**, **Jellyfin**, **Audiobookshelf** y **Xtream Codes (TV en directo y EPG)** en una sola aplicación *OLED Cinema*, sin cuentas propias ni analíticas.

## Características principales

- **Home y Biblioteca Unificados:** *Seguir viendo* y búsqueda global entre Plex, Jellyfin y Audiobookshelf, con deduplicación automática por `TMDB` / `IMDb` y selector de fuente/versión.
- **Reproductor Direct Play (`KSPlayer`):** Reproducción directa de MKV, 4K/HDR, selección de pistas de audio y subtítulos, personalización de subtítulos, *Stats for Nerds*, PiP y AirPlay, con sincronización de progreso.
- **Audiolibros y Podcasts (`Audiobookshelf`):** Reproductor en segundo plano (`AVPlayer` + `MPNowPlayingInfoCenter`), soporte multi-pista, capítulos, marcadores, velocidad variable (`0.75×–2.0×`) y *Sleep Timer* con *fade out*.
- **TV en Directo (`Xtream Codes`):** Canales en directo, favoritos, recientes, ocultar categorías, guía EPG (*Ahora y Siguiente* + caché en disco) y zapping rápido.
- **Privacidad y Seguridad:** Credenciales guardadas exclusivamente en el **Keychain** del dispositivo, `NSPrivacyTracking: false`, exportación JSON y borrado total de datos locales.
- **Arquitectura Modular (`Packages/LumenCore`):** Lógica de red, modelos `Sendable`, unificador y seguridad aislados en un Swift Package local preparado para **tvOS**.

## Compilación en local

1. Instala [XcodeGen](https://github.com/yonaskolb/XcodeGen):
   ```bash
   brew install xcodegen
   ```
2. Copia la configuración local opcional:
   ```bash
   cp Local.xcconfig.example Local.xcconfig
   ```
   *(Edita `DEVELOPMENT_TEAM` si vas a firmar en dispositivo físico).*
3. Genera el proyecto Xcode y compila:
   ```bash
   xcodegen generate
   open Lumen.xcodeproj
   ```

## Privacidad y Contacto

Desarrollado por **EverFolk Studio**.  
Contacto: `contact@everfolkstudio.es` · DMCA: `copyright@everfolkstudio.es`
