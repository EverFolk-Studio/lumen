<div align="center">
  <img src="https://raw.githubusercontent.com/EverFolk-Studio/lumen/main/assets/banner.png" alt="Lumen — EverFolk Studio" width="100%" />
</div>

<div align="center">
  <img src="docs/assets/logo.png" alt="Lumen Logo" width="128" height="128" style="border-radius: 28px;" />

  # Lumen

  **Cliente multimedia nativo para iPhone e iPad que unifica Plex, Jellyfin, Audiobookshelf y Xtream Codes (Live TV y EPG) en una sola app.**

  [🌐 Ver web del proyecto (GitHub Pages)](https://everfolk-studio.github.io/lumen/) · [📲 Instalar vía Sideload](https://everfolkstudio.es/sideload)

  ![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)
  ![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?style=flat-square&logo=apple&logoColor=white)
  ![Platforms](https://img.shields.io/badge/iOS%20%7C%20iPadOS-17.0%2B-1C1C1E?style=flat-square)
  ![Servers](https://img.shields.io/badge/Plex%20%7C%20Jellyfin%20%7C%20ABS%20%7C%20Xtream-F59E0B?style=flat-square)
  ![Version](https://img.shields.io/badge/Release-v0.1.0-22C55E?style=flat-square)
</div>

---

## Vistas de la aplicación

| Inicio (Dynamic Type) | Servidores, Privacidad y Derechos |
| :---: | :---: |
| <img src="docs/assets/screen-home.png" alt="Inicio Lumen" width="240" /> | <img src="docs/assets/screen-servers.png" alt="Servidores y Derechos" width="240" /> |

---

## Características principales

- **Home y Biblioteca Unificados:** *Seguir viendo* y búsqueda global entre **Plex**, **Jellyfin** y **Audiobookshelf**, con deduplicación automática por `TMDB` / `IMDb` y selector de fuente/versión.
- **Reproductor Direct Play (`KSPlayer`):** Reproducción directa de MKV, 4K/HDR, selección de pistas de audio y subtítulos, personalización de subtítulos, *Stats for Nerds*, PiP y AirPlay, con sincronización de progreso.
- **Audiolibros y Podcasts (`Audiobookshelf`):** Reproductor en segundo plano (`AVPlayer` + `MPNowPlayingInfoCenter`), soporte multi-pista, capítulos, marcadores, velocidad variable (`0.75×–2.0×`) y *Sleep Timer* con *fade out*.
- **TV en Directo (`Xtream Codes`):** Canales en directo, favoritos, recientes, ocultar categorías, guía EPG (*Ahora y Siguiente* + caché en disco) y zapping rápido.
- **Arquitectura Modular (`Packages/LumenCore`):** Lógica de red, modelos `Sendable`, `MediaCatalogRepository`, `ServerSessionStore`, unificador y seguridad aislados en un Swift Package local preparado para **tvOS**.

---

## Seguridad y Privacidad

- **Credenciales en Keychain:** Los tokens y contraseñas se almacenan cifrados exclusivamente en el Llavero de iOS (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- **Cero analíticas ni cookies:** `NSPrivacyTracking: false`, sin cuentas propias ni telemetría.
- **Control total de tus datos:** Exportación local en JSON (sin exponer secretos) y borrado total desde *Servidores > Tus datos y derechos*.

---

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

---

## Contacto y Legal

Desarrollado por **EverFolk Studio**.  
Contacto y privacidad: `contact@everfolkstudio.es` · DMCA: `copyright@everfolkstudio.es`
