#!/usr/bin/env bash
# En un Mac con Xcode: compila la versión de release y la sube a TestFlight con la llave de la API de App Store Connect.
# Variables (en el CI salen de los secretos del repo):
#   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (ruta al .p8)   la llave de App Store Connect (rol App Manager o Admin)
#   RELOJ_TEAM        el Team ID de tu cuenta de Apple Developer (10 caracteres)
#   RELOJ_BUNDLE_ID   el bundle id de la app que creaste en App Store Connect (p. ej. com.tunombre.agentes)
#   TORRE_HOST        el dominio de la Torre, sin https:// (p. ej. torre-vps.vercel.app)   } opcionales: sin ellos la app
#   RELOJ_TOKEN       la llave de alcance «reloj» de la Torre                             } sale en modo demo
set -euo pipefail
cd "$(dirname "$0")/.."
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 RELOJ_TEAM RELOJ_BUNDLE_ID; do
  [ -n "${!v:-}" ] || { echo "Falta $v" >&2; exit 1; }
done
TORRE_HOST=${TORRE_HOST:-} RELOJ_TOKEN=${RELOJ_TOKEN:-}
if [ -z "$TORRE_HOST" ] || [ -z "$RELOJ_TOKEN" ]; then
  echo "Sin TORRE_HOST o RELOJ_TOKEN: la app sale en modo demo (agentes de ejemplo)."
fi
case "$RELOJ_TOKEN$TORRE_HOST" in *//* | *\"* | *\$*) echo "TORRE_HOST o RELOJ_TOKEN traen // \" o \$: no caben en un xcconfig" >&2; exit 1 ;; esac
command -v xcodegen >/dev/null || brew install xcodegen

umask 077
cat >Config/Secretos.xcconfig <<EOF
RELOJ_BUNDLE_ID = $RELOJ_BUNDLE_ID
RELOJ_TEAM = $RELOJ_TEAM
TORRE_HOST = $TORRE_HOST
RELOJ_TOKEN = $RELOJ_TOKEN
EOF
trap 'rm -f Config/Secretos.xcconfig' EXIT
xcodegen generate --quiet

NUM=${BUILD_NUM:-$(date -u +%y%m%d%H%M)}
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_P8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
rm -rf build/Agentes.xcarchive build/export
# Se archiva el contenedor de iPhone (AgentesStore), que lleva adentro la app del reloj: el reloj solo no se exporta.
xcodebuild -project Agentes.xcodeproj -scheme AgentesStore -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/Agentes.xcarchive CURRENT_PROJECT_VERSION="$NUM" "${AUTH[@]}" archive -quiet

cat >build/export.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$RELOJ_TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath build/Agentes.xcarchive -exportOptionsPlist build/export.plist \
  -exportPath build/export "${AUTH[@]}"
echo "Subida la versión 1.0 ($NUM). Aparece en TestFlight cuando Apple termina de procesarla (5 a 15 min)."
