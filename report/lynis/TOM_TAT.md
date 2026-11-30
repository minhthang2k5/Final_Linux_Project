# Lynis — so sánh trước/sau (VM1 web01, Lynis 3.0.7)

| | Lần 1 (30/11, trước) | Lần 2 (30/11, sau) |
|---|---|---|
| Hardening index | **60** | **67** |
| Tests performed | 260 | 264 |
| Warnings | 2 | **0** |
| Suggestions | 49 | 45 |

Điều kiện: cả hai lần chạy sau UFW + SSH hardening, trên VM chưa cài Nginx/PostgreSQL (chưa ráp).
Lần 1 trước khi cài fail2ban/auditd; lần 2 sau khi khắc phục và reboot.

## Các mục đã khắc phục (đối chiếu `diff` hai file `lynis-report-lan*.dat`)

| Mã | Lynis báo | Cách khắc phục |
|---|---|---|
| PKGS-7392 | **Warning**: có gói chứa lỗ hổng chưa vá | `apt update && apt upgrade` |
| MAIL-8818 | **Warning**: banner SMTP lộ tên phần mềm/hệ điều hành | `postconf -e 'smtpd_banner = $myhostname ESMTP'` |
| DEB-0880 | Chưa có fail2ban | Cài fail2ban, jail `sshd` cổng 2222 (`configs/fail2ban/jail.local`) |
| ACCT-9628 | Chưa có auditd | Cài auditd, theo dõi `/etc/passwd`, `/etc/shadow` (`configs/auditd/identity.rules`) |

## Các gợi ý cố ý không sửa (lý do)
- AUTH-9328 (umask 027): file do `sysadmin` deploy sẽ thành 640, Nginx (`www-data`) không đọc được `/var/www/status`.
- KRNL-6000 `kernel.modules_disabled=1`: khóa nạp module kernel, dễ hỏng VM/UFW.
- FILE-6310 (tách `/home`, `/tmp`, `/var`): phải cài lại hệ điều hành, không tương xứng với phạm vi đồ án.
- SSH-7408, BANN-7126/7130, KRNL-6000 (các sysctl khác): rủi ro thấp trong lab, nhóm ưu tiên xử lý toàn bộ Warning.

File gốc: `lynis-lan1.txt`, `lynis-lan2.txt` (output đầy đủ), `lynis-report-lan1.dat`, `lynis-report-lan2.dat`.
