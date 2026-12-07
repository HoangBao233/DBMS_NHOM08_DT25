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

-- ============================================================================
-- Hàm 1: fn_tinh_chiet_khau (Hàm vô hướng - IMMUTABLE)
-- ============================================================================

-- Tac gia: Bhling Trường
-- Quy tac nghiep vu: R9
-- Mo ta: Ham vo huong IMMUTABLE tinh so tien chiet khau (VND) dua tren tong tam tinh (bac gia tri don hang) va hang khach hang ('thuong', 'bac', 'vang', 'kim_cuong').
CREATE OR REPLACE FUNCTION fn_tinh_chiet_khau(
    p_tam_tinh        NUMERIC,
    p_hang_khach_hang VARCHAR DEFAULT 'thuong'
)
RETURNS NUMERIC(16, 2)
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_ty_le_hang NUMERIC(5, 4);
    v_ty_le_bac  NUMERIC(5, 4);
    v_tong_ty_le NUMERIC(5, 4);
BEGIN
    -- 1. Kiểm tra dữ liệu đầu vào hợp lệ
    IF p_tam_tinh IS NULL OR p_tam_tinh < 0 THEN
        RAISE EXCEPTION 'Gia tri tam tinh khong hop le (phai >= 0, nhan duoc: %).', p_tam_tinh;
    END IF;

    IF p_hang_khach_hang IS NULL OR p_hang_khach_hang NOT IN ('thuong', 'bac', 'vang', 'kim_cuong') THEN
        RAISE EXCEPTION 'Hang khach hang "%" khong hop le (chi chap nhan: thuong, bac, vang, kim_cuong).',
            p_hang_khach_hang;
    END IF;

    -- 2. Tỷ lệ chiết khấu cơ bản theo hạng khách hàng (khớp R3, 02_data.sql & R7)
    v_ty_le_hang := CASE p_hang_khach_hang
        WHEN 'kim_cuong' THEN 0.08
        WHEN 'vang'      THEN 0.05
        WHEN 'bac'       THEN 0.02
        ELSE 0.00
    END;

    -- 3. Tỷ lệ chiết khấu cộng thêm theo bậc giá trị đơn hàng
    IF p_tam_tinh >= 20000000 THEN
        v_ty_le_bac := 0.03;
    ELSIF p_tam_tinh >= 10000000 THEN
        v_ty_le_bac := 0.02;
    ELSIF p_tam_tinh >= 5000000 THEN
        v_ty_le_bac := 0.01;
    ELSE
        v_ty_le_bac := 0.00;
    END IF;

    -- 4. Tổng tỷ lệ (giới hạn trần 15%) và làm tròn 2 chữ số thập phân
    v_tong_ty_le := LEAST(0.15, v_ty_le_hang + v_ty_le_bac);

    RETURN ROUND(p_tam_tinh * v_tong_ty_le, 2)::NUMERIC(16, 2);
END;
$$;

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
