-- =====================================================================
-- init.sql - Tạo bảng todos cho ứng dụng Todo list (Người 3)
-- Chạy bằng tài khoản quản trị (postgres) trên database appdb:
--     sudo -u postgres psql -d appdb < init.sql
-- Chạy lại nhiều lần KHÔNG lỗi nhờ "IF NOT EXISTS"; GRANT chạy lại cũng không sao.
--
-- Bản chuẩn của bảng todos là configs/postgres/schema.sql (Người 4, chạy qua setup-db.sh).
-- File này giữ ĐỊNH NGHĨA GIỐNG HỆT để app có thể tự dựng bảng khi chạy riêng;
-- sửa cấu trúc bảng hay quyền thì sửa cả hai file.
-- =====================================================================

-- Bảng todos: mỗi dòng là một việc cần làm
CREATE TABLE IF NOT EXISTS todos (
    id         SERIAL PRIMARY KEY,                                         -- số thứ tự tự tăng, không trùng
    title      TEXT        NOT NULL CHECK (length(title) BETWEEN 1 AND 200), -- nội dung việc, 1-200 ký tự
    done       BOOLEAN     NOT NULL DEFAULT FALSE,                         -- đã xong chưa (mặc định: chưa)
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()                          -- thời điểm tạo, tự điền
);

-- Cấp quyền tối thiểu cho tài khoản của app (appuser):
-- được kết nối vào database appdb
GRANT CONNECT ON DATABASE appdb TO appuser;
-- chỉ được đọc, thêm, sửa bảng todos (KHÔNG có DELETE, DROP); REVOKE trước để thu hồi quyền thừa nếu có
REVOKE ALL ON TABLE todos FROM appuser;
GRANT SELECT, INSERT, UPDATE ON TABLE todos TO appuser;
-- được dùng "máy phát số" của cột id để thêm dòng mới
GRANT USAGE, SELECT ON SEQUENCE todos_id_seq TO appuser;
