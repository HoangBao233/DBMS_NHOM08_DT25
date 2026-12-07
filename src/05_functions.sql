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

-- ----------------------------------------------------------------------------
-- Hàm 3: Tra cứu độ trễ dữ liệu (staleness) của Materialized View
-- ----------------------------------------------------------------------------
-- Tac gia: Le Quang Khanh
-- Quy tac nghiep vu: R12
-- Mo ta: So sanh moc giao dich moi nhat trong don_hang (ngay_dat / ngay_cap_nhat)
--        voi thoi_diem_ket_thuc cua lan REFRESH 'thanh_cong' gan nhat trong
--        nhat_ky_lam_moi_mv de xac dinh do tre du lieu (staleness) cua MV.
CREATE OR REPLACE FUNCTION fn_tra_cuu_do_tre_mv(
    p_ten_mv VARCHAR
)
RETURNS TABLE (
    ten_mv               VARCHAR,
    lan_lam_moi_gan_nhat TIMESTAMPTZ,
    giao_dich_moi_nhat   TIMESTAMPTZ,
    do_tre               INTERVAL,
    do_tre_giay          NUMERIC(14, 2),
    trang_thai_du_lieu   VARCHAR
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_ten_mv_chuan   VARCHAR := LOWER(BTRIM(p_ten_mv));
    v_ton_tai_mv     BOOLEAN;
    v_lan_lam_moi    TIMESTAMPTZ;
    v_giao_dich_cuoi TIMESTAMPTZ;
    v_chenh_lech     INTERVAL;
BEGIN
    -- 1. Kiem tra tham so dau vao va su ton tai cua Materialized View
    IF v_ten_mv_chuan IS NULL OR v_ten_mv_chuan = '' THEN
        RAISE EXCEPTION 'Ten Materialized View khong duoc de trong.';
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM pg_matviews
        WHERE schemaname = 'public'
          AND matviewname = v_ten_mv_chuan
    ) INTO v_ton_tai_mv;

    IF NOT v_ton_tai_mv THEN
        RAISE EXCEPTION 'Materialized View "%" khong ton tai trong schema public.', v_ten_mv_chuan;
    END IF;

    -- 2. Lay thoi diem ket thuc cua lan REFRESH 'thanh_cong' gan nhat (theo R12)
    SELECT MAX(nk.thoi_diem_ket_thuc)
    INTO v_lan_lam_moi
    FROM nhat_ky_lam_moi_mv nk
    WHERE nk.ten_mv = v_ten_mv_chuan
      AND nk.trang_thai = 'thanh_cong';

    -- 3. Lay moc thoi gian giao dich moi nhat trong bang don_hang
    SELECT MAX(GREATEST(dh.ngay_dat, dh.ngay_cap_nhat))
    INTO v_giao_dich_cuoi
    FROM don_hang dh;

    -- 4. Tinh toan do tre du lieu (staleness)
    IF v_giao_dich_cuoi IS NULL THEN
        v_chenh_lech := INTERVAL '0 seconds';
    ELSIF v_lan_lam_moi IS NULL THEN
        v_chenh_lech := NULL;
    ELSE
        v_chenh_lech := GREATEST(INTERVAL '0 seconds', v_giao_dich_cuoi - v_lan_lam_moi);
    END IF;

    RETURN QUERY
    SELECT
        v_ten_mv_chuan AS ten_mv,
        v_lan_lam_moi AS lan_lam_moi_gan_nhat,
        v_giao_dich_cuoi AS giao_dich_moi_nhat,
        COALESCE(v_chenh_lech, INTERVAL '0 seconds') AS do_tre,
        CASE
            WHEN v_lan_lam_moi IS NULL AND v_giao_dich_cuoi IS NOT NULL THEN NULL
            ELSE ROUND(EXTRACT(EPOCH FROM COALESCE(v_chenh_lech, INTERVAL '0 seconds'))::NUMERIC, 2)
        END AS do_tre_giay,
        CASE
            WHEN v_lan_lam_moi IS NULL THEN 'CHUA_GHI_NHAN_LOG'::VARCHAR
            WHEN v_giao_dich_cuoi IS NULL OR v_giao_dich_cuoi <= v_lan_lam_moi THEN 'DA_DONG_BO'::VARCHAR
            ELSE 'BI_TRE_DU_LIEU'::VARCHAR
        END AS trang_thai_du_lieu;
END;
$$;
