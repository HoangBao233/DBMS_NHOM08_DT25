# YÊU CẦU & PHÂN CÔNG TRIỂN KHAI ĐỀ TÀI DT25

- **Đề tài:** DT25 – Báo cáo quản trị bằng Materialized View
- **Bài toán nhóm chọn:** Quản lý doanh thu bán hàng
- **Môi trường bắt buộc:** PostgreSQL 18, công cụ `pgAdmin 4` hoặc `psql`, mã nguồn SQL và PL/pgSQL
- **Thành viên (7 người):** Bảo (Nhóm trưởng), Tấn, Trường, Tài, Huy, Duy, Khanh
- **Tài liệu gốc đối chiếu:** `DANHMUCDETAI_DBMS.md`

---

## 1. Câu hỏi trọng tâm & Yêu cầu kỹ thuật bắt buộc

### Câu hỏi trọng tâm phải trả lời trực tiếp
> *"Khi nào nên dùng materialized view thay cho khung nhìn thường, và làm mới nó thế nào cho an toàn?"*

### Phần lõi kỹ thuật & phần riêng DT25 (bắt buộc đủ 100%)
1. **Lược đồ & Dữ liệu (`01_schema.sql`, `02_data.sql`):**
   - Tối thiểu 6 bảng (nên dùng 7 bảng, có bảng nhật ký làm mới MV `nhat_ky_lam_moi_mv`) với đầy đủ khóa chính (`PRIMARY KEY`), khóa ngoại (`FOREIGN KEY`), `NOT NULL`, `CHECK`.
   - Bảng danh mục $\ge 20$ dòng; **bảng giao dịch $\ge 100.000$ dòng** (sinh bằng `generate_series`, dữ liệu trải đều qua nhiều tháng/chi nhánh/trạng thái).
2. **Truy vấn & Khung nhìn (`03_queries_views.sql`):**
   - $\ge 6$ truy vấn nghiệp vụ bao phủ: `JOIN`, truy vấn lồng, `GROUP BY`/`HAVING`, phép toán tập hợp (`UNION`/`INTERSECT`/`EXCEPT`), `CTE`.
   - **3 Materialized View tổng hợp** (mỗi MV phải có `UNIQUE INDEX` hợp lệ để chạy `REFRESH ... CONCURRENTLY`) và **3 View thường tương ứng**.
3. **Thủ tục lưu trữ (`04_procedures.sql`):**
   - $\ge 3$ `PROCEDURE` gọi bằng `CALL`.
   - Có đủ: tham số `IN`, `INOUT`/`OUT`, ít nhất 1 tham số có giá trị mặc định, biến cục bộ, `IF`/`LOOP`, xử lý lỗi bằng `RAISE EXCEPTION` và khối `EXCEPTION`.
   - Trong đó có thủ tục làm mới MV dùng `REFRESH MATERIALIZED VIEW CONCURRENTLY` có ghi nhật ký lần làm mới.
4. **Hàm do người dùng định nghĩa (`05_functions.sql`):**
   - $\ge 3$ `FUNCTION` (không tính hàm trigger): có ít nhất 1 hàm trả về giá trị vô hướng, 1 hàm trả về bảng (`RETURNS TABLE` hoặc `SETOF`), khai báo đúng `IMMUTABLE` / `STABLE` / `VOLATILE` (kèm giải thích trong báo cáo).
5. **Bẫy sự kiện / Trigger (`06_triggers.sql`):**
   - $\ge 3$ trigger bao phủ cả `INSERT`, `UPDATE`, `DELETE` và cả `BEFORE`, `AFTER`.
   - Ít nhất 1 trigger dùng `OLD`/`NEW` để chặn vi phạm quy tắc nghiệp vụ.
6. **Kiểm thử (`07_tests.sql`):**
   - Mỗi thủ tục, hàm, trigger có **$\ge 2$ ca kiểm thử**: 1 ca hợp lệ và 1 ca vi phạm; ghi rõ câu lệnh chạy, kết quả mong đợi và kết quả thực tế.
   - Toàn bộ thư mục `src/` (`01` → `07`) chạy tuần tự trên một CSDL trống **không phát sinh lỗi**.
7. **Sao lưu & Phục hồi (`.backup`):**
   - Tạo tệp sao lưu bằng `pg_dump -Fc` và kiểm chứng phục hồi thành công bằng `pg_restore` vào một CSDL trống.
8. **Minh chứng riêng DT25:**
   - Bảng đo thời gian truy vấn (`EXPLAIN (ANALYZE, BUFFERS)`, đo lặp lại nhiều lần) so sánh giữa 3 View thường và 3 Materialized View trên $\ge 100.000$ dòng.
   - Bảng/số liệu phân tích độ trễ dữ liệu (staleness) và khuyến nghị tần suất làm mới có lập luận.
9. **Quy định cá nhân & Đóng gói nộp bài:**
   - **Mọi thành viên** phải là tác giả chính của $\ge 1$ thủ tục, hàm hoặc trigger và ghi chú thích `-- Tac gia: <Họ tên>` ngay phía trên lệnh `CREATE`.
   - Mỗi thành viên đều trình bày một phần khi thuyết trình và trả lời được câu hỏi vấn đáp về chính đối tượng mình viết.
   - Gói nộp `NhomXX_DT25.zip` gồm: Báo cáo PDF (A4, Times New Roman 13, 20–35 trang chưa tính phụ lục), thư mục `src/` (`01_schema.sql` → `07_tests.sql`, `README.md`), tệp `.backup`, slide trình bày, nhật ký nhóm (hoặc lịch sử commit Git).

---

## 2. Quy ước code chung (Bắt buộc tuân thủ để ghép file không lỗi)

- Đặt tên toàn bộ bảng, cột, view, hàm, thủ tục, trigger bằng `snake_case`, tiếng Việt không dấu.
- Tiền tố thống nhất:
  - View thường: `v_<ten>`
  - Materialized View: `mv_<ten>` (kèm chỉ mục duy nhất `ux_<ten>`)
  - Thủ tục: `sp_<ten>`
  - Hàm: `fn_<ten>`
  - Hàm trigger & Trigger: `fn_trg_<ten>` / `trg_<ten>`
- Đầu mỗi `PROCEDURE`, `FUNCTION`, `TRIGGER` bắt buộc có comment:
  ```sql
  -- Tac gia: <Ho va ten>
  -- Quy tac nghiep vu: R...
  -- Mo ta: ...
  ```
- Không tự ý sửa đổi phá vỡ cấu trúc `01_schema.sql` sau khi Tấn đã push xong; nếu một thành viên cần thêm cột/index phụ trợ thì chủ động cập nhật kèm ghi chú trong commit Git để người sau pull về đồng bộ.
- **Nguyên tắc phối hợp bất đồng bộ (không cần họp):** Mọi thành viên làm việc trực tiếp qua repo Git và công cụ Agent. Người phụ trách phần nào được **toàn quyền tự quyết** thiết kế chi tiết của phần đó, miễn đảm bảo đọc kỹ các file đã push trước (đặc biệt `01_schema.sql` và `02_data.sql`) để khớp tên bảng, tên cột và quy tắc nghiệp vụ.

---

## 3. Thứ tự triển khai tổng thể (Bất đồng bộ, không cần họp)

*(Làm theo thứ tự phụ thuộc — người làm bước trước push lên Git để mở khóa cho bước sau; thành viên tự quyết chi tiết phần mình phụ trách và đồng bộ bằng cách pull repo mới nhất.)*

| Thứ tự | Nội dung | Ai phụ trách | Cách tự quyết & đồng bộ qua Git | Điều kiện qua bước |
| :---: | :--- | :--- | :--- | :--- |
| **B1** | Khởi tạo khung `src/` & Quy ước repo | **Bảo** | Bảo tự quyết cấu trúc thư mục `src/01..07`, `README.md` và push lên `main`. | Có sẵn khung `src/` sạch trên repo. |
| **B2** | Thiết kế & push `01_schema.sql`, `02_data.sql` ($\ge 100.000$ dòng) | **Tấn** | **Tấn toàn quyền tự quyết** tên bảng, cột, ràng buộc `CHECK`, quy tắc `R1..Rn` và dữ liệu mẫu, miễn đủ các cột phục vụ View/MV/Proc/Func/Trigger; ghi rõ schema + `R1..Rn` khi push. | `01` + `02` chạy sạch trên DB trống trên PostgreSQL 18. |
| **B3** | Code song song: Truy vấn, 3 View/MV, 3 Thủ tục, 3 Hàm, 3 Trigger + ca test riêng | **Bảo, Tấn, Trường, Tài, Huy, Duy, Khanh** | Mỗi thành viên pull `01` & `02`, tự quyết phần mã mình đứng tên sao cho khớp `01_schema.sql` và quy tắc `R1..Rn` đã push. Trường/Tài/Huy push `03_queries_views.sql` trước hoặc song song để Bảo & Khanh lấy đúng tên 3 MV + `UNIQUE INDEX`. | Tất cả đối tượng chạy đúng, có `-- Tac gia:` và đủ $\ge 2$ ca test mỗi đối tượng. |
| **B4** | Ghép `01` → `07` chạy trên DB trống + Đo benchmark + Test `pg_dump`/`pg_restore` | **Duy, Bảo, Khanh** | Duy tổng hợp `07_tests.sql`; Bảo & Duy kiểm tra chạy tuần tự `01` → `07`; **Khanh tự quyết** kịch bản đo `EXPLAIN ANALYZE`, bảng độ trễ và khuyến nghị tần suất làm mới rồi push số liệu lên repo. | Chạy `01` → `07` không lỗi; có bảng số liệu đo; `pg_restore` thành công. |
| **B5** | Hoàn thiện Báo cáo PDF, Slide & Đóng gói `.zip` | **Cả nhóm** (**Bảo** & **Khanh** ghép chính) | Mỗi người viết phần báo cáo của mình dựa trên code & số liệu đã push trên repo; Bảo tổng hợp PDF + đóng gói `NhomXX_DT25.zip`. | Đủ gói `NhomXX_DT25.zip`, mọi người nắm chắc đoạn code mình đứng tên. |

---

## 4. Chi tiết nhiệm vụ & Thứ tự làm việc của từng thành viên

### 1) Bảo *(Nhóm trưởng)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `sp_lam_moi_bao_cao` *(Thủ tục trọng tâm DT25: làm mới 1 hoặc toàn bộ MV bằng `REFRESH MATERIALIZED VIEW CONCURRENTLY`, ghi log vào `nhat_ky_lam_moi_mv`, trả về thông tin qua `OUT`/`INOUT`)*.
  - `sp_chot_bao_cao_ky` *(Thủ tục chốt/đối soát báo cáo doanh thu theo kỳ, có tham số mặc định, `IF`/`LOOP`, `RAISE EXCEPTION` + khối `EXCEPTION`)*.
- **Thứ tự làm việc:**
  1. **(Bước 1):** Tạo khung thư mục `src/` (`01_schema.sql` → `07_tests.sql`) và `README.md` rồi push lên repo để Tấn bắt đầu.
  2. **(Bước 2 – Sau khi Tấn push `01` & `02`):** Pull và chạy thử xác nhận `01_schema.sql` + `02_data.sql` chạy sạch trên DB trống.
  3. **(Bước 3 – Sau khi có 3 MV trong `03_queries_views.sql`):** Pull `03_queries_views.sql`, tự quyết thiết kế `sp_lam_moi_bao_cao` và `sp_chot_bao_cao_ky` trong `04_procedures.sql` + viết ít nhất 2 ca test cho mỗi thủ tục *(lưu ý tự kiểm tra ràng buộc `REFRESH CONCURRENTLY` không chạy trong transaction block / khối `BEGIN ... EXCEPTION` của PostgreSQL 18)*.
  4. **(Bước 4–5):** Phối hợp Duy kiểm tra chạy sạch tuần tự `01` → `07`; viết **Mục 1 báo cáo** (Bìa, Bảng phân công), tổng hợp xuất báo cáo PDF, đóng gói `NhomXX_DT25.zip` và phụ trách **demo trực tiếp** quy trình làm mới MV.

---

### 2) Tấn *(Phụ trách Schema, Dữ liệu $\ge 100.000$ dòng & Trigger 1)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `trg_kiem_tra_chi_tiet_don` *(Trigger `BEFORE INSERT OR UPDATE` trên bảng chi tiết đơn hàng, dùng `NEW`/`OLD` kiểm tra số lượng $> 0$, đơn giá hợp lệ, không vượt tồn kho)*.
- **Thứ tự làm việc:**
  1. **(Bước 2 – Làm đầu tiên sau khi có khung `src/`):** **Tự quyết toàn bộ** thiết kế `01_schema.sql` (đủ $\ge 6$ bảng, nên gồm `chi_nhanh`, `danh_muc`, `san_pham`, `khach_hang`, `don_hang`, `chi_tiet_don_hang`, `nhat_ky_lam_moi_mv`) và danh sách quy tắc nghiệp vụ `R1..Rn` (ghi chú rõ ngay đầu `01_schema.sql` hoặc trong `README.md` để 6 thành viên còn lại bám theo).
     - *Yêu cầu đầu ra tối thiểu để không thiếu dữ liệu cho phần sau:* có cột `ton_kho` & `don_gia` (sản phẩm); `ngay_dat` trải nhiều tháng/năm, `trang_thai`, `tong_tien` (đơn hàng); `so_luong`, `don_gia_luc_ban` (chi tiết); bảng `nhat_ky_lam_moi_mv` (lưu tên MV, thời điểm bắt đầu/kết thúc, trạng thái, số dòng).
  2. **(Bước 2 tiếp):** Viết `02_data.sql` (danh mục $\ge 20$ dòng; giao dịch $\ge 100.000$ dòng bằng `generate_series`, phân bố đều theo thời gian & chi nhánh), chạy test sạch trên DB trống rồi push lên Git để mở khóa cho 6 thành viên còn lại.
  3. **(Bước 3 – Ngay sau khi push `01` & `02`):** Viết `trg_kiem_tra_chi_tiet_don` trong `06_triggers.sql` và 2 ca kiểm thử (1 hợp lệ, 1 vi phạm) đưa vào `07_tests.sql` (hoặc gửi Duy ghép).
  4. **(Bước 5):** Viết **Mục 2 & Mục 3 báo cáo** (Phân tích bài toán, quy tắc R1..Rn, sơ đồ ERD, lược đồ quan hệ, ràng buộc toàn vẹn) dựa trên chính `01_schema.sql` đã chốt và trình bày phần thiết kế CSDL.

---

### 3) Trường *(Phụ trách Truy vấn 1–3, Cặp View/MV 1 & Hàm vô hướng)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `fn_tinh_chiet_khau` *(Hàm vô hướng `IMMUTABLE`, tính mức/số tiền chiết khấu theo bậc giá trị đơn hàng hoặc hạng khách hàng)*.
- **Thứ tự làm việc:**
  1. **(Bước 3 – Ngay sau khi Tấn push `01` & `02`):** Pull repo, đọc `01_schema.sql` rồi tự quyết và viết:
     - 3 trong 6 truy vấn nghiệp vụ trong `03_queries_views.sql` (bao phủ `JOIN`, `GROUP BY`/`HAVING`, `CTE`).
     - **Cặp 1:** View thường `v_doanh_thu_thang` và Materialized View `mv_doanh_thu_thang` kèm `UNIQUE INDEX` (push sớm lên `03_queries_views.sql` để Bảo và Khanh có tên MV đối chiếu).
     - `fn_tinh_chiet_khau` trong `05_functions.sql` (khai báo `IMMUTABLE`, kèm giải thích lý do chọn `IMMUTABLE`) + 2 ca kiểm thử (hợp lệ/vi phạm).
  2. **(Bước 5):** Viết phần báo cáo thuộc **Mục 4.1 & 4.3** cho các truy vấn, cặp MV 1 và hàm mình phụ trách; trình bày phần này khi thuyết trình.

---

### 4) Tài *(Phụ trách Truy vấn 4–6, Cặp View/MV 2 & Hàm trả về bảng)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `fn_top_san_pham_theo_chi_nhanh` *(Hàm `RETURNS TABLE`, `STABLE`, thống kê top sản phẩm doanh thu cao theo chi nhánh và khoảng ngày)*.
- **Thứ tự làm việc:**
  1. **(Bước 3 – Ngay sau khi Tấn push `01` & `02`):** Pull repo (và pull `03_queries_views.sql` của Trường nếu Trường push trước để tránh trùng truy vấn), tự quyết và viết:
     - 3 truy vấn nghiệp vụ còn lại trong `03_queries_views.sql` (bao phủ truy vấn lồng và phép toán tập hợp `UNION`/`INTERSECT`/`EXCEPT`).
     - **Cặp 2:** View thường `v_hieu_suat_san_pham` và Materialized View `mv_hieu_suat_san_pham` kèm `UNIQUE INDEX` (push lên `03_queries_views.sql` để Bảo và Khanh có tên MV đối chiếu).
     - `fn_top_san_pham_theo_chi_nhanh` trong `05_functions.sql` (khai báo `STABLE`) + 2 ca kiểm thử (hợp lệ/vi phạm).
  2. **(Bước 5):** Viết phần báo cáo thuộc **Mục 4.1 & 4.3** cho 3 truy vấn, cặp MV 2 và hàm trả về bảng; trình bày phần này khi thuyết trình.

---

### 5) Huy *(Phụ trách Cặp View/MV 3 & Thủ tục nghiệp vụ tạo đơn hàng)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `sp_tao_don_hang` *(Thủ tục `PROCEDURE` nhận thông tin khách hàng và danh sách mặt hàng dạng mảng hoặc `JSONB`, dùng biến cục bộ, `IF`/`LOOP`, trừ tồn kho, xử lý lỗi bằng `RAISE EXCEPTION` và khối `EXCEPTION`)*.
- **Thứ tự làm việc:**
  1. **(Bước 3 – Ngay sau khi Tấn push `01` & `02`):** Pull repo, đọc `01_schema.sql` (và `06_triggers.sql` nếu Trigger 1/2 đã push để xử lý tồn kho/tổng tiền không bị cộng trừ trùng), tự quyết và viết:
     - **Cặp 3:** View thường `v_phan_khuc_khach_hang` và Materialized View `mv_phan_khuc_khach_hang` kèm `UNIQUE INDEX` (push lên `03_queries_views.sql` để Bảo và Khanh có tên MV đối chiếu).
     - `sp_tao_don_hang` trong `04_procedures.sql` + 2 ca kiểm thử (hợp lệ: đủ hàng; vi phạm: sai mã / thiếu tồn kho).
  2. **(Bước 5):** Viết phần báo cáo thuộc **Mục 4.1 & 4.2** cho cặp MV 3 và thủ tục `sp_tao_don_hang`; trình bày phần thủ tục xử lý giao dịch khi thuyết trình.

---

### 6) Duy *(Phụ trách Trigger 2, Trigger 3 & Tổng hợp kiểm thử `07_tests.sql`)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `trg_cap_nhat_tong_tien_don` *(Trigger `AFTER INSERT OR UPDATE OR DELETE` trên `chi_tiet_don_hang`, tự động tính lại `tong_tien` đơn hàng và đồng bộ tồn kho khi thêm/sửa/xóa chi tiết)*.
  - `trg_chan_xoa_don_da_hoan_tat` *(Trigger `BEFORE DELETE` trên `don_hang`, dùng `OLD` chặn xóa cứng đơn hàng đã hoàn tất, buộc phải chuyển sang trạng thái hủy)*.
- **Thứ tự làm việc:**
  1. **(Bước 3 – Ngay sau khi Tấn push `01` & `02`):** Pull `01_schema.sql` (và đối chiếu `06_triggers.sql` / `04_procedures.sql` nếu Tấn/Huy đã push để tránh lặp vô hạn hoặc trừ kho 2 lần), tự quyết và viết `trg_cap_nhat_tong_tien_don` + `trg_chan_xoa_don_da_hoan_tat` trong `06_triggers.sql`, kèm 4 ca kiểm thử (đủ `INSERT`, `UPDATE`, `DELETE`, `BEFORE`, `AFTER`).
  2. **(Bước 4 – Sau khi các thành viên hoàn thành Bước 3):** Thu gom toàn bộ ca test từ repo vào `07_tests.sql`, chuẩn hóa trình bày (lệnh, kết quả mong đợi, kết quả thực tế), chạy kiểm tra tuần tự `01` → `07` trên CSDL trống và sửa lỗi tích hợp nếu có.
  3. **(Bước 5):** Viết **Mục 4.4 báo cáo** (Bẫy sự kiện / Trigger + bảng đối chiếu quy tắc `R` với ca kiểm thử) và trình bày phần Trigger.

---

### 7) Khanh *(Phụ trách Hàm đo độ trễ, Benchmark DT25, Sao lưu & Slide)*
- **Đối tượng đứng tên (`-- Tac gia:`):**
  - `fn_tra_cuu_do_tre_mv` *(Hàm `STABLE` hoặc `VOLATILE` kiểm tra độ trễ dữ liệu của một Materialized View: so sánh mốc giao dịch mới nhất trong `don_hang` với lần làm mới `REFRESH` thành công gần nhất trong `nhat_ky_lam_moi_mv`)*.
- **Thứ tự làm việc:**
  1. **(Bước 3 – Sau khi có `03_queries_views.sql` và `04_procedures.sql`):** Pull repo, viết `fn_tra_cuu_do_tre_mv` trong `05_functions.sql` + 2 ca kiểm thử (MV đã làm mới khớp dữ liệu vs MV đang bị trễ sau khi phát sinh đơn mới).
  2. **(Bước 4 – Sau khi `01` → `06` chạy ổn định trên $\ge 100.000$ dòng):**
     - Tự quyết và chạy benchmark `EXPLAIN (ANALYZE, BUFFERS)` lặp lại (tối thiểu 3–5 lần mỗi truy vấn) so sánh 3 View thường vs 3 Materialized View (cả thời gian đọc, thời gian `REFRESH` vs `REFRESH CONCURRENTLY`, và cấu hình máy đo).
     - Tự lập bảng số liệu đo thời gian, độ trễ dữ liệu và đề xuất khuyến nghị tần suất làm mới có lập luận cho câu hỏi trọng tâm DT25 rồi push kết quả lên repo.
     - Thực hiện sao lưu `pg_dump -Fc` ra file `.backup` và test phục hồi bằng `pg_restore` vào một CSDL trống, lưu log/ảnh minh chứng.
  3. **(Bước 5):** Viết **Mục 5, 6, 7 báo cáo** (Nội dung trọng tâm DT25, Kết luận, Tài liệu tham khảo PostgreSQL 18), làm **Slide trình bày chính** dựa trên toàn bộ nội dung repo và tổng hợp lịch sử commit Git / nhật ký nhóm.

---

## 5. Bảng phân công tóm tắt (Dùng đưa vào Mục 1 Báo cáo)

| Thành viên | Phần việc và đối tượng phụ trách (`-- Tac gia:`) | Mục báo cáo & sản phẩm phụ trách | Tỷ lệ đóng góp (%) |
| :--- | :--- | :--- | :---: |
| **Bảo** *(NT)* | Thủ tục `sp_lam_moi_bao_cao`, `sp_chot_bao_cao_ky`; điều phối `src/01..07`, `README.md` | Mục 1, ghép PDF & `.zip`, demo làm mới MV | 15% |
| **Tấn** | `01_schema.sql`, `02_data.sql` ($\ge 100.000$ dòng); Trigger `trg_kiem_tra_chi_tiet_don` | Mục 2, Mục 3 (ERD, lược đồ, quy tắc R) | 15% |
| **Trường** | 3 truy vấn nghiệp vụ; `v_doanh_thu_thang` & `mv_doanh_thu_thang`; Hàm `fn_tinh_chiet_khau` | Mục 4.1, Mục 4.3 (hàm vô hướng) | 14% |
| **Tài** | 3 truy vấn nghiệp vụ; `v_hieu_suat_san_pham` & `mv_hieu_suat_san_pham`; Hàm `fn_top_san_pham_theo_chi_nhanh` | Mục 4.1, Mục 4.3 (hàm bảng) | 14% |
| **Huy** | `v_phan_khuc_khach_hang` & `mv_phan_khuc_khach_hang`; Thủ tục `sp_tao_don_hang` | Mục 4.1, Mục 4.2 (thủ tục giao dịch) | 14% |
| **Duy** | Trigger `trg_cap_nhat_tong_tien_don`, `trg_chan_xoa_don_da_hoan_tat`; tổng hợp `07_tests.sql` | Mục 4.4 (trigger & bảng kiểm thử) | 14% |
| **Khanh** | Hàm `fn_tra_cuu_do_tre_mv`; Benchmark `EXPLAIN ANALYZE`; `pg_dump`/`pg_restore` | Mục 5, 6, 7 (trọng tâm DT25), Slide chính | 14% |
