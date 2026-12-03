#!/usr/bin/env bash
# Create the self-signed TLS certificate used by both lab.local virtual hosts.
# Run on web01: sudo ./generate-cert.sh
set -Eeuo pipefail

readonly SCRIPT_NAME="${0##*/}"
readonly CERT_DIR=/etc/nginx/ssl
readonly CERT_FILE="$CERT_DIR/lab.local.crt"
readonly KEY_FILE="$CERT_DIR/lab.local.key"

usage() {
    cat <<EOF
Usage: sudo ${SCRIPT_NAME} [-h|--help]

Create a self-signed RSA 2048 certificate (365 days) with SAN for
app.lab.local and status.lab.local:
  certificate: ${CERT_FILE}  (0644)
  private key: ${KEY_FILE}  (0600, root only)
Then run: sudo nginx -t && sudo systemctl reload nginx
EOF
}

# Report the failing line instead of failing silently.
on_error() {
    local exit_code=$? line=$1
    printf '%s: error at line %s (exit %s)\n' "$SCRIPT_NAME" "$line" "$exit_code" >&2
    exit "$exit_code"
}
trap 'on_error $LINENO' ERR

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    '') ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
esac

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
