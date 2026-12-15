# Lumen Watch Party Server

Micro-servidor WebSocket ligero (~20 MB RAM) para sincronizar salas de reproducción en **Lumen**.

## Despliegue rápido con Docker

```bash
docker build -t lumen-watch-party .
docker run -d --name lumen-watch-party --restart unless-stopped -p 8787:8787 lumen-watch-party
```

Expón el puerto `8787` detrás de tu proxy inverso (con soporte WebSocket activado) y configura la URL `wss://tu-dominio.com` dentro de **Lumen → Watch Party**.
