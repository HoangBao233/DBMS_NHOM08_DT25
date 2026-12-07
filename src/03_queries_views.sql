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

-- ============================================================================
-- Cặp 3 (Huy): Phân khúc khách hàng
--   - v_phan_khuc_khach_hang  (View thường)
--   - mv_phan_khuc_khach_hang (Materialized View)
--   - ux_phan_khuc_khach_hang (UNIQUE INDEX hỗ trợ REFRESH CONCURRENTLY)
-- Lưu ý ngưỡng phân khúc chi tiêu (phan_khuc_chi_tieu):
--   Quy tắc R1..R12 trong 01_schema.sql chưa quy định ngưỡng chi tiêu chính
--   thức cho phân khúc (chỉ có hang_khach_hang theo R3). Các ngưỡng dưới đây
--   (>= 300tr: VIP; >= 150tr: Than thiet; >= 50tr: Tiem nang; < 50tr: Co ban)
--   là ĐỀ XUẤT dựa trên phân bố dữ liệu mẫu 2024-2026 và cần nhóm xác nhận.
-- ============================================================================

-- Tac gia: Huy
-- Quy tac nghiep vu: R3, R4, R10
-- Mo ta: View thuong tong hop so don hoan tat, so don huy, tong chi tieu, gia tri don trung binh, lan mua gan nhat va phan khuc chi tieu (de xuat) theo tung khach hang.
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
    kh.trang_thai;

-- Tac gia: Huy
-- Quy tac nghiep vu: R10
-- Mo ta: Chi muc duy nhat tren khach_hang_id cua mv_phan_khuc_khach_hang (khong chua WHERE) de ho tro REFRESH MATERIALIZED VIEW CONCURRENTLY.
CREATE UNIQUE INDEX ux_phan_khuc_khach_hang
    ON mv_phan_khuc_khach_hang (khach_hang_id);
