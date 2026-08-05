#!/bin/bash
set -euo pipefail

IDENTITY_NAME="SoBreak Local Code Signing"
LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
TEMP_DIR="$(mktemp -d /tmp/sobreak-signing.XXXXXX)"
KEY_PATH="$TEMP_DIR/private-key.pem"
CERT_PATH="$TEMP_DIR/certificate.pem"
P12_PATH="$TEMP_DIR/identity.p12"
P12_PASSWORD="$(openssl rand -hex 24)"

cleanup() {
    # Keep generated private-key material out of the Trash in readable form.
    for sensitive_file in "$KEY_PATH" "$P12_PATH"; do
        if [ -f "$sensitive_file" ]; then
            file_size="$(stat -f '%z' "$sensitive_file")"
            if [ "$file_size" -gt 0 ]; then
                dd if=/dev/zero of="$sensitive_file" bs="$file_size" count=1 conv=notrunc 2>/dev/null || true
            fi
        fi
    done
    trash "$TEMP_DIR"
}
trap cleanup EXIT

trust_certificate() {
    echo "macOS may ask you to approve the certificate for code signing."
    security add-trusted-cert \
        -r trustRoot \
        -p codeSign \
        -k "$LOGIN_KEYCHAIN" \
        "$CERT_PATH"

    if ! security find-identity -v -p codesigning | grep -Fq "\"$IDENTITY_NAME\""; then
        echo "Error: '$IDENTITY_NAME' is not available to codesign after trust setup." >&2
        return 1
    fi
}

if security find-identity -v -p codesigning | grep -Fq "\"$IDENTITY_NAME\""; then
    echo "Code-signing identity already available: $IDENTITY_NAME"
    exit 0
fi

if security find-certificate -c "$IDENTITY_NAME" "$LOGIN_KEYCHAIN" >/dev/null 2>&1; then
    echo "Completing trust setup for the existing So Break identity..."
    security find-certificate -p -c "$IDENTITY_NAME" "$LOGIN_KEYCHAIN" > "$CERT_PATH"
    trust_certificate
    echo "Code-signing identity ready: $IDENTITY_NAME"
    exit 0
fi

echo "Creating dedicated So Break code-signing identity..."
openssl req -x509 -newkey rsa:3072 -sha256 -days 3650 -nodes \
    -keyout "$KEY_PATH" \
    -out "$CERT_PATH" \
    -subj "/CN=$IDENTITY_NAME/O=Peter Hartree/OU=SoBreak" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
    -addext "keyUsage=critical,digitalSignature,keyCertSign" \
    -addext "extendedKeyUsage=codeSigning" \
    >/dev/null 2>&1

openssl pkcs12 -legacy -export \
    -out "$P12_PATH" \
    -inkey "$KEY_PATH" \
    -in "$CERT_PATH" \
    -passout "pass:$P12_PASSWORD"

security import "$P12_PATH" \
    -k "$LOGIN_KEYCHAIN" \
    -P "$P12_PASSWORD" \
    -T /usr/bin/codesign

trust_certificate
echo "Code-signing identity ready: $IDENTITY_NAME"
