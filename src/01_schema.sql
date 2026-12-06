-- ============================================================================
-- Tệp: 01_schema.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách chính: Tấn
-- Mô tả: Tạo lược đồ CSDL (>= 6 bảng có PK, FK, NOT NULL, CHECK), bảng
--        nhat_ky_lam_moi_mv phục vụ DT25 và ghi chú danh sách quy tắc R1..Rn.
-- Quy ước đặt tên: snake_case, tiếng Việt không dấu.
-- Lưu ý: Chạy tuần tự trên CSDL trống từ 01 -> 07 phải không lỗi.
-- ============================================================================

-- TODO (Tấn): Ghi danh sách quy tắc nghiệp vụ R1, R2... tại đây để các thành viên bám theo.

-- TODO (Tấn): Tạo các bảng lược đồ (gợi ý: chi_nhanh, danh_muc, san_pham,
-- khach_hang, don_hang, chi_tiet_don_hang, nhat_ky_lam_moi_mv) và các chỉ mục cần thiết.
