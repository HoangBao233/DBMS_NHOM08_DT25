# Hướng dẫn cài đặt & chạy mã nguồn – Nhóm 08 (DT25)

- **Đề tài:** DT25 – Báo cáo quản trị bằng Materialized View (*Quản lý doanh thu bán hàng*)
- **Môi trường:** PostgreSQL 18 (`psql` hoặc `pgAdmin 4`)

---

## 1. Thứ tự chạy các tệp SQL trên CSDL trống

Tạo một cơ sở dữ liệu trống (ví dụ `dt25_nhom08`), sau đó chạy tuần tự **đúng theo thứ tự** từ `01` đến `07`:

1. `01_schema.sql` — Tạo lược đồ bảng, khóa chính, khóa ngoại, ràng buộc toàn vẹn và bảng nhật ký làm mới MV.
2. `02_data.sql` — Nạp dữ liệu danh mục ($\ge 20$ dòng) và sinh dữ liệu giao dịch ($\ge 100.000$ dòng).
3. `03_queries_views.sql` — Chạy/tạo 6 truy vấn nghiệp vụ, 3 View thường, 3 Materialized View và `UNIQUE INDEX`.
4. `04_procedures.sql` — Tạo các `PROCEDURE` (bao gồm thủ tục làm mới MV `CONCURRENTLY`).
5. `05_functions.sql` — Tạo các `FUNCTION` (vô hướng, trả về bảng).
6. `06_triggers.sql` — Tạo các hàm trigger và `TRIGGER`.
7. `07_tests.sql` — Chạy toàn bộ ca kiểm thử hợp lệ/vi phạm và kịch bản benchmark DT25.

### Chạy nhanh bằng `psql` (khuyên dùng)

```powershell
psql -U postgres -c "DROP DATABASE IF EXISTS dt25_nhom08;"
psql -U postgres -c "CREATE DATABASE dt25_nhom08;"

psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 01_schema.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 02_data.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 03_queries_views.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 04_procedures.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 05_functions.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 06_triggers.sql
psql -U postgres -d dt25_nhom08 -v ON_ERROR_STOP=1 -f 07_tests.sql
```

### Chạy bằng `pgAdmin 4`

- Mở **Query Tool** trên database `dt25_nhom08`, lần lượt mở và nhấn **Execute (`F5`)** theo đúng thứ tự `01` → `07`.
- Đảm bảo bật **Auto-commit** và chạy riêng câu lệnh `CALL` có chứa `REFRESH MATERIALIZED VIEW CONCURRENTLY` ở mức câu lệnh đơn lẻ (không gộp chung trong một transaction block).

---

## 2. Sao lưu và phục hồi (`pg_dump` / `pg_restore`)

```powershell
# Tạo tệp sao lưu định dạng custom (-Fc)
pg_dump -U postgres -Fc -d dt25_nhom08 -f Nhom08_DT25.backup

# Phục hồi vào một CSDL trống để kiểm chứng
psql -U postgres -c "CREATE DATABASE dt25_restore;"
pg_restore -U postgres -d dt25_restore Nhom08_DT25.backup
```

---

## 3. Quy ước đóng góp mã nguồn cho thành viên nhóm

- Đặt tên đối tượng bằng `snake_case`, tiếng Việt không dấu (`v_*`, `mv_*`, `ux_*`, `sp_*`, `fn_*`, `trg_*`).
- **Bắt buộc** ghi chú thích tác giả ngay phía trên mỗi lệnh `CREATE PROCEDURE`, `CREATE FUNCTION`, `CREATE TRIGGER`:

```sql
-- Tac gia: <Ho va ten>
-- Quy tac nghiep vu: R...
-- Mo ta: <Mo ta ngan gon chuc nang doi tuong>
```

- Không tự ý sửa cấu trúc bảng trong `01_schema.sql` làm ảnh hưởng code thành viên khác; nếu cần bổ sung cột/chỉ mục thì ghi rõ trong thông điệp commit.
