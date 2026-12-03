<div class="cover">
<p class="school">ĐẠI HỌC QUỐC GIA TP.HCM<br>TRƯỜNG ĐẠI HỌC KHOA HỌC TỰ NHIÊN</p>
<p class="course">Hệ điều hành Linux &amp; Ứng dụng</p>
<h1 class="title">BÁO CÁO ĐỒ ÁN CUỐI KỲ</h1>
<p class="subtitle">Hệ thống web hợp nhất: Nginx – ứng dụng Todo – PostgreSQL,<br>gia cố bảo mật, sao lưu/khôi phục và bộ công cụ vận hành Bash</p>
<table class="members">
<thead><tr><th>#</th><th>Họ tên</th><th>MSSV</th><th>Phụ trách</th></tr></thead>
<tbody>
<tr><td>1</td><td>Trịnh Hồ Minh Thắng (nhóm trưởng)</td><td>23120354</td><td>Hạ tầng, mạng, gia cố hệ thống</td></tr>
<tr><td>2</td><td>Nguyễn Anh Tuấn</td><td>23120394</td><td>Nginx, virtual host, TLS</td></tr>
<tr><td>3</td><td>Nguyễn Trọng An</td><td>24120017</td><td>Ứng dụng Todo &amp; systemd</td></tr>
<tr><td>4</td><td>Nguyễn Trần Minh Trí</td><td>24120471</td><td>CSDL, sao lưu &amp; khôi phục</td></tr>
<tr><td>5</td><td>Võ Hữu Thắng</td><td>23120355</td><td>Bộ công cụ tự động hóa &amp; cảnh báo</td></tr>
</tbody>
</table>
<p class="date">TP. Hồ Chí Minh, tháng 12/2026</p>
</div>

## 1. Tổng quan hệ thống

### 1.1 Hướng đồ án và môi trường

Nhóm chọn **hệ thống hợp nhất** gồm ba thành phần bắt buộc của đề. Người dùng truy cập ứng dụng Todo qua **Nginx** (reverse proxy, 2 virtual host, HTTPS tự ký); Nginx chuyển tiếp tới ứng dụng **Node.js/Express** chạy bằng systemd; ứng dụng lưu dữ liệu trong **PostgreSQL** chỉ nghe localhost. Mọi thao tác vận hành (triển khai, sao lưu, khôi phục, giám sát, xoay log) đi qua **bộ công cụ Bash** đặt tại `/opt/labtools`, và bản sao lưu được đẩy sang máy thứ hai bằng rsync.

- **Trình ảo hóa:** Oracle VirtualBox trên Windows 11. **Hệ điều hành:** Ubuntu Server 22.04.5 LTS (kernel 5.15), cài sạch từ ISO.
- **Hai máy ảo:** `web01` (192.168.56.10) chạy toàn bộ dịch vụ; `backup01` (192.168.56.20) nhận bản sao lưu và đóng vai máy tấn công khi demo fail2ban. Hostname đặt theo chức năng; VM2 được clone từ VM1 rồi tạo lại SSH host key và machine-id.
- **Tài khoản quản trị** `sysadmin` (non-root, có sudo) cho mọi công việc; root không đăng nhập SSH được.

### 1.2 Sơ đồ VM và chế độ mạng

<pre class="diagram">
                    Internet
                    │  NAT 10.0.2.0/24: mỗi VM một card, chỉ để đi ra
        ┌───────────┴───────────────────┐
┌───────┴──────────────────────┐  ┌─────┴──────────────────┐
│ VM1 web01   192.168.56.10    │  │ VM2 backup01  .56.20   │
│ UFW: 2222, 80, 443           │  │ UFW: 2222              │
│                              │  │                        │
│ Nginx :80 ─301─► :443        │  │                        │
│  ├ app.lab.local             │  │                        │
│  │  └► labapp 127.0.0.1:5000 │  │                        │
│  │      └► PostgreSQL        │  │                        │
│  │         127.0.0.1:5432    │  │                        │
│  └ status.lab.local          │  │                        │
│     └► /var/www/status       │  │                        │
│ /opt/labtools (Bash)         │  │                        │
│ /data/backup ─ rsync :2222 ──┼──┼─► /data/backup-recv    │
│                              │  │                        │
└───────┬──────────────────────┘  └─────┬──────────────────┘
        └── Host-Only 192.168.56.0/24 ──┘
                    │
      Windows 192.168.56.1 (trình duyệt, SSH quản trị)
</pre>

| Card | Chế độ | Dùng để |
|---|---|---|
| Adapter 1 (`enp0s3`) | NAT, DHCP | Ra Internet để cài gói, cập nhật bảo mật, gửi mail. Từ ngoài không vào ngược được |
| Adapter 2 (`enp0s8`) | Host-Only, IP tĩnh, **không gateway** | Windows ↔ VM và VM1 ↔ VM2: mạng riêng, IP cố định cho mọi kết nối quản trị và dịch vụ |

**Luồng xử lý một request:** trình duyệt gọi `https://app.lab.local` → Nginx (443) bắt tay TLS, gắn header `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` → `127.0.0.1:5000` (labapp, user `appsvc`) → PostgreSQL `127.0.0.1:5432` (role `appuser`) → JSON quay lại qua Nginx đã mã hóa. Ứng dụng và CSDL chỉ nghe loopback và UFW không mở hai cổng này, nên từ ngoài chỉ vào được qua Nginx.

### 1.3 Bảng phân công

| Thành phần của đề | Người | Sản phẩm chính |
|---|---|---|
| TP1 — Hạ tầng, Web &amp; Bảo mật (Mục 3) | 1 — Minh Thắng | 2 VM, mạng, `/data`, UFW, SSH, fail2ban, auditd, Lynis, ráp hệ thống |
| | 2 — Anh Tuấn | Nginx 2 vhost, reverse proxy, TLS tự ký, chuyển hướng 301 |
| TP2 — Ứng dụng &amp; CSDL (Mục 4) | 3 — Trọng An | App Todo Node.js/Express, `labapp.service`, `app.env` |
| | 4 — Minh Trí (phần CSDL) | PostgreSQL chỉ localhost, `pg_hba.conf`, role quyền tối thiểu |
| TP3 — Vận hành &amp; Tự động hóa (Mục 5) | 4 — Minh Trí | `backup.sh`, `restore.sh`, systemd timer 02:00 |
| | 5 — Hữu Thắng | `lib.sh`, `menu.sh`, `deploy.sh`, `healthcheck.sh`, `logrotate.sh`, cảnh báo mail |

Cả nhóm làm theo một **hợp đồng chung** (IP, cổng, tên DB, đường dẫn, quy ước tên backup) để mỗi người làm độc lập trên VM riêng (dùng mock cho phần của người khác), sau đó ráp lên một máy và kiểm tra lại toàn bộ trên hệ thống đã ráp.

## 2. Các bước xây dựng

Phần này nêu **thứ tự ráp và các quyết định then chốt**, không chép lại mọi lệnh. Lệnh đầy đủ nằm ở mục 6 của `README.md`; các file cấu hình thật nằm trong `configs/` của gói nộp.

**Bước 1 — Hạ tầng (VM1, VM2).** IP tĩnh bằng netplan. Sau lần reboot đầu, IP tĩnh bị mất vì **cloud-init ghi đè** `50-cloud-init.yaml` khi khởi động; nhóm tắt cloud-init quản lý mạng bằng `99-disable-network-config.cfg`. Vùng dữ liệu `/data` là một logical volume 8 GB riêng trong `ubuntu-vg`, mount qua `/etc/fstab` bằng **UUID** và tùy chọn **`nofail`**: UUID không đổi khi thứ tự ổ đĩa thay đổi, còn `nofail` cho máy vẫn khởi động và SSH được khi đĩa thiếu. Tách `/data` để bản sao lưu đầy đĩa không làm ngừng PostgreSQL và hệ điều hành; `backup.sh` còn kiểm tra `mountpoint -q /data` để không ghi nhầm xuống ổ gốc. Múi giờ `Asia/Ho_Chi_Minh` để log và tên file backup đúng giờ.

**Bước 2 — File bí mật trước CSDL.** User hệ thống `appsvc` (`--system`, shell `nologin`) và `/etc/labapp/app.env` (`640 root:appsvc`, mật khẩu sinh ngẫu nhiên bằng `openssl rand`) được tạo **trước** PostgreSQL, vì `setup-db.sh` đọc mật khẩu `appuser` từ chính file này. Nhờ vậy không ai phải gõ hay biết mật khẩu DB; nó không nằm trong repo, lịch sử shell hay danh sách tiến trình.

<figure class="w70"><img src="images/n3_app-env-640.png"><figcaption>Hình 1. Quyền file bí mật <code>/etc/labapp/app.env</code>: <code>-rw-r----- root appsvc</code> (640), chỉ root sửa, chỉ app đọc.</figcaption></figure>

**Bước 3 — PostgreSQL** (`configs/postgres/`). Không sửa `postgresql.conf` gốc mà thêm `conf.d/99-lab.conf` (`listen_addresses = 'localhost'`, `scram-sha-256`). `pg_hba.conf` viết lại từ đầu, chỉ cho phép `postgres` qua `peer` và `appuser` vào `appdb` từ localhost, mọi thứ khác `reject`. `appuser` không superuser/createdb/createrole, chỉ có `SELECT, INSERT, UPDATE` trên `todos`: đúng ba thao tác app dùng, không có `DELETE` vì app không có chức năng xóa. `schema.sql` là bản chuẩn của bảng `todos`; `app/init.sql` giữ định nghĩa giống hệt.

<figure class="w90"><img src="images/n1_rap-02-postgres.png"><figcaption>Hình 2. Trên hệ thống đã ráp: <code>appuser</code> có INSERT nhưng không có DELETE (<code>t|f</code>), quyền bảng <code>appuser=arw</code>, và <code>ss</code> cho thấy PostgreSQL chỉ nghe <code>127.0.0.1:5432</code>.</figcaption></figure>

**Bước 4 — Ứng dụng** (`app/`, `configs/systemd/labapp.service`). Node.js 20 LTS từ NodeSource (kho Ubuntu chỉ có Node 12). Code triển khai vào `/opt/app` thuộc `root`, `appsvc` chỉ đọc, để app bị chiếm cũng không sửa được chính nó; thư viện cài bằng `npm ci --omit=dev` theo đúng `package-lock.json`. App chỉ đọc cấu hình từ biến môi trường, dùng truy vấn có tham số (chống SQL injection) và `textContent` ở giao diện (chống XSS). Unit `labapp.service`: `User=appsvc`, `EnvironmentFile=/etc/labapp/app.env`, `Restart=on-failure`, `RestartSec=3`, log ra journald, `NoNewPrivileges=true`, `Wants=postgresql.service` (DB tắt thì app vẫn sống và `/health` báo 503).

**Bước 5 — Nginx và TLS** (`configs/nginx/`, `configs/tls/generate-cert.sh`, `web/status/`). Bốn khối `server`: hai khối cổng 80 chỉ trả `301` sang HTTPS, hai khối cổng 443 cho `app.lab.local` (reverse proxy tới `127.0.0.1:5000`) và `status.lab.local` (trang tĩnh `/var/www/status`). Một chứng chỉ RSA 2048 tự ký có SAN cho cả hai tên; khóa riêng `600 root`. Xóa site `default` để truy cập bằng IP không lộ trang "Welcome to nginx". Luôn `nginx -t` trước `reload`.

<figure class="w70"><img src="images/n2_proxy-headers-backend.png"><figcaption>Hình 3. Backend nhận đủ header do Nginx chuyển tiếp: <code>Host</code>, <code>X-Real-IP</code>, <code>X-Forwarded-For</code> là IP thật của máy Windows, <code>X-Forwarded-Proto: https</code>.</figcaption></figure>

**Bước 6 — Bộ công cụ** (`scripts/`, `configs/labtools/`). Script cài vào `/opt/labtools` (`root`, 755; `lib.sh` 644), cấu hình `/etc/labtools/labtools.conf` (640), log `/var/log/labtools` (750). `lib.sh` từ chối chạy nếu file cấu hình bị người khác ghi được, vì các script chạy bằng root.

**Bước 7 — Sao lưu:** `labbackup.timer` 02:00, chạy backup đầu tiên và thử khôi phục (Mục 4). **Bước 8 — Gia cố:** UFW, SSH, fail2ban, auditd, Lynis (Mục 3).

<div class="pair">
<figure><img src="images/n1_rap-04-app-browser.png"><figcaption>Hình 4. Ứng dụng Todo mở từ trình duyệt Windows qua <code>https://app.lab.local</code> trên hệ thống đã ráp; todo "Test" được thêm từ giao diện.</figcaption></figure>
<figure><img src="images/n1_rap-05-healthcheck.png"><figcaption>Hình 5. <code>healthcheck.sh</code> trên hệ thống đã ráp: CPU/RAM/đĩa, 3 dịch vụ, 5 cổng (gồm SSH 2222), DB, app trực tiếp và qua HTTPS đều đạt, <code>rc=0</code>.</figcaption></figure>
</div>

<figure class="w90"><img src="images/n2_integrated-curl.png"><figcaption>Hình 6. Từ Windows: cổng 80 của cả hai vhost trả <code>301</code>, <code>/health</code> và <code>/todos</code> qua HTTPS trả dữ liệu thật từ PostgreSQL, trang status phục vụ đúng.</figcaption></figure>

## 3. Bảo mật

### 3.1 Tường lửa UFW

Chính sách: **mặc định chặn chiều vào, cho phép chiều ra, chỉ mở cổng có người ngoài cần dùng** (`configs/ufw/setup-ufw.sh`, kèm `ufw status` và `user.rules` thật của hai VM).

| Cổng | VM1 | VM2 | Vì sao mở | Kẻ tấn công được gì / giảm rủi ro |
|---|---|---|---|---|
| 2222/tcp | ✔ | ✔ | SSH quản trị; VM2 nhận rsync | Dò mật khẩu để vào máy → khóa, cấm root, `AllowUsers`, `MaxAuthTries`, fail2ban |
| 80/tcp | ✔ | | Chuyển 301 sang HTTPS | Đọc trộm nếu phục vụ nội dung qua HTTP → cổng 80 không phục vụ nội dung |
| 443/tcp | ✔ | | HTTPS cho 2 vhost | Khai thác lỗ hổng Nginx/app → app không lộ trực tiếp, TLS mã hóa đường truyền |

**Không mở** 5000 (app) và 5432 (PostgreSQL): mở ra là cho phép bỏ qua Nginx/TLS hoặc dò mật khẩu DB. Hai cổng này có hai lớp chặn độc lập: dịch vụ chỉ bind `127.0.0.1` và UFW không mở. Cổng 25 (Postfix) chỉ nghe localhost. Cổng 22 chỉ mở tạm trong lúc chuyển SSH sang 2222 và được xóa sau khi đã vào được cổng mới.

<figure class="w70"><img src="images/n1_ufw-status-vm1.png"><figcaption>Hình 7. UFW trạng thái cuối trên web01: <code>deny (incoming)</code>, chỉ 2222/80/443.</figcaption></figure>

### 3.2 Gia cố SSH và đánh đổi

File `configs/ssh/10-lab-hardening.conf` đặt trong `/etc/ssh/sshd_config.d/` trên cả hai VM. Tên bắt đầu bằng `10-` vì sshd lấy giá trị đầu tiên đọc được, phải đứng trước `50-cloud-init.conf`.

| Dòng | Chặn điều gì |
|---|---|
| `PermitRootLogin no` | Tên `root` ai cũng biết, vào được là toàn quyền; quản trị qua `sysadmin` + `sudo` (có log) |
| `PubkeyAuthentication yes` | Khóa ed25519: khóa riêng không đi qua mạng, không dò được như mật khẩu |
| `AllowUsers sysadmin` | `appsvc`, `postgres` hay tài khoản lỡ tạo đều không SSH vào được |
| `Port 2222` | Giảm bot quét tự động cổng 22. **Chỉ giảm nhiễu**, không phải lớp bảo vệ chính |
| `MaxAuthTries 3`, `LoginGraceTime 30` | Làm chậm dò mật khẩu, không cho chiếm chỗ bằng kết nối treo |
| `X11Forwarding no` | Tắt tính năng không dùng trên máy chủ không có đồ họa |

**Đánh đổi `PasswordAuthentication yes`:** fail2ban chỉ phát hiện được khi có người gõ sai mật khẩu, nên nhóm giữ đăng nhập mật khẩu để trình diễn ban trực tiếp. Rủi ro là kẻ tấn công có thể dò mật khẩu `sysadmin`; được giảm nhẹ bởi `MaxAuthTries 3`, `AllowUsers`, fail2ban (3 lần sai → ban) và mật khẩu đủ dài. Cấu hình đúng chuẩn sau buổi demo là `PasswordAuthentication no`, chỉ dùng khóa.

<figure class="w90"><img src="images/n1_ssh-root-log-vm1.png"><figcaption>Hình 8. Log sshd: root bị từ chối với lý do <code>not listed in AllowUsers</code>, sau đó bị ngắt do <code>MaxAuthTries</code>.</figcaption></figure>

### 3.3 fail2ban

`configs/fail2ban/jail.local` (fail2ban 0.11.2, viết trong `jail.local` để nâng cấp gói không ghi đè). Jail `sshd`: `port = 2222` (sai cổng thì ban vào cổng 22 vô dụng), `maxretry = 3`, `findtime = 10m`, `bantime = 10m`, `banaction = ufw`, `ignoreip` gồm localhost và máy Windows điều khiển demo (192.168.56.1), **không** gồm VM2 vì VM2 đóng vai kẻ tấn công.

**Cơ chế:** sshd ghi `Failed password ... from <IP>` vào `/var/log/auth.log` → fail2ban dùng regex trong `filter.d/sshd.conf` trích IP và đếm → đủ 3 lần trong 10 phút thì chèn luật `REJECT` lên đầu UFW → hết 10 phút tự gỡ. **Mô phỏng tấn công:** từ VM2 dùng `sshpass` thử mật khẩu sai 5 lần; 3 lần đầu `Permission denied`, từ lần 4 `Connection refused`. Gỡ ban bằng `fail2ban-client set sshd unbanip`, VM2 kết nối lại được.

<div class="pair">
<figure><img src="images/n1_fail2ban-tan-cong.png"><figcaption>Hình 9. Tấn công dò mật khẩu từ VM2.</figcaption></figure>
<figure><img src="images/n1_fail2ban-ban.png"><figcaption>Hình 10. IP 192.168.56.20 bị ban, UFW có luật <code>REJECT</code> trên cùng, log ghi <code>Ban</code>.</figcaption></figure>
</div>

### 3.4 auditd

`configs/auditd/identity.rules` (đặt trong `/etc/audit/rules.d/`, giữ được sau reboot): `-w /etc/passwd -p rwa -k identity` và `-w /etc/shadow -p rwa -k identity`. `/etc/shadow` chứa mật khẩu đã băm, `/etc/passwd` là danh sách tài khoản (sửa để tạo cửa sau). Kiểm chứng: `sudo cat /etc/shadow` rồi `ausearch -k identity`. Sự kiện ghi `proctitle=cat /etc/shadow`, `uid=root` nhưng **`auid=sysadmin`**: auditd giữ danh tính người đăng nhập ban đầu kể cả sau `sudo`, nên truy cập không thể chối. Đánh giá: `-p r` trên `/etc/passwd` sinh nhiều sự kiện vì file này được đọc liên tục; thực tế thường chỉ theo dõi `wa` cho `passwd`, nhóm giữ `rwa` theo yêu cầu đề.

<figure class="w100"><img src="images/n1_auditd-shadow.png"><figcaption>Hình 11. Luật auditd đang nạp và sự kiện đọc <code>/etc/shadow</code> bằng <code>cat</code>, ghi <code>auid=sysadmin</code>.</figcaption></figure>

### 3.5 Lynis và các mục đã khắc phục

Lynis 3.0.7 chạy trên web01 hai lần trong cùng điều kiện (sau UFW/SSH, trước khi ráp Nginx/PostgreSQL). Output đầy đủ và `lynis-report.dat` của cả hai lần nằm trong `report/lynis/`.

| | Lần 1 (trước) | Lần 2 (sau) |
|---|---|---|
| **Hardening index** | **60** | **67** |
| Warnings | 2 | **0** |
| Suggestions | 49 | 45 |

So sánh hai file `lynis-report.dat` cho thấy đúng bốn mục đã biến mất:

| Mã | Lynis báo | Khắc phục |
|---|---|---|
| PKGS-7392 | **Warning:** gói chứa lỗ hổng đã công bố chưa vá | `apt update && apt upgrade`, khởi động lại |
| MAIL-8818 | **Warning:** banner SMTP lộ `Postfix (Ubuntu)` | `postconf -e 'smtpd_banner = $myhostname ESMTP'` |
| DEB-0880 | Chưa có fail2ban | Mục 3.3 |
| ACCT-9628 | Chưa có auditd | Mục 3.4 |

Cố ý không sửa: umask 027 (AUTH-9328) làm file triển khai thành 640, Nginx (`www-data`) không đọc được trang tĩnh; `kernel.modules_disabled=1` khóa nạp module, dễ làm hỏng VM; tách `/home /tmp /var` phải cài lại hệ điều hành. Các gợi ý SSH/banner/sysctl còn lại có rủi ro thấp trong lab, nhóm ưu tiên xử lý toàn bộ Warning.

<figure class="w55"><img src="images/n1_lynis-sau.png"><figcaption>Hình 12. Lynis lần 2: Hardening index 67 (lần 1: 60).</figcaption></figure>

### 3.6 Các lớp bảo vệ khác

- **TLS:** mã hóa và chống sửa dữ liệu trên đường truyền. Chứng chỉ tự ký vì `.lab.local` chỉ tồn tại trong mạng Host-Only, máy chủ ACME của Let's Encrypt không thể xác minh tên miền. Trình duyệt cảnh báo vì thiếu chuỗi CA tin cậy, không phải vì mất mã hóa; nhược điểm là người dùng lạ không tự xác thực được máy chủ.
- **Quyền tối thiểu:** app chạy bằng `appsvc` không đăng nhập được, `NoNewPrivileges`, code thuộc root; `appuser` chỉ `arw` trên một bảng; bản backup `600 root` trong thư mục `700`.

## 4. Sao lưu và khôi phục

### 4.1 Sao lưu cái gì, bằng cách nào

`scripts/backup.sh` (cài tại `/opt/labtools`) sao lưu **CSDL** (`pg_dump --clean --if-exists` chạy bằng user `postgres` qua `peer`, không cần lưu mật khẩu) và **nội dung web** (`/var/www/status`, `/opt/app/public`) thành một file `labbackup_YYYYmmdd_HHMMSS.tar.gz` gồm `db.sql`, `web.tar`, `manifest.txt` (thời điểm, số dòng `todos`) và `SHA256SUMS`. Mọi tham số đọc từ `labtools.conf`, không hard-code. Trình tự:

1. **Kiểm tra trước:** `/data` phải là mountpoint thật; khóa `flock` chống chạy chồng; dọn file tạm của lần chạy bị ngắt; tính dung lượng cần (DB + web) × 2 + 100 MiB và so với `df`. Thiếu chỗ → ghi log, gửi cảnh báo, thoát mã 4, **không tạo file nào**.
2. **Dump + gói vào thư mục tạm**, kiểm tra dòng kết thúc của `pg_dump` để chặn dump bị cắt ngang.
3. **Nén** bằng `tar | gzip` có `pipefail` (lỗi ở `tar` không bị `gzip` che), rồi `gzip -t`.
4. **Công bố nguyên tử:** tính sha256, ghi `.sha256`, rồi `mv` file `.part` thành tên chính thức. Vì vậy không bao giờ có bản backup dở dang mang tên hợp lệ.
5. **Retention 7 ngày:** xóa bản cũ hơn `BACKUP_RETENTION_DAYS` **chỉ sau khi** bản mới thành công, nên lỗi không bao giờ làm mất bản cũ.
6. **Rsync sang `backup01:/data/backup-recv`** qua SSH cổng 2222 bằng khóa, rồi chạy `sha256sum -c` **trên VM2**. Rsync lỗi → cảnh báo, mã 3, bản local vẫn giữ.

**Xử lý lỗi:** `set -Eeuo pipefail` + `trap ERR` + `trap EXIT`: lệnh nào lỗi cũng xóa file tạm, ghi log kèm số dòng, gửi cảnh báo qua `send_alert`. Mã thoát: 0 tốt, 1 lỗi, 2 tham số/cấu hình sai, 3 rsync lỗi, 4 thiếu dung lượng.

**Lịch chạy:** `labbackup.timer` (`OnCalendar=*-*-* 02:00:00`, `Persistent=true`) gọi `labbackup.service` (`RequiresMountsFor=/data`). Chọn timer thay cron vì chạy bù khi máy tắt lúc 02:00, không chạy khi `/data` chưa mount, và log có sẵn trong journald.

<figure class="w90"><img src="images/n1_rap-06-backup-log-clean.png"><figcaption>Hình 13. Backup trên hệ thống đã ráp: kiểm dung lượng, dump 6 dòng todos, gói web, retention, rsync sang VM2 cổng 2222 với checksum khớp; VM2 có đủ hai file.</figcaption></figure>

<figure class="w90"><img src="images/n4_retention.png"><figcaption>Hình 14. Retention: một bản backup giả cũ 8 ngày (<code>touch -d '8 days ago'</code>) bị <code>backup.sh</code> tự xóa, bản mới được giữ.</figcaption></figure>

<div class="pair">
<figure><img src="images/n4_disk-full.png"><figcaption>Hình 15. Thiếu dung lượng: script từ chối chạy, mã 4, không để lại file.</figcaption></figure>
<figure><img src="images/n4_dump-fail.png"><figcaption>Hình 16. <code>pg_dump</code> chết giữa chừng: dừng ở dòng lỗi, mã 1, số bản backup không đổi.</figcaption></figure>
</div>

### 4.2 Quy trình khôi phục

`scripts/restore.sh` **chỉ nhận bản do `backup.sh` tạo** và kiểm tra trước khi động vào hệ thống: tên đúng mẫu, sha256 khớp, `gzip -t`, đủ 4 file, `manifest.txt` có `created_by=backup.sh`, `SHA256SUMS` bên trong khớp, `db.sql` có dòng kết thúc. Sai bất kỳ bước nào → mã 5, không thay đổi gì. DB khôi phục bằng `psql --single-transaction`: `db.sql` lỗi giữa chừng thì PostgreSQL ROLLBACK toàn bộ. Sau khôi phục, script đối chiếu **số dòng** với `manifest.txt` **và sha256 của toàn bộ dữ liệu** `todos` với dữ liệu trong `db.sql`, kiểm `appuser` còn quyền, và sha256 từng file web. Tùy chọn: `-s db|web|all`, `-r` lấy bản từ VM2, `-l` liệt kê.

Quy trình demo (đã chạy trên hệ thống đã ráp): đếm `todos` (6) → `DROP TABLE todos` → app trả lỗi → `restore.sh -y` → đếm lại (6) → app và trình duyệt thấy lại đủ dữ liệu.

<figure class="w90"><img src="images/n1_rap-06-restore.png"><figcaption>Hình 17. Khôi phục trên hệ thống đã ráp: 6 dòng → <code>DROP TABLE</code> → app báo lỗi → restore (checksum nội dung DB và hai thư mục web khớp) → 6 dòng, app trả lại đủ dữ liệu.</figcaption></figure>

### 4.3 Bằng chứng đã kiểm thử

Ngoài lần chạy trên hệ thống đã ráp, `tests/n4_backup_restore_test.sh` kiểm thử tự động **89 trường hợp, 89 PASS** trên web01: retention xóa bản quá 7 ngày mà giữ bản mới; đĩa đầy trước và **trong lúc** ghi; `pg_dump` chết, dump cụt nhưng mã 0, PostgreSQL tắt (đều dừng, không tạo bản rỗng); VM2 không tới được; từ chối file sai tên/sai checksum/hỏng gzip/thiếu-thừa file; restore **3 lần liên tiếp** với DROP, TRUNCATE, DELETE+UPDATE+INSERT; mất cả DB; restore web; restore từ VM2.

<figure class="w90"><img src="images/n4_restore-db.png"><figcaption>Hình 18. Ba lần liên tiếp phá dữ liệu bằng ba cách khác nhau rồi khôi phục: số dòng và checksum nội dung đều khớp.</figcaption></figure>

## 5. Tự động hóa

### 5.1 Các script

Mọi script có shebang `#!/usr/bin/env bash`, chú thích đầu file, `set -euo pipefail`, `trap ERR` (và `EXIT` khi cần dọn/phục hồi), `-h/--help` xử lý trước khi đòi quyền root, `getopts` cho tham số, ghi log vào `/var/log/labtools/` qua `lib.sh`.

| Script | Mục đích | Tham số | Xử lý lỗi / mã thoát | Cảnh báo |
|---|---|---|---|---|
| `lib.sh` | Thư viện chung: `load_config`, `log_info/warn/error`, `send_alert` | được `source` | Từ chối cấu hình sai hoặc ghi được bởi người khác | msmtp → fallback mail local |
| `menu.sh` | Menu 0–5 gọi các công cụ | `-h` | Nhập sai (chữ, số ngoài khoảng, rỗng) thì báo và hỏi lại; tác vụ con lỗi không thoát menu | — |
| `deploy.sh` | Triển khai site, vhost Nginx hoặc app | `-t site\|nginx\|app -s <nguồn>` | Khóa `flock`, lưu bản trước, `nginx -t`/restart, xác nhận HTTP 200; lỗi → `trap EXIT` **tự rollback**, trả 1. Mã: 0 tốt, 1 thất bại, 2 đầu vào sai | Có |
| `healthcheck.sh` | Kiểm trạng thái thật: CPU, RAM, đĩa `/` và `/data` (kể cả mount), dịch vụ, cổng, PostgreSQL, HTTP trực tiếp và qua HTTPS | ngưỡng trong `labtools.conf` | 0 đạt, 1 bất thường, 2 cấu hình/quyền sai | Gộp mọi bất thường vào một cảnh báo |
| `logrotate.sh` | Xoay, nén log, giữ N thế hệ | `-f <log> -n <N>` | Khóa chung với logger để không ghi lúc đang xoay | — |
| `backup.sh`, `restore.sh` | Sao lưu / khôi phục (Mục 4) | `-n`; `-f -r -s -l -y` | Mã 0–5 như Mục 4 | Có |

**Healthcheck kiểm "trạng thái thật"**, không chỉ tiến trình còn chạy: một dịch vụ có thể `active` nhưng không có listener, mất kết nối DB hoặc trả HTTP lỗi. CPU đo bằng chênh lệch hai mẫu `/proc/stat`; RAM dùng `MemAvailable` (bộ nhớ đệm thu hồi được không tính là đã dùng).

### 5.2 Deploy có rollback

Trình tự `deploy.sh`: đọc cấu hình → khóa → kiểm nguồn/đích → lưu bản trước → chuẩn bị candidate → đánh dấu `pending` → thay đích → `nginx -t` + reload hoặc restart `labapp` → xác nhận HTTP 200 (dùng `--resolve` để giữ đúng hostname/SNI). Lỗi ở bất kỳ bước nào sau khi đã thay đích thì `trap EXIT` khôi phục bản trước, xác nhận lại và **trả 1**: hệ thống đã phục hồi nhưng lần triển khai không thành công, công cụ gọi phải biết điều đó. Với app, script tự đặt code về `root:root` sau cả deploy lẫn rollback.

<figure class="w90"><img src="images/n5_deploy-rollback-integrated.png"><figcaption>Hình 19. Đưa directive sai vào vhost <code>app.lab.local-ssl</code>: <code>deploy.sh</code> phát hiện lỗi, khôi phục file tốt, <code>nginx -t</code> hợp lệ và <code>/health</code> qua 443 vẫn tốt.</figcaption></figure>

### 5.3 Cảnh báo

`send_alert` gửi qua **msmtp** (SMTP ngoài, bí mật trong `/etc/msmtprc` quyền 600, không có trong Git), giới hạn thời gian 15 giây; SMTP lỗi thì tự chuyển sang **mail local** qua Postfix local-only (chỉ nghe loopback). Đã kiểm: thư SMTP thật tới Gmail; account SMTP trỏ sai địa chỉ thì thư chuyển sang hộp thư `sysadmin`; dừng Nginx thì `healthcheck.sh` phát hiện ba bất thường và thư cảnh báo thực sự tới hộp thư. Bài thử dừng dịch vụ được thực hiện trên một site thử riêng ở cổng 8443 để không làm gián đoạn hệ thống chính.

<figure class="w90"><img src="images/n5_service-alert.png"><figcaption>Hình 20. Dừng dịch vụ: healthcheck phát hiện, cảnh báo tới hộp thư; sau khi khôi phục dịch vụ hoạt động lại.</figcaption></figure>

### 5.4 Kết quả shellcheck

Chạy `shellcheck -x` (0.8.0) trên web01 cho **toàn bộ 13 script** của nhóm: bộ công cụ `scripts/*.sh`, ba script cài đặt trong `configs/` và hai script kiểm thử trong `tests/`. **Tất cả trả mã 0, không còn cảnh báo nào**, nên không có cảnh báo nào phải giải thích. Output đầy đủ: `report/evidence/n1_shellcheck_all.txt` (toàn bộ) và `report/evidence/n5_shellcheck.txt` (lần kiểm của Người 5, kèm `bash -n`).

```text
# Chạy trên web01 (2026-12-03 13:12:27 +0700), version: 0.8.0
$ shellcheck -x -P scripts:SCRIPTDIR <file>
scripts/backup.sh                  rc=0
scripts/deploy.sh                  rc=0
scripts/healthcheck.sh             rc=0
scripts/lib.sh                     rc=0
scripts/logrotate.sh               rc=0
scripts/menu.sh                    rc=0
scripts/restore.sh                 rc=0
scripts/_template.sh               rc=0
configs/ufw/setup-ufw.sh           rc=0
configs/tls/generate-cert.sh       rc=0
configs/postgres/setup-db.sh       rc=0
tests/n4_backup_restore_test.sh    rc=0
tests/n4_demo.sh                   rc=0
```

<figure class="w80"><img src="images/n5_shellcheck.png"><figcaption>Hình 21. Kiểm cú pháp và ShellCheck toàn bộ <code>scripts/*.sh</code>: cả hai mã thoát đều 0.</figcaption></figure>

<div class="appendix" markdown="1">

## Phụ lục A. Nội dung gói nộp

| Thư mục / file | Nội dung |
|---|---|
| `README.md` | Hướng đồ án, sơ đồ VM, bảng phân công, cách tái tạo hệ thống từng bước |
| `scripts/` | `lib.sh`, `menu.sh`, `deploy.sh`, `healthcheck.sh`, `logrotate.sh`, `backup.sh`, `restore.sh` |
| `configs/nginx/`, `configs/tls/` | 4 vhost Nginx, script tạo chứng chỉ (không kèm khóa riêng) |
| `configs/systemd/` | `labapp.service`, `labbackup.service`, `labbackup.timer` |
| `configs/postgres/` | `99-lab.conf`, `pg_hba.conf`, `schema.sql`, `sample-data.sql`, `setup-db.sh` |
| `configs/ufw/` | `setup-ufw.sh`, `ufw status` và `user.rules` thật của web01, backup01 |
| `configs/ssh/`, `configs/fail2ban/`, `configs/auditd/` | `10-lab-hardening.conf`, `jail.local`, `identity.rules` |
| `configs/labtools/` | `labtools.conf.example` |
| `app/`, `web/status/` | Mã nguồn ứng dụng, `app.env.example`, `init.sql`, trang tĩnh status |
| `tests/` | `n4_backup_restore_test.sh` (89 ca), `n4_demo.sh` |
| `report/lynis/` | Output và `lynis-report.dat` hai lần chạy Lynis |
| `report/evidence/` | Output shellcheck toàn bộ script; bằng chứng deploy/rollback của bộ công cụ |

Không có trong gói: mật khẩu thật (`app.env`, `msmtprc`), khóa riêng TLS/SSH, file máy ảo.

## Phụ lục B. Bằng chứng bổ sung

<div class="pair">
<figure><img src="images/n1_sshd-config.png"><figcaption>B1. <code>sshd -T</code>: cổng 2222, cấm root, khóa, <code>AllowUsers</code>.</figcaption></figure>
<figure><img src="images/n2_two-vhosts.png"><figcaption>B2. Cùng IP, khác header <code>Host</code>: Nginx chọn đúng vhost.</figcaption></figure>
</div>
<div class="pair">
<figure><img src="images/n3_kill-restart-journal.png"><figcaption>B3. <code>kill -9</code> app → systemd tự khởi động lại sau 3 giây (journald).</figcaption></figure>
<figure><img src="images/n4_timer.png"><figcaption>B4. <code>labbackup.timer</code>: lần chạy kế tiếp 02:00.</figcaption></figure>
</div>
<div class="pair">
<figure><img src="images/n4_test-pass.png"><figcaption>B5. Bộ kiểm thử sao lưu/khôi phục: 89 PASS, 0 FAIL.</figcaption></figure>
<figure><img src="images/n5_logrotate.png"><figcaption>B6. <code>logrotate.sh</code> giữ 2 thế hệ nén, log hiện tại ghi tiếp.</figcaption></figure>
</div>
<div class="pair">
<figure><img src="images/n5_menu-input.png"><figcaption>B7. <code>menu.sh</code>: nhập sai được báo và hỏi lại; gọi healthcheck rồi quay về menu.</figcaption></figure>
<figure><img src="images/n5_mail-fallback.png"><figcaption>B8. SMTP lỗi → cảnh báo chuyển sang mail local của <code>sysadmin</code>.</figcaption></figure>
</div>

</div>
