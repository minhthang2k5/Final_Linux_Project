# Phần 2 — Nginx, virtual host và TLS

**Người phụ trách:** Nguyễn Anh Tuấn - 23120394

## 1. Mục tiêu và kiến trúc

Nginx chạy trên VM `web01` (`192.168.56.10`) và là điểm vào duy nhất của web. Hệ thống có hai virtual host:

| Tên miền           | Vai trò                 | Đích xử lý                                           |
| ------------------ | ----------------------- | ---------------------------------------------------- |
| `app.lab.local`    | Ứng dụng Todo           | Nginx reverse proxy tới Express tại `127.0.0.1:5000` |
| `status.lab.local` | Website trạng thái tĩnh | Nginx đọc file tại `/var/www/status`                 |

Trong giai đoạn làm riêng, backend của `app.lab.local` là một Python mock server lắng nghe tại `127.0.0.1:5000`. Mock server in các header nhận được để kiểm chứng Nginx proxy đúng. Trên VM đã ráp, backend là ứng dụng Todo thật chạy bằng `labapp.service` của Người 3. Nginx giữ nguyên cấu hình vì ứng dụng thật dùng cùng địa chỉ và cổng.

```
Máy Windows (192.168.56.1)
       │ HTTPS :443
       ▼
web01 (192.168.56.10)
  Nginx
   ├── app.lab.local ──► 127.0.0.1:5000 (Express)
   └── status.lab.local ──► /var/www/status
```

## 2. Cấu hình Nginx

Các file cấu hình thật nằm trong `configs/nginx/`:

| File                   | Vai trò                                                        |
| ---------------------- | -------------------------------------------------------------- |
| `app.lab.local`        | Nhận HTTP cổng 80 và trả redirect 301 sang HTTPS cho app       |
| `app.lab.local-ssl`    | Lắng nghe HTTPS cổng 443, kết thúc TLS và proxy tới app        |
| `status.lab.local`     | Nhận HTTP cổng 80 và trả redirect 301 sang HTTPS cho site tĩnh |
| `status.lab.local-ssl` | Lắng nghe HTTPS cổng 443 và phục vụ `/var/www/status`          |

Virtual host app dùng `proxy_pass http://127.0.0.1:5000`. App chỉ lắng nghe loopback nên không thể bị truy cập trực tiếp từ mạng; mọi request bên ngoài phải qua Nginx. Cấu hình proxy chuyển bốn header sau:

| Header              | Giá trị Nginx gửi            | Ý nghĩa                                                                            |
| ------------------- | ---------------------------- | ---------------------------------------------------------------------------------- |
| `Host`              | `$host`                      | Giữ tên miền người dùng đã gọi, để backend biết request dành cho virtual host nào. |
| `X-Real-IP`         | `$remote_addr`               | IP thật của client kết nối tới Nginx.                                              |
| `X-Forwarded-For`   | `$proxy_add_x_forwarded_for` | Chuỗi IP client/proxy; giữ được thông tin khi có nhiều proxy.                      |
| `X-Forwarded-Proto` | `$scheme`                    | Cho backend biết request gốc dùng `http` hay `https`.                              |

Nếu thiếu `X-Forwarded-For`, backend chỉ thấy địa chỉ của Nginx (`127.0.0.1`) thay vì địa chỉ client. Điều này làm log, audit, giới hạn tốc độ hoặc chính sách theo IP thiếu chính xác.

Trước mỗi lần áp dụng cấu hình đều chạy:

```bash
sudo nginx -t
sudo systemctl reload nginx
```

`nginx -t` chỉ kiểm tra cú pháp và khả năng nạp cấu hình, chưa thay đổi service. `reload` yêu cầu Nginx nạp cấu hình mới nhưng giữ các request đang phục vụ; `restart` dừng rồi khởi động lại process nên có thể làm gián đoạn ngắn.

![Kết quả nginx -t](images/n2_nginx-test.png)

## 3. TLS tự ký và chuyển hướng HTTPS

Script `configs/tls/generate-cert.sh` tạo một certificate RSA 2048 bit, hiệu lực 365 ngày, tại:

```text
/etc/nginx/ssl/lab.local.crt
/etc/nginx/ssl/lab.local.key
```

Certificate chứa Subject Alternative Name (SAN) cho cả `app.lab.local` và `status.lab.local`. Private key thuộc `root:root`, mode `600`; certificate có thể đọc công khai, mode `644`. Key và certificate sinh ra trên VM không được commit vào Git; `.gitignore` bỏ qua `*.key`, `*.pem` và `*.crt`.

![Subject, hạn dùng, SAN và quyền certificate/key](images/n2_certificate.png)

Mỗi virtual host HTTP chỉ thực hiện:

```nginx
return 301 https://$host$request_uri;
```

Nhờ vậy mọi đường dẫn và query string được giữ nguyên khi chuyển sang HTTPS. Virtual host HTTPS lắng nghe cổng 443 và sử dụng cùng certificate/key trên.

### Vì sao không dùng Let's Encrypt

Let's Encrypt cần thực hiện thử thách ACME để xác nhận người yêu cầu kiểm soát domain. Hai tên `app.lab.local` và `status.lab.local` chỉ được khai báo trong file `hosts` của máy Windows, thuộc mạng VirtualBox Host-Only và không có DNS công khai. Máy chủ ACME trên Internet không thể kết nối vào VM tại `192.168.56.10` để xác minh HTTP-01 hoặc TLS-ALPN-01. Vì vậy certificate tự ký là lựa chọn phù hợp cho môi trường lab nội bộ. Trình duyệt cảnh báo "Not secure" vì certificate không được CA mà trình duyệt tin cậy ký, không phải vì kết nối bị mất mã hóa.

## 4. Kết quả kiểm thử

### 4.1 HTTP chuyển hướng sang HTTPS

Từ Windows, cả hai virtual host trả `301 Moved Permanently` và `Location` đúng domain HTTPS.

![HTTP redirect sang HTTPS](images/n2_http-redirect.png)

### 4.2 HTTPS hoạt động cho hai virtual host

`curl.exe -k` bỏ qua bước kiểm chứng CA của certificate tự ký để kiểm tra kết nối TLS. Kết quả cho thấy `app.lab.local` chuyển request tới backend, còn `status.lab.local` trả trang tĩnh.

![Hai endpoint HTTPS](images/n2_https-curl.png)

Kết quả trên trình duyệt cũng xác nhận hai domain phân biệt:

![App qua HTTPS](images/n2_https-app.png)

![Status qua HTTPS](images/n2_https-status.png)

### 4.3 Kiểm tra phân giải virtual host theo Host header

Hai request gửi cùng tới IP `192.168.56.10` nhưng thay đổi `Host` header. Nginx chọn đúng virtual host: app trả output backend, status trả nội dung tĩnh.

![Hai vhost theo Host header](images/n2_two-vhosts.png)

HTTP đã được thiết kế để redirect bắt buộc sang HTTPS, nên kiểm tra nội dung hai vhost được thực hiện qua HTTPS. Kiểm tra redirect HTTP được tách riêng ở mục 4.1.

### 4.4 Header proxy thực sự tới backend

Client Windows gọi `https://app.lab.local`. Response từ mock backend và log trên `web01` đều cho thấy các header do Nginx thêm vào:

```text
Host: app.lab.local
X-Real-IP: 192.168.56.1
X-Forwarded-For: 192.168.56.1
X-Forwarded-Proto: https
```

![Header thấy ở client](images/n2_proxy-headers-client.png)

![Header ghi nhận ở backend](images/n2_proxy-headers-backend.png)

### 4.5 Firewall và kiểm tra từ máy khác

UFW bật với chính sách mặc định chặn incoming, cho phép outgoing. Chỉ ba cổng TCP cần thiết được mở: `2222` cho SSH quản trị, `80` để redirect HTTP sang HTTPS, và `443` cho hai virtual host HTTPS. Windows truy cập được cả hai endpoint HTTPS qua mạng Host-Only.

![UFW và truy cập từ Windows](images/n2_ufw-443.png)

### 4.6 Kiểm thử lại trên VM đã ráp

Sau khi nhóm triển khai `labapp.service` và PostgreSQL trên `web01`, đã kiểm tra lại từ máy Windows (`192.168.56.1`):

| Kiểm tra | Kết quả |
|---|---|
| `nginx -t` | Cú pháp hợp lệ, `test is successful` |
| `nginx`, `labapp`, `postgresql` | Cả ba service đều `active` |
| HTTP tới cả hai domain | Trả `301`, `Location` trỏ tới HTTPS đúng domain |
| `https://app.lab.local/health` | `{"status":"ok","db":"ok"}` |
| `https://app.lab.local/todos` | Trả danh sách Todo từ PostgreSQL |
| `https://status.lab.local/` | Trả trang tĩnh trạng thái hệ thống |
| Trình duyệt Todo | Xem, thêm và đánh dấu xong được; `POST /todos` trả `201`, `PUT /todos/7` trả `200` |
| Log `labapp` | Request từ Windows được ghi `IP: 192.168.56.1` |

Chứng chỉ trên VM đã ráp có SAN cho cả hai domain; private key vẫn thuộc `root:root` với mode `600`. UFW bật và chỉ mở `2222/tcp`, `80/tcp`, `443/tcp`. App thật ghi lại IP từ `X-Real-IP`; ảnh mock backend ở mục 4.4 là bằng chứng cho đầy đủ bốn proxy header.

![Kiểm tra HTTP, HTTPS và app thật từ Windows trên VM đã ráp](images/n2_integrated-curl.png)

Log của `labapp` trên VM đã ráp xác nhận request từ Windows mang IP client `192.168.56.1`; thao tác thêm Todo trả `201` và đánh dấu hoàn thành trả `200`:

![Log app thật nhận request qua Nginx](images/n2_integrated-app-log.png)

Trình duyệt Windows hiển thị ứng dụng Todo thật qua HTTPS và việc mới được đánh dấu hoàn thành:

![Giao diện Todo qua HTTPS trên VM đã ráp](images/n2_integrated-browser.png)

Ảnh nhóm chụp trên VM đã ráp cho thấy `/health` qua Nginx trả thành công và giao diện Todo thật đọc được dữ liệu:

![Nginx và health trên VM đã ráp](images/n1_rap-04-nginx.png)

![Giao diện Todo trên VM đã ráp](images/n1_rap-04-app-browser.png)

## 5. Cách tái tạo trên web01

```bash
# 1. Cài Nginx
sudo apt update
sudo apt install -y nginx openssl curl

# 2. Cài site tĩnh
sudo install -d -o www-data -g www-data -m 0755 /var/www/status
sudo install -o www-data -g www-data -m 0644 web/status/index.html /var/www/status/index.html

# 3. Cài Nginx config từ repo
sudo cp configs/nginx/* /etc/nginx/sites-available/
sudo ln -s /etc/nginx/sites-available/app.lab.local /etc/nginx/sites-enabled/
sudo ln -s /etc/nginx/sites-available/app.lab.local-ssl /etc/nginx/sites-enabled/
sudo ln -s /etc/nginx/sites-available/status.lab.local /etc/nginx/sites-enabled/
sudo ln -s /etc/nginx/sites-available/status.lab.local-ssl /etc/nginx/sites-enabled/

# 4. Tạo certificate và nạp cấu hình
sudo bash configs/tls/generate-cert.sh
sudo nginx -t
sudo systemctl enable --now nginx
sudo systemctl reload nginx
```

Trên máy Windows, thêm hai dòng sau vào file `C:\Windows\System32\drivers\etc\hosts` bằng quyền Administrator:

```text
192.168.56.10 app.lab.local
192.168.56.10 status.lab.local
```

Khi app thật đã được triển khai, kiểm tra luồng tích hợp bằng:

```powershell
curl.exe -k https://app.lab.local/health
curl.exe -k https://app.lab.local/todos
```

## 6. Câu hỏi vấn đáp tự đặt

1. **Một request tới `https://app.lab.local/todos` đi như thế nào?** Trình duyệt phân giải domain thành `192.168.56.10`, bắt tay TLS với Nginx tại cổng 443, Nginx giải mã và proxy request tới `127.0.0.1:5000`. Express xử lý `/todos`, truy vấn PostgreSQL tại `127.0.0.1:5432`, rồi response quay lại qua Nginx đã mã hóa TLS tới trình duyệt.
2. **Tại sao app chỉ nghe `127.0.0.1`?** App không cần phơi cổng 5000 ra mạng. Nginx chịu trách nhiệm TLS, virtual host và log truy cập, giảm bề mặt tấn công của app.
3. **Certificate tự ký khác certificate CA ở đâu?** Cả hai đều mã hóa TLS. Certificate CA được ký bởi một CA mà trình duyệt đã tin cậy, nên trình duyệt xác thực được danh tính domain; certificate tự ký không có chuỗi tin cậy đó nên cảnh báo.
4. **`reload` khác `restart` thế nào?** `reload` nạp lại config và giữ request đang xử lý; `restart` dừng process rồi khởi động lại, có thể làm request ngắt trong thời gian ngắn.
5. **Vì sao vẫn mở cổng 80 khi tất cả nội dung dùng HTTPS?** Cổng 80 không phục vụ nội dung ứng dụng; nó trả 301 để người dùng gõ URL HTTP vẫn được chuyển an toàn sang HTTPS.
