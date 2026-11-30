# Phần 5 — Bộ công cụ tự động hóa và cảnh báo

**Phụ trách:** Người 5 (N5). **Phạm vi kết quả:** VM riêng `web01`/`backup01`, bằng chứng thực hành ngày 23–24/11 và tích hợp ngày 30/11/2026. Đây là phần báo cáo để nhóm trưởng chọn lọc ghép vào PDF; hướng dẫn vận hành riêng ở [README_N5.md](../README_N5.md).

## 5.1. Mục tiêu, kiến trúc và phạm vi

N5 xây dựng điểm vào Bash cho vận hành hệ thống: menu, triển khai, healthcheck, xoay log và thư viện log/cảnh báo dùng chung với N4. Mục tiêu đáp ứng đề §2.4, §5.1–5.2 và hỗ trợ xác nhận HTTPS theo §6. Backup/restore do N4 viết; N5 cung cấp giao diện gọi và API dùng chung, không thay thế quy trình nghiệm thu dữ liệu của N4.

Luồng vận hành: `menu.sh → deploy / healthcheck / logrotate / backup / restore`. Source ở `scripts/`; bản chạy ở `/opt/labtools`; cấu hình ở `/etc/labtools/labtools.conf`; log ở `/var/log/labtools`. Trên VM tích hợp N5, source nhận từ main được giải nén vào `~/final-project-main`; người nhận khác có thể đặt checkout ở vị trí khác.

Giá trị kiểm trên VM riêng: web01 `192.168.56.10`, backup01 `192.168.56.20`; SSH 22, web 80/443, app localhost:5000, PostgreSQL localhost:5432. Kế hoạch nhóm dự kiến SSH 2222: đây là chênh lệch môi trường cần N1 chốt khi ráp, không phải khẳng định đã gia cố SSH hoàn tất. Ngưỡng 85%, retention backup 7 ngày và đường dẫn là quyết định nhóm; đề yêu cầu ngưỡng/retention có cấu hình, không bắt buộc hai con số này.

## 5.2. Các bước xây dựng và quyết định kỹ thuật

1. **Thư viện và cấu hình:** phát triển `lib.sh` giữ API `load_config`, `log_info/warn/error`, `send_alert`; cấu hình root sở hữu, không cho group/others ghi. Công cụ source lib để nhận cấu hình và hàm chung. Không đặt trap nghiệp vụ trong thư viện để tránh ghi đè trap N4.
2. **Mail:** dùng msmtp gửi SMTP ngoài, Postfix local-only/mailutils làm dự phòng. Secret SMTP ở `/etc/msmtprc`, không trong Git. Local chỉ nghe loopback, không mở cổng 25 ra mạng.
3. **Healthcheck:** đo CPU bằng chênh lệch hai mẫu `/proc/stat`; RAM dựa trên MemAvailable; đo filesystem `/`, `/data` và kiểm mount riêng; phối hợp service, socket TCP, PostgreSQL readiness, HTTP trực tiếp và HTTPS qua Nginx. Tổng hợp bất thường vào một cảnh báo mỗi lần chạy.
4. **Deploy:** kiểm hệ thống nền, khóa, kiểm nguồn/đích, lưu bản trước, chuẩn bị candidate, đổi đích, kiểm cấu hình/restart và HTTP; phục hồi khi thất bại. Secret DB nằm ngoài `/opt/app`, không chạy migration.
5. **Log và menu:** logger/logrotate dùng cùng khóa để tránh ghi lúc truncate; nén và giữ N thế hệ. Menu chạy công cụ bằng Bash con, xử lý nhập sai, giữ menu khi tác vụ con lỗi và báo thiếu script N4.
6. **Tích hợp:** cài sản phẩm N3/N4/N2 lên VM riêng; `/health` trực tiếp và qua HTTPS tốt, hai filesystem được kiểm. Tháo site thử 8443 rồi kiểm healthcheck đầy đủ và kiểm lại sau reboot. Cài source không tự thay bản `/opt`, do đó cập nhật dùng `install` với quyền rõ ràng.

Ảnh thư viện chứng minh nạp cấu hình và ghi log; file sample trong repo không chứa secret:

![Thư viện và log](images/n5_library-log.png)

*Nạp cấu hình và ghi dấu vết qua thư viện dùng chung.*

## 5.3. Công cụ, tham số, đường dẫn và quyền

| Công cụ | Tham số chính | Hành vi / mã thoát chủ động |
|---|---|---|
| `healthcheck.sh` | `-h`, `--help`; file cấu hình chọn bằng `LABTOOLS_CONF` | 0 đạt; 1 bất thường; 2 cấu hình/quyền/tham số sai |
| `deploy.sh` | `-t site\|nginx\|app -s <source>`, `-h/--help` | 0 deploy tốt; 1 thất bại, khóa hoặc nền chưa tốt; 2 đầu vào sai |
| `logrotate.sh` | `-f <log> -n <N>`, `-h/--help` | 0 xoay tốt; 2 đầu vào/quyền sai; lỗi hệ thống giữ mã khác 0 |
| `menu.sh` | `-h/--help`, tương tác 0..5 | Gọi tool con, log mã lỗi rồi hỏi tiếp; mã thoát menu không thay mã từng tác vụ |
| `lib.sh` | Được source; `send_alert "subject" "body"` | Alert 0 nếu một tuyến chấp nhận thư, 1 nếu cả hai thất bại |
| `backup.sh` — N4 | `-n` local-only; mặc định có rsync | 0 tốt; 1 lỗi; 2 đầu vào; 3 rsync lỗi/bản local còn; 4 thiếu chỗ |
| `restore.sh` — N4 | `-f`, `-r`, `-s`, `-l`, `-y` | 0 tốt; 1 lỗi; 2 đầu vào; 5 archive không hợp lệ |

Mã lệnh hệ thống bất ngờ có thể được giữ nguyên. Chụp `$?` ngay sau thao tác để không nhầm với mã lệnh tiếp theo. Các công cụ dùng strict mode, trap ERR để ghi lỗi; EXIT phục vụ dọn/phục hồi khi cần. Help được xử lý trước khi yêu cầu root/config. Lib là thành phần được source, không phải tác vụ độc lập có giao diện help.

| Đường dẫn | Chủ sở hữu / quyền theo bản cài |
|---|---|
| `/opt/labtools/{deploy,healthcheck,logrotate,menu}.sh` | root:root 755 |
| `/opt/labtools/lib.sh` | root:root 644 |
| `/etc/labtools/labtools.conf` | root:root 640 |
| `/etc/msmtprc` | root:root 600 |
| `/etc/labapp/app.env` — N3 | root:appsvc 640 |
| `/var/log/labtools` | root:root 750 |
| `/var/lib/labtools/deploy` | root:root 711, cho appsvc traverse tới staging |
| Bản trước của app trong mỗi phiên deploy | 700 để hạn chế truy cập bản lưu |

![Quyền công cụ và cấu hình](images/n5_permissions.png)

*Quyền các công cụ N5 và ba file cấu hình đúng thiết kế: tool 755, lib 644, cấu hình chung 640, SMTP 600 và app.env 640.*

## 5.4. Luồng deploy và rollback

Trình tự thực hiện:

```text
đọc tham số/config -> khóa flock -> kiểm nguồn, đích và bản nền
 -> lưu previous -> chuẩn bị candidate/dependency
 -> pending=1 trước thay đổi đầu tiên -> thay đích
 -> nginx -t/reload hoặc restart app -> xác nhận HTTP
     tốt: pending=0, trả 0
     lỗi: EXIT trap khôi phục previous, xác nhận lại, trả 1
```

Khóa `/var/lib/labtools/deploy/deploy.lock` ngăn hai phiên deploy cùng sửa đích. Source không được trùng/chứa đích; site nằm trong danh sách cho phép, app cố định `/opt/app`, config Nginx phải nằm trong `/etc/nginx`. Với app, `npm ci --omit=dev` chạy bằng appsvc trong staging, cần lockfile và code tin cậy. Đích chỉ bị thay sau khi chuẩn bị xong. Thư mục app có thể bị đồng bộ thay toàn bộ, nên không đặt upload/DB/secret bền vững bên trong.

Hàm xác nhận yêu cầu HTTP 200, dùng `--resolve` giữ đúng hostname/SNI trên IP xác định, không phụ thuộc DNS Windows. Chứng thư lab dùng `-k`; phép kiểm này không xác nhận CA trust. App được kiểm trực tiếp `/health` và qua Nginx; site status cũng phải tốt. Có retry cho startup: một lượt `Connection refused` rồi PASS có thể chỉ là Node chưa mở listener; lỗi cả lượt thử thì không coi thành công.

### Phục hồi code và quyền truy cập

Trong nhánh deploy và rollback app, script đặt toàn bộ code đích thuộc root:root, thư mục đích 0755 rồi restart dịch vụ. Candidate dùng appsvc để cài dependency; bản lưu dùng 0700; thư mục chạy cần quyền traverse cho user appsvc. Nhánh rollback tự kiểm kết quả từng thao tác:

```bash
# Trong nhánh rollback app, sau rsync và trước restart.
chown -R root:root -- "$target" || return 1
chmod 0755 -- "$target" || return 1
```

Lượt thử ngày 30/11 lúc **12:40** có log rollback thành công; deploy trả 1, app active và cả health trực tiếp/HTTPS trả DB tốt. Mã 1 là đúng: cập nhật mới không đạt, dù hệ thống đã được phục hồi.

![Rollback app](images/n5_app-rollback.png)

*Lượt 12:40:56 xác nhận rollback thành công, app active và hai đường health trực tiếp/qua HTTPS đều trả DB tốt.*

![Rollback cấu hình HTTPS thật](images/n5_deploy-rollback-integrated.png)

*Thêm directive sai vào bản sao vhost `app.lab.local-ssl`; script phát hiện lỗi, khôi phục file tốt, `nginx -t` hợp lệ và `/health` qua 443 tốt. Đây là bằng chứng tích hợp khác với bài thử 8443.*

![Khóa deploy](images/n5_deploy-lock.png)

*Lần deploy thứ hai bị từ chối “Có deploy khác đang chạy”, trả 1.*

Chính sách owner được thực hiện tự động trong script, không cần chown thủ công. Kiểm thực tế trên web01 ngày 30/11 lúc 17:41–17:42 xác nhận deploy tốt trả 0; deploy app lỗi trả 1 và rollback thành công. Ở cả hai trường hợp, `/opt/app` là root:root 755, `server.js` root:root 644, toàn bộ cây app không có owner/group ngoài root. Appsvc đọc được file code nhưng không ghi được; code sau rollback có SHA256 khớp bản tốt. Health trực tiếp/HTTPS và healthcheck đầy đủ đạt; nội dung Todo và hai file cấu hình SMTP/DB không thay đổi.

Bằng chứng: [deploy và quyền code](evidence/n5_owner_deploy.txt), [rollback và quyền code](evidence/n5_owner_rollback.txt), [cú pháp/ShellCheck, dữ liệu và healthcheck cuối](evidence/n5_owner_final_checks.txt).

## 5.5. Cảnh báo SMTP và local fallback

`send_alert` ghi log, kiểm điều kiện SMTP, gửi qua msmtp và timeout. Nếu SMTP lỗi/chưa sẵn sàng thì ghi lý do và gọi mail local qua Postfix. `MAIL_TIMEOUT=15` giây giới hạn từng tiến trình gửi; cấu hình msmtp còn đặt timeout 10 giây. `MAILRC=/dev/null` tránh cấu hình mail cá nhân làm lệch bài thử. Postfix local-only giúp demo có thư ngay trong VM khi mất Internet; không dùng `msmtp-mta` thay đường sendmail.

Mã 0 của SMTP/mail nghĩa đã chấp nhận để chuyển tiếp, chưa đủ kết luận thư đến. Kiểm chứng cần mở đúng hộp thư nhận. Một lỗi healthcheck vẫn trả 1 ngay cả khi cảnh báo gửi thành công; nếu cả hai tuyến lỗi, thư viện trả 1 và công cụ còn ghi lỗi gửi cảnh báo.

![SMTP thật và thư nhận](images/n5_mail-smtp.png)

*Lệnh gửi SMTP trả 0, ảnh có thư “SMTP online test” trong Gmail.*

![Fallback SMTP sang mail local](images/n5_mail-fallback.png)

*Account thử trỏ localhost:1 bị từ chối; log chuyển local và mailbox sysadmin có đúng nội dung thư. Không cần cắt mạng hoặc SSH để tạo lỗi.*

![Thư nội bộ](images/n5_mail-local.png)

*Mail local được đọc trực tiếp bằng sysadmin, xác nhận Postfix/mailutils hoạt động độc lập tuyến ngoài.*

## 5.6. Kết quả kiểm thử và phạm vi bằng chứng

| Ca thử | Kết quả quan sát | Bằng chứng |
|---|---|---|
| Cấu hình sai | `MEM_THRESHOLD=sai` bị từ chối, mã 2 | `n5_health-bad-config.png` |
| Vượt ngưỡng | RAM 25% > ngưỡng thử 0%, ghi log, SMTP chấp nhận, healthcheck mã 1 | `n5_health-threshold.png` |
| Dừng service | Nginx inactive, 8443 không nghe, HTTPS lỗi; thư Gmail nhận 3 bất thường; trap bật lại và web v2 tốt | `n5_service-alert.png`, **môi trường thử 8443** |
| Deploy site | Nội dung v2 sau deploy | `n5_deploy-success.png`, môi trường thử |
| Deploy config sai | Rollback tốt | `n5_deploy-rollback.png` ở 8443 và ảnh tích hợp 443 ở §5.4 |
| Deploy app sai | Rollback tốt, mã 1, health trực tiếp/HTTPS tốt | `n5_app-rollback.png`, §5.4 |
| Owner app tự động | Deploy tốt/rollback đều root:root; appsvc đọc nhưng không ghi code; health tốt, dữ liệu và secret giữ nguyên | [Deploy](evidence/n5_owner_deploy.txt), [rollback](evidence/n5_owner_rollback.txt), [kiểm cuối](evidence/n5_owner_final_checks.txt) |
| Chạy đồng thời | Từ chối phiên thứ hai, mã 1 | `n5_deploy-lock.png` |
| Xoay log giữ 2 | Sau 3 lần, .1 là Bản 3, .2 là Bản 2, không .3; log hiện tại ghi tiếp | `n5_logrotate.png` |
| Menu nhập sai/gọi tool | `abc`, `99` báo sai; gọi healthcheck tốt và quay về menu | `n5_menu-input.png` |
| Backup qua menu N5 | Chọn 2, tạo archive DB/web, rsync sang backup01, checksum trên VM2 khớp, menu nhận hoàn tất | `n5_menu-backup.png` |
| Nhận bản backup từ VM2 | Tải archive và checksum qua SSH cổng 22; kiểm SHA256 của bản nhận trả OK | `n5_backup-from-vm2.png` |
| Restore qua menu N5 | Chọn 3, xác nhận RESTORE/YES, script N4 phục hồi DB và hai thư mục web, menu nhận hoàn tất | `n5_menu-restore.png` |
| Toàn vẹn sau restore | Dữ liệu Todo và trang status so với bản trước đều mã 0; healthcheck đầy đủ mã 0 | `n5_restore-integrity.png` |
| Quyền bản cài | Tool/lib/config đúng mode, không in secret | `n5_permissions.png` |
| Healthcheck tích hợp | Kiểm đầy đủ `/`, `/data`, service, port, DB và HTTP/HTTPS, PASS mã 0; 8443 không còn listener | `n5_integrated-health.png` |
| Sau reboot web01 | `/data` mount, nginx/labapp/postgresql active; healthcheck đầy đủ mã 0 | `n5_integrated-health-after-reboot.png` |
| Cú pháp và ShellCheck | Kiểm toàn bộ `scripts/*.sh`, cả hai mã 0 | `n5_shellcheck.png`, [output ShellCheck](evidence/n5_shellcheck.txt) |

![Cấu hình sai bị từ chối](images/n5_health-bad-config.png)

*Không thực hiện nghiệp vụ với ngưỡng không phải số, trả mã 2.*

![Cảnh báo dịch vụ và thư thực nhận](images/n5_service-alert.png)

*Trên site riêng 8443, service dừng kích hoạt cảnh báo thực nhận; sau phục hồi service active và trang v2 hoạt động.*

![Xoay và nén log](images/n5_logrotate.png)

*Hai bản nén chứa Bản 3 và Bản 2; log hiện tại tiếp tục nhận nội dung. File .lock là khóa, không tính là thế hệ log.*

![Menu xử lý đầu vào và gọi healthcheck](images/n5_menu-input.png)

*Menu xử lý chữ/số ngoài khoảng và quay về lựa chọn sau khi công cụ healthcheck hoàn tất.*

![Healthcheck tích hợp](images/n5_integrated-health.png)

*Ngày 30/11, hai nhóm disk/service và các lớp DB/HTTP/HTTPS đều đạt; site thử đã không còn listener 8443.*

![Kiểm sau reboot](images/n5_integrated-health-after-reboot.png)

*Trên web01, mount và dịch vụ tồn tại sau khởi động lại, healthcheck đầy đủ trả 0.*

## 5.7. Tích hợp backup/restore N4 và kiểm chất lượng script

### Backup qua menu và nhận bản sao từ VM2

Trên web01, chọn mục **2 — Backup** trong menu N5. Công cụ N4 kiểm dung lượng, dump `appdb` với **5 dòng todos**, đóng gói `/var/www/status` và `/opt/app/public`, tạo `/data/backup/labbackup_20261130_171521.tar.gz`. Luồng retention 7 ngày thực thi với kết quả 0 bản cũ cần xóa trong lần chạy này.

Archive và file SHA256 được rsync sang `sysadmin@192.168.56.20:/data/backup-recv`. Log lúc 17:15:23 xác nhận **Rsync OK, checksum trên VM2 khớp**, backup hoàn tất và menu nhận `backup.sh hoàn tất` rồi hiển thị lựa chọn tiếp theo.

![Backup qua menu N5 và gửi sang VM2](images/n5_menu-backup.png)

*Menu điều phối tới backup N4; archive DB/web được tạo và bản trên backup01 có checksum khớp.*

Trên web01, tải archive `labbackup_20261130_171521.tar.gz` cùng file `.sha256` từ backup01 qua SSH cổng 22 vào `/var/tmp/n5-evidence-from-vm2/`. Lệnh `sha256sum -c` trên bản nhận trả **OK**, xác nhận bản sao có thể được lấy về nguyên vẹn từ VM2.

![Lấy bản sao từ backup01 và kiểm SHA256](images/n5_backup-from-vm2.png)

*Nguồn tải là `/data/backup-recv` trên 192.168.56.20; archive và checksum được nhận đầy đủ, kiểm tra toàn vẹn đạt.*

### Restore dữ liệu qua menu

Lượt thử ngày 30/11 dùng archive `labbackup_20261130_132745.tar.gz` tại `/var/tmp/n5-restore-from-vm2/`. Menu chuyển lựa chọn 3 thành lời gọi `restore.sh -f <archive>`. Sau hai bước xác nhận, N4 kiểm archive và khôi phục phạm vi `all`.

Kết quả lúc 13:30:41: bảng todos từ **0 lên 5 dòng**, checksum nội dung khớp backup; `/var/www/status` và `/opt/app/public` đều có thông báo Web OK. Script báo khôi phục hoàn tất và menu hiển thị lựa chọn tiếp theo.

![Restore qua menu N5](images/n5_menu-restore.png)

*Menu gọi công cụ N4 đúng giao diện và nhận kết quả hoàn tất; DB và cả hai thư mục web có checksum khớp.*

Sau phục hồi, phép so sánh dữ liệu Todo với bản lưu trước thử trả 0; so sánh file status trả 0. App được bật và healthcheck kiểm đầy đủ CPU/RAM, hai filesystem, ba dịch vụ, các cổng, DB và HTTP/HTTPS đều đạt, mã 0.

![Kiểm toàn vẹn và sức khỏe sau restore](images/n5_restore-integrity.png)

*Hai phép so sánh DB/web và healthcheck sau phục hồi đều trả 0.*

### Kiểm cú pháp và ShellCheck

Đã kiểm toàn bộ `scripts/*.sh` trên web01 trong `~/final-project-main`. `bash -n` chạy trong shell con `-e`; output ShellCheck được lưu bằng tee kết hợp pipefail để không che mã lỗi:

```bash
mkdir -p "$HOME/n5-lab/evidence"
bash -e -c 'for script in scripts/*.sh; do bash -n "$script"; done'
printf 'Mã cú pháp: %s\n' "$?"
bash -o pipefail -c 'shellcheck -x -P scripts scripts/*.sh 2>&1 | tee "$HOME/n5-lab/evidence/shellcheck.txt"'
printf 'Mã ShellCheck: %s\n' "$?"
```

Kết quả: **mã cú pháp 0, mã ShellCheck 0**, không có chẩn đoán ShellCheck trong lần kiểm cuối. [Output ShellCheck](evidence/n5_shellcheck.txt) ghi lệnh kiểm toàn bộ `scripts/*.sh` và kết quả `Ma ShellCheck: 0`.

![Kiểm cú pháp và ShellCheck đạt](images/n5_shellcheck.png)

*Kiểm toàn bộ script trong source tích hợp; hai mã thoát đều 0.*

**Kết quả tích hợp N5–N4 đạt:** menu gọi backup và restore đúng giao diện; backup được gửi sang VM2 và lấy về với checksum khớp; DB/web phục hồi đúng dữ liệu, hệ thống hoạt động sau restore. Cú pháp và ShellCheck của bộ script đạt. Các ca nghiệm thu này có ảnh và output tương ứng trong bảng §5.6.

Chính sách xóa bản backup quá hạn và lịch systemd timer được trình bày trong [phần CSDL và sao lưu của N4](04_csdl_sao_luu.md). Deploy vận hành trong phạm vi code/config; dữ liệu DB được phục hồi bằng công cụ N4.

## 5.8. Năm câu hỏi vấn đáp

**1. `set -euo pipefail` và trap xử lý lỗi thế nào?** `-e` dừng ở lỗi chưa xử lý trong phạm vi Bash áp dụng; `-u` bắt biến chưa thiết lập; pipefail không để lệnh cuối thành công che lỗi phía trước. `-E` kế thừa ERR trap ở phạm vi hỗ trợ. ERR ghi lỗi, EXIT dọn/phục hồi theo trạng thái; điều kiện `if/!` và hàm gọi trong điều kiện có ngoại lệ nên không thay thế xử lý lỗi chủ động. Chỉ vào `pending` và các bước `|| return 1` trong rollback làm ví dụ.

**2. Tại sao app active chưa đủ, và đo CPU/RAM ra sao?** Service có thể sống nhưng thiếu listener, lỗi DB hoặc trả HTTP lỗi. Kết hợp systemctl, ss, readiness, health trực tiếp và qua proxy. CPU lấy chênh lệch tổng/idle giữa hai mẫu; RAM dùng MemAvailable vì cache có thể thu hồi; `/data` cần mount riêng để không nhầm với đĩa gốc.

**3. Vì sao rollback thành công vẫn mã 1, và xác nhận phục hồi thế nào?** Yêu cầu triển khai bản mới thất bại, công cụ gọi phải biết để không báo cập nhật thành công. Script phục hồi code/config và quyền truy cập, chạy lại dịch vụ rồi kiểm health trực tiếp và qua HTTPS. Log rollback, trạng thái active và HTTP 200 cùng chứng minh kết quả.

**4. SMTP lỗi thì cảnh báo đi đâu; mail thành công có chứng minh hệ thống khỏe?** Thư viện chuyển mail local qua Postfix, giới hạn thời gian từng tuyến. Phải mở mailbox/Gmail để xác nhận nhận thư. Cảnh báo gửi thành công chỉ chứng minh kênh thông báo, healthcheck vẫn trả 1 khi dịch vụ lỗi. Nếu cả hai tuyến lỗi, ghi lỗi gửi và giữ lỗi nghiệp vụ.

**5. Hai giờ sáng đĩa đầy hoặc cần khôi phục dữ liệu thì ai xử lý?** N4 kiểm chỗ trống trước backup, dọn file dở khi lỗi, dùng send_alert của N5. Restore phải dùng archive do backup tạo và kiểm toàn vẹn; rollback deploy chỉ khôi phục code/config, không thay restore DB. N5 phải gọi đúng tham số N4 trong menu và không đánh dấu toàn bộ đạt chỉ vì menu hiện được.

## 5.9. Tài liệu và file bàn giao

- [README_N5.md](../README_N5.md): điều kiện đầu vào, cài công cụ, cấu hình/mail, vận hành và phối hợp N4; người nhận không cần tài liệu học cá nhân.
- [scripts](../scripts/): source các công cụ; [mẫu cấu hình](../configs/labtools/labtools.conf.example).
- [KEHOACH.md](../KEHOACH.md): hợp đồng nhóm; [báo cáo N2](02_nginx_tls.md), [N3](03_ung-dung-systemd.md), [N4](04_csdl_sao_luu.md): bản nền và điểm nối.
- Tài liệu bàn giao gồm source, cấu hình mẫu, hướng dẫn cài/vận hành và ảnh kết quả. Secret SMTP/DB, private key và archive/staging thật được giữ riêng trên VM.
