#!/bin/bash
# Amorceur generique du template GPU hebreu. Lit ICALL_FETCH_B64 (variable d'environnement de l'instance, posee a la location) =
# base64 d'un manifeste, une ligne par fichier :  chemin_absolu|octets|sha256_8_premiers_ou_-|url_presignee
# Un chemin commencant par `tar:` = archive extraite dans / puis /opt/icall-setup.sh execute si present. Idempotent (taille identique = saute).
# Ne jamais imprimer d'URL (elles sont des secrets a duree limitee).
set -uo pipefail
utils=/opt/supervisor-scripts/utils
. "${utils}/logging.sh" ""
. "${utils}/environment.sh"
t0=$(date +%s); log(){ echo "[icall-bootstrap +$(( $(date +%s) - t0 ))s] $*"; }
if [ -z "${ICALL_FETCH_B64:-}" ]; then log "ICALL_FETCH_B64 absent : rien a telecharger (machine nue)"; exit 0; fi
work=/workspace/.icall-fetch; mkdir -p "$work"
printf '%s' "$ICALL_FETCH_B64" | base64 -d > "$work/manifest" || { log "manifeste illisible"; exit 1; }
fetch_one() {
  IFS='|' read -r dest size sha url <<<"$1"
  local tarmode=0 target="$dest"
  case "$dest" in tar:*) tarmode=1; target="$work/$(basename "${dest#tar:}")";; esac
  if [ -f "$target" ] && [ "$(stat -c %s "$target")" = "$size" ]; then echo "= $(basename "$target") deja la"; return 0; fi
  mkdir -p "$(dirname "$target")"
  curl -fsS --retry 6 --retry-delay 2 --retry-all-errors --connect-timeout 10 -o "$target.part" "$url" || { echo "ECHEC telechargement $(basename "$target")"; return 1; }
  [ "$(stat -c %s "$target.part")" = "$size" ] || { echo "ECHEC taille $(basename "$target")"; return 1; }
  if [ "$sha" != "-" ]; then [ "$(sha256sum "$target.part" | cut -c1-${#sha})" = "$sha" ] || { echo "ECHEC sha $(basename "$target")"; return 1; }; fi
  mv "$target.part" "$target"; echo "+ $(basename "$target") $size octets"
}
export -f fetch_one; export work
grep -v '^\s*$' "$work/manifest" | xargs -d '\n' -P 4 -I{} bash -c 'fetch_one "$1"' _ {} || { log "TELECHARGEMENT EN ECHEC"; exit 1; }
log "fichiers recus"
while IFS='|' read -r dest size sha url; do
  case "$dest" in tar:*) tar -xzf "$work/$(basename "${dest#tar:}")" -C / || { log "archive illisible"; exit 1; };; esac
done < <(grep -v '^\s*$' "$work/manifest")
[ -x /opt/icall-setup.sh ] && { log "setup"; /opt/icall-setup.sh; rc=$?; log "setup rc=$rc"; exit $rc; }
log "termine (pas de setup)"
