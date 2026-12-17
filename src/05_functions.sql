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

SET client_encoding = 'UTF8';

-- ============================================================================
-- Hàm 2: fn_top_san_pham_theo_chi_nhanh (Hàm trả về bảng - STABLE)
-- ============================================================================


-- Tac gia: Tai
-- Quy tac nghiep vu: R4, R6, R10
-- Mo ta: Ham tra ve bang (STABLE) thong ke top san pham doanh thu cao nhat theo chi nhanh (hoac toan he thong neu p_chi_nhanh_id IS NULL) trong khoang ngay [p_tu_ngay, p_den_ngay].
CREATE OR REPLACE FUNCTION fn_top_san_pham_theo_chi_nhanh(
    p_chi_nhanh_id INTEGER DEFAULT NULL,
    p_tu_ngay      DATE    DEFAULT DATE '2024-01-01',
    p_den_ngay     DATE    DEFAULT CURRENT_DATE,
    p_gioi_han     INTEGER DEFAULT 10
)
RETURNS TABLE (
    hang              INTEGER,
    chi_nhanh_id      INTEGER,
    ma_chi_nhanh      VARCHAR(20),
    ten_chi_nhanh     VARCHAR(150),
    san_pham_id       INTEGER,
    ma_san_pham       VARCHAR(30),
    ten_san_pham      VARCHAR(200),
    ten_danh_muc      VARCHAR(120),
    so_don_hoan_tat   INTEGER,
    tong_so_luong_ban BIGINT,
    doanh_thu         NUMERIC(18, 2)
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_ma_cn  VARCHAR(20);
    v_ten_cn VARCHAR(150);
BEGIN
    -- Kiểm tra tính hợp lệ của khoảng ngày
    IF p_tu_ngay IS NULL OR p_den_ngay IS NULL OR p_tu_ngay > p_den_ngay THEN
        RAISE EXCEPTION 'Khoang ngay khong hop le: p_tu_ngay (%) phai nho hon hoac bang p_den_ngay (%).',
            p_tu_ngay, p_den_ngay;
    END IF;

    -- Kiểm tra giới hạn số dòng trả về
    IF p_gioi_han IS NULL OR p_gioi_han <= 0 THEN
        RAISE EXCEPTION 'Gia tri p_gioi_han (%) phai lon hon 0.', p_gioi_han;
    END IF;

    -- Nếu truyền chi nhánh cụ thể thì kiểm tra tồn tại, ngược lại dùng nhãn toàn hệ thống
    IF p_chi_nhanh_id IS NOT NULL THEN
        SELECT cn.ma_chi_nhanh, cn.ten_chi_nhanh
        INTO v_ma_cn, v_ten_cn
        FROM chi_nhanh cn
        WHERE cn.chi_nhanh_id = p_chi_nhanh_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Chi nhanh chi_nhanh_id=% khong ton tai trong he thong.', p_chi_nhanh_id;
        END IF;
    ELSE
        v_ma_cn := 'TAT_CA';
        v_ten_cn := 'Toan he thong';
    END IF;

    RETURN QUERY
    SELECT
        ROW_NUMBER() OVER (
            ORDER BY SUM(ct.thanh_tien) DESC, SUM(ct.so_luong) DESC, sp.san_pham_id ASC
        )::INTEGER AS hang,
        p_chi_nhanh_id::INTEGER AS chi_nhanh_id,
        v_ma_cn::VARCHAR(20) AS ma_chi_nhanh,
        v_ten_cn::VARCHAR(150) AS ten_chi_nhanh,
        sp.san_pham_id::INTEGER,
        sp.ma_san_pham::VARCHAR(30),
        sp.ten_san_pham::VARCHAR(200),
        dm.ten_danh_muc::VARCHAR(120),
        COUNT(DISTINCT dh.don_hang_id)::INTEGER AS so_don_hoan_tat,
        SUM(ct.so_luong)::BIGINT AS tong_so_luong_ban,
        SUM(ct.thanh_tien)::NUMERIC(18, 2) AS doanh_thu
    FROM don_hang dh
    JOIN chi_tiet_don_hang ct
        ON ct.don_hang_id = dh.don_hang_id
    JOIN san_pham sp
        ON sp.san_pham_id = ct.san_pham_id
    JOIN danh_muc dm
        ON dm.danh_muc_id = sp.danh_muc_id
    WHERE (p_chi_nhanh_id IS NULL OR dh.chi_nhanh_id = p_chi_nhanh_id)
      AND dh.trang_thai = 'hoan_tat'
      AND dh.ngay_dat >= p_tu_ngay::TIMESTAMPTZ
      AND dh.ngay_dat <  (p_den_ngay + 1)::TIMESTAMPTZ
    GROUP BY
        sp.san_pham_id,
        sp.ma_san_pham,
        sp.ten_san_pham,
        dm.ten_danh_muc
    ORDER BY doanh_thu DESC, tong_so_luong_ban DESC, sp.san_pham_id ASC
    LIMIT p_gioi_han;
END;
$$;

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
