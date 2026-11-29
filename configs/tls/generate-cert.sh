#!/usr/bin/env bash
# Create the self-signed TLS certificate used by both lab.local virtual hosts.
# Run on web01: sudo ./generate-cert.sh
set -Eeuo pipefail

readonly CERT_DIR=/etc/nginx/ssl
readonly CERT_FILE="$CERT_DIR/lab.local.crt"
readonly KEY_FILE="$CERT_DIR/lab.local.key"

if (( EUID != 0 )); then
    printf 'Run this script with sudo.\n' >&2
    exit 2
fi

install -d -o root -g root -m 0700 "$CERT_DIR"
umask 077

openssl req -x509 -nodes -newkey rsa:2048 -sha256 -days 365 \
    -keyout "$KEY_FILE" \
    -out "$CERT_FILE" \
    -subj '/CN=app.lab.local' \
    -addext 'subjectAltName=DNS:app.lab.local,DNS:status.lab.local'

chmod 0600 "$KEY_FILE"
chmod 0644 "$CERT_FILE"

printf 'Created %s and %s\n' "$CERT_FILE" "$KEY_FILE"
openssl x509 -in "$CERT_FILE" -noout -subject -dates -ext subjectAltName
