# ArtexClient

Clientes nativos (SwiftUI + WKWebView) para iPhone/iPad y Mac de una instancia de
[ARTEX](https://github.com/rbc33/artex) self-hosted.

## Instalar

**Mac (Homebrew)**

```bash
brew install --cask rbc33/artexclient/artexclient
```

**iPhone / iPad (SideStore)**: añade la source en Sources → +:

```
https://raw.githubusercontent.com/rbc33/ArtexClient/main/source.json
```

O instálala dentro de LiveContainer (no gasta hueco de app) con:

```
https://github.com/rbc33/ArtexClient/releases/latest/download/com.rbc33.artex.ipa
```

## Qué hace

- Sesión persistente (no hay que volver a iniciar sesión)
- Bloqueo con Face ID / Touch ID
- Pantalla de error con reintento si el servidor o Tailscale no responden
- Enlaces externos → navegador; descargas (informes, evidencias) → hoja de compartir (iOS) o ~/Descargas (Mac)
- Stream SSE de la actividad de los agentes en directo
- Web Inspector activado para depurar
- **iOS:** tira hacia abajo para recargar, agita el iPhone para abrir los ajustes
- **Mac:** ajustes con ⌘, · recargar ⌘R · atrás/adelante ⌘[ ⌘] · zoom ⌘+ ⌘- ⌘0

## Scripts

| Script | Qué hace |
|---|---|
| `./build-ipa.sh` | `.ipa` sin firmar → `build/com.rbc33.artex.ipa` |
| `./build-mac.sh [--open]` | App universal firmada ad-hoc + DMG → `build/ARTEX.dmg` |
| `./release.sh <versión> [notas]` | Sube versión, compila ambos, GitHub Release, `source.json` y cask del tap |
| `./update.sh [zip] [--delete]` | Aplica un `ArtexClient.zip` nuevo conservando versión y `source.json` |
| `host/setup-host.sh` | Configura el servidor (se ejecuta en rictow, ver abajo) |

Requisitos: `brew install xcodegen` (opcional `xcbeautify`).

SideStore deduce el bundle ID del nombre del archivo, por eso el `.ipa` se llama
`com.rbc33.artex.ipa`.

## Estructura

- `Sources/`: app iOS (`AppSettings.swift` y `LockManager.swift` se comparten con Mac)
- `Mac/`: app macOS
- `host/`: configuración del servidor
- `icon.png`: icono de la source de SideStore

## Servidor

ARTEX escucha en el 8787 (web, API y stream SSE en el mismo puerto). La idea es no exponerlo
en la LAN ni en el router y entrar solo por Tailscale con HTTPS.

Copia `host/setup-host.sh` al servidor y ejecútalo:

```bash
scp host/setup-host.sh ric@rictow:~/artex/
ssh ric@rictow 'cd ~/artex && ./setup-host.sh'
```

El script:

1. Deja `ARTEX_BIND_ADDR=127.0.0.1` en `.env` (con `--lan` lo mantiene en `0.0.0.0`).
2. Pone `ARTEX_TRUSTED_PROXIES=<gateway de Docker>/32`, para que el límite de 10 logins/minuto
   vea la IP real y no la del proxy (si no, un fallo bloquea a todos).
3. Recrea el contenedor y espera a `/api/health`.
4. Publica `https://<servidor>.<tailnet>.ts.net:8443` con `tailscale serve`. Usa el 8443 porque el
   443 ya es de Odysseus. Cambia el puerto con `--port`.

Hace copia de `.env` antes de tocarlo (`.env.bak.<fecha>`). Para deshacer el serve:
`./setup-host.sh --reset`.

Necesita HTTPS activado en la tailnet (admin de Tailscale → DNS → HTTPS Certificates).

### Qué poner en la app

| Desde | URL |
|---|---|
| iPhone (LiveContainer), o para tener micrófono o portapapeles | `https://rictow.<tailnet>.ts.net:8443` |
| Mac por Tailscale | lo mismo, o `http://rictow:8787` si usaste `--lan` |
| Mac en la LAN (`--lan`) | `http://192.168.0.100:8787` |

Si escribes un `*.ts.net` sin esquema, la app usa https aunque lleve puerto.

### A mano (sin el script)

```bash
# .env
ARTEX_BIND_ADDR=127.0.0.1
ARTEX_TRUSTED_PROXIES=$(docker network inspect artex_default --format '{{(index .IPAM.Config 0).Gateway}}')/32

docker compose up -d
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8787
```
