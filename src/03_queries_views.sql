-- ============================================================================
-- Tệp: 03_queries_views.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Trường, Tài, Huy
-- Mô tả:
--   1. >= 6 truy vấn nghiệp vụ bao phủ: JOIN, truy vấn lồng, GROUP BY/HAVING,
--      phép toán tập hợp (UNION/INTERSECT/EXCEPT), CTE.
--   2. 3 cặp View thường (v_*) và Materialized View tổng hợp (mv_*) tương ứng.
--   3. Mỗi Materialized View PHẢI có UNIQUE INDEX (ux_*) không chứa WHERE để
--      hỗ trợ REFRESH MATERIALIZED VIEW CONCURRENTLY.
-- Quy ước đặt tên: v_<ten>, mv_<ten>, ux_<ten>.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- PHẦN A: 6 TRUY VẤN NGHIỆP VỤ (Trường: 3 câu; Tài: 3 câu)
-- ----------------------------------------------------------------------------

-- TODO (Trường): 3 truy vấn nghiệp vụ (JOIN, GROUP BY/HAVING, CTE)

-- TODO (Tài): 3 truy vấn nghiệp vụ (truy vấn lồng, phép toán tập hợp)

-- ----------------------------------------------------------------------------
-- PHẦN B: 3 CẶP VIEW THƯỜNG & MATERIALIZED VIEW + UNIQUE INDEX
-- ----------------------------------------------------------------------------

-- TODO (Trường): Cặp 1 - v_doanh_thu_thang & mv_doanh_thu_thang + ux_doanh_thu_thang

-- TODO (Tài): Cặp 2 - v_hieu_suat_san_pham & mv_hieu_suat_san_pham + ux_hieu_suat_san_pham

-- TODO (Huy): Cặp 3 - v_phan_khuc_khach_hang & mv_phan_khuc_khach_hang + ux_phan_khuc_khach_hang
