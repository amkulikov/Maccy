#!/usr/bin/env bash
set -euo pipefail

REPO="amkulikov/Maccy"
CERT_NAME="${LOCAL_CODESIGN_CERT:-Personal macOS Local}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
APP_NAME="Maccy.app"
DEST_APP="/Applications/${APP_NAME}"
DOWNLOAD_URL="https://github.com/${REPO}/releases/latest/download/Maccy.zip"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ensure_signing_cert() {
  if security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
    echo "==> Reusing existing code signing certificate: ${CERT_NAME}"
    return 0
  fi

  echo "==> Creating 10-year self-signed code signing certificate: ${CERT_NAME}"
  local cert_dir="${TMP_DIR}/cert"
  mkdir -p "$cert_dir"
  chmod 700 "$cert_dir"

  local cnf="${cert_dir}/openssl.cnf"
  local key="${cert_dir}/cert.key"
  local crt="${cert_dir}/cert.crt"
  local p12="${cert_dir}/cert.p12"
  local p12_pass
  p12_pass="$(/usr/bin/openssl rand -hex 24)"

  cat > "$cnf" <<EOF
[ req ]
default_bits       = 2048
distinguished_name = req_dn
x509_extensions    = codesign_ext
prompt             = no

[ req_dn ]
CN = ${CERT_NAME}

[ codesign_ext ]
basicConstraints = critical, CA:false
keyUsage         = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

  /usr/bin/openssl req -x509 -newkey rsa:2048 -sha256 -nodes \
    -keyout "$key" \
    -out "$crt" \
    -days 3650 \
    -config "$cnf" >/dev/null 2>&1

  /usr/bin/openssl pkcs12 -export \
    -inkey "$key" \
    -in "$crt" \
    -out "$p12" \
    -passout "pass:${p12_pass}" \
    -certpbe PBE-SHA1-3DES \
    -keypbe PBE-SHA1-3DES \
    -macalg sha1

  security import "$p12" \
    -k "$KEYCHAIN" \
    -P "$p12_pass" \
    -T /usr/bin/codesign \
    -T /usr/bin/security

  echo "==> Trusting certificate for code signing (macOS may prompt for password / Touch ID)..."
  security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$crt"

  if ! security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
    echo "Error: code signing identity \"${CERT_NAME}\" is not available in ${KEYCHAIN}." >&2
    exit 1
  fi
}

ZIP_PATH="${TMP_DIR}/Maccy.zip"
EXTRACT_DIR="${TMP_DIR}/extracted"
mkdir -p "$EXTRACT_DIR"

echo "==> Downloading latest personal Maccy release from ${DOWNLOAD_URL}..."
curl -fSL --retry 3 --retry-delay 2 "$DOWNLOAD_URL" -o "$ZIP_PATH"

echo "==> Extracting ${APP_NAME}..."
ditto -x -k "$ZIP_PATH" "$EXTRACT_DIR"

APP_SRC="${EXTRACT_DIR}/${APP_NAME}"
if [[ ! -d "$APP_SRC" ]]; then
  echo "Error: ${APP_NAME} was not found in downloaded archive." >&2
  exit 1
fi

echo "==> Stripping extended attributes..."
xattr -cr "$APP_SRC"

ensure_signing_cert

ENTITLEMENTS_FILE="${TMP_DIR}/Maccy.entitlements"
cat > "$ENTITLEMENTS_FILE" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.cs.disable-library-validation</key>
	<true/>
	<key>com.apple.security.files.user-selected.read-only</key>
	<true/>
</dict>
</plist>
EOF

echo "==> Signing ${APP_NAME} with \"${CERT_NAME}\"..."
if [[ -d "${APP_SRC}/Contents/Frameworks" ]]; then
  find "${APP_SRC}/Contents/Frameworks" -maxdepth 2 \( -name "*.framework" -o -name "*.dylib" \) -print0 |
    while IFS= read -r -d '' item; do
      codesign --force --timestamp=none --options runtime --sign "$CERT_NAME" "$item"
    done
fi
find "${APP_SRC}/Contents/MacOS" -maxdepth 1 -name "*.dylib" -print0 |
  while IFS= read -r -d '' dylib; do
    codesign --force --timestamp=none --options runtime --sign "$CERT_NAME" "$dylib"
  done

codesign --force --timestamp=none --options runtime \
  --entitlements "$ENTITLEMENTS_FILE" \
  --sign "$CERT_NAME" \
  "$APP_SRC"

echo "==> Verifying signature..."
codesign --verify --deep --strict "$APP_SRC"

if pgrep -x "Maccy" >/dev/null 2>&1; then
  echo "==> Stopping running Maccy..."
  osascript -e 'tell application "Maccy" to quit' >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5; do
    pgrep -x "Maccy" >/dev/null 2>&1 || break
    sleep 0.5
  done
  pkill -x "Maccy" >/dev/null 2>&1 || true
  sleep 0.5
fi

echo "==> Installing to ${DEST_APP}..."
if [[ -e "$DEST_APP" ]]; then
  rm -rf "$DEST_APP"
fi
ditto "$APP_SRC" "$DEST_APP"
xattr -cr "$DEST_APP"

echo "==> Launching ${DEST_APP}..."
open "$DEST_APP"
echo "==> Done! Maccy installed and signed with \"${CERT_NAME}\"."
