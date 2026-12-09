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

-- TODO (Khanh): Hàm 3 - fn_tra_cuu_do_tre_mv (đo độ trễ dữ liệu MV, STABLE/VOLATILE)
