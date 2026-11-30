#!/usr/bin/env bash
# ------------------------------------------------------------------
# setup-ufw.sh — Cấu hình tường lửa UFW cho VM1 (web01) và VM2 (backup01)
# Tác giả: Người 1 (Minh Thắng) | Ngày: 2026-11-30
# ------------------------------------------------------------------
# Chính sách: chặn mọi chiều vào, cho phép chiều ra, chỉ mở cổng cần thiết.
#
#   Cổng      VM1  VM2  Lý do
#   2222/tcp  x    x    SSH quản trị (đã chuyển khỏi 22); VM2 nhận rsync backup qua cổng này
#   80/tcp    x         HTTP, Nginx chỉ trả 301 sang HTTPS, không phục vụ nội dung
#   443/tcp   x         HTTPS cho app.lab.local và status.lab.local
#   22/tcp    (tạm)     Chỉ giữ trong lúc chuyển SSH sang 2222 (cờ -k)
#
# KHÔNG mở 5000 (Express) và 5432 (PostgreSQL): cả hai chỉ nghe 127.0.0.1,
# người dùng đi qua Nginx; mở ra là cho phép bỏ qua Nginx/TLS hoặc dò mật khẩu DB.
#
# Script chạy lại nhiều lần không sao (ufw allow/delete là idempotent).
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"

usage() {
    cat <<EOF
Cách dùng: sudo ${SCRIPT_NAME} -r <web|backup> [-k] [-h]

  -r web      Cấu hình cho VM1 web01  (mở 2222, 80, 443)
  -r backup   Cấu hình cho VM2 backup01 (chỉ mở 2222)
  -k          Giữ tạm cổng 22 (dùng khi SSH chưa chuyển sang 2222)
  -h          Hiển thị trợ giúp

Không có -k: script xóa luật cổng 22, nhưng chỉ khi sshd đã nghe ở 2222
(tránh tự khóa mình khỏi VM).
EOF
}

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }

on_error() {
    local exit_code=$? line=$1
    log "LỖI: ${SCRIPT_NAME} dừng ở dòng ${line} (mã ${exit_code})" >&2
    exit "${exit_code}"
}
trap 'on_error ${LINENO}' ERR

ROLE=""
KEEP_22=0

while getopts ":r:kh" opt; do
    case "${opt}" in
        r) ROLE="${OPTARG}" ;;
        k) KEEP_22=1 ;;
        h) usage; exit 0 ;;
        :) echo "Thiếu giá trị cho -${OPTARG}" >&2; usage; exit 2 ;;
        *) echo "Tuỳ chọn không hợp lệ: -${OPTARG}" >&2; usage; exit 2 ;;
    esac
done

case "${ROLE}" in
    web)    PORTS=("2222/tcp|SSH quan tri" "80/tcp|HTTP - chuyen huong 301 sang HTTPS" "443/tcp|HTTPS - app va status") ;;
    backup) PORTS=("2222/tcp|SSH quan tri va rsync backup") ;;
    *)      echo "Phải chọn -r web hoặc -r backup" >&2; usage; exit 2 ;;
esac

if [[ ${EUID} -ne 0 ]]; then
    echo "Cần chạy bằng sudo" >&2
    exit 1
fi
command -v ufw >/dev/null || { echo "Chưa cài ufw (sudo apt install ufw)" >&2; exit 1; }

main() {
    log "Cấu hình UFW cho vai trò '${ROLE}' (giữ cổng 22: ${KEEP_22})"

    ufw default deny incoming
    ufw default allow outgoing

    local entry port comment
    for entry in "${PORTS[@]}"; do
        port="${entry%%|*}"
        comment="${entry#*|}"
        ufw allow "${port}" comment "${comment}"
    done

    if (( KEEP_22 )); then
        ufw allow 22/tcp comment 'SSH tam thoi - dong sau khi doi cong'
    elif ss -tlnH 'sport = :2222' | grep -q .; then
        log "sshd đã nghe ở 2222 -> xóa luật cổng 22"
        ufw --force delete allow 22/tcp >/dev/null 2>&1 || true
    else
        log "CẢNH BÁO: sshd chưa nghe ở 2222, GIỮ cổng 22 để không bị khóa ngoài" >&2
        ufw allow 22/tcp comment 'SSH tam thoi - dong sau khi doi cong'
    fi

    ufw --force enable
    ufw status verbose
}

main "$@"
