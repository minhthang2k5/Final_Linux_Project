# Bàn giao N5 — Bộ công cụ vận hành và cảnh báo

Tài liệu dành cho N1 và các thành viên nhận code để **cài phần N5 trên VM của nhóm**. Đọc theo thứ tự dưới đây; không cần có `guide.md` hoặc `book_learning.md`. Pull repo chỉ cập nhật source, không cài gói, tạo cấu hình trong `/etc` hoặc cập nhật công cụ đang chạy trong `/opt`.

## 1. Sản phẩm và điều kiện trước khi cài

| File trong repo | Chức năng / nơi cài |
|---|---|
| `scripts/lib.sh` | Cấu hình, log, mail, kiểm HTTP; `/opt/labtools/lib.sh` |
| `scripts/healthcheck.sh` | CPU/RAM/disk/mount/service/port/HTTP/DB |
| `scripts/deploy.sh` | Deploy site, vhost hoặc app, khóa và rollback |
| `scripts/logrotate.sh` | Xoay/nén log labtools, giữ N thế hệ |
| `scripts/menu.sh` | Điểm vào tương tác, điều phối cả công cụ N4 |
| `configs/labtools/labtools.conf.example` | Mẫu cấu hình; bản chạy tại `/etc/labtools/labtools.conf` |
| `scripts/backup.sh`, `scripts/restore.sh` | **N4 phụ trách**; cài cạnh menu khi tích hợp |
| [Báo cáo N5](report/05_tu_dong_hoa.md) | Quyết định kỹ thuật, kết quả và ảnh minh chứng |

Trên `web01` cần có bản nền tốt trước khi N5 deploy:

- **N1:** Ubuntu 22.04, user sysadmin/sudo, mạng, mount riêng `/data` qua fstab; VM2 có `/data/backup-recv`, SSH key và quyền nhận backup.
- **N2:** Nginx với hai vhost HTTPS `app.lab.local`, `status.lab.local`, HTTP chuyển HTTPS; status có `index.html`. Xem [bàn giao N2](report/02_nginx_tls.md).
- **N3:** Node theo bản bàn giao, app tốt ở `/opt/app`, service `labapp` chạy bằng `appsvc`, `/etc/labapp/app.env` là `root:appsvc 640`, source có `package-lock.json`. Xem [bàn giao N3](report/03_ung-dung-systemd.md).
- **N4:** PostgreSQL localhost:5432, DB `appdb`, user `appuser`, bảng todos; cấu hình backup/restore. Xem [bàn giao N4](report/04_csdl_sao_luu.md).

Nếu chỉ mới import VM base, thực hiện thứ tự N1 → N4/N3 → N2 theo các bàn giao trên rồi mới cài N5. Công cụ deploy cập nhật **hệ thống đã chạy tốt**, không dựng app/DB/TLS lần đầu. Không chạy lại setup DB hoặc tạo khóa TLS trên hệ thống đã có dữ liệu mà chưa đối chiếu.

**Giá trị cần chốt khi nhận:** VM thử N5 ngày 30/11/2026 dùng SSH **22** cho cả web01 `.10` và backup01 `.20`; hợp đồng nhóm trong [KEHOACH.md](KEHOACH.md) dùng **2222**. Hai cổng dưới đây phải lấy theo từng máy thực tế, không đổi sshd theo ví dụ:

| Giá trị | Dùng ở đâu |
|---|---|
| SSH web01 | Có trong `MONITORED_PORTS` để healthcheck |
| SSH backup01 | `REMOTE_BACKUP_PORT` để N4 rsync/restore từ xa |

## 2. Nhận source và kiểm bản nền

**web01 / Bash:** đứng trong thư mục repo đã nhận. Ví dụ checkout nằm ở `~/final-project-source`; nếu dùng bản giải nén `~/final-project-main` thì `cd` vào tên đó. Các đường dẫn tương đối phía dưới đều tính từ gốc source; không cần hard-code đường home trong cấu hình chạy.

```bash
cd "$HOME/final-project-source" # Đổi theo vị trí source thực tế của người nhận.
hostname
findmnt --mountpoint /data
sudo systemctl is-active nginx labapp postgresql
sudo systemctl show labapp -p User -p WorkingDirectory
node --version
npm --version
sudo nginx -t
sudo ss -ltnp
curl --noproxy '*' -fsS --max-time 10 http://127.0.0.1:5000/health
printf '\n'
curl --noproxy '*' -fkS --max-time 10 --resolve app.lab.local:443:127.0.0.1 https://app.lab.local/health
printf '\n'
curl --noproxy '*' -fkS --max-time 10 --resolve status.lab.local:443:127.0.0.1 https://status.lab.local/
printf '\n'
```

Mong đợi: mount `/data`, ba dịch vụ active, appsvc/`/opt/app`, health trả `{"status":"ok","db":"ok"}`, status trả HTML. App/DB chỉ bind loopback. Nếu lỗi, xử lý bản nền trước deploy. `-k` chỉ phục vụ chứng thư lab tự ký; không chứng minh xác thực chứng thư theo CA tin cậy.

## 3. Chuẩn bị công cụ và kiểm source

```bash
sudo apt-get update
sudo apt-get install -y shellcheck curl rsync ca-certificates util-linux procps openssl postgresql-client

# Kiểm trước khi cài; đọc kết quả từng lệnh, không tiếp tục nếu có lỗi.
bash -e -c 'for script in scripts/*.sh; do bash -n "$script"; done'
printf 'Mã cú pháp, cần 0: %s\n' "$?"
shellcheck -x -P scripts scripts/*.sh
printf 'Mã ShellCheck, cần 0: %s\n' "$?"
```

Kết quả kiểm trên VM tích hợp được lưu ở [ảnh ShellCheck](report/images/n5_shellcheck.png) và [output văn bản](report/evidence/n5_shellcheck.txt): cú pháp và ShellCheck đều mã 0. Các file Bash dùng xuống dòng LF; giữ định dạng này khi chuyển source giữa Windows và Linux.

Help không chạy nghiệp vụ và không cần sudo:

```bash
for tool in healthcheck deploy logrotate menu backup restore; do
    bash "scripts/$tool.sh" --help
done
```

## 4. Cài hoặc cập nhật N5

Nếu đã có bản N5/N4 đang dùng, giữ bản sao trước khi cài. Snapshot tốt cần có trước thử rollback/gây lỗi.

```bash
# Bản sao riêng có quyền hạn chế vì có thể chứa cấu hình thật.
sudo bash <<'EOF'
set -euo pipefail
saved="/var/backups/labtools/n5-$(date +%Y%m%d-%H%M%S)"
install -d -m 0700 "$saved"
for path in /opt/labtools /etc/labtools; do
    if [[ -d "$path" ]]; then cp -a -- "$path" "$saved/"; fi
done
printf 'Đã sao lưu trước cài: %s\n' "$saved"
EOF

sudo install -d -o root -g root -m 0755 /opt/labtools
sudo install -d -o root -g root -m 0750 /etc/labtools /var/log/labtools
# appsvc cần traverse thư mục cha để cài dependency trong staging.
sudo install -d -o root -g root -m 0711 /var/lib/labtools/deploy
sudo install -o root -g root -m 0644 scripts/lib.sh /opt/labtools/lib.sh
for tool in healthcheck deploy logrotate menu; do
    sudo install -o root -g root -m 0755 "scripts/$tool.sh" "/opt/labtools/$tool.sh"
done
```

**Cập nhật phiên bản:** pull source, kiểm cú pháp/ShellCheck rồi install đúng file. Pull không tự đổi bản `/opt`. Khi rollback app, script đặt quyền thư mục đích 0755 trước restart để appsvc truy cập được code.

N4 dùng cùng thư viện; thống nhất trước khi thay bản lib đang được N4 sử dụng. Khi N4 đã bàn giao và xác nhận hai script, cài cạnh menu:

```bash
# Nếu /opt đã có bản N4 sửa riêng, so sánh trước; không chép đè không đối chiếu.
for tool in backup restore; do
    sudo install -o root -g root -m 0755 "scripts/$tool.sh" "/opt/labtools/$tool.sh"
done
```

## 5. Tạo/ghép cấu hình thật

```bash
if sudo test -e /etc/labtools/labtools.conf; then
    printf '%s\n' 'Đã có cấu hình, giữ giá trị đang dùng và ghép bằng editor.'
else
    sudo install -o root -g root -m 0640 \
      configs/labtools/labtools.conf.example /etc/labtools/labtools.conf
fi
sudoedit /etc/labtools/labtools.conf
```

Giữ các biến trong mẫu và sửa những dòng tương ứng dưới đây, mỗi biến chỉ xuất hiện một lần. Ví dụ này dùng **SSH 22 của VM thử**; nếu N1 bàn giao 2222, đổi đúng cổng từng VM. Không dùng `practice.conf` đã tắt kiểm tra để nghiệm thu.

```ini
CPU_THRESHOLD=85
MEM_THRESHOLD=85
DISK_THRESHOLD=85
CPU_SAMPLE_SECONDS=1
DISK_PATHS="/ /data"
REQUIRE_DATA_MOUNT=1
MONITORED_SERVICES="nginx labapp postgresql"
MONITORED_PORTS="80 443 5000 5432 22"
CHECK_APP=1
CHECK_WEB=1
CHECK_DB=1
APP_HEALTH_URL=http://127.0.0.1:5000/health
APP_DOMAIN=app.lab.local
STATUS_DOMAIN=status.lab.local
WEB_PORT=443
WEB_IP=127.0.0.1
HTTP_TIMEOUT=5
HTTP_ATTEMPTS=5
LOG_DIR=/var/log/labtools
LOG_KEEP=7
DEPLOY_STATE=/var/lib/labtools/deploy
STATUS_DIR=/var/www/status
NGINX_SITE_CONF=/etc/nginx/sites-available/app.lab.local-ssl
BACKUP_DIR=/data/backup
BACKUP_RETENTION_DAYS=7
REMOTE_BACKUP_HOST=192.168.56.20
REMOTE_BACKUP_USER=sysadmin
REMOTE_BACKUP_DIR=/data/backup-recv
REMOTE_BACKUP_PORT=22
ALERT_EMAIL=THAY_EMAIL_NHAN_THAT
LOCAL_ALERT_USER=sysadmin
SMTP_CONFIG=/etc/msmtprc
SMTP_ACCOUNT=default
MAIL_TIMEOUT=15
```

Thay `THAY_EMAIL_NHAN_THAT` trong editor. Password SMTP không nằm ở đây; password DB nằm trong `/etc/labapp/app.env`. File cấu hình là Bash được source, phải do quản trị viên kiểm soát.

`app.lab.local-ssl` là **tên file N2**, chứa HTTPS/proxy; file `app.lab.local` chỉ redirect HTTP. Domain không có hậu tố `-ssl`. Nếu N2 đổi tên file ở máy chính, sửa `NGINX_SITE_CONF` theo file thực tế.

```bash
sudo chown root:root /etc/labtools/labtools.conf
sudo chmod 0640 /etc/labtools/labtools.conf
```

N4 có thêm tùy chọn `BACKUP_DB_NAME`, `BACKUP_WEB_PATHS`, `BACKUP_RESERVE_MB`, `REMOTE_BACKUP_KEY`, `REMOTE_BACKUP_ENABLED` trong mẫu. Đối chiếu N4 trước khi đổi; dùng cổng/key đúng để job root chạy tự động. Healthcheck không tự kiểm rsync.

## 6. Thiết lập cảnh báo trên VM người nhận

Máy mới cần cấu hình mail riêng. Nếu đã có Postfix/SMTP dùng chung, sao lưu và ghép cấu hình, không chạy lại bước tạo rỗng file. Không commit `/etc/msmtprc`, app.env thật hoặc key.

### 6.1. Postfix local để dự phòng mất mạng

```bash
sudo apt-get install postfix mailutils msmtp
# Trong cấu hình Postfix lần đầu: chọn Local only, mail name web01.lab.local.
# Nếu chưa có hộp thoại và chưa cấu hình đúng: sudo dpkg-reconfigure postfix.
```

Không cài `msmtp-mta` thay Postfix/sendmail; tuyến mail local cần độc lập với SMTP ngoài. Với VM mới chọn local-only, kiểm/sửa:

```bash
# Sao lưu cấu hình Postfix trước khi chỉnh, tránh ghi đè bản trước đó.
sudo cp -a /etc/postfix/main.cf "/etc/postfix/main.cf.before-n5-$(date +%Y%m%d-%H%M%S)"
sudo postconf -e 'inet_interfaces = loopback-only'
sudo postconf -e 'myhostname = web01.lab.local'
sudo postconf -e 'mydestination = $myhostname, web01, localhost.localdomain, localhost'
sudo postfix check
# Chỉ restart khi kiểm tra trên thành công.
sudo systemctl restart postfix
sudo ss -ltnp 'sport = :25' # Chỉ loopback, không mở UFW 25 ra ngoài.
printf '%s\n' 'N5 local handover test' | mail -s 'N5 local test' sysadmin
mail # Đọc bằng sysadmin: nhập số thư, q để thoát.
```

### 6.2. SMTP ngoài

Tạo file lần đầu có quyền hạn chế; nếu đã có, editor giữ lại account đang dùng:

```bash
if ! sudo test -e /etc/msmtprc; then
    sudo install -o root -g root -m 0600 /dev/null /etc/msmtprc
fi
sudoedit /etc/msmtprc
```

Mẫu account Gmail đã dùng trên VM thử; thay placeholder bằng thông tin được cấp trên VM người nhận. Tài khoản phải cho phép app password; không dùng mật khẩu đăng nhập thường.

```text
defaults
auth on
tls on
tls_trust_file /etc/ssl/certs/ca-certificates.crt
timeout 10

account gmail
host smtp.gmail.com
port 587
from THAY_EMAIL_GUI
user THAY_EMAIL_GUI
password THAY_APP_PASSWORD

account offline
host 127.0.0.1
port 1
auth off
tls off
from n5@web01.lab.local

account default : gmail
```

```bash
sudo chown root:root /etc/msmtprc
sudo chmod 0600 /etc/msmtprc
sudo bash -c '
source /opt/labtools/lib.sh
send_alert "N5 handover SMTP test" "Kiểm tra thư thật ở hộp thư nhận."
'
```

Mở hộp thư nhận, không chỉ nhìn mã gửi. Để kiểm fallback trên VM thử, tạo cấu hình tạm root-only, đổi account sang offline (cổng 1 phải không có listener), giữ nguyên file thật:

```bash
sudo bash <<'EOF'
set -euo pipefail
temporary=$(mktemp /etc/labtools/offline-check.XXXXXX)
trap 'rm -f -- "$temporary"' EXIT
cp /etc/labtools/labtools.conf "$temporary"
chmod 0600 "$temporary"
sed -i 's/^SMTP_ACCOUNT=.*/SMTP_ACCOUNT=offline/' "$temporary"
LABTOOLS_CONF="$temporary"
source /opt/labtools/lib.sh
send_alert "N5 handover fallback test" "SMTP lỗi chủ đích, kiểm thư local."
EOF
mail
```

Mong đợi log SMTP thất bại rồi nộp local và mailbox sysadmin có thư. Thư viện đặt timeout ngoài tối đa `MAIL_TIMEOUT=15` giây cho từng tuyến; gửi cảnh báo thành công không đổi mã lỗi của nghiệp vụ gốc.

## 7. Chạy và kiểm sau cài

```bash
sudo stat -c '%U:%G %a %n' /etc/labtools/labtools.conf /etc/msmtprc /etc/labapp/app.env
sudo /opt/labtools/healthcheck.sh
printf 'Mã healthcheck, cần 0: %s\n' "$?"
sudo /opt/labtools/menu.sh
```

Quyền mong đợi: config chung root:root 640; SMTP root:root 600; app.env root:appsvc 640; tool root:root 755 và lib 644. Trong menu thử chữ, số ngoài 0..5, Enter rỗng rồi chọn healthcheck; `0` thoát. Công cụ con lỗi phải báo mã và quay lại menu.

### Cách dùng các công cụ

```bash
# Source app là thư mục app/ trong checkout người nhận, không phải /opt/app.
sudo /opt/labtools/deploy.sh -t app -s "$PWD/app"
printf 'Mã deploy: %s\n' "$?"

# Site source phải có index.html; vhost source phải là file config tin cậy.
# Ví dụ cú pháp (thay đường nguồn trước khi chạy):
# sudo /opt/labtools/deploy.sh -t site -s /duong/dan/site-moi
# sudo /opt/labtools/deploy.sh -t nginx -s /duong/dan/vhost-moi.conf

# Chỉ xoay log labtools đã tồn tại; archive mới nhất là .1.gz.
sudo /opt/labtools/logrotate.sh -f /var/log/labtools/healthcheck.log -n 7
```

Deploy app dừng/restart dịch vụ nên có gián đoạn ngắn. `curl: Connection refused` một lượt lúc startup có thể tạm thời; chỉ coi đạt khi script PASS và health cuối tốt. Nếu “Hệ thống nền chưa tốt” thì chưa triển khai, chưa phải rollback đạt.

**Quyền code app:** candidate thuộc appsvc để cài dependency. Sau rsync, cả nhánh deploy và rollback tự đặt toàn bộ cây `/opt/app` thuộc root:root, thư mục gốc 0755, rồi mới restart dịch vụ. Appsvc đọc/chạy code và không ghi được `server.js`; không cần chown thủ công sau deploy. Quyền file secret giữ theo bảng ở trên.

### Mã thoát và log

| Công cụ | Mã thường dùng |
|---|---|
| healthcheck | 0 đạt; 1 có bất thường; 2 cấu hình/tham số/quyền sai |
| deploy | 0 thành công; 1 lỗi/khóa/bản nền hoặc deploy thất bại dù rollback tốt; 2 đầu vào sai |
| logrotate | 0 thành công; 2 đầu vào/quyền sai; lỗi lệnh có thể giữ mã khác 0 |
| menu | Không coi mã thoát menu là kết quả mọi công cụ con; đọc log từng tác vụ |
| send_alert | 0 nếu một tuyến chấp nhận thư; 1 nếu cả hai thất bại |
| backup N4 | 0 tốt; 1 lỗi; 2 đầu vào sai; 3 rsync lỗi nhưng bản local còn; 4 thiếu chỗ |
| restore N4 | 0 tốt; 1 lỗi; 2 đầu vào sai; 5 archive không hợp lệ |

```bash
sudo tail -n 30 /var/log/labtools/healthcheck.log
sudo tail -n 30 /var/log/labtools/deploy.log
sudo journalctl -u labapp -n 40 --no-pager
```

Các mã trên mô tả nhánh chủ động của script; lỗi lệnh hệ thống chưa dự kiến có thể giữ mã gốc. `lib.sh` mặc định ghi `labtools.log` nếu bên gọi không đặt TOOL_NAME. Logrotate chỉ giữ N thế hệ log, khác retention backup 7 ngày.

## 8. Điểm nối N4 và nghiệm thu chung

- API thư viện: `load_config`, `log_info`, `log_warn`, `log_error`, `send_alert "subject" "body"`. Source lib nạp config; không ghi đè trap của bên gọi. Bên gọi chuẩn bị thư mục log và giữ mã lỗi nghiệp vụ khi gửi thư thành công.
- Menu gọi `backup.sh` không đối số và `restore.sh -f <archive>`. Restore có hai bước xác nhận: `RESTORE` ở menu và `YES` ở công cụ N4.
- Backup đầy đủ cần mount, DB/web thật, SSH tự động và rsync sang VM2; healthcheck 0 không xác nhận các điều kiện backup này.

```bash
# web01 / sysadmin: đổi 22 theo cổng VM2 thực tế; xác minh fingerprint với N1 trước lần đầu.
ssh -p 22 -o BatchMode=yes -o ConnectTimeout=5 sysadmin@192.168.56.20 \
  'hostname; findmnt --mountpoint /data; ls -ld /data/backup-recv'
```

Root chạy backup có key/known_hosts khác sysadmin. N4 hỗ trợ `REMOTE_BACKUP_KEY`; kiểm đúng danh tính trước khi bật timer. Sau khi phối hợp N4 và có snapshot/dữ liệu thử, có thể chạy backup thật bằng `sudo /opt/labtools/backup.sh`; **không chạy restore lên dữ liệu hiện tại chỉ để thử menu**. Quy trình phá dữ liệu/restore, checksum và bật `labbackup.timer` theo bàn giao N4.

Kiểm tra khi cài trên VM của người nhận:

- Kiểm cú pháp và ShellCheck toàn bộ source.
- Kiểm hai HTTPS từ Windows/VM2; dùng `curl.exe --resolve` trên Windows nếu chưa có DNS/hosts.
- Thử deploy lỗi/rollback và cảnh báo dịch vụ trên VM có snapshot, phục hồi mọi dịch vụ.
- Reboot có phối hợp, kiểm mount/dịch vụ và healthcheck đầy đủ lại; không tự reboot máy chính đang có người dùng.
- N4 nghiệm thu backup → rsync → restore thật và timer; chốt schema/quyền DB với N3.
- Nếu VM có site thử N5 8443, sau khi lưu bằng chứng, tắt đúng `/etc/nginx/conf.d/n5-practice.conf` bằng đổi hậu tố ra ngoài `.conf`, kiểm `nginx -t` rồi mới reload. Không xóa vhost N2; kiểm lại hai site thật, bỏ kiểm 8443 trong cấu hình thật.

## 9. Kết quả tích hợp và phạm vi vận hành

VM tích hợp N5 ngày 30/11/2026 có các kết quả:

- Healthcheck đầy đủ PASS, mount/dịch vụ tồn tại sau reboot.
- Deploy app và Nginx có rollback; khóa từ chối phiên deploy đồng thời.
- Deploy app thành công và rollback đều tự đặt owner root:root; kiểm toàn bộ cây app không có owner/group khác root, appsvc đọc được nhưng không ghi được file code. Health trực tiếp/HTTPS và healthcheck cuối đạt; dữ liệu Todo và cấu hình bí mật giữ nguyên. Xem [log deploy](report/evidence/n5_owner_deploy.txt), [log rollback](report/evidence/n5_owner_rollback.txt), [kiểm tra cuối](report/evidence/n5_owner_final_checks.txt).
- SMTP ngoài và local fallback hoạt động, có thư thực nhận.
- Menu gọi backup của N4, tạo archive DB/web và gửi sang backup01; checksum trên VM2 khớp. Archive và checksum tải về web01 qua SSH được kiểm SHA256 đạt.
- Menu gọi restore của N4: Todo từ 0 lên 5 dòng, checksum DB và hai thư mục web khớp; so sánh dữ liệu trước/sau và healthcheck đều mã 0.
- Cú pháp và ShellCheck toàn bộ script trên VM đều mã 0, có ảnh và output văn bản.

**Các ca nghiệm thu N5 nêu trên đã hoàn thành.** Ảnh và mô tả chi tiết nằm trong [báo cáo N5](report/05_tu_dong_hoa.md). Đối chiếu từng yêu cầu và phần cần chốt trước bàn giao cuối: [checklist N5](report/05_checklist_nghiem_thu.md). Hướng dẫn cài ở tài liệu này dành cho việc tái tạo môi trường trên VM của nhóm.

Staging/bản trước nằm ở `/var/lib/labtools/deploy`; người quản trị theo dõi dung lượng và dọn các bản đã hết nhu cầu phục hồi. Deploy có khoảng dừng dịch vụ; rollback chỉ áp dụng code/config. Giữ dữ liệu upload/DB và secret ngoài cây app; quy trình backup, retention, timer và restore dữ liệu theo bàn giao N4.

Khi báo lỗi cho N5, gửi lệnh, mã thoát ngay sau lệnh, log tool và trạng thái service. Không gửi SMTP password, DB password hoặc private key.
