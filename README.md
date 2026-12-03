# Đồ án Linux — Hệ thống web + CSDL + vận hành tự động

> Hệ điều hành Linux & Ứng dụng — ĐHQG-HCM, ĐH Khoa học Tự nhiên.
> Chi tiết phân công và lịch làm việc: xem [KEHOACH.md](KEHOACH.md). Checklist kiểm tra hoàn thành từng người nằm ngay trong KEHOACH.md (Mục 2) và Mục 7.

## 1. Hướng đồ án đã chọn
Hệ thống hợp nhất: Nginx (reverse proxy, 2 vhost, HTTPS tự ký) → Express app (Node.js, systemd) → PostgreSQL (chỉ localhost), vận hành bằng bộ công cụ Bash (deploy, backup, restore, health-check, xoay log), sao lưu rsync sang VM2.

Trình ảo hóa: VirtualBox. Hệ điều hành: Ubuntu 22.04 LTS Server.

## 2. Sơ đồ VM

```
                       Internet
                          │
               ┌──────────┴───────────┐   NAT (10.0.2.0/24): mỗi VM một card riêng,
               │                      │   chỉ dùng để đi ra ngoài (apt, mail)
   ┌───────────┴──────────┐  ┌────────┴─────────────┐
   │ VM1 web01            │  │ VM2 backup01         │
   │ enp0s3: NAT (DHCP)   │  │ enp0s3: NAT (DHCP)   │
   │ enp0s8: .56.10       │  │ enp0s8: .56.20       │
   │ UFW: 2222, 80, 443   │  │ UFW: 2222            │
   │                      │  │                      │
   │ Nginx :80 → 301 :443 │  │                      │
   │ ├ app.lab.local      │  │                      │
   │ │  → labapp          │  │                      │
   │ │    127.0.0.1:5000  │  │                      │
   │ │  → PostgreSQL      │  │                      │
   │ │    127.0.0.1:5432  │  │                      │
   │ └ status.lab.local   │  │                      │
   │    → /var/www/status │  │                      │
   │ /opt/labtools (Bash) │  │                      │
   │ /data/backup ────────┼──┼─► /data/backup-recv  │
   │      rsync qua SSH 2222 (02:00, systemd timer) │
   └───────────┬──────────┘  └────────┬─────────────┘
               │  Host-Only 192.168.56.0/24         │
               └──────────────┬─────────────────────┘
                              │
                   Windows (192.168.56.1)
                   trình duyệt, SSH quản trị
```

| VM | Hostname | IP Host-Only | Vai trò | Cổng mở (UFW) |
|---|---|---|---|---|
| VM1 | `web01` | `192.168.56.10` | Nginx (2 vhost, HTTPS tự ký), app `labapp`, PostgreSQL, bộ công cụ `/opt/labtools`, backup 02:00 | 2222/tcp (SSH), 80/tcp, 443/tcp |
| VM2 | `backup01` | `192.168.56.20` | Nhận bản sao backup qua rsync; làm máy tấn công khi demo fail2ban | 2222/tcp (SSH) |

| Card mạng | Chế độ | Dùng để |
|---|---|---|
| Adapter 1 (`enp0s3`) | NAT, DHCP | Ra Internet cài gói, cập nhật, gửi mail. Từ ngoài không vào ngược được |
| Adapter 2 (`enp0s8`) | Host-Only, IP tĩnh, **không đặt gateway** | Windows ↔ VM và VM1 ↔ VM2. Mạng riêng, không lộ ra mạng thật |

App (5000) và PostgreSQL (5432) chỉ nghe `127.0.0.1` và UFW không mở hai cổng này: từ ngoài chỉ vào được qua Nginx.
Lý do từng quyết định: [report/01](report/01_tong_quan_ha_tang.md) Mục 1.2–1.3.

## 3. Bảng phân công

| # | Thành viên | MSSV | Vai trò | Thư mục / file phụ trách | Báo cáo |
|---|---|---|---|---|---|
| 1 | Trịnh Hồ Minh Thắng (nhóm trưởng) | 23120354 | Hạ tầng, mạng, gia cố hệ thống | `configs/ssh ufw fail2ban auditd`, `web/status`, VM `.ova` | [report/01](report/01_tong_quan_ha_tang.md) |
| 2 | Nguyễn Anh Tuấn | 23120394 | Nginx, vhost, TLS | `configs/nginx`, `configs/tls` | [report/02](report/02_nginx_tls.md) |
| 3 | Nguyễn Trọng An | 24120017 | Ứng dụng & systemd | `app/`, `configs/systemd/labapp.service` | [report/03](report/03_ung-dung-systemd.md) |
| 4 | Nguyễn Trần Minh Trí | 24120471 | CSDL & sao lưu/khôi phục | `configs/postgres`, `scripts/backup.sh restore.sh`, `configs/systemd/labbackup.*`, `tests/n4_*` | [report/04](report/04_csdl_sao_luu.md) |
| 5 | Võ Hữu Thắng | 23120355 | Bộ công cụ tự động hóa & cảnh báo | `scripts/` (lib, menu, deploy, healthcheck, logrotate), `configs/labtools` | [report/05](report/05_tu_dong_hoa.md), [README_N5.md](README_N5.md) |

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

Muốn dùng thử thì import bản đã ráp (Mục 5c), không cần làm lại. Phần dưới để dựng lại từ đầu, **theo đúng thứ tự** đã dùng
khi ráp `web01-da-rap.ova`. Lệnh chạy trên VM, trong thư mục repo đã clone (`git clone …` rồi `cd Final_Linux_Project`),
trừ khi ghi rõ máy khác. Giải thích và cách kiểm tra từng bước nằm ở mục "Cách tái tạo" trong báo cáo của từng người.

**Bước 1 — Hạ tầng (Người 1, VM1 và VM2).** Ubuntu 22.04 Server, user `sysadmin` có sudo, NAT + Host-Only (Mục 2),
múi giờ `Asia/Ho_Chi_Minh`, đĩa phụ mount `/data` qua fstab (`/data/backup` trên VM1, `/data/backup-recv` trên VM2).
Có thể bắt đầu từ `web01-base.ova` (Mục 5b). Chi tiết: [report/01](report/01_tong_quan_ha_tang.md) Mục 1.3, 1.4, 1.10.
```bash
echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
sudo nano /etc/netplan/50-cloud-init.yaml && sudo netplan apply   # enp0s8 IP tĩnh, không gateway
sudo ./configs/ufw/setup-ufw.sh -r web -k        # VM2: -r backup -k   (tạm giữ cổng 22)
sudo cp configs/ssh/10-lab-hardening.conf /etc/ssh/sshd_config.d/
sudo sshd -t && sudo systemctl restart ssh       # thử từ máy khác: ssh -p 2222 sysadmin@<ip>
sudo ./configs/ufw/setup-ufw.sh -r web           # VM2: -r backup   (đóng 22 khi đã vào được 2222)
ssh-keygen -t ed25519                            # VM1, không passphrase (backup chạy tự động 02:00)
ssh-copy-id -p 2222 sysadmin@192.168.56.20       # VM1 → VM2, để rsync không hỏi mật khẩu
```

**Bước 2 — PostgreSQL (Người 4, VM1).** `setup-db.sh` đọc mật khẩu `appuser` từ `/etc/labapp/app.env`, nên tạo file bí mật
của app trước. Chi tiết: [report/04](report/04_csdl_sao_luu.md) Mục 4.1.
```bash
sudo useradd --system --no-create-home --shell /usr/sbin/nologin appsvc
sudo mkdir -p /etc/labapp && sudo cp app/app.env.example /etc/labapp/app.env
sudo nano /etc/labapp/app.env                    # đặt DB_PASSWORD
sudo chown root:appsvc /etc/labapp/app.env && sudo chmod 640 /etc/labapp/app.env
sudo apt -y install postgresql
sudo ./configs/postgres/setup-db.sh -s           # localhost + scram-sha-256, tạo appdb/appuser/todos, dữ liệu mẫu
ss -tlnp | grep 5432                             # chỉ thấy 127.0.0.1:5432
```

**Bước 3 — Ứng dụng + systemd (Người 3, VM1).** Bảng `todos` đã có từ Bước 2. Chi tiết: [report/03](report/03_ung-dung-systemd.md) Mục 6.
```bash
curl -fsSL https://deb.nodesource.com/setup_20.x -o nodesource_setup.sh
sudo -E bash nodesource_setup.sh && sudo apt install -y nodejs
sudo mkdir -p /opt/app
sudo rsync -a --exclude node_modules --exclude .gitignore --exclude .gitkeep app/ /opt/app/
cd /opt/app && sudo npm ci --omit=dev && cd -
sudo chown -R root:root /opt/app && sudo chmod -R u=rwX,go=rX /opt/app
sudo cp configs/systemd/labapp.service /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now labapp
curl 127.0.0.1:5000/health
```

**Bước 4 — Nginx + TLS (Người 2, VM1).** Chi tiết: [report/02](report/02_nginx_tls.md) Mục 5.
```bash
sudo apt install -y nginx openssl
sudo install -d -o www-data -g www-data -m 0755 /var/www/status
sudo install -o www-data -g www-data -m 0644 web/status/index.html /var/www/status/index.html
sudo cp configs/nginx/* /etc/nginx/sites-available/
for s in app.lab.local app.lab.local-ssl status.lab.local status.lab.local-ssl; do
    sudo ln -sf "/etc/nginx/sites-available/$s" /etc/nginx/sites-enabled/
done
sudo rm -f /etc/nginx/sites-enabled/default      # bỏ trang "Welcome to nginx" (lộ phần mềm khi truy cập bằng IP)
sudo bash configs/tls/generate-cert.sh
sudo nginx -t && sudo systemctl enable --now nginx && sudo systemctl reload nginx
curl -k https://app.lab.local/todos
```
Trên Windows thêm `app.lab.local` và `status.lab.local` → `192.168.56.10` vào file hosts (Mục 5c bước 4).

**Bước 5 — Bộ công cụ vận hành và cảnh báo (Người 5, VM1).** Cài `lib.sh menu.sh deploy.sh healthcheck.sh logrotate.sh`
cùng `backup.sh restore.sh` vào `/opt/labtools`, tạo `/etc/labtools/labtools.conf` từ `configs/labtools/labtools.conf.example`
(VM2 cổng 2222, bật `REMOTE_BACKUP_ENABLED=1` và `REMOTE_BACKUP_KEY`), cấu hình mail cảnh báo.
Làm theo [README_N5.md](README_N5.md) Mục 4–7, rồi:
```bash
sudo /opt/labtools/healthcheck.sh; echo "rc=$?"   # PASS, rc=0
```

**Bước 6 — Sao lưu đầu tiên và kiểm tra khôi phục (Người 4, VM1 + VM2).** Chi tiết: [report/04](report/04_csdl_sao_luu.md) Mục 4.2–4.5.
```bash
sudo /opt/labtools/backup.sh                     # /data/backup/labbackup_*.tar.gz + bản sao trên VM2
sudo cp configs/systemd/labbackup.service configs/systemd/labbackup.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now labbackup.timer
systemctl list-timers labbackup.timer            # lần chạy kế tiếp 02:00
sudo tests/n4_demo.sh restore                    # 3 lần: phá dữ liệu → restore → đủ số dòng, checksum khớp
sudo /opt/labtools/restore.sh -r -y              # khôi phục từ bản trên VM2
```

**Bước 7 — fail2ban, auditd, Lynis (Người 1).** Làm sau cùng vì có thể ảnh hưởng dịch vụ.
Chi tiết: [report/01](report/01_tong_quan_ha_tang.md) Mục 1.7–1.9.
```bash
sudo apt -y install fail2ban auditd lynis
sudo cp configs/fail2ban/jail.local /etc/fail2ban/ && sudo systemctl enable --now fail2ban
sudo cp configs/auditd/identity.rules /etc/audit/rules.d/ && sudo augenrules --load
sudo lynis audit system
```

**Bước 8 — Kiểm tra toàn luồng.** Từ Windows mở `https://app.lab.local` (thêm, đánh dấu xong todo) và `https://status.lab.local`;
`sudo /opt/labtools/healthcheck.sh` trả `PASS`; `sudo fail2ban-client status sshd`; `sudo ausearch -k identity`.
Chạy được hết thì chụp snapshot cả hai VM.

## 7. Quy tắc làm việc
- Không commit mật khẩu / private key; chỉ commit file `*.example`.
- Mọi script: shebang, chú thích, `set -euo pipefail`, `trap` ERR, `--help`, qua `shellcheck` sạch (xem `scripts/_template.sh`).
- Mỗi người chỉ sửa thư mục của mình; muốn sửa của người khác thì báo trước.
- Push ít nhất 1 lần/ngày.
