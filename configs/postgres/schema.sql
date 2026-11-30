-- N4: lược đồ appdb theo hợp đồng (bảng todos). Chạy bằng user postgres qua setup-db.sh,
-- chạy lại nhiều lần không lỗi. Bảng thuộc postgres; appuser chỉ được cấp đúng quyền cần.
-- ĐÂY LÀ BẢN CHUẨN của bảng todos. app/init.sql (Người 3) giữ định nghĩa giống hệt;
-- sửa cấu trúc bảng hay quyền thì sửa cả hai file.

CREATE TABLE IF NOT EXISTS todos (
    id         SERIAL PRIMARY KEY,
    title      TEXT        NOT NULL CHECK (length(title) BETWEEN 1 AND 200),
    done       BOOLEAN     NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Không ai (kể cả appuser) được tạo bảng mới trong schema public.
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO appuser;

-- Quyền tối thiểu cho app: đúng 3 thao tác app dùng (GET/POST/PUT /todos) và sequence để sinh id.
-- KHÔNG cấp DELETE: app không có chức năng xóa, nếu app bị chiếm quyền thì không xóa được dữ liệu.
-- REVOKE trước để chạy lại trên DB cũ cũng thu hồi quyền thừa (vd DELETE đã cấp ở bản trước).
REVOKE ALL ON todos FROM appuser;
GRANT SELECT, INSERT, UPDATE ON todos TO appuser;
GRANT USAGE, SELECT ON SEQUENCE todos_id_seq TO appuser;
