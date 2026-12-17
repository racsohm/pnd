#!/bin/sh
# Rota el log de MongoDB (pdnmx-mongo) sin reiniciarlo: copia comprimida + vaciado.
# Funciona porque mongod.conf usa logAppend: true. Pueden perderse las líneas
# escritas entre el fin de la copia y el vaciado.
# Cron (cada hora): 17 * * * * /dataismo/pnd/rotar-log-mongo.sh
# Uso manual: rotar-log-mongo.sh [--force]
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin

LOG="${MONGO_LOG:-/dataismo/pnd_tecali/database-test/mongodb/data/log/mongod.log}"
MAX_MB="${MAX_MB:-100}"   # rota al superar este tamaño
KEEP="${KEEP:-7}"         # copias comprimidas que se conservan

DIR=$(dirname "$LOG")
REG="$DIR/rotacion.log"
registrar() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$REG"; }

if [ ! -f "$LOG" ] || [ -L "$LOG" ]; then
  registrar "ERROR: no existe el log o es un enlace: $LOG"
  exit 1
fi

# Evita dos rotaciones simultáneas (el bloqueo se libera al terminar).
exec 9> "$DIR/.rotacion.lock"
flock -n 9 || exit 0

size=$(stat -c %s "$LOG")
[ "${1:-}" = "--force" ] || [ "$size" -gt $((MAX_MB * 1024 * 1024)) ] || exit 0

dest="$LOG.$(date +%Y%m%d-%H%M%S).gz"
tmp="$dest.tmp"
trap 'rm -f "$tmp"' EXIT

# Solo se vacía el log si la copia se creó y se verificó.
if gzip -c "$LOG" > "$tmp" && gzip -t "$tmp"; then
  mv "$tmp" "$dest"
  truncate -s 0 "$LOG"
  registrar "OK: $size bytes -> $(basename "$dest")"
else
  registrar "ERROR: falló la copia; el log no se vació"
  exit 1
fi

# Borra solo las copias creadas por este script, de la más antigua en adelante.
ls -1r "$LOG".[0-9]*-[0-9]*.gz | tail -n +$((KEEP + 1)) | while IFS= read -r viejo; do
  rm -f "$viejo"
done
