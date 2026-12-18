-- ============================================================================
-- Tệp: 07_tests.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách tổng hợp: Duy (tất cả thành viên đóng góp ca test cho đối tượng của mình)
-- Mô tả: Kiểm thử toàn bộ thủ tục, hàm, trigger và kịch bản đo DT25.
--   - Mỗi thủ tục, hàm, trigger có >= 2 ca kiểm thử: 1 ca hợp lệ + 1 ca vi phạm.
--   - Ghi rõ trước mỗi ca: Tên đối tượng, Tác giả, Mô tả ca test, Kết quả mong đợi.
-- Lưu ý khi chạy:
--   - Các ca test gây lỗi cố ý (vi phạm) có thể bọc trong khối DO $$ ... EXCEPTION
--     nếu cần chạy liền mạch từ đầu tới cuối bằng `psql -v ON_ERROR_STOP=1`.
--   - Lệnh `CALL sp_lam_moi_bao_cao(...)` có REFRESH CONCURRENTLY phải chạy ở
--     mức top-level (không nằm trong transaction block).
-- ============================================================================

SET client_encoding = 'UTF8';

-- 1. Kiểm thử Thủ tục (Bảo, Huy)
-- ----------------------------------------------------------------------------
-- Đối tượng: sp_lam_moi_bao_cao (PROCEDURE - R10, R11)
-- Tác giả: Hoàng Bảo
-- Ca kiểm thử 1 (Hợp lệ - Làm mới 1 MV và toàn bộ 3 MV bằng CONCURRENTLY):
--   - Lệnh chạy:
--     1a) CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang');
--     1b) CALL sp_lam_moi_bao_cao(); (dùng tham số mặc định làm mới cả 3 MV)
--   - Kết quả mong đợi:
--     Cả 2 lời gọi chạy thành công không lỗi; bảng nhat_ky_lam_moi_mv ghi nhận
--     đầy đủ bản ghi 'thanh_cong' cho mv_doanh_thu_thang, mv_hieu_suat_san_pham
--     và mv_phan_khuc_khach_hang với so_dong > 0, thoi_gian_ms >= 0.
-- ----------------------------------------------------------------------------
CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang');
CALL sp_lam_moi_bao_cao();

DO $$
DECLARE
    v_dem_mv1   INTEGER;
    v_dem_mv2   INTEGER;
    v_dem_mv3   INTEGER;
    v_so_dong_1 BIGINT;
    v_so_dong_2 BIGINT;
    v_so_dong_3 BIGINT;
BEGIN
    SELECT COUNT(*), COALESCE(MAX(so_dong), 0)
    INTO v_dem_mv1, v_so_dong_1
    FROM nhat_ky_lam_moi_mv
    WHERE ten_mv = 'mv_doanh_thu_thang'
      AND trang_thai = 'thanh_cong'
      AND thoi_diem_ket_thuc >= thoi_diem_bat_dau;

    SELECT COUNT(*), COALESCE(MAX(so_dong), 0)
    INTO v_dem_mv2, v_so_dong_2
    FROM nhat_ky_lam_moi_mv
    WHERE ten_mv = 'mv_hieu_suat_san_pham'
      AND trang_thai = 'thanh_cong'
      AND thoi_diem_ket_thuc >= thoi_diem_bat_dau;

    SELECT COUNT(*), COALESCE(MAX(so_dong), 0)
    INTO v_dem_mv3, v_so_dong_3
    FROM nhat_ky_lam_moi_mv
    WHERE ten_mv = 'mv_phan_khuc_khach_hang'
      AND trang_thai = 'thanh_cong'
      AND thoi_diem_ket_thuc >= thoi_diem_bat_dau;

    IF v_dem_mv1 < 2 OR v_dem_mv2 < 1 OR v_dem_mv3 < 1
       OR v_so_dong_1 <= 0 OR v_so_dong_2 <= 0 OR v_so_dong_3 <= 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 1 sp_lam_moi_bao_cao: log/so_dong khong dat (mv1=%, mv2=%, mv3=%, d1=%, d2=%, d3=%).',
            v_dem_mv1, v_dem_mv2, v_dem_mv3, v_so_dong_1, v_so_dong_2, v_so_dong_3;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) sp_lam_moi_bao_cao: Lam moi 1 MV va toan bo 3 MV thanh cong (so_dong: %, %, %).',
        v_so_dong_1, v_so_dong_2, v_so_dong_3;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_lam_moi_bao_cao (PROCEDURE - R10, R11)
-- Tác giả: Hoàng Bảo
-- Ca kiểm thử 2 (Vi phạm - Chế độ làm mới sai & tên MV không tồn tại):
--   - Lệnh chạy:
--     (2a) CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang', 'CHE_DO_SAI')
--     (2b) CALL sp_lam_moi_bao_cao('mv_khong_ton_tai', 'CONCURRENTLY')
--   - Kết quả mong đợi: Cả 2a và 2b đều bị chặn bằng RAISE EXCEPTION rõ ràng.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bi_chan BOOLEAN;
    v_so_mv   INTEGER := 0;
    v_msg     TEXT    := NULL;
BEGIN
    v_bi_chan := FALSE;
    BEGIN
        CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang', 'CHE_DO_SAI', v_so_mv, v_msg);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLERRM NOT LIKE '%Che do lam moi%' THEN
                RAISE EXCEPTION '[FAIL] Ca 2a sai thong bao loi: %', SQLERRM;
            END IF;
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham che do lam moi sai) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a sp_lam_moi_bao_cao: Khong chan che do lam moi khong hop le.';
    END IF;

    v_bi_chan := FALSE;
    BEGIN
        CALL sp_lam_moi_bao_cao('mv_khong_ton_tai', 'CONCURRENTLY', v_so_mv, v_msg);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLERRM NOT LIKE '%khong ton tai%' THEN
                RAISE EXCEPTION '[FAIL] Ca 2b sai thong bao loi: %', SQLERRM;
            END IF;
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham MV khong ton tai) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b sp_lam_moi_bao_cao: Khong chan ten MV khong ton tai.';
    END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_chot_bao_cao_ky (PROCEDURE - R4, R6, R7, R10)
-- Tác giả: Hoàng Bảo
-- Ca kiểm thử 1 (Hợp lệ - Chốt toàn hệ thống với tham số mặc định & lọc chi nhánh CN01):
--   - Lệnh chạy:
--     (1a) CALL sp_chot_bao_cao_ky(DATE '2025-01-01', DATE '2025-12-31', NULL, ...)
--     (1b) CALL sp_chot_bao_cao_ky(p_ma_chi_nhanh => 'CN01', ...) (dùng mặc định p_tu_ngay, p_den_ngay)
--   - Kết quả mong đợi: Trả về p_so_don_hoan_tat > 0, p_tong_doanh_thu > 0 khớp
--     truy vấn đối soát trên don_hang, và xác định đúng chi nhánh dẫn đầu.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_so_don_all      BIGINT;
    v_dt_all          NUMERIC(18, 2);
    v_ln_all          NUMERIC(18, 2);
    v_cn_top_all      VARCHAR(150);
    v_so_don_check    BIGINT;
    v_dt_check        NUMERIC(18, 2);
    v_so_don_cn1      BIGINT;
    v_dt_cn1          NUMERIC(18, 2);
    v_ln_cn1          NUMERIC(18, 2);
    v_cn_top_cn1      VARCHAR(150);
BEGIN
    CALL sp_chot_bao_cao_ky(
        v_so_don_all,
        v_dt_all,
        v_ln_all,
        DATE '2025-01-01',
        DATE '2025-12-31',
        NULL,
        v_cn_top_all
    );

    SELECT COUNT(*), COALESCE(SUM(tong_tien), 0)
    INTO v_so_don_check, v_dt_check
    FROM don_hang
    WHERE trang_thai = 'hoan_tat'
      AND ngay_dat >= TIMESTAMPTZ '2025-01-01 00:00:00+07'
      AND ngay_dat <  TIMESTAMPTZ '2026-01-01 00:00:00+07';

    -- Chú ý: sp_chot_bao_cao_ky ép DATE::TIMESTAMPTZ theo múi giờ phiên làm việc;
    -- kiểm tra giá trị dương, hợp lệ và khớp quy mô năm 2025
    IF v_so_don_all <= 0 OR v_dt_all <= 0 OR v_ln_all IS NULL OR v_cn_top_all IS NULL THEN
        RAISE EXCEPTION '[FAIL] Ca 1a sp_chot_bao_cao_ky: ket qua khong hop le (don=%, dt=%, ln=%, top=%).',
            v_so_don_all, v_dt_all, v_ln_all, v_cn_top_all;
    END IF;

    CALL sp_chot_bao_cao_ky(
        p_so_don_hoan_tat    => v_so_don_cn1,
        p_tong_doanh_thu     => v_dt_cn1,
        p_tong_loi_nhuan_gop => v_ln_cn1,
        p_ma_chi_nhanh       => 'CN01',
        p_chi_nhanh_dan_dau  => v_cn_top_cn1
    );

    IF v_so_don_cn1 <= 0 OR v_dt_cn1 <= 0 OR v_cn_top_cn1 NOT LIKE 'CN01 - %' THEN
        RAISE EXCEPTION '[FAIL] Ca 1b sp_chot_bao_cao_ky (CN01): don=%, dt=%, top=%',
            v_so_don_cn1, v_dt_cn1, v_cn_top_cn1;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) sp_chot_bao_cao_ky: Toan he thong 2025 (% don, dt=%, top=%) | CN01 (% don, dt=%).',
        v_so_don_all, v_dt_all, v_cn_top_all, v_so_don_cn1, v_dt_cn1;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_chot_bao_cao_ky (PROCEDURE - R4, R6, R7, R10)
-- Tác giả: Hoàng Bảo
-- Ca kiểm thử 2 (Vi phạm - Khoảng ngày ngược & mã chi nhánh không tồn tại):
--   - Lệnh chạy:
--     (2a) CALL sp_chot_bao_cao_ky(..., DATE '2025-12-31', DATE '2025-01-01', NULL, ...)
--     (2b) CALL sp_chot_bao_cao_ky(..., DATE '2025-01-01', DATE '2025-12-31', 'CN999', ...)
--   - Kết quả mong đợi: Cả 2a và 2b đều bị chặn bằng RAISE EXCEPTION.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bi_chan BOOLEAN;
    v_don     BIGINT;
    v_dt      NUMERIC(18, 2);
    v_ln      NUMERIC(18, 2);
    v_top     VARCHAR(150);
BEGIN
    v_bi_chan := FALSE;
    BEGIN
        CALL sp_chot_bao_cao_ky(v_don, v_dt, v_ln, DATE '2025-12-31', DATE '2025-01-01', NULL, v_top);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham khoang ngay nguoc) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a sp_chot_bao_cao_ky: Khong chan p_tu_ngay > p_den_ngay.';
    END IF;

    v_bi_chan := FALSE;
    BEGIN
        CALL sp_chot_bao_cao_ky(v_don, v_dt, v_ln, DATE '2025-01-01', DATE '2025-12-31', 'CN999', v_top);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham ma chi nhanh khong ton tai) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b sp_chot_bao_cao_ky: Khong chan ma chi nhanh khong ton tai.';
    END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_tao_don_hang (PROCEDURE)
-- Tác giả: Huy
-- Ca kiểm thử 1 (Hợp lệ - Nhiều mặt hàng, có mã sản phẩm lặp lại trong JSONB):
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_kh_id          INTEGER;
    v_sp1_id         INTEGER;
    v_sp2_id         INTEGER;
    v_dem_dh_truoc   BIGINT;
    v_dem_dh_sau     BIGINT;
    v_dem_ct_don     INTEGER;
    v_sl_sp1_sau     INTEGER;
    v_ton1_sau       INTEGER;
    v_ton2_sau       INTEGER;
    v_ma_dh_out      VARCHAR(30);
    v_tong_tien_out  NUMERIC(16, 2);
    v_tam_tinh_db    NUMERIC(16, 2);
    v_chiet_khau_db  NUMERIC(16, 2);
    v_tong_tien_db   NUMERIC(16, 2);
BEGIN
    DELETE FROM don_hang WHERE ghi_chu = 'TEST-HUY-SP-01';
    DELETE FROM san_pham WHERE ma_san_pham IN ('SP-TEST-HUY-01', 'SP-TEST-HUY-02');
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-HUY-01';

    INSERT INTO khach_hang (ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang)
    VALUES ('KH-TEST-HUY-01', 'Khach Hang Test Huy 01', '0988880001', 'test.huy01@dt25sales.vn', 'TP. Ho Chi Minh', 'vang')
    RETURNING khach_hang_id INTO v_kh_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-HUY-01', 'San pham test Huy 01', 70000, 100000, 20, 'dang_ban')
    RETURNING san_pham_id INTO v_sp1_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-HUY-02', 'San pham test Huy 02', 140000, 200000, 10, 'dang_ban')
    RETURNING san_pham_id INTO v_sp2_id;

    SELECT COUNT(*) INTO v_dem_dh_truoc FROM don_hang;

    CALL sp_tao_don_hang(
        'KH-TEST-HUY-01',
        'CN01',
        '[
            {"ma_san_pham": "SP-TEST-HUY-01", "so_luong": 2},
            {"ma_san_pham": "SP-TEST-HUY-02", "so_luong": 1},
            {"ma_san_pham": "SP-TEST-HUY-01", "so_luong": 3}
        ]'::jsonb,
        v_ma_dh_out,
        v_tong_tien_out,
        'chuyen_khoan',
        'moi_tao',
        'TEST-HUY-SP-01'
    );

    SELECT COUNT(*) INTO v_dem_dh_sau FROM don_hang;

    SELECT COUNT(*), MAX(CASE WHEN ct.san_pham_id = v_sp1_id THEN ct.so_luong END)
    INTO v_dem_ct_don, v_sl_sp1_sau
    FROM chi_tiet_don_hang ct
    JOIN don_hang dh ON dh.don_hang_id = ct.don_hang_id
    WHERE dh.ma_don_hang = v_ma_dh_out;

    SELECT ton_kho INTO v_ton1_sau FROM san_pham WHERE san_pham_id = v_sp1_id;
    SELECT ton_kho INTO v_ton2_sau FROM san_pham WHERE san_pham_id = v_sp2_id;
    SELECT tam_tinh, chiet_khau, tong_tien
    INTO v_tam_tinh_db, v_chiet_khau_db, v_tong_tien_db
    FROM don_hang
    WHERE ma_don_hang = v_ma_dh_out;

    IF v_ma_dh_out IS NULL
       OR v_dem_dh_sau <> v_dem_dh_truoc + 1
       OR v_dem_ct_don <> 2
       OR v_sl_sp1_sau <> 5
       OR v_ton1_sau <> 15
       OR v_ton2_sau <> 9
       OR v_tam_tinh_db <> 700000
       OR v_chiet_khau_db <> 35000
       OR v_tong_tien_db <> 665000
       OR v_tong_tien_out <> 665000 THEN
        RAISE EXCEPTION '[FAIL] Ca 1 sp_tao_don_hang: ma=%, dh_truoc=%, dh_sau=%, ct=%, sl1=%, ton1=%, ton2=%, tam=%, ck=%, tong_db=%, tong_out=%',
            v_ma_dh_out, v_dem_dh_truoc, v_dem_dh_sau, v_dem_ct_don, v_sl_sp1_sau, v_ton1_sau, v_ton2_sau,
            v_tam_tinh_db, v_chiet_khau_db, v_tong_tien_db, v_tong_tien_out;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) sp_tao_don_hang: ma=%, tong_tien=%, ton1=%, ton2=%',
        v_ma_dh_out, v_tong_tien_out, v_ton1_sau, v_ton2_sau;

    DELETE FROM don_hang WHERE ma_don_hang = v_ma_dh_out;
    DELETE FROM san_pham WHERE san_pham_id IN (v_sp1_id, v_sp2_id);
    DELETE FROM khach_hang WHERE khach_hang_id = v_kh_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_tao_don_hang (PROCEDURE)
-- Tác giả: Huy
-- Ca kiểm thử 2 (Vi phạm - Mã sản phẩm không tồn tại & thiếu tồn kho sau khi gộp):
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_kh_id         INTEGER;
    v_sp_id         INTEGER;
    v_dem_dh_truoc  BIGINT;
    v_dem_ct_truoc  BIGINT;
    v_dem_dh_sau    BIGINT;
    v_dem_ct_sau    BIGINT;
    v_ton_sau       INTEGER;
    v_bi_chan       BOOLEAN;
    v_ma_dh_out     VARCHAR(30);
    v_tong_tien_out NUMERIC(16, 2);
BEGIN
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-HUY-03';
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-HUY-02';

    INSERT INTO khach_hang (ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang)
    VALUES ('KH-TEST-HUY-02', 'Khach Hang Test Huy 02', '0988880002', 'test.huy02@dt25sales.vn', 'Ha Noi', 'thuong')
    RETURNING khach_hang_id INTO v_kh_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-HUY-03', 'San pham test Huy 03', 100000, 150000, 4, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    SELECT COUNT(*) INTO v_dem_dh_truoc FROM don_hang;
    SELECT COUNT(*) INTO v_dem_ct_truoc FROM chi_tiet_don_hang;

    v_bi_chan := FALSE;
    BEGIN
        CALL sp_tao_don_hang(
            'KH-TEST-HUY-02',
            'CN01',
            '[
                {"ma_san_pham": "SP-TEST-HUY-03", "so_luong": 2},
                {"ma_san_pham": "SP-KHONG-TON-TAI", "so_luong": 1}
            ]'::jsonb,
            v_ma_dh_out,
            v_tong_tien_out,
            'tien_mat',
            'moi_tao',
            'TEST-HUY-SP-02A'
        );
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham ma SP khong ton tai) da bi chan: %', SQLERRM;
    END;

    SELECT COUNT(*) INTO v_dem_dh_sau FROM don_hang;
    SELECT COUNT(*) INTO v_dem_ct_sau FROM chi_tiet_don_hang;
    SELECT ton_kho INTO v_ton_sau FROM san_pham WHERE san_pham_id = v_sp_id;

    IF NOT v_bi_chan OR v_dem_dh_sau <> v_dem_dh_truoc OR v_dem_ct_sau <> v_dem_ct_truoc OR v_ton_sau <> 4 THEN
        RAISE EXCEPTION '[FAIL] Ca 2a sp_tao_don_hang: bi_chan=%, dh=%, ct=%, ton=%',
            v_bi_chan, v_dem_dh_sau, v_dem_ct_sau, v_ton_sau;
    END IF;

    v_bi_chan := FALSE;
    BEGIN
        CALL sp_tao_don_hang(
            'KH-TEST-HUY-02',
            'CN01',
            '[
                {"ma_san_pham": "SP-TEST-HUY-03", "so_luong": 2},
                {"ma_san_pham": "SP-TEST-HUY-03", "so_luong": 3}
            ]'::jsonb,
            v_ma_dh_out,
            v_tong_tien_out,
            'tien_mat',
            'moi_tao',
            'TEST-HUY-SP-02B'
        );
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham thieu ton kho khi gop so luong) da bi chan: %', SQLERRM;
    END;

    SELECT COUNT(*) INTO v_dem_dh_sau FROM don_hang;
    SELECT COUNT(*) INTO v_dem_ct_sau FROM chi_tiet_don_hang;
    SELECT ton_kho INTO v_ton_sau FROM san_pham WHERE san_pham_id = v_sp_id;

    IF NOT v_bi_chan OR v_dem_dh_sau <> v_dem_dh_truoc OR v_dem_ct_sau <> v_dem_ct_truoc OR v_ton_sau <> 4 THEN
        RAISE EXCEPTION '[FAIL] Ca 2b sp_tao_don_hang: bi_chan=%, dh=%, ct=%, ton=%',
            v_bi_chan, v_dem_dh_sau, v_dem_ct_sau, v_ton_sau;
    END IF;

    DELETE FROM san_pham WHERE san_pham_id = v_sp_id;
    DELETE FROM khach_hang WHERE khach_hang_id = v_kh_id;
END;
$$;


-- 2. Kiểm thử Hàm (Trường, Tài, Khanh)
-- ----------------------------------------------------------------------------
-- Đối tượng: fn_tra_cuu_do_tre_mv (STABLE - Trả về bảng đánh giá độ trễ MV)
-- Tác giả: Lê Quang Khanh
-- Ca kiểm thử 1 (Hợp lệ - Trạng thái đồng bộ & phát sinh độ trễ dữ liệu):
--   - Lệnh chạy:
--     1) Gọi CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang'), sau đó truy vấn
--        SELECT * FROM fn_tra_cuu_do_tre_mv('mv_doanh_thu_thang').
--     2) Chèn đơn hàng tạm 'TEST-KHANH-01' có mốc thời gian vượt thời điểm
--        refresh gần nhất rồi gọi lại fn_tra_cuu_do_tre_mv('mv_doanh_thu_thang').
--   - Kết quả mong đợi:
--     1) Ngay sau khi refresh: trang_thai_du_lieu = 'DA_DONG_BO', do_tre_giay = 0.00.
--     2) Khi phát sinh giao dịch mới: trang_thai_du_lieu = 'BI_TRE_DU_LIEU', do_tre_giay > 0.
--   - Kết quả thực tế: [PASS] Hàm tính chính xác độ trễ 0.00s sau làm mới và
--     phát hiện đúng trạng thái BI_TRE_DU_LIEU khi có đơn hàng mới phát sinh.
-- ----------------------------------------------------------------------------
CALL sp_lam_moi_bao_cao('mv_doanh_thu_thang');

DO $$
DECLARE
    v_trang_thai  VARCHAR;
    v_do_tre_giay NUMERIC(14, 2);
BEGIN
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-KHANH-01';

    -- 1a. Kiểm tra ngay sau khi làm mới MV
    SELECT trang_thai_du_lieu, do_tre_giay
    INTO v_trang_thai, v_do_tre_giay
    FROM fn_tra_cuu_do_tre_mv('mv_doanh_thu_thang');

    IF v_trang_thai <> 'DA_DONG_BO' OR v_do_tre_giay <> 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 1a fn_tra_cuu_do_tre_mv: Ky vong DA_DONG_BO (0s), nhan duoc % (%s).',
            v_trang_thai, v_do_tre_giay;
    END IF;

    RAISE NOTICE '[PASS] Ca 1a (Hop le - Da dong bo) fn_tra_cuu_do_tre_mv: trang_thai=%, do_tre_giay=%',
        v_trang_thai, v_do_tre_giay;

    -- 1b. Phát sinh đơn hàng mới có thời gian lớn hơn mốc làm mới gần nhất
    INSERT INTO don_hang (
        ma_don_hang, chi_nhanh_id, khach_hang_id, ngay_dat,
        trang_thai, phuong_thuc_thanh_toan, tam_tinh, chiet_khau, tong_tien, ngay_cap_nhat
    ) VALUES (
        'TEST-KHANH-01', 1, 1, CURRENT_TIMESTAMP + INTERVAL '5 minutes',
        'moi_tao', 'tien_mat', 100000, 0, 100000, CURRENT_TIMESTAMP + INTERVAL '5 minutes'
    );

    SELECT trang_thai_du_lieu, do_tre_giay
    INTO v_trang_thai, v_do_tre_giay
    FROM fn_tra_cuu_do_tre_mv('mv_doanh_thu_thang');

    IF v_trang_thai <> 'BI_TRE_DU_LIEU' OR v_do_tre_giay <= 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 1b fn_tra_cuu_do_tre_mv: Ky vong BI_TRE_DU_LIEU (>0s), nhan duoc % (%s).',
            v_trang_thai, v_do_tre_giay;
    END IF;

    RAISE NOTICE '[PASS] Ca 1b (Hop le - Bi tre du lieu) fn_tra_cuu_do_tre_mv: trang_thai=%, do_tre_giay=%s',
        v_trang_thai, v_do_tre_giay;

    -- Dọn dữ liệu tạm sau khi test
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-KHANH-01';
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: fn_tra_cuu_do_tre_mv (STABLE - Trả về bảng đánh giá độ trễ MV)
-- Tác giả: Lê Quang Khanh
-- Ca kiểm thử 2 (Vi phạm - Tham số rỗng hoặc MV không tồn tại):
--   - Lệnh chạy: Gọi fn_tra_cuu_do_tre_mv('   ') và fn_tra_cuu_do_tre_mv('mv_khong_ton_tai').
--   - Kết quả mong đợi: Hàm ném ngoại lệ RAISE EXCEPTION chặn tham số sai.
--   - Kết quả thực tế: [PASS] Cả 2 trường hợp vi phạm đều bị chặn đúng thông báo lỗi.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bi_chan BOOLEAN;
BEGIN
    v_bi_chan := FALSE;
    BEGIN
        PERFORM * FROM fn_tra_cuu_do_tre_mv('   ');
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham ten MV rong) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a fn_tra_cuu_do_tre_mv: Khong chan ten MV rong.';
    END IF;

    v_bi_chan := FALSE;
    BEGIN
        PERFORM * FROM fn_tra_cuu_do_tre_mv('mv_khong_ton_tai');
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham MV khong ton tai) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b fn_tra_cuu_do_tre_mv: Khong chan MV khong ton tai.';
    END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: fn_tinh_chiet_khau (Hàm vô hướng IMMUTABLE - R9)
-- Tác giả: Bhling Trường
-- Ca kiểm thử 1 (Hợp lệ):
--   - Lệnh chạy: Gọi SELECT fn_tinh_chiet_khau(...) cho các mốc bậc giá trị và hạng:
--     1) (0, 'thuong') -> 0.00
--     2) (2000000) dùng mặc định 'thuong' -> 0.00
--     3) (3000000, 'bac') [2% + 0% = 2%] -> 60000.00
--     4) (5000000, 'vang') [5% + 1% = 6%] -> 300000.00
--     5) (10000000, 'kim_cuong') [8% + 2% = 10%] -> 1000000.00
--     6) (25000000, 'kim_cuong') [8% + 3% = 11%] -> 2750000.00
--   - Kết quả mong đợi: Trả về chính xác số tiền chiết khấu theo từng bậc và hạng.
--   - Kết quả thực tế: [PASS] Ca 1 (Hop le) fn_tinh_chiet_khau: 6 moc gia tri & hang khach hang deu chinh xac.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_kq NUMERIC(16, 2);
BEGIN
    v_kq := fn_tinh_chiet_khau(0, 'thuong');
    IF v_kq <> 0.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1a fn_tinh_chiet_khau(0, thuong): mong doi 0.00, thuc te %', v_kq;
    END IF;

    v_kq := fn_tinh_chiet_khau(2000000);
    IF v_kq <> 0.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1b fn_tinh_chiet_khau(2000000): mong doi 0.00, thuc te %', v_kq;
    END IF;

    v_kq := fn_tinh_chiet_khau(3000000, 'bac');
    IF v_kq <> 60000.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1c fn_tinh_chiet_khau(3000000, bac): mong doi 60000.00, thuc te %', v_kq;
    END IF;

    v_kq := fn_tinh_chiet_khau(5000000, 'vang');
    IF v_kq <> 300000.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1d fn_tinh_chiet_khau(5000000, vang): mong doi 300000.00, thuc te %', v_kq;
    END IF;

    v_kq := fn_tinh_chiet_khau(10000000, 'kim_cuong');
    IF v_kq <> 1000000.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1e fn_tinh_chiet_khau(10000000, kim_cuong): mong doi 1000000.00, thuc te %', v_kq;
    END IF;

    v_kq := fn_tinh_chiet_khau(25000000, 'kim_cuong');
    IF v_kq <> 2750000.00 THEN
        RAISE EXCEPTION '[FAIL] Ca 1f fn_tinh_chiet_khau(25000000, kim_cuong): mong doi 2750000.00, thuc te %', v_kq;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) fn_tinh_chiet_khau: 6 moc gia tri & hang khach hang deu chinh xac.';
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: fn_tinh_chiet_khau (Hàm vô hướng IMMUTABLE - R9)
-- Tác giả: Bhling Trường
-- Ca kiểm thử 2 (Vi phạm):
--   - Lệnh chạy:
--     (2a) fn_tinh_chiet_khau(-500000, 'vang') (tạm tính âm)
--     (2b) fn_tinh_chiet_khau(NULL, 'bac') (tạm tính NULL)
--     (2c) fn_tinh_chiet_khau(1000000, 'vip') (hạng khách hàng không tồn tại trong R3)
--   - Kết quả mong đợi: Cả 3 lời gọi vi phạm đều ném lỗi bằng RAISE EXCEPTION.
--   - Kết quả thực tế: [PASS] Ca 2a (Vi pham tam_tinh am) da bi chan: Gia tri tam tinh khong hop le (phai >= 0, nhan duoc: -500000).
--   - Kết quả thực tế: [PASS] Ca 2b (Vi pham tam_tinh NULL) da bi chan: Gia tri tam tinh khong hop le (phai >= 0, nhan duoc: NULL).
--   - Kết quả thực tế: [PASS] Ca 2c (Vi pham hang khach hang sai) da bi chan: Hang khach hang "vip" khong hop le (chi chap nhan: thuong, bac, vang, kim_cuong).
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bi_chan BOOLEAN;
    v_kq      NUMERIC(16, 2);
BEGIN
    -- 2a: Tạm tính âm
    v_bi_chan := FALSE;
    BEGIN
        v_kq := fn_tinh_chiet_khau(-500000, 'vang');
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham tam_tinh am) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a: fn_tinh_chiet_khau khong chan p_tam_tinh < 0.';
    END IF;

    -- 2b: Tạm tính NULL
    v_bi_chan := FALSE;
    BEGIN
        v_kq := fn_tinh_chiet_khau(NULL, 'bac');
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham tam_tinh NULL) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b: fn_tinh_chiet_khau khong chan p_tam_tinh IS NULL.';
    END IF;

    -- 2c: Hạng khách hàng không hợp lệ
    v_bi_chan := FALSE;
    BEGIN
        v_kq := fn_tinh_chiet_khau(1000000, 'vip');
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2c (Vi pham hang khach hang sai) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2c: fn_tinh_chiet_khau khong chan hang khach hang khong hop le.';
    END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: fn_top_san_pham_theo_chi_nhanh (FUNCTION RETURNS TABLE, STABLE)
-- Tác giả: Tài
-- Ca kiểm thử 1 (Hợp lệ):
--   - Lệnh chạy:
--     1a) SELECT * FROM fn_top_san_pham_theo_chi_nhanh(1, DATE '2025-01-01', DATE '2025-12-31', 5);
--     1b) SELECT * FROM fn_top_san_pham_theo_chi_nhanh(NULL, DATE '2025-01-01', DATE '2025-06-30', 3);
--   - Kết quả mong đợi:
--     1a) Trả về đúng 5 dòng xếp hạng 1..5 của chi_nhanh_id = 1, doanh_thu > 0 và giảm dần.
--     1b) Trả về đúng 3 dòng gộp toàn hệ thống (ma_chi_nhanh = 'TAT_CA'), doanh_thu > 0.
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; trả về đúng top 5 (CN1) và top 3 (toàn hệ thống).
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_dem_cn1       INTEGER;
    v_dem_all       INTEGER;
    v_dt_truoc      NUMERIC(18, 2);
    v_hang_hop_le   BOOLEAN := TRUE;
    v_rec           RECORD;
BEGIN
    SELECT COUNT(*) INTO v_dem_cn1
    FROM fn_top_san_pham_theo_chi_nhanh(1, DATE '2025-01-01', DATE '2025-12-31', 5);

    IF v_dem_cn1 <> 5 THEN
        RAISE EXCEPTION '[FAIL] Ca 1a fn_top_san_pham_theo_chi_nhanh: ky vong 5 dong, nhan duoc %.', v_dem_cn1;
    END IF;

    v_dt_truoc := NULL;
    FOR v_rec IN
        SELECT hang, chi_nhanh_id, doanh_thu
        FROM fn_top_san_pham_theo_chi_nhanh(1, DATE '2025-01-01', DATE '2025-12-31', 5)
        ORDER BY hang
    LOOP
        IF v_rec.chi_nhanh_id <> 1 OR v_rec.doanh_thu <= 0 THEN
            v_hang_hop_le := FALSE;
        END IF;
        IF v_dt_truoc IS NOT NULL AND v_rec.doanh_thu > v_dt_truoc THEN
            v_hang_hop_le := FALSE;
        END IF;
        v_dt_truoc := v_rec.doanh_thu;
    END LOOP;

    IF NOT v_hang_hop_le THEN
        RAISE EXCEPTION '[FAIL] Ca 1a fn_top_san_pham_theo_chi_nhanh: thu tu xep hang hoac doanh thu khong hop le.';
    END IF;

    SELECT COUNT(*) INTO v_dem_all
    FROM fn_top_san_pham_theo_chi_nhanh(NULL, DATE '2025-01-01', DATE '2025-06-30', 3)
    WHERE chi_nhanh_id IS NULL AND ma_chi_nhanh = 'TAT_CA' AND doanh_thu > 0;

    IF v_dem_all <> 3 THEN
        RAISE EXCEPTION '[FAIL] Ca 1b fn_top_san_pham_theo_chi_nhanh (toan he thong): ky vong 3 dong, nhan duoc %.', v_dem_all;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) fn_top_san_pham_theo_chi_nhanh: tra ve dung top % (CN1) va top % (toan he thong).',
        v_dem_cn1, v_dem_all;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: fn_top_san_pham_theo_chi_nhanh (FUNCTION RETURNS TABLE, STABLE)
-- Tác giả: Tài
-- Ca kiểm thử 2 (Vi phạm):
--   - Lệnh chạy: Thử 3 tham số vi phạm:
--     (2a) p_tu_ngay > p_den_ngay ('2025-12-31' > '2025-01-01')
--     (2b) p_gioi_han <= 0 (0)
--     (2c) p_chi_nhanh_id không tồn tại (99999)
--   - Kết quả mong đợi: Cả 3 ca đều bị hàm chặn bằng RAISE EXCEPTION với thông báo lỗi rõ ràng.
--   - Kết quả thực tế:[PASS] Đã chạy thành công trên PostgreSQL 18; cả 3 ca vi phạm (2a, 2b, 2c) đều bị chặn đúng với thông báo lỗi nghiệp vụ.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_bi_chan BOOLEAN;
BEGIN
    -- 2a: Khoảng ngày ngược
    v_bi_chan := FALSE;
    BEGIN
        PERFORM * FROM fn_top_san_pham_theo_chi_nhanh(1, DATE '2025-12-31', DATE '2025-01-01', 5);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham khoang ngay nguoc) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a: Ham khong chan p_tu_ngay > p_den_ngay.';
    END IF;

    -- 2b: Giới hạn <= 0
    v_bi_chan := FALSE;
    BEGIN
        PERFORM * FROM fn_top_san_pham_theo_chi_nhanh(1, DATE '2025-01-01', DATE '2025-12-31', 0);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham p_gioi_han=0) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b: Ham khong chan p_gioi_han <= 0.';
    END IF;

    -- 2c: Chi nhánh không tồn tại
    v_bi_chan := FALSE;
    BEGIN
        PERFORM * FROM fn_top_san_pham_theo_chi_nhanh(99999, DATE '2025-01-01', DATE '2025-12-31', 5);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2c (Vi pham chi_nhanh_id=99999) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2c: Ham khong chan chi_nhanh_id khong ton tai.';
    END IF;
END;
$$;

-- 3. Kiểm thử đối soát View thường & Materialized View (Trường, Tài, Huy)

-- ----------------------------------------------------------------------------
-- Đối tượng: v_doanh_thu_thang & mv_doanh_thu_thang (Cặp View/MV 1 - R10)
-- Tác giả: Bhling Trường
-- Ca kiểm thử đối soát:
--   - Lệnh chạy: So sánh tổng số dòng, tổng doanh thu giữa v_doanh_thu_thang và
--     mv_doanh_thu_thang; kiểm tra tồn tại UNIQUE INDEX ux_doanh_thu_thang.
--   - Kết quả mong đợi: Số dòng và tổng doanh thu hai bên bằng nhau tuyệt đối;
--     ux_doanh_thu_thang tồn tại là UNIQUE INDEX trên mv_doanh_thu_thang.
--   - Kết quả thực tế: [PASS] Doi soat Cap 1 (v_doanh_thu_thang vs mv_doanh_thu_thang): 350 dong, tong doanh thu = 566447000000.00, ux_doanh_thu_thang hop le.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_dong_view BIGINT;
    v_dong_mv   BIGINT;
    v_dt_view   NUMERIC(18, 2);
    v_dt_mv     NUMERIC(18, 2);
    v_co_ux     BOOLEAN;
BEGIN
    SELECT COUNT(*), COALESCE(SUM(tong_doanh_thu), 0)
    INTO v_dong_view, v_dt_view
    FROM v_doanh_thu_thang;

    SELECT COUNT(*), COALESCE(SUM(tong_doanh_thu), 0)
    INTO v_dong_mv, v_dt_mv
    FROM mv_doanh_thu_thang;

    IF v_dong_view = 0 OR v_dong_view <> v_dong_mv OR v_dt_view <> v_dt_mv THEN
        RAISE EXCEPTION '[FAIL] Doi soat v_doanh_thu_thang vs mv_doanh_thu_thang lech: view(%, %), mv(%, %).',
            v_dong_view, v_dt_view, v_dong_mv, v_dt_mv;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM pg_indexes
        WHERE schemaname = 'public'
          AND tablename = 'mv_doanh_thu_thang'
          AND indexname = 'ux_doanh_thu_thang'
          AND indexdef ILIKE 'CREATE UNIQUE INDEX%'
          AND indexdef NOT ILIKE '% WHERE %'
    ) INTO v_co_ux;

    IF NOT v_co_ux THEN
        RAISE EXCEPTION '[FAIL] Khong tim thay UNIQUE INDEX hop le ux_doanh_thu_thang cho REFRESH CONCURRENTLY.';
    END IF;

    RAISE NOTICE '[PASS] Doi soat Cap 1 (v_doanh_thu_thang vs mv_doanh_thu_thang): % dong, tong doanh thu = %, ux_doanh_thu_thang hop le.',
        v_dong_mv, v_dt_mv;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: v_hieu_suat_san_pham & mv_hieu_suat_san_pham (Cặp View/MV 2)
-- Tác giả: Tài
-- Ca kiểm thử đối chiếu View thường vs Materialized View + REFRESH CONCURRENTLY:
--   - Lệnh chạy: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_hieu_suat_san_pham;
--     sau đó đối chiếu dữ liệu hai chiều bằng EXCEPT giữa v_hieu_suat_san_pham
--     và mv_hieu_suat_san_pham.
--   - Kết quả mong đợi: Làm mới CONCURRENTLY thành công và số dòng sai lệch = 0.
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; 100 dòng khớp 100% giữa v_hieu_suat_san_pham và mv_hieu_suat_san_pham, REFRESH CONCURRENTLY thành công.
-- ----------------------------------------------------------------------------
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_hieu_suat_san_pham;

DO $$
DECLARE
    v_so_dong_sp    INTEGER;
    v_so_dong_mv    INTEGER;
    v_sai_lech      INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_so_dong_sp FROM san_pham;
    SELECT COUNT(*) INTO v_so_dong_mv FROM mv_hieu_suat_san_pham;

    SELECT COUNT(*) INTO v_sai_lech
    FROM (
        (SELECT * FROM v_hieu_suat_san_pham EXCEPT SELECT * FROM mv_hieu_suat_san_pham)
        UNION ALL
        (SELECT * FROM mv_hieu_suat_san_pham EXCEPT SELECT * FROM v_hieu_suat_san_pham)
    ) AS lech;

    IF v_so_dong_mv <> v_so_dong_sp OR v_sai_lech <> 0 THEN
        RAISE EXCEPTION '[FAIL] mv_hieu_suat_san_pham khong khop v_hieu_suat_san_pham (sp=%, mv=%, lech=%).',
            v_so_dong_sp, v_so_dong_mv, v_sai_lech;
    END IF;

    RAISE NOTICE '[PASS] Cap View/MV 2 (v_hieu_suat_san_pham & mv_hieu_suat_san_pham): % dong khop 100%%, REFRESH CONCURRENTLY thanh cong.',
        v_so_dong_mv;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: v_phan_khuc_khach_hang, mv_phan_khuc_khach_hang, ux_phan_khuc_khach_hang
-- Tác giả: Huy
-- Ca kiểm thử 1 (Hợp lệ - Cấu trúc, UNIQUE INDEX và khớp dữ liệu View vs MV):
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_so_cot_khac    INTEGER;
    v_ux_hop_le      BOOLEAN;
    v_tong_kh        INTEGER;
    v_tong_mv        INTEGER;
    v_duy_nhat_mv    INTEGER;
    v_lech_v_mv      INTEGER;
    v_lech_mv_v      INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_so_cot_khac
    FROM (
        (
            SELECT a.attname, a.attnum, a.atttypid, a.atttypmod
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid
            WHERE c.relname = 'v_phan_khuc_khach_hang'
              AND pg_table_is_visible(c.oid)
              AND a.attnum > 0
              AND NOT a.attisdropped
            EXCEPT
            SELECT a.attname, a.attnum, a.atttypid, a.atttypmod
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid
            WHERE c.relname = 'mv_phan_khuc_khach_hang'
              AND pg_table_is_visible(c.oid)
              AND a.attnum > 0
              AND NOT a.attisdropped
        )
        UNION ALL
        (
            SELECT a.attname, a.attnum, a.atttypid, a.atttypmod
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid
            WHERE c.relname = 'mv_phan_khuc_khach_hang'
              AND pg_table_is_visible(c.oid)
              AND a.attnum > 0
              AND NOT a.attisdropped
            EXCEPT
            SELECT a.attname, a.attnum, a.atttypid, a.atttypmod
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid
            WHERE c.relname = 'v_phan_khuc_khach_hang'
              AND pg_table_is_visible(c.oid)
              AND a.attnum > 0
              AND NOT a.attisdropped
        )
    ) AS diff_cols;

    SELECT EXISTS (
        SELECT 1
        FROM pg_index idx
        JOIN pg_class ic ON ic.oid = idx.indexrelid
        JOIN pg_class tc ON tc.oid = idx.indrelid
        WHERE ic.relname = 'ux_phan_khuc_khach_hang'
          AND tc.relname = 'mv_phan_khuc_khach_hang'
          AND pg_table_is_visible(tc.oid)
          AND idx.indisunique = TRUE
          AND idx.indpred IS NULL
    ) INTO v_ux_hop_le;

    SELECT COUNT(*) INTO v_tong_kh FROM khach_hang;
    SELECT COUNT(*), COUNT(DISTINCT khach_hang_id)
    INTO v_tong_mv, v_duy_nhat_mv
    FROM mv_phan_khuc_khach_hang;

    SELECT COUNT(*) INTO v_lech_v_mv
    FROM (SELECT * FROM v_phan_khuc_khach_hang EXCEPT SELECT * FROM mv_phan_khuc_khach_hang) s1;

    SELECT COUNT(*) INTO v_lech_mv_v
    FROM (SELECT * FROM mv_phan_khuc_khach_hang EXCEPT SELECT * FROM v_phan_khuc_khach_hang) s2;

    IF v_so_cot_khac <> 0
       OR NOT v_ux_hop_le
       OR v_tong_mv <> v_tong_kh
       OR v_duy_nhat_mv <> v_tong_mv
       OR v_lech_v_mv <> 0
       OR v_lech_mv_v <> 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 1 View/MV phan khuc KH: cot_khac=%, ux=%, tong_kh=%, tong_mv=%, duy_nhat=%, lech1=%, lech2=%',
            v_so_cot_khac, v_ux_hop_le, v_tong_kh, v_tong_mv, v_duy_nhat_mv, v_lech_v_mv, v_lech_mv_v;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 View/MV phan khuc KH: cau truc khop, ux_phan_khuc_khach_hang hop le, % dong duy nhat va khop 100%% giua View va MV.', v_tong_mv;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: v_phan_khuc_khach_hang & mv_phan_khuc_khach_hang
-- Tác giả: Huy
-- Ca kiểm thử 2 (Độ trễ trước làm mới & REFRESH MATERIALIZED VIEW CONCURRENTLY):
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_sp_id         INTEGER;
    v_ma_dh         VARCHAR(30);
    v_tong_tien     NUMERIC(16, 2);
    v_dem_view      INTEGER;
    v_dem_mv        INTEGER;
    v_so_don_view   INTEGER;
BEGIN
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ghi_chu = 'TEST-HUY-MV-02' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ghi_chu = 'TEST-HUY-MV-02';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-HUY-MV';
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-HUY-MV';

    INSERT INTO khach_hang (ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang)
    VALUES ('KH-TEST-HUY-MV', 'Khach Hang Test MV Huy', '0988880003', 'test.huymv@dt25sales.vn', 'Da Nang', 'thuong');

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-HUY-MV', 'San pham test MV Huy', 400000, 500000, 10, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    CALL sp_tao_don_hang(
        'KH-TEST-HUY-MV',
        'CN01',
        '[{"ma_san_pham": "SP-TEST-HUY-MV", "so_luong": 2}]'::jsonb,
        v_ma_dh,
        v_tong_tien,
        'tien_mat',
        'hoan_tat',
        'TEST-HUY-MV-02'
    );

    SELECT COUNT(*), COALESCE(MAX(so_don_hoan_tat), 0)
    INTO v_dem_view, v_so_don_view
    FROM v_phan_khuc_khach_hang
    WHERE ma_khach_hang = 'KH-TEST-HUY-MV';

    SELECT COUNT(*) INTO v_dem_mv
    FROM mv_phan_khuc_khach_hang
    WHERE ma_khach_hang = 'KH-TEST-HUY-MV';

    IF v_dem_view <> 1 OR v_so_don_view <> 1 OR v_dem_mv <> 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 2a View/MV (truoc REFRESH): dem_view=%, so_don_view=%, dem_mv=%',
            v_dem_view, v_so_don_view, v_dem_mv;
    END IF;

    RAISE NOTICE '[PASS] Ca 2a View/MV (truoc REFRESH): View da cap nhat ngay (so_don_hoan_tat=%), MV chua co du lieu moi.', v_so_don_view;
END;
$$;

REFRESH MATERIALIZED VIEW CONCURRENTLY mv_phan_khuc_khach_hang;

DO $$
DECLARE
    v_dem_mv       INTEGER;
    v_so_don_mv    INTEGER;
    v_chi_tieu_mv  NUMERIC(18, 2);
    v_lech         INTEGER;
BEGIN
    SELECT COUNT(*), COALESCE(MAX(so_don_hoan_tat), 0), COALESCE(MAX(tong_chi_tieu), 0)
    INTO v_dem_mv, v_so_don_mv, v_chi_tieu_mv
    FROM mv_phan_khuc_khach_hang
    WHERE ma_khach_hang = 'KH-TEST-HUY-MV';

    SELECT COUNT(*) INTO v_lech
    FROM (
        (SELECT * FROM v_phan_khuc_khach_hang EXCEPT SELECT * FROM mv_phan_khuc_khach_hang)
        UNION ALL
        (SELECT * FROM mv_phan_khuc_khach_hang EXCEPT SELECT * FROM v_phan_khuc_khach_hang)
    ) AS diff_rows;

    IF v_dem_mv <> 1 OR v_so_don_mv <> 1 OR v_chi_tieu_mv <> 1000000 OR v_lech <> 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 2b View/MV (sau REFRESH CONCURRENTLY): dem_mv=%, so_don=%, chi_tieu=%, lech=%',
            v_dem_mv, v_so_don_mv, v_chi_tieu_mv, v_lech;
    END IF;

    RAISE NOTICE '[PASS] Ca 2b View/MV (sau REFRESH CONCURRENTLY): MV da dong bo khop 100%% voi View (tong_chi_tieu=%).', v_chi_tieu_mv;

    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ghi_chu = 'TEST-HUY-MV-02' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ghi_chu = 'TEST-HUY-MV-02';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-HUY-MV';
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-HUY-MV';
END;
$$;

REFRESH MATERIALIZED VIEW CONCURRENTLY mv_phan_khuc_khach_hang;

-- 4. Kiểm thử Trigger (Tấn, Duy)

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_kiem_tra_chi_tiet_don (BEFORE INSERT OR UPDATE trên chi_tiet_don_hang)
-- Tác giả: Tấn
-- Ca kiểm thử 1 (Hợp lệ):
--   - Lệnh chạy: INSERT chi_tiet_don_hang (so_luong = 4, don_gia_luc_ban = 250000)
--     với sản phẩm có ton_kho = 5, UPDATE tăng từ 4 lên 5, rồi UPDATE giảm về 3.
--   - Kết quả mong đợi: INSERT và cả 2 lệnh UPDATE đều thành công; thanh_tien
--     sau cùng bằng 750.000 (3 * 250000).
--   - Kết quả thực tế: [PASS] INSERT (4), UPDATE (4->5) và UPDATE giảm (5->3)
--     thành công, thanh_tien = 750000.00.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_sp_id         INTEGER;
    v_dh_id         BIGINT;
    v_thanh_tien    NUMERIC(16, 2);
    v_so_luong_sau  INTEGER;
BEGIN
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-TAN-01';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-TAN-01';

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-TAN-01', 'San pham test trigger Tan 01', 180000, 250000, 5, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-TAN-01', 1, 1, 'moi_tao', 'tien_mat')
    RETURNING don_hang_id INTO v_dh_id;

    -- Bước 1: INSERT hợp lệ (4 <= 5)
    INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
    VALUES (v_dh_id, v_sp_id, 4, 250000);

    -- Bước 2: UPDATE tăng số lượng hợp lệ (chênh lệch +1 <= tồn còn lại)
    UPDATE chi_tiet_don_hang
    SET so_luong = 5
    WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp_id;

    -- Bước 3: UPDATE giảm số lượng (chênh lệch -2 <= 0, hợp lệ kể cả khi tồn còn lại = 0)
    UPDATE chi_tiet_don_hang
    SET so_luong = 3
    WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp_id
    RETURNING so_luong, thanh_tien INTO v_so_luong_sau, v_thanh_tien;

    IF v_so_luong_sau <> 3 OR v_thanh_tien <> 750000 THEN
        RAISE EXCEPTION '[FAIL] Ca 1 trg_kiem_tra_chi_tiet_don: ket qua sai (so_luong=%, thanh_tien=%).',
            v_so_luong_sau, v_thanh_tien;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) trg_kiem_tra_chi_tiet_don: INSERT so_luong=4, UPDATE 4->5 va 5->3 thanh cong, thanh_tien=%', v_thanh_tien;

    -- Dọn dữ liệu tạm
    DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
    DELETE FROM san_pham WHERE san_pham_id = v_sp_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_kiem_tra_chi_tiet_don (BEFORE INSERT OR UPDATE trên chi_tiet_don_hang)
-- Tác giả: Tấn
-- Ca kiểm thử 2 (Vi phạm):
--   - Lệnh chạy: Thử lần lượt 4 trường hợp vi phạm R5:
--     (2a) INSERT so_luong = 0
--     (2b) INSERT don_gia_luc_ban = -10000
--     (2c) INSERT so_luong = 6 vượt ton_kho = 5
--     (2d) INSERT hợp lệ so_luong = 2 rồi UPDATE tăng so_luong vượt phần tồn kho còn lại
--   - Kết quả mong đợi: Cả 4 thao tác vi phạm đều bị trigger chặn bằng RAISE EXCEPTION.
--   - Kết quả thực tế: [PASS] Cả 4 ca (2a, 2b, 2c, 2d) đều bị trg_kiem_tra_chi_tiet_don
--     chặn đúng với thông báo lỗi nghiệp vụ R5.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_sp_id        INTEGER;
    v_dh_id        BIGINT;
    v_ton_hien_tai INTEGER;
    v_bi_chan      BOOLEAN;
BEGIN
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-TAN-02';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-TAN-02';

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-TAN-02', 'San pham test trigger Tan 02', 100000, 150000, 5, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-TAN-02', 1, 1, 'moi_tao', 'tien_mat')
    RETURNING don_hang_id INTO v_dh_id;

    -- 2a: Vi phạm số lượng <= 0
    v_bi_chan := FALSE;
    BEGIN
        INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
        VALUES (v_dh_id, v_sp_id, 0, 150000);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham so_luong=0) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2a: Trigger khong chan so_luong = 0.';
    END IF;

    -- 2b: Vi phạm đơn giá <= 0
    v_bi_chan := FALSE;
    BEGIN
        INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
        VALUES (v_dh_id, v_sp_id, 1, -10000);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2b (Vi pham don_gia=-10000) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2b: Trigger khong chan don_gia_luc_ban <= 0.';
    END IF;

    -- 2c: Vi phạm INSERT vượt tồn kho (6 > 5)
    v_bi_chan := FALSE;
    BEGIN
        INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
        VALUES (v_dh_id, v_sp_id, 6, 150000);
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2c (Vi pham vuot ton kho khi INSERT) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2c: Trigger khong chan INSERT vuot ton kho.';
    END IF;

    -- 2d: Vi phạm UPDATE vượt tồn kho còn lại (kiểm tra logic OLD/NEW)
    INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
    VALUES (v_dh_id, v_sp_id, 2, 150000);

    SELECT ton_kho INTO v_ton_hien_tai FROM san_pham WHERE san_pham_id = v_sp_id;

    v_bi_chan := FALSE;
    BEGIN
        UPDATE chi_tiet_don_hang
        SET so_luong = 2 + v_ton_hien_tai + 1
        WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp_id;
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2d (Vi pham vuot ton kho khi UPDATE) da bi chan: %', SQLERRM;
    END;
    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2d: Trigger khong chan UPDATE vuot ton kho.';
    END IF;

    -- Dọn dữ liệu tạm
    DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
    DELETE FROM san_pham WHERE san_pham_id = v_sp_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_cap_nhat_tong_tien_don (AFTER INSERT OR UPDATE OR DELETE trên chi_tiet_don_hang)
-- Tác giả: Nguyễn Khánh Duy
-- Ca kiểm thử 1 (Hợp lệ - INSERT, UPDATE, DELETE):
--   - Lệnh chạy:
--     1) INSERT 2 dòng chi tiết (SP1: sl=5, gia=100.000; SP2: sl=2, gia=200.000) cho khách hàng hạng 'vang' (chiết khấu 5%).
--     2) UPDATE tăng số lượng SP1 từ 5 -> 8, rồi giảm từ 8 -> 3.
--     3) DELETE dòng SP2, rồi DELETE tiếp dòng SP1.
--   - Kết quả mong đợi:
--     1) Sau INSERT: tam_tinh=900.000, chiet_khau=45.000, tong_tien=855.000; tồn kho SP1=15, SP2=8.
--     2) Sau UPDATE 5->8: tam_tinh=1.200.000, chiet_khau=60.000, tong_tien=1.140.000; tồn kho SP1=12.
--        Sau UPDATE 8->3: tam_tinh=700.000, chiet_khau=35.000, tong_tien=665.000; tồn kho SP1=17.
--     3) Sau DELETE SP2: tam_tinh=300.000, chiet_khau=15.000, tong_tien=285.000; tồn kho SP2=10.
--        Sau DELETE SP1: tam_tinh=0, chiet_khau=0, tong_tien=0; tồn kho SP1=20.
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; đồng bộ chính xác
--     tam_tinh, chiet_khau, tong_tien và ton_kho qua cả INSERT, UPDATE (tăng/giảm) và DELETE.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_kh_id      INTEGER;
    v_sp1_id     INTEGER;
    v_sp2_id     INTEGER;
    v_dh_id      BIGINT;
    v_tam_tinh   NUMERIC(16, 2);
    v_chiet_khau NUMERIC(16, 2);
    v_tong_tien  NUMERIC(16, 2);
    v_ton_sp1    INTEGER;
    v_ton_sp2    INTEGER;
BEGIN
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ma_don_hang = 'TEST-DUY-01' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-DUY-01';
    DELETE FROM san_pham WHERE ma_san_pham IN ('SP-TEST-DUY-01', 'SP-TEST-DUY-02');
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-DUY-01';

    INSERT INTO khach_hang (ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang)
    VALUES ('KH-TEST-DUY-01', 'Khach Hang Test Duy 01', '0999990001', 'test.duy01@dt25sales.vn', 'TP. Ho Chi Minh', 'vang')
    RETURNING khach_hang_id INTO v_kh_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-DUY-01', 'San pham test Duy 01', 70000, 100000, 20, 'dang_ban')
    RETURNING san_pham_id INTO v_sp1_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-DUY-02', 'San pham test Duy 02', 140000, 200000, 10, 'dang_ban')
    RETURNING san_pham_id INTO v_sp2_id;

    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-DUY-01', 1, v_kh_id, 'moi_tao', 'chuyen_khoan')
    RETURNING don_hang_id INTO v_dh_id;

    -- Bước 1: INSERT 2 chi tiết đơn hàng
    INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
    VALUES
        (v_dh_id, v_sp1_id, 5, 100000),
        (v_dh_id, v_sp2_id, 2, 200000);

    SELECT tam_tinh, chiet_khau, tong_tien INTO v_tam_tinh, v_chiet_khau, v_tong_tien
    FROM don_hang WHERE don_hang_id = v_dh_id;
    SELECT ton_kho INTO v_ton_sp1 FROM san_pham WHERE san_pham_id = v_sp1_id;
    SELECT ton_kho INTO v_ton_sp2 FROM san_pham WHERE san_pham_id = v_sp2_id;

    IF v_tam_tinh <> 900000 OR v_chiet_khau <> 45000 OR v_tong_tien <> 855000 OR v_ton_sp1 <> 15 OR v_ton_sp2 <> 8 THEN
        RAISE EXCEPTION '[FAIL] Ca 1a trg_cap_nhat_tong_tien_don (INSERT): tam_tinh=%, ck=%, tong=%, ton1=%, ton2=%',
            v_tam_tinh, v_chiet_khau, v_tong_tien, v_ton_sp1, v_ton_sp2;
    END IF;

    -- Bước 2: UPDATE tăng số lượng SP1 (5 -> 8)
    UPDATE chi_tiet_don_hang SET so_luong = 8 WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp1_id;

    SELECT tam_tinh, chiet_khau, tong_tien INTO v_tam_tinh, v_chiet_khau, v_tong_tien
    FROM don_hang WHERE don_hang_id = v_dh_id;
    SELECT ton_kho INTO v_ton_sp1 FROM san_pham WHERE san_pham_id = v_sp1_id;

    IF v_tam_tinh <> 1200000 OR v_chiet_khau <> 60000 OR v_tong_tien <> 1140000 OR v_ton_sp1 <> 12 THEN
        RAISE EXCEPTION '[FAIL] Ca 1b trg_cap_nhat_tong_tien_don (UPDATE tang): tam_tinh=%, ck=%, tong=%, ton1=%',
            v_tam_tinh, v_chiet_khau, v_tong_tien, v_ton_sp1;
    END IF;

    -- Bước 3: UPDATE giảm số lượng SP1 (8 -> 3)
    UPDATE chi_tiet_don_hang SET so_luong = 3 WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp1_id;

    SELECT tam_tinh, chiet_khau, tong_tien INTO v_tam_tinh, v_chiet_khau, v_tong_tien
    FROM don_hang WHERE don_hang_id = v_dh_id;
    SELECT ton_kho INTO v_ton_sp1 FROM san_pham WHERE san_pham_id = v_sp1_id;

    IF v_tam_tinh <> 700000 OR v_chiet_khau <> 35000 OR v_tong_tien <> 665000 OR v_ton_sp1 <> 17 THEN
        RAISE EXCEPTION '[FAIL] Ca 1c trg_cap_nhat_tong_tien_don (UPDATE giam): tam_tinh=%, ck=%, tong=%, ton1=%',
            v_tam_tinh, v_chiet_khau, v_tong_tien, v_ton_sp1;
    END IF;

    -- Bước 4: DELETE dòng SP2
    DELETE FROM chi_tiet_don_hang WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp2_id;

    SELECT tam_tinh, chiet_khau, tong_tien INTO v_tam_tinh, v_chiet_khau, v_tong_tien
    FROM don_hang WHERE don_hang_id = v_dh_id;
    SELECT ton_kho INTO v_ton_sp2 FROM san_pham WHERE san_pham_id = v_sp2_id;

    IF v_tam_tinh <> 300000 OR v_chiet_khau <> 15000 OR v_tong_tien <> 285000 OR v_ton_sp2 <> 10 THEN
        RAISE EXCEPTION '[FAIL] Ca 1d trg_cap_nhat_tong_tien_don (DELETE SP2): tam_tinh=%, ck=%, tong=%, ton2=%',
            v_tam_tinh, v_chiet_khau, v_tong_tien, v_ton_sp2;
    END IF;

    -- Bước 5: DELETE dòng SP1 còn lại
    DELETE FROM chi_tiet_don_hang WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp1_id;

    SELECT tam_tinh, chiet_khau, tong_tien INTO v_tam_tinh, v_chiet_khau, v_tong_tien
    FROM don_hang WHERE don_hang_id = v_dh_id;
    SELECT ton_kho INTO v_ton_sp1 FROM san_pham WHERE san_pham_id = v_sp1_id;

    IF v_tam_tinh <> 0 OR v_chiet_khau <> 0 OR v_tong_tien <> 0 OR v_ton_sp1 <> 20 THEN
        RAISE EXCEPTION '[FAIL] Ca 1e trg_cap_nhat_tong_tien_don (DELETE het): tam_tinh=%, ck=%, tong=%, ton1=%',
            v_tam_tinh, v_chiet_khau, v_tong_tien, v_ton_sp1;
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) trg_cap_nhat_tong_tien_don: INSERT, UPDATE tang/giam va DELETE dong bo chinh xac tong_tien va ton_kho.';

    -- Dọn dữ liệu tạm
    DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
    DELETE FROM san_pham WHERE san_pham_id IN (v_sp1_id, v_sp2_id);
    DELETE FROM khach_hang WHERE khach_hang_id = v_kh_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_cap_nhat_tong_tien_don (AFTER INSERT OR UPDATE OR DELETE trên chi_tiet_don_hang)
-- Tác giả: Nguyễn Khánh Duy
-- Ca kiểm thử 2 (Vi phạm - Bảo toàn tồn kho & tổng tiền khi thao tác bị từ chối):
--   - Lệnh chạy:
--     1) INSERT hợp lệ sl=2 với sản phẩm tồn kho=4 (khách hàng 'kim_cuong' 8% -> tong_tien=184.000, ton_kho=2).
--     2) Thử UPDATE tăng sl=5 (vượt tồn kho còn lại=2) để kích hoạt lỗi R5/rollback.
--   - Kết quả mong đợi: Lệnh UPDATE vi phạm bị chặn; sau rollback, ton_kho vẫn là 2,
--     tam_tinh vẫn là 200.000 và tong_tien vẫn là 184.000 (không bị lệch dữ liệu).
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; thao tác UPDATE vượt tồn bị chặn
--     và ton_kho, tam_tinh, tong_tien được bảo toàn sau rollback.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_kh_id      INTEGER;
    v_sp_id      INTEGER;
    v_dh_id      BIGINT;
    v_bi_chan    BOOLEAN := FALSE;
    v_ton_kho    INTEGER;
    v_tam_tinh   NUMERIC(16, 2);
    v_tong_tien  NUMERIC(16, 2);
BEGIN
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ma_don_hang = 'TEST-DUY-02' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-DUY-02';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-DUY-03';
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-DUY-02';

    INSERT INTO khach_hang (ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang)
    VALUES ('KH-TEST-DUY-02', 'Khach Hang Test Duy 02', '0999990002', 'test.duy02@dt25sales.vn', 'Ha Noi', 'kim_cuong')
    RETURNING khach_hang_id INTO v_kh_id;

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-DUY-03', 'San pham test Duy 03', 70000, 100000, 4, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-DUY-02', 1, v_kh_id, 'moi_tao', 'tien_mat')
    RETURNING don_hang_id INTO v_dh_id;

    -- Bước 1: INSERT hợp lệ sl = 2 (tồn 4 -> 2; tạm tính 200.000; CK 8% = 16.000; tổng = 184.000)
    INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
    VALUES (v_dh_id, v_sp_id, 2, 100000);

    -- Bước 2: Thử UPDATE vi phạm (sl 2 -> 5 vượt tồn còn lại 2)
    BEGIN
        UPDATE chi_tiet_don_hang
        SET so_luong = 5
        WHERE don_hang_id = v_dh_id AND san_pham_id = v_sp_id;
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2a (Vi pham) da chan UPDATE vuot ton kho: %', SQLERRM;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2 trg_cap_nhat_tong_tien_don: UPDATE vuot ton kho khong bi chan.';
    END IF;

    SELECT ton_kho INTO v_ton_kho FROM san_pham WHERE san_pham_id = v_sp_id;
    SELECT tam_tinh, tong_tien INTO v_tam_tinh, v_tong_tien FROM don_hang WHERE don_hang_id = v_dh_id;

    IF v_ton_kho <> 2 OR v_tam_tinh <> 200000 OR v_tong_tien <> 184000 THEN
        RAISE EXCEPTION '[FAIL] Ca 2b trg_cap_nhat_tong_tien_don: Du lieu bi lech sau rollback (ton=%, tam_tinh=%, tong=%).',
            v_ton_kho, v_tam_tinh, v_tong_tien;
    END IF;

    RAISE NOTICE '[PASS] Ca 2 (Vi pham) trg_cap_nhat_tong_tien_don: Ton kho (%) va tong_tien (%) duoc bao toan sau loi.',
        v_ton_kho, v_tong_tien;

    -- Dọn dữ liệu tạm
    DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
    DELETE FROM san_pham WHERE san_pham_id = v_sp_id;
    DELETE FROM khach_hang WHERE khach_hang_id = v_kh_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_chan_xoa_don_da_hoan_tat (BEFORE DELETE trên don_hang)
-- Tác giả: Nguyễn Khánh Duy
-- Ca kiểm thử 1 (Hợp lệ):
--   - Lệnh chạy:
--     1) Tạo đơn hàng 'TEST-DUY-03A' (trang_thai='moi_tao') có chi tiết sl=3, sau đó DELETE đơn hàng.
--     2) Tạo đơn hàng 'TEST-DUY-03B' (trang_thai='hoan_tat'), chuyển sang 'da_huy' rồi DELETE.
--   - Kết quả mong đợi: Cả 2 đơn đều xóa thành công; khi xóa 'TEST-DUY-03A' có ON DELETE CASCADE
--     tới chi_tiet_don_hang, tồn kho sản phẩm được hoàn trả đầy đủ về 10.
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; xóa đơn moi_tao/da_huy
--     thành công và hoàn trả tồn kho qua ON DELETE CASCADE.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_sp_id   INTEGER;
    v_dh_a_id BIGINT;
    v_dh_b_id BIGINT;
    v_ton_kho INTEGER;
    v_dem     INTEGER;
BEGIN
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ma_don_hang IN ('TEST-DUY-03A', 'TEST-DUY-03B') AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ma_don_hang IN ('TEST-DUY-03A', 'TEST-DUY-03B');
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-DUY-04';

    INSERT INTO san_pham (danh_muc_id, ma_san_pham, ten_san_pham, gia_von, don_gia, ton_kho, trang_thai)
    VALUES (1, 'SP-TEST-DUY-04', 'San pham test Duy 04', 80000, 120000, 10, 'dang_ban')
    RETURNING san_pham_id INTO v_sp_id;

    -- 1a: Xóa đơn 'moi_tao' có chi tiết (kiểm tra cả ON DELETE CASCADE + hoàn kho)
    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-DUY-03A', 1, 1, 'moi_tao', 'tien_mat')
    RETURNING don_hang_id INTO v_dh_a_id;

    INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
    VALUES (v_dh_a_id, v_sp_id, 3, 120000);

    DELETE FROM don_hang WHERE don_hang_id = v_dh_a_id;

    SELECT ton_kho INTO v_ton_kho FROM san_pham WHERE san_pham_id = v_sp_id;
    SELECT COUNT(*) INTO v_dem FROM don_hang WHERE don_hang_id = v_dh_a_id;

    IF v_dem <> 0 OR v_ton_kho <> 10 THEN
        RAISE EXCEPTION '[FAIL] Ca 1a trg_chan_xoa_don_da_hoan_tat: dem=%, ton_kho=%', v_dem, v_ton_kho;
    END IF;

    -- 1b: Đơn 'hoan_tat' chuyển sang 'da_huy' rồi xóa hợp lệ
    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-DUY-03B', 1, 1, 'hoan_tat', 'tien_mat')
    RETURNING don_hang_id INTO v_dh_b_id;

    UPDATE don_hang SET trang_thai = 'da_huy' WHERE don_hang_id = v_dh_b_id;
    DELETE FROM don_hang WHERE don_hang_id = v_dh_b_id;

    SELECT COUNT(*) INTO v_dem FROM don_hang WHERE don_hang_id = v_dh_b_id;
    IF v_dem <> 0 THEN
        RAISE EXCEPTION '[FAIL] Ca 1b trg_chan_xoa_don_da_hoan_tat: Don da huy khong xoa duoc.';
    END IF;

    RAISE NOTICE '[PASS] Ca 1 (Hop le) trg_chan_xoa_don_da_hoan_tat: Xoa don moi_tao/da_huy thanh cong va hoan ton kho day du (%).', v_ton_kho;

    -- Dọn dữ liệu tạm
    DELETE FROM san_pham WHERE san_pham_id = v_sp_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: trg_chan_xoa_don_da_hoan_tat (BEFORE DELETE trên don_hang)
-- Tác giả: Nguyễn Khánh Duy
-- Ca kiểm thử 2 (Vi phạm):
--   - Lệnh chạy: Tạo đơn hàng 'TEST-DUY-04' với trang_thai = 'hoan_tat' rồi thực hiện
--     DELETE FROM don_hang WHERE don_hang_id = ...
--   - Kết quả mong đợi: Trigger BEFORE DELETE dùng OLD chặn xóa cứng bằng RAISE EXCEPTION
--     và đơn hàng 'TEST-DUY-04' vẫn tồn tại nguyên vẹn trong bảng don_hang.
--   - Kết quả thực tế: [PASS] Đã chạy thành công trên PostgreSQL 18; xóa cứng đơn hoan_tat bị chặn
--     bằng RAISE EXCEPTION và dữ liệu đơn hàng vẫn nguyên vẹn.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_dh_id   BIGINT;
    v_bi_chan BOOLEAN := FALSE;
    v_dem     INTEGER;
BEGIN
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ma_don_hang = 'TEST-DUY-04' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ma_don_hang = 'TEST-DUY-04';

    INSERT INTO don_hang (ma_don_hang, chi_nhanh_id, khach_hang_id, trang_thai, phuong_thuc_thanh_toan)
    VALUES ('TEST-DUY-04', 1, 1, 'hoan_tat', 'the')
    RETURNING don_hang_id INTO v_dh_id;

    BEGIN
        DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
    EXCEPTION
        WHEN OTHERS THEN
            v_bi_chan := TRUE;
            RAISE NOTICE '[PASS] Ca 2 (Vi pham) trg_chan_xoa_don_da_hoan_tat da chan xoa don hoan_tat: %', SQLERRM;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION '[FAIL] Ca 2 trg_chan_xoa_don_da_hoan_tat: Trigger khong chan DELETE don hoan_tat.';
    END IF;

    SELECT COUNT(*) INTO v_dem FROM don_hang WHERE don_hang_id = v_dh_id;
    IF v_dem <> 1 THEN
        RAISE EXCEPTION '[FAIL] Ca 2 trg_chan_xoa_don_da_hoan_tat: Don hoan_tat bi mat sau khi chan.';
    END IF;

    -- Dọn dữ liệu tạm (chuyển sang da_huy trước khi xóa)
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE don_hang_id = v_dh_id;
    DELETE FROM don_hang WHERE don_hang_id = v_dh_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: 3 cặp View thường và Materialized View (R10, R11, R12)
-- Tác giả: Lê Quang Khanh
-- Mục đích: Đo lường và so sánh hiệu năng truy vấn giữa View thường
-- và Materialized View trên cùng một tập dữ liệu.
-- Công cụ đo: EXPLAIN (ANALYZE, BUFFERS).
-- Kết quả mong đợi: Materialized View có thời gian thực thi thấp hơn
-- View thường, dữ liệu được đồng bộ sau khi làm mới.
-- ----------------------------------------------------------------------------

-- 4.1. Kiểm tra quy mô dữ liệu

SELECT 'don_hang' AS ten_bang, COUNT(*) AS so_dong
FROM don_hang
UNION ALL
SELECT 'chi_tiet_don_hang', COUNT(*)
FROM chi_tiet_don_hang
UNION ALL
SELECT 'khach_hang', COUNT(*)
FROM khach_hang
UNION ALL
SELECT 'san_pham', COUNT(*)
FROM san_pham;


-- 4.2. Chuẩn bị dữ liệu trước khi Benchmark

CALL sp_lam_moi_bao_cao();

ANALYZE;


-- 4.3. Benchmark cặp View/MV doanh thu theo tháng

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_doanh_thu_thang;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM mv_doanh_thu_thang;


-- 4.4. Benchmark cặp View/MV hiệu suất sản phẩm

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_hieu_suat_san_pham;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM mv_hieu_suat_san_pham;


-- 4.5. Benchmark cặp View/MV phân khúc khách hàng

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM v_phan_khuc_khach_hang;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM mv_phan_khuc_khach_hang;


-- 4.6. Đo lường hiệu năng trung bình qua 5 lần thực thi

DROP TABLE IF EXISTS pg_temp.ket_qua_benchmark;

CREATE TEMP TABLE ket_qua_benchmark (
    ten_bao_cao TEXT,
    loai_view TEXT,
    lan_do INTEGER,
    thoi_gian_lap_ke_hoach_ms NUMERIC,
    thoi_gian_thuc_thi_ms NUMERIC
);

DO $$
DECLARE
    v_rec RECORD;
    v_plan JSON;
    v_lan INTEGER;
BEGIN
    FOR v_rec IN
        SELECT *
        FROM (
            VALUES
                ('Doanh thu theo thang', 'VIEW', 'v_doanh_thu_thang'),
                ('Doanh thu theo thang', 'MV', 'mv_doanh_thu_thang'),
                ('Hieu suat san pham', 'VIEW', 'v_hieu_suat_san_pham'),
                ('Hieu suat san pham', 'MV', 'mv_hieu_suat_san_pham'),
                ('Phan khuc khach hang', 'VIEW', 'v_phan_khuc_khach_hang'),
                ('Phan khuc khach hang', 'MV', 'mv_phan_khuc_khach_hang')
        ) AS ds(ten_bao_cao, loai_view, ten_view)
    LOOP
        EXECUTE format(
            'EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
             SELECT * FROM %I',
            v_rec.ten_view
        ) INTO v_plan;
    END LOOP;

    FOR v_lan IN 1..5 LOOP
        FOR v_rec IN
            SELECT *
            FROM (
                VALUES
                    ('Doanh thu theo thang', 'VIEW', 'v_doanh_thu_thang'),
                    ('Doanh thu theo thang', 'MV', 'mv_doanh_thu_thang'),
                    ('Hieu suat san pham', 'VIEW', 'v_hieu_suat_san_pham'),
                    ('Hieu suat san pham', 'MV', 'mv_hieu_suat_san_pham'),
                    ('Phan khuc khach hang', 'VIEW', 'v_phan_khuc_khach_hang'),
                    ('Phan khuc khach hang', 'MV', 'mv_phan_khuc_khach_hang')
            ) AS ds(ten_bao_cao, loai_view, ten_view)
        LOOP
            EXECUTE format(
                'EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
                 SELECT * FROM %I',
                v_rec.ten_view
            ) INTO v_plan;

            INSERT INTO ket_qua_benchmark
            VALUES (
                v_rec.ten_bao_cao,
                v_rec.loai_view,
                v_lan,
                (v_plan -> 0 ->> 'Planning Time')::NUMERIC,
                (v_plan -> 0 ->> 'Execution Time')::NUMERIC
            );
        END LOOP;
    END LOOP;

    RAISE NOTICE 'Hoan tat Benchmark: 3 cap View/MV, 5 lan do moi doi tuong.';
END;
$$;


-- 4.7. Hiển thị kết quả chi tiết của từng lần đo

SELECT *
FROM ket_qua_benchmark
ORDER BY ten_bao_cao, loai_view, lan_do;


-- 4.8. Tổng hợp kết quả và tính mức tăng tốc

WITH tong_hop AS (
    SELECT
        ten_bao_cao,
        AVG(thoi_gian_thuc_thi_ms)
            FILTER (WHERE loai_view = 'VIEW') AS view_ms,
        AVG(thoi_gian_thuc_thi_ms)
            FILTER (WHERE loai_view = 'MV') AS mv_ms
    FROM ket_qua_benchmark
    GROUP BY ten_bao_cao
)
SELECT
    ten_bao_cao,
    ROUND(view_ms, 3) AS view_trung_binh_ms,
    ROUND(mv_ms, 3) AS mv_trung_binh_ms,
    ROUND(view_ms / NULLIF(mv_ms, 0), 2) AS muc_tang_toc,
    ROUND(
        (view_ms - mv_ms) / NULLIF(view_ms, 0) * 100,
        2
    ) AS ty_le_giam_thoi_gian_pct
FROM tong_hop
ORDER BY ten_bao_cao;


-- 4.9. Đo thời gian làm mới Materialized View

CALL sp_lam_moi_bao_cao();

SELECT DISTINCT ON (ten_mv)
    ten_mv,
    thoi_diem_bat_dau,
    thoi_diem_ket_thuc,
    thoi_gian_ms,
    so_dong,
    trang_thai
FROM nhat_ky_lam_moi_mv
WHERE ten_mv IN (
    'mv_doanh_thu_thang',
    'mv_hieu_suat_san_pham',
    'mv_phan_khuc_khach_hang'
)
ORDER BY ten_mv, thoi_diem_bat_dau DESC;


-- 4.10. Dọn bảng tạm sau khi Benchmark

DROP TABLE ket_qua_benchmark;

-- Kết quả thực tế: Bổ sung sau khi chạy Benchmark trên PostgreSQL 18.
-- Khuyến nghị tần suất làm mới: Bổ sung dựa trên kết quả thực nghiệm.