# 1. Tổng quan hệ thống, hạ tầng và gia cố bảo mật (Người 1)

> Phụ trách: Minh Thắng (nhóm trưởng). Phạm vi: hai máy ảo, mạng, lưu trữ `/data`, tường lửa UFW,
> gia cố SSH, fail2ban, auditd, Lynis. Tương ứng thành phần TP1 (Mục 3 của đề) và tiêu chí **Bảo mật 20%**.

## 1.1 Hướng đồ án và môi trường

- **Hướng chọn:** hệ thống hợp nhất. Nginx (reverse proxy, 2 vhost, HTTPS tự ký) → ứng dụng Todo
  (Node.js/Express, chạy bằng systemd) → PostgreSQL (chỉ nghe localhost), vận hành bằng bộ công cụ Bash
  và sao lưu rsync sang máy thứ hai.
- **Trình ảo hóa:** Oracle VirtualBox trên Windows 11.
- **Hệ điều hành:** Ubuntu Server 22.04.5 LTS (kernel 5.15.0-204), cài sạch từ ISO.

| Máy | Hostname | IP Host-Only | Vai trò |
|---|---|---|---|
| VM1 | `web01` | 192.168.56.10 | Nginx, app, PostgreSQL, bộ công cụ, nguồn backup |
| VM2 | `backup01` | 192.168.56.20 | Nhận bản sao lưu qua rsync (`/data/backup-recv`), đóng vai máy tấn công khi demo fail2ban |

Hostname đặt theo chức năng để nhìn dấu nhắc lệnh là biết đang đứng trên máy nào. `hostnamectl` cho thấy
hai máy có Machine ID khác nhau, xác nhận VM2 đã được tạo lại định danh sau khi clone.

![hostnamectl và sudo -l trên web01](images/n1_hostname-sudo-vm1.png)

![hostnamectl và sudo -l trên backup01](images/n1_hostname-sudo-vm2.png)

### Bảng phân công

| Người | Vai trò | Thành phần của đề |
|---|---|---|
| 1 | Hạ tầng, mạng, gia cố hệ thống | TP1 (Mục 3) |
| 2 | Nginx, vhost, TLS | TP1 (Mục 3) |
| 3 | Ứng dụng & systemd | TP2 (Mục 4) |
| 4 | CSDL, sao lưu & khôi phục | TP2 (CSDL) + TP3 (Mục 5) |
| 5 | Bộ công cụ tự động hóa & cảnh báo | TP3 (Mục 5) |

## 1.2 Sơ đồ VM và chế độ mạng

```
                     Internet
                        │
             ┌──────────┴───────────┐  NAT (10.0.2.0/24) — mỗi VM một card riêng,
             │                      │  chỉ dùng để ra ngoài (apt, mail)
   ┌─────────┴──────────┐  ┌────────┴───────────┐
   │ VM1 web01          │  │ VM2 backup01       │
   │ enp0s3: 10.0.2.15  │  │ enp0s3: 10.0.2.15  │
   │ enp0s8: .56.10     │  │ enp0s8: .56.20     │
   │                    │  │                    │
   │ UFW: 2222,80,443   │  │ UFW: 2222          │
   │ Nginx :443 ─► app  │  │                    │
   │ 127.0.0.1:5000 ─►  │  │ /data/backup-recv  │
   │ PostgreSQL         │  │                    │
   │ 127.0.0.1:5432     │  │                    │
   │ /data/backup ──────┼──┼─► rsync qua SSH    │
   └─────────┬──────────┘  └────────┬───────────┘
             │  Host-Only 192.168.56.0/24       │
             └──────────────┬───────────────────┘
                            │
                 Windows (192.168.56.1)
                 trình duyệt, SSH quản trị
```

| Card | Chế độ | Dùng để |
|---|---|---|
| Adapter 1 (`enp0s3`) | NAT, DHCP | Ra Internet để cài gói, cập nhật bảo mật. Từ ngoài không truy cập ngược vào được |
| Adapter 2 (`enp0s8`) | Host-Only, IP tĩnh | Máy Windows ↔ VM và VM1 ↔ VM2. Mạng riêng, không lộ ra mạng thật |

Hai card tách biệt vai trò: Host-Only cho mọi kết nối quản trị và dịch vụ (IP cố định, không phụ thuộc
mạng nhà), NAT chỉ để đi ra. Card Host-Only **không đặt gateway**, nếu không route mặc định sẽ đi nhầm
ra mạng không có Internet.

## 1.3 Các bước xây dựng (quyết định then chốt)

1. **VM nền dùng chung.** Dựng VM1 một lần, cập nhật và cài công cụ chung (`git curl rsync shellcheck
   mailutils`), rồi export `web01-base.ova` cho cả nhóm để mọi người làm trên cùng một môi trường.
   VM2 được clone từ VM1, sau đó **tạo lại SSH host key và machine-id** để hai máy không trùng định danh.
2. **IP tĩnh bằng netplan** (`/etc/netplan/50-cloud-init.yaml`): `enp0s3` DHCP, `enp0s8` địa chỉ tĩnh.
   Sau lần reboot đầu tiên IP tĩnh bị mất vì **cloud-init ghi đè file netplan khi khởi động**; khắc phục
   bằng `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg` chứa `network: {config: disabled}`.
3. **Múi giờ `Asia/Ho_Chi_Minh`** để log, timer 02:00 và tên file backup có timestamp đúng giờ Việt Nam.
4. **`/etc/hosts`** ánh xạ `web01 app.lab.local status.lab.local` và `backup01`, để gọi máy bằng tên.
5. **Tài khoản quản trị non-root `sysadmin`** có sudo; mọi thao tác dùng `sudo` nên được ghi log và
   auditd ghi nhận người thật (`auid`). Root không đăng nhập SSH được (Mục 1.6).
6. **SSH key** ed25519 từ Windows sang hai VM, và khóa riêng của `sysadmin` trên VM1 sang VM2 (không
   passphrase vì `backup.sh` chạy tự động lúc 02:00). `~/.ssh/config` trên VM1 khai báo `backup01`
   dùng cổng 2222.

## 1.4 Vùng dữ liệu `/data` mount qua fstab

Đề yêu cầu *vùng dữ liệu/sao lưu riêng mount qua `/etc/fstab`, tồn tại sau reboot*. Ổ ảo 25 GB được
cài với LVM; volume group `ubuntu-vg` còn trống 11.5 GB nên tạo một logical volume riêng:

```bash
sudo lvcreate -L 8G -n data ubuntu-vg
sudo mkfs.ext4 /dev/ubuntu-vg/data
sudo mkdir -p /data /data/backup /data/backup-recv
# dòng fstab:
UUID=961b9cf4-4338-41a8-9b5d-d84a0b180cbe /data ext4 defaults,nofail 0 2
```

- **Vì sao tách riêng:** backup lớn dần; nếu nằm chung ổ gốc mà đầy thì PostgreSQL, log và app cùng ngừng.
  Tách ra thì `/data` đầy chỉ làm backup lỗi. `backup.sh` còn kiểm tra `mountpoint -q /data` để không
  âm thầm ghi xuống ổ gốc khi `/data` chưa mount.
- **Vì sao UUID:** UUID gắn với hệ thống file, không đổi khi thêm/bớt ổ (tên `/dev/sdX` có thể đổi).
- **Vì sao `nofail`:** nếu đĩa hỏng hoặc thiếu, máy vẫn khởi động và SSH vào được để sửa, thay vì kẹt ở
  emergency mode.
- Kiểm tra không cần reboot: `sudo umount /data && sudo mount -a && findmnt --verify`. Sau đó reboot thật
  và xác nhận `/data` vẫn được mount.

![fstab UUID trên VM1](images/n1_fstab-uuid.png)

![Sau reboot: /data còn, các dịch vụ bảo mật tự chạy](images/n1_reboot-data.png)

## 1.5 Tường lửa UFW

Chính sách: **mặc định chặn mọi chiều vào, cho phép chiều ra, chỉ mở đúng cổng có người ngoài cần dùng.**
File nộp: `configs/ufw/setup-ufw.sh` (script tạo luật, `-r web|backup`), `ufw-status-*.txt` và
`user.rules-*` lấy từ hai VM.

| Cổng | VM1 | VM2 | Vì sao mở | Kẻ tấn công được gì nếu cổng mở | Giảm rủi ro |
|---|---|---|---|---|---|
| 2222/tcp | ✔ | ✔ | SSH quản trị; VM2 nhận rsync backup | Dò mật khẩu để vào máy, rồi leo quyền qua sudo | Key, cấm root, `AllowUsers`, `MaxAuthTries`, fail2ban |
| 80/tcp | ✔ | | Nginx trả 301 sang HTTPS | Đọc trộm nếu có nội dung đi qua HTTP | Cổng 80 không phục vụ nội dung, chỉ chuyển hướng |
| 443/tcp | ✔ | | HTTPS cho `app.lab.local`, `status.lab.local` | Tấn công lỗ hổng Nginx/app | App không lộ trực tiếp, TLS mã hóa đường truyền |

**Không mở:** 5000 (Express) và 5432 (PostgreSQL) chỉ nghe `127.0.0.1` và đi qua Nginx, mở ra là cho phép
bỏ qua TLS hoặc dò mật khẩu DB; 25 (Postfix) chỉ nghe localhost. Với 5000/5432 có hai lớp chặn: dịch vụ
chỉ bind localhost và tường lửa không mở. Cổng 22 chỉ mở tạm trong lúc chuyển SSH sang 2222, sau khi
kiểm tra cổng mới thì xóa.

![UFW trạng thái cuối trên VM1](images/n1_ufw-status-vm1.png)

![UFW trạng thái cuối trên VM2](images/n1_ufw-status-vm2.png)

## 1.6 Gia cố SSH

File nộp: `configs/ssh/10-lab-hardening.conf`, đặt trong `/etc/ssh/sshd_config.d/` trên cả hai VM.
Tên bắt đầu bằng `10-` vì sshd lấy **giá trị đầu tiên** đọc được, phải đứng trước `50-cloud-init.conf`.

| Dòng | Chặn điều gì |
|---|---|
| `Port 2222` | Bot quét tự động cổng 22. Chỉ giảm nhiễu, **không** phải lớp bảo vệ chính |
| `PermitRootLogin no` | Tên `root` ai cũng biết, vào được là toàn quyền. Quản trị qua `sysadmin` + `sudo` (có log) |
| `PubkeyAuthentication yes` | Khóa riêng không gửi qua mạng, không dò được như mật khẩu |
| `PasswordAuthentication yes` | **Tạm bật**, xem đánh đổi bên dưới |
| `AllowUsers sysadmin` | Chỉ `sysadmin` được SSH; `appsvc`, `postgres` hay tài khoản lỡ tạo đều bị từ chối |
| `MaxAuthTries 3` | Mỗi kết nối tối đa 3 lần thử, làm chậm dò mật khẩu; khớp `maxretry` của fail2ban |
| `LoginGraceTime 30` | Không cho chiếm chỗ bằng hàng loạt kết nối treo ở bước đăng nhập |
| `X11Forwarding no` | Máy chủ không có giao diện đồ họa; tắt tính năng không dùng |

Thứ tự áp dụng để không tự khóa mình: mở 2222 trên UFW → `sshd -t` → restart ssh → thử cổng mới ở
phiên khác → mới xóa luật cổng 22.

**Đánh đổi `PasswordAuthentication yes`:** fail2ban chỉ phát hiện được khi có người gõ sai mật khẩu, nên
nhóm giữ đăng nhập mật khẩu để trình diễn ban trực tiếp. Rủi ro: kẻ tấn công có thể dò mật khẩu của
`sysadmin`. Giảm nhẹ bằng `MaxAuthTries 3`, `AllowUsers`, fail2ban (3 lần sai → ban) và mật khẩu đủ dài.
Sau buổi demo, cấu hình đúng chuẩn là đổi thành `PasswordAuthentication no` và chỉ dùng khóa.

![sshd -T: các tùy chọn đang có hiệu lực](images/n1_sshd-config.png)

![sysadmin vào được cổng 2222, root bị từ chối](images/n1_ssh-root-denied.png)

![Log máy chủ: root bị chặn vì không có trong AllowUsers](images/n1_ssh-root-log-vm1.png)

## 1.7 fail2ban

File nộp: `configs/fail2ban/jail.local` (fail2ban 0.11.2). Viết trong `jail.local` thay vì sửa `jail.conf`
để không bị ghi đè khi nâng cấp gói.

```ini
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 192.168.56.1   # máy Windows điều khiển demo không bao giờ bị ban
maxretry = 3
findtime = 10m
bantime  = 10m
banaction = ufw                           # ban hiện ra trong "ufw status"

[sshd]
enabled = true
port    = 2222                            # sai cổng thì ban vào cổng 22 vô dụng
logpath = %(sshd_log)s                    # /var/log/auth.log trên Ubuntu
```

**Cơ chế:** sshd ghi `Failed password ... from <IP>` vào `/var/log/auth.log` → fail2ban đọc log, dùng regex
trong `filter.d/sshd.conf` trích IP và đếm → đủ 3 lần trong 10 phút thì chạy `ufw insert 1 reject from <IP>`
(luật nằm trên cùng, xét trước các luật ALLOW) → hết 10 phút tự gỡ. Chỉ bật jail `sshd` vì SSH là dịch vụ
duy nhất có đăng nhập mở ra ngoài; app Todo không có trang login nên jail nginx không có gì để canh.

**Mô phỏng tấn công:** VM2 (không nằm trong `ignoreip`) dùng `sshpass` thử mật khẩu sai 5 lần vào
`192.168.56.10:2222`. Ba lần đầu `Permission denied`, từ lần 4 `Connection refused`.

![Vòng lặp tấn công từ VM2](images/n1_fail2ban-tan-cong.png)

![IP 192.168.56.20 bị ban, UFW có luật REJECT, log ghi Ban](images/n1_fail2ban-ban.png)

![Gỡ ban bằng fail2ban-client set sshd unbanip](images/n1_fail2ban-unban.png)

## 1.8 auditd

File nộp: `configs/auditd/identity.rules` (đặt trong `/etc/audit/rules.d/`, nạp bằng `augenrules --load`,
giữ được sau reboot).

```
-w /etc/passwd -p rwa -k identity
-w /etc/shadow -p rwa -k identity
```

`/etc/shadow` chứa mật khẩu đã băm (kẻ xâm nhập đọc để bẻ), `/etc/passwd` là danh sách tài khoản (sửa để
tạo tài khoản cửa sau). `-p rwa` ghi lại đọc, ghi và đổi thuộc tính; `-k identity` gắn nhãn để tìm.

Kiểm chứng: `sudo cat /etc/shadow`, rồi `sudo ausearch -k identity -f /etc/shadow -x /usr/bin/cat -i`.
Sự kiện ghi `proctitle=cat /etc/shadow`, `uid=root` nhưng **`auid=sysadmin`**: auditd nhớ người đăng nhập
ban đầu, kể cả khi đã nâng quyền bằng sudo, nên truy cập không thể chối.

Đánh giá: `-p r` trên `/etc/passwd` sinh nhiều sự kiện vì file này được đọc liên tục (`sudo`, `ls -l`…).
Thực tế thường chỉ theo dõi `wa` cho `passwd`; nhóm giữ `rwa` theo yêu cầu đề.

![Luật auditd và dấu vết đọc /etc/shadow](images/n1_auditd-shadow.png)

## 1.9 Lynis

Chạy `lynis audit system` (3.0.7) trên VM1, hai lần trong cùng điều kiện (sau UFW/SSH, chưa cài
Nginx/PostgreSQL). Output đầy đủ và file `lynis-report.dat` lưu trong `report/lynis/`.

| | Lần 1 (trước) | Lần 2 (sau) |
|---|---|---|
| **Hardening index** | **60** | **67** |
| Warnings | 2 | **0** |
| Suggestions | 49 | 45 |

So sánh hai file `lynis-report.dat` cho thấy đúng 4 mục đã biến mất:

| Mã | Lynis báo | Khắc phục |
|---|---|---|
| PKGS-7392 | **Warning**: gói chứa lỗ hổng đã công bố chưa vá | `apt update && apt upgrade`, reboot |
| MAIL-8818 | **Warning**: banner SMTP lộ `Postfix (Ubuntu)` | `postconf -e 'smtpd_banner = $myhostname ESMTP'` |
| DEB-0880 | Chưa có fail2ban | Mục 1.7 |
| ACCT-9628 | Chưa có auditd | Mục 1.8 |

Cố ý không sửa: umask 027 (AUTH-9328) làm file deploy thành 640, Nginx `www-data` không đọc được trang tĩnh;
`kernel.modules_disabled=1` khóa nạp module, dễ hỏng VM; tách `/home /tmp /var` phải cài lại hệ điều hành.
Các gợi ý SSH/banner/sysctl còn lại rủi ro thấp trong lab, nhóm ưu tiên xử lý hết Warning.

![Lynis lần 1: 60](images/n1_lynis-truoc.png)

![Hai cảnh báo đã khắc phục](images/n1_lynis-khac-phuc.png)

![Lynis lần 2: 67](images/n1_lynis-sau.png)

## 1.10 Cách tái tạo trên VM mới

```bash
# 1. Mạng: sửa /etc/netplan/50-cloud-init.yaml (enp0s8 IP tĩnh), tắt cloud-init quản lý mạng
echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
sudo netplan apply
# 2. /data: lvcreate + mkfs.ext4 + dòng fstab UUID ... nofail (Mục 1.4), sudo mount -a
# 3. UFW (giữ 22 tạm thời)
sudo ./configs/ufw/setup-ufw.sh -r web -k        # VM2: -r backup -k
# 4. SSH
sudo cp configs/ssh/10-lab-hardening.conf /etc/ssh/sshd_config.d/
sudo sshd -t && sudo systemctl restart ssh       # thử: ssh -p 2222 sysadmin@<ip>
sudo ./configs/ufw/setup-ufw.sh -r web           # đóng 22 khi sshd đã nghe 2222
# 5. fail2ban, auditd
sudo apt -y install fail2ban auditd
sudo cp configs/fail2ban/jail.local /etc/fail2ban/ && sudo systemctl enable --now fail2ban
sudo cp configs/auditd/identity.rules /etc/audit/rules.d/ && sudo augenrules --load
```

## 1.11 Câu hỏi vấn đáp tự đặt

1. **Vì sao mở 2222, 80, 443 mà không mở 5000, 5432?** Chỉ mở cổng người ngoài cần. App và DB chỉ nghe
   localhost, người dùng đi qua Nginx; mở ra là cho phép bỏ qua TLS hoặc dò mật khẩu DB.
2. **Đổi cổng SSH có làm máy an toàn không?** Chỉ giảm bot quét cổng 22. Bảo vệ thật là khóa, cấm root,
   `AllowUsers` và fail2ban.
3. **fail2ban đọc log nào, ban bằng cách nào?** Đọc `/var/log/auth.log`, regex trích IP đăng nhập sai,
   3 lần/10 phút thì chèn luật `REJECT` vào đầu UFW trong 10 phút.
4. **Vì sao fstab dùng UUID và `nofail`? Thiếu đĩa thì sao?** UUID không đổi khi thứ tự ổ đổi; `nofail` cho
   máy vẫn boot và SSH được khi đĩa thiếu, thay vì kẹt emergency mode.
5. **auditd khác log thường ở đâu?** Ghi ở mức nhân, có `auid` là người đăng nhập thật dù đã `sudo`.

## 1.12 Bằng chứng ảnh

| Ảnh | Nội dung |
|---|---|
| `n1_hostname-sudo-vm1.png`, `n1_hostname-sudo-vm2.png` | Hostname, Ubuntu 22.04.5, Machine ID khác nhau, `sysadmin` có sudo |
| `n1_fstab-uuid.png`, `n1_fstab-uuid-vm2.png` | fstab UUID + nofail, `findmnt --verify` không lỗi |
| `n1_reboot-data.png` | Sau reboot: `/data` còn, ufw/ssh/fail2ban/auditd tự chạy |
| `n1_ssh-key-vm1.png`, `n1_ssh-key-vm2.png` | Windows → VM bằng khóa, không hỏi mật khẩu |
| `n1_ssh-vm1-to-vm2.png` | `ssh backup01 true` không mật khẩu (cho rsync) |
| `n1_ufw-status-vm1.png`, `n1_ufw-status-vm2.png` | UFW trạng thái cuối |
| `n1_sshd-port-2222.png`, `n1_sshd-config.png` | sshd nghe 2222, `sshd -T` |
| `n1_ssh-root-denied.png`, `n1_ssh-root-log-vm1.png`, `n1_ssh-root-log-vm2.png` | Root bị từ chối, log AllowUsers |
| `n1_fail2ban-status-truoc.png`, `n1_fail2ban-tan-cong.png`, `n1_fail2ban-ban.png`, `n1_fail2ban-unban.png`, `n1_fail2ban-unban-vm2.png` | Trước, tấn công, ban, gỡ ban |
| `n1_auditd-shadow.png` | Luật auditd và dấu vết đọc `/etc/shadow` |
| `n1_lynis-truoc.png`, `n1_lynis-khac-phuc.png`, `n1_lynis-sau.png`, `n1_lynis-sau-warning.png` | Lynis 60 → 67, 0 warning |
