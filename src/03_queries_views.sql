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

SET client_encoding = 'UTF8';

-- ----------------------------------------------------------------------------
-- PHẦN A: 6 TRUY VẤN NGHIỆP VỤ (Trường: 3 câu; Tài: 3 câu)
-- ----------------------------------------------------------------------------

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

-- ============================================================================
-- Truy vấn 4 (Tài - Truy vấn lồng):
-- Mục tiêu: Tìm các sản phẩm đang bán có doanh thu hoàn tất cao hơn mức doanh
--           thu trung bình của các sản phẩm thuộc cùng danh mục, kèm tỷ lệ đóng
--           góp doanh thu trong danh mục đó.
-- Kỹ thuật: Truy vấn lồng tương quan (correlated subquery) + truy vấn lồng
--           trong FROM/SELECT + JOIN + GROUP BY.
-- ============================================================================
-- Tac gia: Tai
-- Quy tac nghiep vu: R2, R4, R6, R10
SELECT
    dm.ma_danh_muc,
    dm.ten_danh_muc,
    sp.ma_san_pham,
    sp.ten_san_pham,
    SUM(ct.so_luong) AS tong_so_luong_ban,
    SUM(ct.thanh_tien)::NUMERIC(18, 2) AS doanh_thu_san_pham,
    ROUND(
        SUM(ct.thanh_tien) * 100.0 / NULLIF(
            (
                SELECT SUM(ct_dm.thanh_tien)
                FROM chi_tiet_don_hang ct_dm
                JOIN don_hang dh_dm
                    ON dh_dm.don_hang_id = ct_dm.don_hang_id
                JOIN san_pham sp_dm
                    ON sp_dm.san_pham_id = ct_dm.san_pham_id
                WHERE dh_dm.trang_thai = 'hoan_tat'
                  AND sp_dm.danh_muc_id = sp.danh_muc_id
            ),
            0
        ),
        2
    ) AS ty_le_dong_gop_danh_muc_pct
FROM san_pham sp
JOIN danh_muc dm
    ON dm.danh_muc_id = sp.danh_muc_id
JOIN chi_tiet_don_hang ct
    ON ct.san_pham_id = sp.san_pham_id
JOIN don_hang dh
    ON dh.don_hang_id = ct.don_hang_id
WHERE sp.trang_thai = 'dang_ban'
  AND dh.trang_thai = 'hoan_tat'
GROUP BY
    sp.danh_muc_id,
    dm.ma_danh_muc,
    dm.ten_danh_muc,
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham
HAVING SUM(ct.thanh_tien) > (
    SELECT AVG(dt_cung_dm.doanh_thu_sp)
    FROM (
        SELECT
            sp_sub.san_pham_id,
            SUM(ct_sub.thanh_tien) AS doanh_thu_sp
        FROM san_pham sp_sub
        JOIN chi_tiet_don_hang ct_sub
            ON ct_sub.san_pham_id = sp_sub.san_pham_id
        JOIN don_hang dh_sub
            ON dh_sub.don_hang_id = ct_sub.don_hang_id
        WHERE sp_sub.danh_muc_id = sp.danh_muc_id
          AND dh_sub.trang_thai = 'hoan_tat'
        GROUP BY sp_sub.san_pham_id
    ) AS dt_cung_dm
)
ORDER BY dm.ma_danh_muc, doanh_thu_san_pham DESC;

-- ============================================================================
-- Truy vấn 5 (Tài - Phép toán tập hợp EXCEPT + truy vấn lồng):
-- Mục tiêu: Tìm các khách hàng hạng 'vang' hoặc 'kim_cuong' đang hoạt động
--           đã từng hoàn tất đơn hàng trong năm 2025 nhưng chưa phát sinh đơn
--           hoàn tất nào trong Quý 4/2026 (01/10/2026 - 31/12/2026) để chăm sóc
--           giữ chân khách hàng.
-- Kỹ thuật: Phép trừ tập hợp (EXCEPT) kết hợp truy vấn lồng (IN).
-- ============================================================================
-- Tac gia: Tai
-- Quy tac nghiep vu: R3, R4, R10
SELECT
    kh.khach_hang_id,
    kh.ma_khach_hang,
    kh.ho_ten,
    kh.hang_khach_hang,
    kh.tinh_thanh,
    kh.so_dien_thoai
FROM khach_hang kh
WHERE kh.trang_thai = 'hoat_dong'
  AND kh.hang_khach_hang IN ('vang', 'kim_cuong')
  AND kh.khach_hang_id IN (
      SELECT DISTINCT dh1.khach_hang_id
      FROM don_hang dh1
      WHERE dh1.trang_thai = 'hoan_tat'
        AND dh1.ngay_dat >= TIMESTAMPTZ '2025-01-01 00:00:00+07'
        AND dh1.ngay_dat <  TIMESTAMPTZ '2026-01-01 00:00:00+07'
      EXCEPT
      SELECT DISTINCT dh2.khach_hang_id
      FROM don_hang dh2
      WHERE dh2.trang_thai = 'hoan_tat'
        AND dh2.ngay_dat >= TIMESTAMPTZ '2026-10-01 00:00:00+07'
        AND dh2.ngay_dat <  TIMESTAMPTZ '2027-01-01 00:00:00+07'
  )
ORDER BY kh.hang_khach_hang DESC, kh.ma_khach_hang
LIMIT 30;

-- ============================================================================
-- Truy vấn 6 (Tài - Phép toán tập hợp INTERSECT & UNION ALL):
-- Mục tiêu: Xác định các sản phẩm bán chạy đồng đều ở cả 3 miền (có doanh thu
--           hoàn tất >= 500.000.000 VNĐ tại mỗi miền Bắc, Trung, Nam), đồng thời
--           liệt kê bảng tổng hợp kết hợp các sản phẩm trọng tâm đó với nhóm
--           sản phẩm cần kiểm tra tồn kho thấp (ton_kho < 300) bằng UNION ALL.
-- Kỹ thuật: Phép giao tập hợp (INTERSECT) trong truy vấn lồng + UNION ALL.
-- ============================================================================
-- Tac gia: Tai
-- Quy tac nghiep vu: R2, R4, R6, R10
(
    SELECT
        'Ban chay ca 3 mien'::VARCHAR(40) AS nhom_canh_bao,
        sp.san_pham_id,
        sp.ma_san_pham,
        sp.ten_san_pham,
        sp.ton_kho,
        sp.don_gia
    FROM san_pham sp
    WHERE sp.san_pham_id IN (
        SELECT ct.san_pham_id
        FROM chi_tiet_don_hang ct
        JOIN don_hang dh ON dh.don_hang_id = ct.don_hang_id
        JOIN chi_nhanh cn ON cn.chi_nhanh_id = dh.chi_nhanh_id
        WHERE dh.trang_thai = 'hoan_tat' AND cn.khu_vuc = 'Mien Bac'
        GROUP BY ct.san_pham_id
        HAVING SUM(ct.thanh_tien) >= 500000000
        INTERSECT
        SELECT ct.san_pham_id
        FROM chi_tiet_don_hang ct
        JOIN don_hang dh ON dh.don_hang_id = ct.don_hang_id
        JOIN chi_nhanh cn ON cn.chi_nhanh_id = dh.chi_nhanh_id
        WHERE dh.trang_thai = 'hoan_tat' AND cn.khu_vuc = 'Mien Trung'
        GROUP BY ct.san_pham_id
        HAVING SUM(ct.thanh_tien) >= 500000000
        INTERSECT
        SELECT ct.san_pham_id
        FROM chi_tiet_don_hang ct
        JOIN don_hang dh ON dh.don_hang_id = ct.don_hang_id
        JOIN chi_nhanh cn ON cn.chi_nhanh_id = dh.chi_nhanh_id
        WHERE dh.trang_thai = 'hoan_tat' AND cn.khu_vuc = 'Mien Nam'
        GROUP BY ct.san_pham_id
        HAVING SUM(ct.thanh_tien) >= 500000000
    )
    ORDER BY sp.ma_san_pham
    LIMIT 15
)
UNION ALL
(
    SELECT
        'Ton kho thap (< 300)'::VARCHAR(40) AS nhom_canh_bao,
        sp.san_pham_id,
        sp.ma_san_pham,
        sp.ten_san_pham,
        sp.ton_kho,
        sp.don_gia
    FROM san_pham sp
    WHERE sp.trang_thai = 'dang_ban'
      AND sp.ton_kho < 300
    ORDER BY sp.ton_kho ASC, sp.ma_san_pham
    LIMIT 15
);

-- ----------------------------------------------------------------------------
-- PHẦN B: 3 CẶP VIEW THƯỜNG & MATERIALIZED VIEW + UNIQUE INDEX
-- ----------------------------------------------------------------------------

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

-- ============================================================================
-- Cặp 2 (Tài): Hiệu suất bán hàng theo sản phẩm
--   - v_hieu_suat_san_pham  (View thường)
--   - mv_hieu_suat_san_pham (Materialized View)
--   - ux_hieu_suat_san_pham (UNIQUE INDEX hỗ trợ REFRESH CONCURRENTLY)
-- ============================================================================

-- Tac gia: Tai
-- Quy tac nghiep vu: R2, R4, R6, R10
-- Mo ta: View thuong tong hop hieu suat ban hang theo tung san pham (so don hoan tat, tong so luong ban, doanh thu gop, tong gia von, loi nhuan gop, ty suat loi nhuan % va lan ban gan nhat).
CREATE OR REPLACE VIEW v_hieu_suat_san_pham AS
SELECT
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham,
    dm.danh_muc_id,
    dm.ten_danh_muc,
    sp.don_vi_tinh,
    sp.gia_von,
    sp.don_gia,
    sp.ton_kho,
    sp.trang_thai,
    COUNT(DISTINCT dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'hoan_tat')::INTEGER AS so_don_hoan_tat,
    COALESCE(SUM(ct.so_luong) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::BIGINT AS tong_so_luong_ban,
    COALESCE(SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS doanh_thu_gop,
    COALESCE(SUM(ct.so_luong * sp.gia_von) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS tong_gia_von,
    COALESCE(SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von)) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS loi_nhuan_gop,
    CASE
        WHEN COALESCE(SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) > 0
            THEN ROUND(
                COALESCE(SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von)) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)
                * 100.0
                / SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'),
                2
            )
        ELSE 0::NUMERIC(6, 2)
    END AS ty_suat_loi_nhuan_pct,
    MAX(dh.ngay_dat) FILTER (WHERE dh.trang_thai = 'hoan_tat') AS lan_ban_gan_nhat
FROM san_pham sp
JOIN danh_muc dm
    ON dm.danh_muc_id = sp.danh_muc_id
LEFT JOIN chi_tiet_don_hang ct
    ON ct.san_pham_id = sp.san_pham_id
LEFT JOIN don_hang dh
    ON dh.don_hang_id = ct.don_hang_id
GROUP BY
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham,
    dm.danh_muc_id,
    dm.ten_danh_muc,
    sp.don_vi_tinh,
    sp.gia_von,
    sp.don_gia,
    sp.ton_kho,
    sp.trang_thai;

DROP MATERIALIZED VIEW IF EXISTS mv_hieu_suat_san_pham;

-- Tac gia: Tai
-- Quy tac nghiep vu: R2, R4, R6, R10
-- Mo ta: Materialized View tong hop hieu suat san pham tuong ung voi v_hieu_suat_san_pham nham tang toc truy van bao cao quan tri.
CREATE MATERIALIZED VIEW mv_hieu_suat_san_pham AS
SELECT
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham,
    dm.danh_muc_id,
    dm.ten_danh_muc,
    sp.don_vi_tinh,
    sp.gia_von,
    sp.don_gia,
    sp.ton_kho,
    sp.trang_thai,
    COUNT(DISTINCT dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'hoan_tat')::INTEGER AS so_don_hoan_tat,
    COALESCE(SUM(ct.so_luong) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::BIGINT AS tong_so_luong_ban,
    COALESCE(SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS doanh_thu_gop,
    COALESCE(SUM(ct.so_luong * sp.gia_von) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS tong_gia_von,
    COALESCE(SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von)) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS loi_nhuan_gop,
    CASE
        WHEN COALESCE(SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) > 0
            THEN ROUND(
                COALESCE(SUM(ct.thanh_tien - (ct.so_luong * sp.gia_von)) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)
                * 100.0
                / SUM(ct.thanh_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'),
                2
            )
        ELSE 0::NUMERIC(6, 2)
    END AS ty_suat_loi_nhuan_pct,
    MAX(dh.ngay_dat) FILTER (WHERE dh.trang_thai = 'hoan_tat') AS lan_ban_gan_nhat
FROM san_pham sp
JOIN danh_muc dm
    ON dm.danh_muc_id = sp.danh_muc_id
LEFT JOIN chi_tiet_don_hang ct
    ON ct.san_pham_id = sp.san_pham_id
LEFT JOIN don_hang dh
    ON dh.don_hang_id = ct.don_hang_id
GROUP BY
    sp.san_pham_id,
    sp.ma_san_pham,
    sp.ten_san_pham,
    dm.danh_muc_id,
    dm.ten_danh_muc,
    sp.don_vi_tinh,
    sp.gia_von,
    sp.don_gia,
    sp.ton_kho,
    sp.trang_thai
WITH DATA;

-- Tac gia: Tai
-- Quy tac nghiep vu: R10
-- Mo ta: Chi muc duy nhat tren san_pham_id cua mv_hieu_suat_san_pham (khong chua WHERE) de ho tro REFRESH MATERIALIZED VIEW CONCURRENTLY.
CREATE UNIQUE INDEX ux_hieu_suat_san_pham
    ON mv_hieu_suat_san_pham (san_pham_id);

-- ============================================================================
-- Cặp 3 (Huy): Phân khúc khách hàng
--   - v_phan_khuc_khach_hang  (View thường)
--   - mv_phan_khuc_khach_hang (Materialized View)
--   - ux_phan_khuc_khach_hang (UNIQUE INDEX hỗ trợ REFRESH CONCURRENTLY)
-- Lưu ý ngưỡng phân khúc chi tiêu (phan_khuc_chi_tieu):
--   >= 300tr: VIP; >= 150tr: Than thiet; >= 50tr: Tiem nang; < 50tr: Co ban.
-- ============================================================================

-- Tac gia: Huy
-- Quy tac nghiep vu: R3, R4, R10
-- Mo ta: View thuong tong hop so don hoan tat, so don huy, tong chi tieu, gia tri don trung binh, lan mua gan nhat va phan khuc chi tieu theo tung khach hang.
CREATE OR REPLACE VIEW v_phan_khuc_khach_hang AS
SELECT
    kh.khach_hang_id,
    kh.ma_khach_hang,
    kh.ho_ten,
    kh.tinh_thanh,
    kh.hang_khach_hang,
    kh.trang_thai AS trang_thai_khach_hang,
    COUNT(dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'hoan_tat')::INTEGER AS so_don_hoan_tat,
    COUNT(dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'da_huy')::INTEGER AS so_don_da_huy,
    COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS tong_chi_tieu,
    COALESCE(AVG(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(16, 2) AS gia_tri_don_trung_binh,
    MAX(dh.ngay_dat) FILTER (WHERE dh.trang_thai = 'hoan_tat') AS lan_mua_gan_nhat,
    CASE
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) = 0 THEN 'Chua phat sinh don'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 300000000 THEN 'VIP'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 150000000 THEN 'Than thiet'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 50000000  THEN 'Tiem nang'
        ELSE 'Co ban'
    END::VARCHAR(30) AS phan_khuc_chi_tieu
FROM khach_hang kh
LEFT JOIN don_hang dh
    ON dh.khach_hang_id = kh.khach_hang_id
GROUP BY
    kh.khach_hang_id,
    kh.ma_khach_hang,
    kh.ho_ten,
    kh.tinh_thanh,
    kh.hang_khach_hang,
    kh.trang_thai;

DROP MATERIALIZED VIEW IF EXISTS mv_phan_khuc_khach_hang;

-- Tac gia: Huy
-- Quy tac nghiep vu: R3, R4, R10
-- Mo ta: Materialized View tong hop phan khuc khach hang tuong ung voi v_phan_khuc_khach_hang de tang toc bao cao quan tri.
CREATE MATERIALIZED VIEW mv_phan_khuc_khach_hang AS
SELECT
    kh.khach_hang_id,
    kh.ma_khach_hang,
    kh.ho_ten,
    kh.tinh_thanh,
    kh.hang_khach_hang,
    kh.trang_thai AS trang_thai_khach_hang,
    COUNT(dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'hoan_tat')::INTEGER AS so_don_hoan_tat,
    COUNT(dh.don_hang_id) FILTER (WHERE dh.trang_thai = 'da_huy')::INTEGER AS so_don_da_huy,
    COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(18, 2) AS tong_chi_tieu,
    COALESCE(AVG(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0)::NUMERIC(16, 2) AS gia_tri_don_trung_binh,
    MAX(dh.ngay_dat) FILTER (WHERE dh.trang_thai = 'hoan_tat') AS lan_mua_gan_nhat,
    CASE
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) = 0 THEN 'Chua phat sinh don'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 300000000 THEN 'VIP'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 150000000 THEN 'Than thiet'
        WHEN COALESCE(SUM(dh.tong_tien) FILTER (WHERE dh.trang_thai = 'hoan_tat'), 0) >= 50000000  THEN 'Tiem nang'
        ELSE 'Co ban'
    END::VARCHAR(30) AS phan_khuc_chi_tieu
FROM khach_hang kh
LEFT JOIN don_hang dh
    ON dh.khach_hang_id = kh.khach_hang_id
GROUP BY
    kh.khach_hang_id,
    kh.ma_khach_hang,
    kh.ho_ten,
    kh.tinh_thanh,
    kh.hang_khach_hang,
    kh.trang_thai
WITH DATA;

-- Tac gia: Huy
-- Quy tac nghiep vu: R10
-- Mo ta: Chi muc duy nhat tren khach_hang_id cua mv_phan_khuc_khach_hang (khong chua WHERE) de ho tro REFRESH MATERIALIZED VIEW CONCURRENTLY.
CREATE UNIQUE INDEX ux_phan_khuc_khach_hang
    ON mv_phan_khuc_khach_hang (khach_hang_id);
