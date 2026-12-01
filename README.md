# Đồ án Linux — Hệ thống web + CSDL + vận hành tự động

> Hệ điều hành Linux & Ứng dụng — ĐHQG-HCM, ĐH Khoa học Tự nhiên.
> Chi tiết phân công và lịch làm việc: xem [KEHOACH.md](KEHOACH.md). Checklist kiểm tra hoàn thành từng người nằm ngay trong KEHOACH.md (Mục 2) và Mục 7.

## 1. Hướng đồ án đã chọn
Hệ thống hợp nhất: Nginx (reverse proxy, 2 vhost, HTTPS tự ký) → Express app (Node.js, systemd) → PostgreSQL (chỉ localhost), vận hành bằng bộ công cụ Bash (deploy, backup, restore, health-check, xoay log), sao lưu rsync sang VM2.

Trình ảo hóa: VirtualBox. Hệ điều hành: Ubuntu 22.04 LTS Server.

## 2. Sơ đồ VM

```
Client ──HTTPS──> VM1 web01 (192.168.56.10)
                   Nginx ──> Express (127.0.0.1:5000) ──> PostgreSQL (127.0.0.1:5432)
                   Bộ công cụ Bash (/opt/labtools)
                       │ rsync (SSH)
                       v
                  VM2 backup01 (192.168.56.20)  /data/backup-recv
```

<!-- TODO (Người 1): thay bằng sơ đồ chính thức + chế độ mạng NAT/Host-Only -->

## 3. Bảng phân công

| # | Thành viên | MSSV | Vai trò | Thư mục phụ trách |
|---|---|---|---|---|
| 1 | Minh Thắng | _TODO_ | Hạ tầng, mạng, gia cố hệ thống | `configs/ssh ufw fail2ban auditd` |
| 2 | _TODO_ | _TODO_ | Nginx, vhost, TLS | `configs/nginx tls` |
| 3 | _TODO_ | _TODO_ | Ứng dụng & systemd | `app/`, `configs/systemd` |
| 4 | _TODO_ | _TODO_ | CSDL & sao lưu/khôi phục | `configs/postgres`, `scripts/backup.sh restore.sh` |
| 5 | _TODO_ | _TODO_ | Bộ công cụ tự động hóa & cảnh báo | `scripts/` (menu, deploy, healthcheck, logrotate, lib), `configs/labtools` |

Ánh xạ lên ba thành phần của đề:

| Thành phần | Người |
|---|---|
| TP1 — Hạ tầng, Web & Bảo mật (Mục 3) | Người 1, Người 2 |
| TP2 — Ứng dụng & CSDL (Mục 4) | Người 3, Người 4 (phần CSDL) |
| TP3 — Vận hành & Tự động hóa (Mục 5) | Người 4 (backup/restore), Người 5 |

## 4. Cấu trúc repo

```
.
├── app/                 # Express app + public/index.html (HTML/JS thuần) + init.sql                    (Người 3)
├── configs/
│   ├── nginx/           # vhost, proxy, TLS                         (Người 2)
│   ├── tls/             # script tạo cert (KHÔNG commit key)        (Người 2)
│   ├── ssh/             # sshd_config                               (Người 1)
│   ├── ufw/             # luật UFW                                  (Người 1)
│   ├── fail2ban/        # jail.local                                (Người 1)
│   ├── auditd/          # audit rules                               (Người 1)
│   ├── systemd/         # labapp.service, backup.timer              (Người 3, 4)
│   ├── postgres/        # postgresql.conf, pg_hba.conf             (Người 4)
│   └── labtools/        # labtools.conf.example                     (Người 5)
├── scripts/             # toàn bộ script Bash
│   ├── _template.sh     # mẫu script chuẩn (copy khi viết script mới)
│   └── lib.sh           # hàm dùng chung: log, load config, alert
├── report/              # nháp báo cáo + ảnh bằng chứng (images/)
├── KEHOACH.md           # kế hoạch & hợp đồng chung
└── README.md
```

## 5. Hợp đồng chung
Bảng giá trị cố định (IP, cổng, tên DB, đường dẫn…) nằm ở **Mục 1 của [KEHOACH.md](KEHOACH.md)**. Không tự đổi; muốn đổi thì báo cả nhóm và sửa bảng đó trước.

## 5b. Import VM nền (`web01-base.ova`)
File `.ova` do Người 1 gửi qua Drive (không commit lên Git). Mật khẩu `sysadmin` hỏi Người 1 qua tin nhắn riêng.

1. VirtualBox → **File → Import Appliance** → chọn `web01-base.ova`.
2. Ở màn hình cài đặt, tích **Generate new MAC addresses for all network adapters**, rồi Import.
3. Mở **Settings → Network** của VM: Adapter 1 = NAT, Adapter 2 = **Host-only Adapter**. Mạng Host-only trên máy bạn phải là `192.168.56.1/24` (xem File → Tools → Network Manager).
4. Bật VM, từ PowerShell: `ping 192.168.56.10` rồi `ssh sysadmin@192.168.56.10`.
5. Nếu SSH báo `REMOTE HOST IDENTIFICATION HAS CHANGED` thì chạy `ssh-keygen -R 192.168.56.10` rồi SSH lại (khóa cũ từ VM khác trên máy bạn, không phải tấn công).
6. Bên trong VM đã có sẵn: Ubuntu 22.04 đã cập nhật, hostname `web01`, múi giờ `Asia/Ho_Chi_Minh`, `/data` (8 GB, mount qua fstab, có `backup/` và `backup-recv/`), `git curl rsync shellcheck mailutils`, `/etc/hosts` đã có `app.lab.local status.lab.local`. **Chưa** cài Nginx, Node, PostgreSQL: mỗi người tự cài phần của mình.

Sửa mạng VM bằng `sudo nano /etc/netplan/50-cloud-init.yaml` (cloud-init đã bị tắt quản lý mạng). Nhớ `sudo netplan apply` sau khi sửa.

## 5c. Dùng thử VM đã ráp (`web01-da-rap.ova`, `backup01-da-rap.ova`)
Bản ráp hoàn chỉnh trên máy Người 1 (đã hardening, đủ Nginx, app, PostgreSQL, bộ công cụ, backup).
**Chỉ để kiểm tra và tập demo.** Sửa gì trên bản này không tính: lỗi thì sửa trong repo, push lên `main`
và báo Người 1 áp dụng lên VM demo. Không đổi IP, cổng, đường dẫn trong hợp đồng chung.

**Ai cần file nào:** cả nhóm import `web01-da-rap.ova`. Cần thêm `backup01-da-rap.ova` nếu thử backup/rsync/restore
từ VM2 (Người 4) hoặc tập demo fail2ban (VM2 đóng vai máy tấn công).

1. VirtualBox → **File → Import Appliance**, MAC Address Policy chọn **Generate new MAC addresses for all network adapters**.
2. **Settings → Network**: Adapter 1 = NAT, Adapter 2 = Host-only, mạng Host-only phải là `192.168.56.1/24`
   (File → Tools → Network Manager). RAM: VM1 ≥ 2 GB, VM2 1 GB là đủ.
3. Bật VM (bật VM1 trước nếu dùng cả hai). Đăng nhập — **SSH đã chuyển sang cổng 2222**, cổng 22 đóng:
   ```powershell
   ssh -p 2222 sysadmin@192.168.56.10
   ```
   Mật khẩu `sysadmin` hỏi Người 1 qua tin nhắn riêng (máy bạn chưa có khóa trong VM nên dùng mật khẩu).
   Nếu báo `REMOTE HOST IDENTIFICATION HAS CHANGED`: `ssh-keygen -R "[192.168.56.10]:2222"` rồi thử lại.
   Gõ sai mật khẩu không bị fail2ban ban, vì `192.168.56.1` (máy Windows) nằm trong `ignoreip`.
4. Mở Notepad **bằng quyền Administrator**, thêm vào `C:\Windows\System32\drivers\etc\hosts`:
   ```
   192.168.56.10  app.lab.local
   192.168.56.10  status.lab.local
   ```
   Mở `https://app.lab.local` và `https://status.lab.local`. Chứng chỉ tự ký nên trình duyệt cảnh báo → Advanced → Proceed.
5. Kiểm tra nhanh toàn hệ thống: `sudo /opt/labtools/healthcheck.sh; echo "rc=$?"` → `PASS`, `rc=0`.

| Thành phần | Ở đâu trên VM1 |
|---|---|
| App (code đang chạy) | `/opt/app`, service `labapp`, user `appsvc`, bí mật `/etc/labapp/app.env` |
| PostgreSQL | DB `appdb`, role `appuser` (quyền `arw`), chỉ nghe `127.0.0.1:5432` |
| Nginx | `/etc/nginx/sites-available/{app,status}.lab.local*`, chứng chỉ `/etc/nginx/ssl/`, trang tĩnh `/var/www/status` |
| Bộ công cụ | `/opt/labtools/*.sh`, cấu hình `/etc/labtools/labtools.conf`, log `/var/log/labtools` |
| Backup | `/data/backup` (chỉ root đọc, dùng `sudo`), timer `labbackup.timer` 02:00, bản sao ở VM2 `/data/backup-recv` |
| Bảo mật | UFW (2222/80/443), `sshd_config.d/10-lab-hardening.conf`, fail2ban jail `sshd`, auditd key `identity` |
| Repo đã clone | `~/Final_Linux_Project` (chạy `git pull` để lấy bản mới) |

**Mỗi người kiểm tra phần mình** theo checklist trong KEHOACH.md trên bản này, chụp lại ảnh 📷 nếu khác bản cũ,
và tập phần demo của mình. Gợi ý:
- **Người 2:** `curl -sI http://app.lab.local`, `sudo nginx -t`, header proxy tới app (`journalctl -u labapp -f`).
- **Người 3:** `systemctl status labapp`, kill app → systemd tự chạy lại, quyền `app.env`.
- **Người 4:** chụp lại `\du` và `\dp todos` (giờ là `appuser=arw`); restore ≥3 lần, thử `restore.sh -r` từ VM2 và `-s web`.
- **Người 5:** `menu.sh`, `deploy.sh` cấu hình lỗi → rollback, tắt app để `healthcheck.sh` báo lỗi và gửi cảnh báo
  (thư tới `sysadmin`: đọc bằng lệnh `mail`).

## 6. Cách tái tạo hệ thống

**Bàn giao phần N5:** xem [README_N5.md](README_N5.md) để cài bộ công cụ, cấu hình cảnh báo và kiểm sau cài; kết quả và ảnh minh chứng nằm trong [báo cáo tự động hóa](report/05_tu_dong_hoa.md).

<!-- TODO: cả nhóm điền sau khi ráp xong. Thứ tự gợi ý: -->
1. Tạo VM1 (`web01`) và VM2 (`backup01`) từ Ubuntu 22.04 Server, mạng NAT + Host-Only.
2. Cài gói, mount `/data`, cấu hình user/SSH/UFW (Người 1).
3. Cài PostgreSQL, tạo DB/role (Người 4).
4. Triển khai app + service systemd (Người 3).
5. Cài Nginx + TLS (Người 2).
6. Cài bộ công cụ vào `/opt/labtools`, cấu hình msmtp (Người 5).
7. Chạy backup đầu tiên, kiểm tra restore.
8. Bật fail2ban, auditd, chạy Lynis (Người 1).

## 7. Quy tắc làm việc
- Không commit mật khẩu / private key; chỉ commit file `*.example`.
- Mọi script: shebang, chú thích, `set -euo pipefail`, `trap` ERR, `--help`, qua `shellcheck` sạch (xem `scripts/_template.sh`).
- Mỗi người chỉ sửa thư mục của mình; muốn sửa của người khác thì báo trước.
- Push ít nhất 1 lần/ngày.
