#!/usr/bin/env bash
# Prepara el servidor (rictow) para ArtexClient:
#   · ARTEX publicado solo en 127.0.0.1:8787 (no expuesto en la LAN)
#   · HTTPS por Tailscale con `tailscale serve` en un puerto propio (443 ya es de Odysseus)
#   · ARTEX_TRUSTED_PROXIES = gateway de Docker, para que el rate limit del login vea la IP real
#
# Se ejecuta EN EL SERVIDOR, dentro o fuera de la carpeta de ARTEX:
#   ./setup-host.sh [--dir ~/artex] [--port 8443] [--lan] [--reset]
#     --dir    carpeta de ARTEX con docker-compose.yml y .env (por defecto ~/artex)
#     --port   puerto HTTPS en la tailnet (por defecto 8443)
#     --lan    mantiene ARTEX también en 0.0.0.0:8787 (acceso http directo desde la LAN)
#     --reset  quita el `tailscale serve` de ese puerto y sale
# Para otro compose (p. ej. docker-compose.ghcr.yml): COMPOSE_FILE=docker-compose.ghcr.yml ./setup-host.sh
set -euo pipefail

ARTEX_DIR="$HOME/artex"
HTTPS_PORT=8443
LOCAL_PORT=8787
LAN=0
RESET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)   ARTEX_DIR="$2"; shift 2 ;;
    --port)  HTTPS_PORT="$2"; shift 2 ;;
    --lan)   LAN=1; shift ;;
    --reset) RESET=1; shift ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "❌ Opción desconocida: $1"; exit 1 ;;
  esac
done

for cmd in docker tailscale curl python3; do
  command -v "$cmd" >/dev/null || { echo "❌ Falta $cmd"; exit 1; }
done

if [[ $RESET -eq 1 ]]; then
  sudo tailscale serve --https="$HTTPS_PORT" off
  echo "✅ tailscale serve :$HTTPS_PORT desactivado"
  exit 0
fi

# Si se lanza desde la carpeta de ARTEX, úsala
[[ -f docker-compose.yml && -f .env && "$ARTEX_DIR" == "$HOME/artex" ]] && ARTEX_DIR="$PWD"
cd "$ARTEX_DIR"
[[ -f docker-compose.yml ]] || { echo "❌ No hay docker-compose.yml en $ARTEX_DIR (usa --dir)"; exit 1; }
[[ -f .env ]] || { echo "❌ No hay .env en $ARTEX_DIR (cp .env.example .env y rellénalo)"; exit 1; }

BACKUP=".env.bak.$(date +%Y%m%d-%H%M%S)"
cp .env "$BACKUP"
echo "▶︎ Copia de seguridad: $ARTEX_DIR/$BACKUP"

# Pone KEY=VALUE en .env (sustituye la línea, también si está comentada)
set_env() {
  local key="$1" val="$2"
  if grep -qE "^[#[:space:]]*$key=" .env; then
    sed -i -E "0,/^[#[:space:]]*$key=.*/s||$key=$val|" .env
  else
    printf '%s=%s\n' "$key" "$val" >> .env
  fi
  echo "   $key=$val"
}

# --- 1. Bind -----------------------------------------------------------------
echo "▶︎ .env"
if [[ $LAN -eq 1 ]]; then
  set_env ARTEX_BIND_ADDR 0.0.0.0
else
  set_env ARTEX_BIND_ADDR 127.0.0.1
fi

# --- 2. Gateway de Docker como proxy de confianza ----------------------------
# tailscale serve → 127.0.0.1:8787 → docker-proxy: ARTEX ve la conexión desde el gateway del bridge
docker compose up -d >/dev/null
CID="$(docker compose ps -q artex)"
[[ -n "$CID" ]] || { echo "❌ El contenedor artex no está levantado (docker compose ps)"; exit 1; }
GATEWAY="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.Gateway}} {{end}}' "$CID" | awk '{print $1}')"
[[ -n "$GATEWAY" ]] || { echo "❌ No se pudo leer el gateway de la red de Docker"; exit 1; }
set_env ARTEX_TRUSTED_PROXIES "$GATEWAY/32"

echo "▶︎ Recreando ARTEX con la nueva configuración"
docker compose up -d

echo -n "▶︎ Esperando a ARTEX en 127.0.0.1:$LOCAL_PORT "
for _ in $(seq 1 60); do
  if curl -fsS -o /dev/null "http://127.0.0.1:$LOCAL_PORT/api/health"; then echo "✔︎"; break; fi
  echo -n "."; sleep 2
done
curl -fsS -o /dev/null "http://127.0.0.1:$LOCAL_PORT/api/health" || { echo; echo "❌ ARTEX no responde (docker compose logs -f artex)"; exit 1; }

# --- 3. HTTPS por Tailscale ---------------------------------------------------
# Puerto propio: el 443 ya lo usa `tailscale serve --bg 7000` de Odysseus.
# tailscale serve no bufferiza text/event-stream, así que el stream SSE de ARTEX funciona.
echo "▶︎ tailscale serve :$HTTPS_PORT → 127.0.0.1:$LOCAL_PORT"
sudo tailscale serve --bg --https="$HTTPS_PORT" "http://127.0.0.1:$LOCAL_PORT"

DNS="$(tailscale status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')"
URL="https://$DNS:$HTTPS_PORT"

echo -n "▶︎ Probando $URL "
if curl -fsS -o /dev/null --max-time 20 "$URL/api/health"; then
  echo "✔︎"
else
  echo "⚠︎ aún no responde (el primer certificado de Tailscale tarda unos segundos)"
fi

echo
echo "✅ Listo. En ArtexClient (iPhone y Mac) pon:"
echo "   $URL"
[[ $LAN -eq 1 ]] && echo "   (o desde la LAN: http://<ip-del-servidor>:$LOCAL_PORT)"
echo
sudo tailscale serve status
