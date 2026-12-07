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

-- ============================================================================
-- Truy vấn 1 (JOIN nhiều bảng + GROUP BY): Thống kê số lượng đơn hàng, khách mua
-- và tổng doanh thu thực nhận theo từng chi nhánh và hạng khách hàng (năm 2025)
-- Tac gia: Bhling Trường
-- ============================================================================
SELECT
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc,
    kh.hang_khach_hang,
    COUNT(dh.don_hang_id)              AS so_don_hoan_tat,
    COUNT(DISTINCT dh.khach_hang_id)   AS so_khach_hang_mua,
    COALESCE(SUM(dh.tam_tinh), 0)      AS tong_tam_tinh,
    COALESCE(SUM(dh.chiet_khau), 0)    AS tong_chiet_khau,
    COALESCE(SUM(dh.tong_tien), 0)     AS tong_doanh_thu
FROM don_hang dh
JOIN chi_nhanh cn
    ON cn.chi_nhanh_id = dh.chi_nhanh_id
JOIN khach_hang kh
    ON kh.khach_hang_id = dh.khach_hang_id
WHERE dh.trang_thai = 'hoan_tat'
  AND dh.ngay_dat >= TIMESTAMPTZ '2025-01-01 00:00:00+07'
  AND dh.ngay_dat <  TIMESTAMPTZ '2026-01-01 00:00:00+07'
GROUP BY
    cn.chi_nhanh_id,
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc,
    kh.hang_khach_hang
ORDER BY
    cn.ma_chi_nhanh,
    tong_doanh_thu DESC;

-- ============================================================================
-- Truy vấn 2 (GROUP BY / HAVING): Lọc các sản phẩm chủ lực đạt doanh số cao
-- (tổng số lượng bán >= 1.500 và tổng thành tiền >= 1,5 tỷ VND trên đơn hoàn tất),
-- kèm biên lợi nhuận gộp ước tính theo từng danh mục
-- Tac gia: Bhling Trường
-- ============================================================================
SELECT
    dm.ma_danh_muc,
    dm.ten_danh_muc,
    sp.ma_san_pham,
    sp.ten_san_pham,
    COUNT(DISTINCT ct.don_hang_id)                           AS so_don_co_sp,
    SUM(ct.so_luong)                                         AS tong_so_luong_ban,
    SUM(ct.thanh_tien)                                       AS tong_thanh_tien,
    SUM(ct.so_luong * sp.gia_von)                            AS tong_gia_von,
    SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von))          AS loi_nhuan_gop_uoc_tinh,
    ROUND(
        SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von))
        * 100.0 / NULLIF(SUM(ct.thanh_tien), 0),
        2
    )                                                        AS ty_suat_loi_nhuan_pct
FROM chi_tiet_don_hang ct
JOIN don_hang dh
    ON dh.don_hang_id = ct.don_hang_id
JOIN san_pham sp
    ON sp.san_pham_id = ct.san_pham_id
JOIN danh_muc dm
    ON dm.danh_muc_id = sp.danh_muc_id
WHERE dh.trang_thai = 'hoan_tat'
GROUP BY
    dm.danh_muc_id,
    dm.ma_danh_muc,
    dm.ten_danh_muc,
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham
HAVING SUM(ct.so_luong) >= 1500
   AND SUM(ct.thanh_tien) >= 1500000000
ORDER BY
    tong_thanh_tien DESC,
    tong_so_luong_ban DESC
LIMIT 20;

-- ============================================================================
-- Truy vấn 3 (CTE): Phân tích đóng góp doanh thu và chênh lệch so với mức
-- trung bình toàn hệ thống của từng chi nhánh (trên các đơn hoàn tất)
-- Tac gia: Bhling Trường
-- ============================================================================
WITH doanh_thu_chi_nhanh AS (
    SELECT
        cn.chi_nhanh_id,
        cn.ma_chi_nhanh,
        cn.ten_chi_nhanh,
        cn.khu_vuc,
        COUNT(dh.don_hang_id)          AS so_don_hoan_tat,
        COALESCE(SUM(dh.tong_tien), 0) AS doanh_thu_thuc_nhan,
        ROUND(COALESCE(AVG(dh.tong_tien), 0), 2) AS gia_tri_tb_don
    FROM chi_nhanh cn
    LEFT JOIN don_hang dh
        ON dh.chi_nhanh_id = cn.chi_nhanh_id
       AND dh.trang_thai = 'hoan_tat'
    GROUP BY
        cn.chi_nhanh_id,
        cn.ma_chi_nhanh,
        cn.ten_chi_nhanh,
        cn.khu_vuc
),
tong_he_thong AS (
    SELECT
        SUM(doanh_thu_thuc_nhan) AS tong_doanh_thu_he_thong,
        AVG(doanh_thu_thuc_nhan) AS doanh_thu_tb_chi_nhanh
    FROM doanh_thu_chi_nhanh
)
SELECT
    dt.ma_chi_nhanh,
    dt.ten_chi_nhanh,
    dt.khu_vuc,
    dt.so_don_hoan_tat,
    dt.doanh_thu_thuc_nhan,
    dt.gia_tri_tb_don,
    ROUND(
        dt.doanh_thu_thuc_nhan * 100.0 / NULLIF(th.tong_doanh_thu_he_thong, 0),
        2
    ) AS ty_trong_he_thong_pct,
    ROUND(dt.doanh_thu_thuc_nhan - th.doanh_thu_tb_chi_nhanh, 2) AS chenh_lech_so_voi_tb,
    RANK() OVER (ORDER BY dt.doanh_thu_thuc_nhan DESC)           AS xep_hang_he_thong
FROM doanh_thu_chi_nhanh dt
CROSS JOIN tong_he_thong th
ORDER BY
    xep_hang_he_thong,
    dt.ma_chi_nhanh;

-- TODO (Tài): 3 truy vấn nghiệp vụ (truy vấn lồng, phép toán tập hợp)

-- ----------------------------------------------------------------------------
-- PHẦN B: 3 CẶP VIEW THƯỜNG & MATERIALIZED VIEW + UNIQUE INDEX
-- ----------------------------------------------------------------------------

-- TODO (Trường): Cặp 1 - v_doanh_thu_thang & mv_doanh_thu_thang + ux_doanh_thu_thang

-- ============================================================================
-- Cặp 1: Báo cáo doanh thu theo tháng và chi nhánh (R10)
--   - View thường: v_doanh_thu_thang
--   - Materialized View: mv_doanh_thu_thang
--   - Chỉ mục duy nhất: ux_doanh_thu_thang (không chứa WHERE để hỗ trợ CONCURRENTLY)
-- Tac gia: Bhling Trường
-- Quy tac nghiep vu: R10
-- Mo ta: Tong hop doanh thu thuc nhan, chiet khau, gia von va loi nhuan gop uoc tinh
--        theo tung thang va chi nhanh cho cac don hang trang_thai = 'hoan_tat'.
-- ============================================================================
DROP MATERIALIZED VIEW IF EXISTS mv_doanh_thu_thang CASCADE;
DROP VIEW IF EXISTS v_doanh_thu_thang CASCADE;

CREATE OR REPLACE VIEW v_doanh_thu_thang AS
WITH chi_tiet_theo_don AS (
    SELECT
        ct.don_hang_id,
        SUM(ct.so_luong)                 AS so_luong_sp,
        SUM(ct.so_luong * sp.gia_von)    AS gia_von_don
    FROM chi_tiet_don_hang ct
    JOIN san_pham sp
        ON sp.san_pham_id = ct.san_pham_id
    GROUP BY ct.don_hang_id
)
SELECT
    DATE_TRUNC('month', dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS thang,
    EXTRACT(YEAR FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER  AS nam,
    EXTRACT(MONTH FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER AS thang_so,
    cn.chi_nhanh_id,
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc,
    COUNT(dh.don_hang_id)                                                  AS so_don_hang,
    COUNT(DISTINCT dh.khach_hang_id)                                       AS so_khach_mua,
    COALESCE(SUM(ctd.so_luong_sp), 0)::BIGINT                              AS tong_so_luong_sp,
    COALESCE(SUM(dh.tam_tinh), 0)::NUMERIC(18, 2)                          AS tong_tam_tinh,
    COALESCE(SUM(dh.chiet_khau), 0)::NUMERIC(18, 2)                        AS tong_chiet_khau,
    COALESCE(SUM(dh.tong_tien), 0)::NUMERIC(18, 2)                         AS tong_doanh_thu,
    COALESCE(SUM(ctd.gia_von_don), 0)::NUMERIC(18, 2)                      AS tong_gia_von,
    (COALESCE(SUM(dh.tong_tien), 0) - COALESCE(SUM(ctd.gia_von_don), 0))::NUMERIC(18, 2) AS loi_nhuan_gop_uoc_tinh,
    ROUND(COALESCE(AVG(dh.tong_tien), 0), 2)::NUMERIC(16, 2)               AS gia_tri_tb_don
FROM don_hang dh
JOIN chi_nhanh cn
    ON cn.chi_nhanh_id = dh.chi_nhanh_id
LEFT JOIN chi_tiet_theo_don ctd
    ON ctd.don_hang_id = dh.don_hang_id
WHERE dh.trang_thai = 'hoan_tat'
GROUP BY
    DATE_TRUNC('month', dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE,
    EXTRACT(YEAR FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER,
    EXTRACT(MONTH FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER,
    cn.chi_nhanh_id,
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc;

CREATE MATERIALIZED VIEW mv_doanh_thu_thang AS
WITH chi_tiet_theo_don AS (
    SELECT
        ct.don_hang_id,
        SUM(ct.so_luong)                 AS so_luong_sp,
        SUM(ct.so_luong * sp.gia_von)    AS gia_von_don
    FROM chi_tiet_don_hang ct
    JOIN san_pham sp
        ON sp.san_pham_id = ct.san_pham_id
    GROUP BY ct.don_hang_id
)
SELECT
    DATE_TRUNC('month', dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS thang,
    EXTRACT(YEAR FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER  AS nam,
    EXTRACT(MONTH FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER AS thang_so,
    cn.chi_nhanh_id,
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc,
    COUNT(dh.don_hang_id)                                                  AS so_don_hang,
    COUNT(DISTINCT dh.khach_hang_id)                                       AS so_khach_mua,
    COALESCE(SUM(ctd.so_luong_sp), 0)::BIGINT                              AS tong_so_luong_sp,
    COALESCE(SUM(dh.tam_tinh), 0)::NUMERIC(18, 2)                          AS tong_tam_tinh,
    COALESCE(SUM(dh.chiet_khau), 0)::NUMERIC(18, 2)                        AS tong_chiet_khau,
    COALESCE(SUM(dh.tong_tien), 0)::NUMERIC(18, 2)                         AS tong_doanh_thu,
    COALESCE(SUM(ctd.gia_von_don), 0)::NUMERIC(18, 2)                      AS tong_gia_von,
    (COALESCE(SUM(dh.tong_tien), 0) - COALESCE(SUM(ctd.gia_von_don), 0))::NUMERIC(18, 2) AS loi_nhuan_gop_uoc_tinh,
    ROUND(COALESCE(AVG(dh.tong_tien), 0), 2)::NUMERIC(16, 2)               AS gia_tri_tb_don
FROM don_hang dh
JOIN chi_nhanh cn
    ON cn.chi_nhanh_id = dh.chi_nhanh_id
LEFT JOIN chi_tiet_theo_don ctd
    ON ctd.don_hang_id = dh.don_hang_id
WHERE dh.trang_thai = 'hoan_tat'
GROUP BY
    DATE_TRUNC('month', dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE,
    EXTRACT(YEAR FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER,
    EXTRACT(MONTH FROM (dh.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh'))::INTEGER,
    cn.chi_nhanh_id,
    cn.ma_chi_nhanh,
    cn.ten_chi_nhanh,
    cn.khu_vuc
WITH DATA;

CREATE UNIQUE INDEX ux_doanh_thu_thang
    ON mv_doanh_thu_thang (thang, chi_nhanh_id);

CREATE INDEX idx_mv_doanh_thu_thang_khu_vuc
    ON mv_doanh_thu_thang (khu_vuc, thang);

-- TODO (Tài): Cặp 2 - v_hieu_suat_san_pham & mv_hieu_suat_san_pham + ux_hieu_suat_san_pham

-- TODO (Huy): Cặp 3 - v_phan_khuc_khach_hang & mv_phan_khuc_khach_hang + ux_phan_khuc_khach_hang
