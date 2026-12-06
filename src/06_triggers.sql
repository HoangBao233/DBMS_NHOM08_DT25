-- ============================================================================
-- Tệp: 06_triggers.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Tấn, Duy
-- Mô tả: >= 3 trigger bao phủ đủ INSERT, UPDATE, DELETE và cả BEFORE, AFTER.
--        Ít nhất 1 trigger dùng OLD/NEW để chặn vi phạm quy tắc nghiệp vụ.
-- Quy ước bắt buộc ngay trên mỗi lệnh CREATE FUNCTION (hàm trigger) và CREATE TRIGGER:
--   -- Tac gia: <Ho va ten>
--   -- Quy tac nghiep vu: R...
--   -- Mo ta: ...
-- ============================================================================

-- TODO (Tấn): Trigger 1 - trg_kiem_tra_chi_tiet_don (BEFORE INSERT OR UPDATE)

-- TODO (Duy): Trigger 2 - trg_cap_nhat_tong_tien_don (AFTER INSERT OR UPDATE OR DELETE)

-- TODO (Duy): Trigger 3 - trg_chan_xoa_don_da_hoan_tat (BEFORE DELETE)
