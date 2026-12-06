-- ============================================================================
-- Tệp: 05_functions.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Trường, Tài, Khanh
-- Mô tả: >= 3 FUNCTION (không tính hàm trigger):
--   - Có hàm trả về giá trị vô hướng và hàm trả về bảng (RETURNS TABLE / SETOF).
--   - Khai báo đúng tính chất IMMUTABLE / STABLE / VOLATILE.
-- Quy ước bắt buộc ngay trên mỗi lệnh CREATE FUNCTION:
--   -- Tac gia: <Ho va ten>
--   -- Quy tac nghiep vu: R...
--   -- Mo ta: ...
-- ============================================================================

-- TODO (Trường): Hàm 1 - fn_tinh_chiet_khau (vô hướng, IMMUTABLE)

-- TODO (Tài): Hàm 2 - fn_top_san_pham_theo_chi_nhanh (RETURNS TABLE, STABLE)

-- TODO (Khanh): Hàm 3 - fn_tra_cuu_do_tre_mv (đo độ trễ dữ liệu MV, STABLE/VOLATILE)
