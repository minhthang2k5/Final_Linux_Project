# Đối chiếu checklist Người 5

Đối chiếu ngày 30/11/2026 với mục “Checklist hoàn thành — Người 5” trong `KEHOACH.md` do người học cung cấp tại thư mục dự án, source nhánh `n5-integration` và ảnh/output trong repo. Tham chiếu phân công chung: [KEHOACH.md](../KEHOACH.md). Kết quả chi tiết: [báo cáo N5](05_tu_dong_hoa.md); hướng dẫn nhận phần N5: [README_N5.md](../README_N5.md).

“Đạt” là có code và bằng chứng phù hợp phạm vi ghi trong hàng. “Cần xác nhận” không có nghĩa chức năng lỗi, mà bằng chứng hiện tại chưa bao phủ đủ câu trong checklist. Không thay đổi các ô checklist của thành viên khác.

## 1. Yêu cầu chung

| Yêu cầu | Kết quả đối chiếu | Căn cứ |
|---|---|---|
| Shebang và chú thích đầu file | Đạt | Source N5 và backup/restore N4 |
| `set -euo pipefail` | Đạt | Các công cụ có strict mode, một số thêm `-E` |
| Trap ERR, EXIT khi cần | Đạt đối với công cụ vận hành | Deploy/rotate dùng EXIT; lib là thư viện được source, để chương trình gọi giữ trap riêng |
| `-h/--help`, getopts khi hợp lý | Đạt đối với 6 công cụ vận hành; template còn điểm cần chốt | Healthcheck/deploy/logrotate/menu/backup/restore có help. `_template.sh` hiện chỉ xử lý `-h`, không có nhánh `--help`; source lib trước khi đọc tham số nên help template còn phụ thuộc cấu hình |
| Log rõ thao tác | Đạt | Log tool, menu và bằng chứng backup/restore |
| ShellCheck toàn bộ script | Đạt trên VM tích hợp; bản Windows đã kiểm tĩnh dạng LF | [Ảnh](images/n5_shellcheck.png), [output mã 0](evidence/n5_shellcheck.txt) |

`lib.sh` và `_template.sh` không phải nghiệp vụ vận hành độc lập: lib cung cấp API; template là khung viết script. Nếu áp dụng dòng “mọi script có --help” cho cả template, cần hoàn thiện giao diện template; không ghi nhận template hiện đã hỗ trợ option dài.

## 2. Từng công cụ

| Yêu cầu | Kết quả đối chiếu | Căn cứ |
|---|---|---|
| Menu gọi từng mục, xử lý chữ/số sai/rỗng | Cần xác nhận đủ các nhánh | Ảnh có `abc`, `99`, gọi healthcheck; ảnh khác có backup và restore. Source có nhánh nhập rỗng/Deploy/Xoay log nhưng chưa có kết quả chạy các nhánh này trong menu |
| Deploy đúng đích, chown/chmod, test → reload → xác nhận | Chức năng triển khai đạt; owner app cần chốt tự động hóa | Site/app deploy thành công. Candidate app thuộc appsvc và được rsync sang `/opt/app`; chính sách root sở hữu code của N3 hiện có bước chown thủ công sau deploy |
| Deploy config lỗi tự rollback, site vẫn chạy | Đạt | [Cấu hình HTTPS thật](images/n5_deploy-rollback-integrated.png) |
| Deploy app restart, kiểm health và rollback khi lỗi | Đạt | [Rollback app](images/n5_app-rollback.png), health trực tiếp/HTTPS tốt |
| Healthcheck CPU/RAM/disk `/` và `/data`, port/service | Đạt | [Healthcheck tích hợp](images/n5_integrated-health.png) |
| Hạ ngưỡng → log và cảnh báo | Đạt | [Ngưỡng thử](images/n5_health-threshold.png): RAM vượt ngưỡng, log, SMTP chấp nhận, mã 1 |
| Dừng service → phát hiện, gửi mail | Đạt ở môi trường thực hành | [Cảnh báo dịch vụ](images/n5_service-alert.png): Nginx/site thử 8443, thư Gmail thực nhận và dịch vụ phục hồi |
| Mail thực sự đến hộp thư | Đạt | [SMTP](images/n5_mail-smtp.png), [mail local](images/n5_mail-local.png), thư cảnh báo dịch vụ |
| Local dự phòng khi SMTP mất kết nối | Đạt | [Fallback](images/n5_mail-fallback.png): SMTP lỗi, thư local nhận được |
| Xoay/nén log, giữ N và xóa thế hệ cũ | Đạt | [Logrotate](images/n5_logrotate.png): 3 lượt, giữ 2, nội dung đúng và ghi tiếp được |
| N4 source lib, ghi log labtools | Đạt | Source backup/restore và log khi [backup qua menu](images/n5_menu-backup.png), [restore qua menu](images/n5_menu-restore.png) |
| Đổi ngưỡng trong config làm hành vi đổi | Đạt | Ngưỡng thử 0 kích hoạt bất thường, không hard-code trong script |
| Cài `/opt/labtools`, cấu hình mẫu trong repo | Đạt | [Quyền bản cài](images/n5_permissions.png), source mẫu cấu hình và kết quả menu tích hợp |

Backup N4 qua menu tạo archive và rsync sang VM2 với checksum khớp; [tải bản sao từ VM2](images/n5_backup-from-vm2.png) đạt SHA256. Restore qua menu phục hồi Todo từ 0 lên 5 dòng và hai thư mục web; [so sánh DB/web và healthcheck sau restore](images/n5_restore-integrity.png) đều mã 0. Các bước tích hợp này đã có bằng chứng hoàn thành.

## 3. Hiểu để trả lời

| Yêu cầu | Trạng thái |
|---|---|
| Giải thích từng cờ strict mode và một tình huống sử dụng | Đã có nội dung trả lời trong báo cáo; cần người học tự trình bày |
| Phân biệt ERR và EXIT | Đã có nội dung trả lời; cần trình bày bằng code |
| Giải thích test → reload → xác nhận → rollback | Đã có luồng và ảnh; cần tập trình bày trực tiếp |
| Phân biệt trạng thái thật với process còn chạy | Đã có nội dung service/port/HTTP/DB; cần tự giải thích |
| Giải thích cảnh báo ShellCheck nếu còn | Kết quả cuối mã 0; cần hiểu ví dụ chẩn đoán và cách kiểm |

Tài liệu và câu trả lời mẫu không thay thế buổi vấn đáp. Chưa có xác nhận diễn tập demo N5 khoảng 4 phút hoặc hỏi chéo nội bộ trong bằng chứng hiện có.

## 4. Công việc còn lại để chốt phần cá nhân

1. Xác nhận menu với Enter rỗng và gọi Deploy/Xoay log từ menu trên VM thử; lưu kết quả để bao phủ đúng dòng “chọn từng mục”. Không cần lặp lại backup/restore hoặc phá dữ liệu.
2. Chốt quyền code app với N3: nếu yêu cầu `/opt/app` root sở hữu sau mỗi deploy, đưa bước đặt owner vào quy trình deploy tự động. Bước thủ công đang ghi trong README mô tả cách vận hành hiện tại.
3. Chốt phạm vi template: nếu dùng yêu cầu `--help` cho mọi file `.sh`, template cần nhánh option dài và xử lý help trước khi phụ thuộc cấu hình. Các công cụ vận hành đã có help.
4. Tập demo và hỏi chéo theo checklist. Dùng cấu hình thật cho demo hệ thống ghép; việc đã đạt trên VM riêng không tự xác nhận hệ thống trên máy chính.
5. N1 review PR, thống nhất cổng SSH 22 ở VM riêng với hợp đồng 2222 khi bàn giao và ghép main; không tự chuyển cổng đang quản trị chỉ để khớp ví dụ.

Gói tài liệu N5 đã có README, báo cáo, ảnh và output ShellCheck. Retention/timer và nghiệm thu restore toàn nhóm thuộc phần phối hợp N4/N1, theo kế hoạch chung.
