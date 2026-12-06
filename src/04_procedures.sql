-- ============================================================================
-- Tệp: 04_procedures.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Bảo, Huy
-- Mô tả: >= 3 PROCEDURE gọi bằng CALL, bao gồm:
--   - Tham số IN, INOUT/OUT, ít nhất 1 tham số có giá trị mặc định.
--   - Biến cục bộ, IF/LOOP, xử lý lỗi bằng RAISE EXCEPTION và khối EXCEPTION.
--   - Thủ tục làm mới MV dùng REFRESH MATERIALIZED VIEW CONCURRENTLY có ghi log.
-- Quy ước bắt buộc ngay trên mỗi lệnh CREATE PROCEDURE:
--   -- Tac gia: <Ho va ten>
--   -- Quy tac nghiep vu: R...
--   -- Mo ta: ...
-- Lưu ý PostgreSQL 18: REFRESH MATERIALIZED VIEW CONCURRENTLY không được chạy
-- bên trong transaction block hoặc khối BEGIN ... EXCEPTION.
-- ============================================================================

-- TODO (Bảo): Thủ tục 1 - sp_lam_moi_bao_cao (làm mới MV + ghi nhat_ky_lam_moi_mv)

-- TODO (Huy): Thủ tục 2 - sp_tao_don_hang (mảng/JSONB, IF/LOOP, RAISE EXCEPTION + EXCEPTION)

-- TODO (Bảo): Thủ tục 3 - sp_chot_bao_cao_ky (tham số mặc định, OUT)
