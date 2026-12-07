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

-- TODO: Ghép các ca kiểm thử theo thứ tự:
-- 1. Kiểm thử Thủ tục (Bảo: chưa ghép; Huy: đã bổ sung bên dưới)
-- 2. Kiểm thử Hàm (Trường, Tài, Khanh)
-- 3. Kiểm thử Trigger (Tấn, Duy)

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_tao_don_hang (PROCEDURE)
-- Tác giả: Huy
-- Ca kiểm thử 1 (Hợp lệ - Nhiều mặt hàng, có mã sản phẩm lặp lại trong JSONB):
--   - Mục đích: Xác minh sp_tao_don_hang gộp đúng sản phẩm trùng mã, khóa & kiểm tra
--     tồn kho, tạo đơn hàng, trừ tồn kho đúng 1 lần qua trigger R7 và trả về
--     p_ma_don_hang, p_tong_tien chính xác.
--   - Lệnh chạy: Gọi CALL sp_tao_don_hang(...) với khách hàng hạng 'vang' (CK 5%),
--     chi nhánh 'CN01', danh sách gồm SP-TEST-HUY-01 (sl=2), SP-TEST-HUY-02 (sl=1),
--     và SP-TEST-HUY-01 lặp lại (sl=3) -> gộp thành 5.
--   - Kết quả mong đợi:
--     + Số dòng don_hang tăng +1; chi_tiet_don_hang của đơn mới có đúng 2 dòng.
--     + Tồn kho SP-TEST-HUY-01 giảm từ 20 -> 15 (không trừ 2 lần); SP-TEST-HUY-02: 10 -> 9.
--     + tam_tinh = 700.000, chiet_khau = 35.000, tong_tien = 665.000 (khớp p_tong_tien).
--   - Kết quả thực tế: [PASS] Đã chạy trên PostgreSQL 18.6 (CSDL dt25_test_huy): ghi nhận
--     thông báo [PASS] tạo đơn hàng hợp lệ, gộp mã sản phẩm trùng, trừ tồn kho đúng
--     1 lần (20 -> 15; 10 -> 9) và trả về tong_tien = 665.000.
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

    -- Dọn dữ liệu tạm (xóa đơn 'moi_tao' hoàn lại tồn kho)
    DELETE FROM don_hang WHERE ma_don_hang = v_ma_dh_out;
    DELETE FROM san_pham WHERE san_pham_id IN (v_sp1_id, v_sp2_id);
    DELETE FROM khach_hang WHERE khach_hang_id = v_kh_id;
END;
$$;

-- ----------------------------------------------------------------------------
-- Đối tượng: sp_tao_don_hang (PROCEDURE)
-- Tác giả: Huy
-- Ca kiểm thử 2 (Vi phạm - Mã sản phẩm không tồn tại & thiếu tồn kho sau khi gộp):
--   - Mục đích: Xác minh thủ tục từ chối thao tác bằng RAISE EXCEPTION và không để
--     lại đơn hàng dở dang hay trừ nhầm tồn kho của mặt hàng hợp lệ đứng trước.
--   - Lệnh chạy:
--     (2a) Gọi CALL sp_tao_don_hang với SP-TEST-HUY-03 (sl=2) kèm mã 'SP-KHONG-TON-TAI'.
--     (2b) Gọi CALL sp_tao_don_hang với SP-TEST-HUY-03 xuất hiện 2 lần (sl=2 + sl=3 = 5 > tồn 4).
--   - Kết quả mong đợi: Cả 2a và 2b đều bị chặn bằng RAISE EXCEPTION; số dòng
--     don_hang, chi_tiet_don_hang và ton_kho (4) của SP-TEST-HUY-03 không đổi.
--   - Kết quả thực tế: [PASS] Đã chạy trên PostgreSQL 18.6 (CSDL dt25_test_huy): ghi nhận
--     thông báo [PASS] cho cả 2a (chặn mã sản phẩm không tồn tại) và 2b (chặn thiếu
--     tồn kho sau khi gộp số lượng); đơn hàng, chi tiết và tồn kho giữ nguyên.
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

    -- 2a: Mã sản phẩm không tồn tại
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

    -- 2b: Thiếu tồn kho do cộng dồn cùng mã sản phẩm (2 + 3 = 5 > 4)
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

-- ----------------------------------------------------------------------------
-- Đối tượng: v_phan_khuc_khach_hang, mv_phan_khuc_khach_hang, ux_phan_khuc_khach_hang
-- Tác giả: Huy
-- Ca kiểm thử 1 (Hợp lệ - Kiểm tra cấu trúc, tính duy nhất và khớp dữ liệu View vs MV):
--   - Mục đích: Xác minh View thường và Materialized View có cùng cấu trúc cột,
--     ux_phan_khuc_khach_hang là UNIQUE INDEX hợp lệ (không chứa WHERE),
--     khach_hang_id là duy nhất trên mv_phan_khuc_khach_hang và dữ liệu khớp với View.
--   - Lệnh chạy: Truy vấn pg_attribute, pg_index, kiểm tra COUNT(DISTINCT khach_hang_id)
--     và đối chiếu EXCEPT hai chiều giữa v_phan_khuc_khach_hang và mv_phan_khuc_khach_hang.
--   - Kết quả mong đợi: Số cột khác biệt = 0, ux_phan_khuc_khach_hang hợp lệ,
--     COUNT(*) = COUNT(DISTINCT khach_hang_id) = COUNT(*) FROM khach_hang,
--     và sai khác dữ liệu hai chiều = 0 dòng.
--   - Kết quả thực tế: [PASS] Đã chạy trên PostgreSQL 18.6 (CSDL dt25_test_huy): ghi nhận
--     thông báo [PASS] khớp cấu trúc cột, ux_phan_khuc_khach_hang hợp lệ,
--     khach_hang_id duy nhất trên MV và dữ liệu khớp 100% giữa View và MV.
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
--   - Mục đích: Xác minh View thường cập nhật tức thì khi phát sinh đơn hoàn tất mới,
--     MV giữ dữ liệu cũ (staleness) cho tới khi chạy REFRESH MATERIALIZED VIEW
--     CONCURRENTLY mv_phan_khuc_khach_hang, sau đó cả hai khớp trở lại.
--   - Lệnh chạy: Chèn khách hàng & đơn 'hoan_tat' tạm -> kiểm tra độ lệch giữa View và MV
--     -> chạy REFRESH MATERIALIZED VIEW CONCURRENTLY ở mức top-level -> đối chiếu khớp
--     -> dọn dữ liệu tạm -> REFRESH lại để đưa CSDL về trạng thái sạch.
--   - Kết quả mong đợi: Trước REFRESH, View thấy KH mới có so_don_hoan_tat=1 còn MV chưa có;
--     sau REFRESH CONCURRENTLY, MV và View khớp nhau hoàn toàn.
--   - Kết quả thực tế: [PASS] Đã chạy trên PostgreSQL 18.6 (CSDL dt25_test_huy): ghi nhận
--     thông báo [PASS] cả trước REFRESH (View cập nhật tức thì, MV chưa có dữ liệu mới)
--     và sau REFRESH MATERIALIZED VIEW CONCURRENTLY (MV đồng bộ khớp 100% với View).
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

-- Lệnh REFRESH CONCURRENTLY phải chạy ở mức top-level (ngoài DO / transaction block)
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

    -- Dọn dữ liệu tạm (tuân thủ R8: chuyển đơn hoan_tat sang da_huy trước khi DELETE)
    UPDATE don_hang SET trang_thai = 'da_huy' WHERE ghi_chu = 'TEST-HUY-MV-02' AND trang_thai = 'hoan_tat';
    DELETE FROM don_hang WHERE ghi_chu = 'TEST-HUY-MV-02';
    DELETE FROM san_pham WHERE ma_san_pham = 'SP-TEST-HUY-MV';
    DELETE FROM khach_hang WHERE ma_khach_hang = 'KH-TEST-HUY-MV';
END;
$$;

REFRESH MATERIALIZED VIEW CONCURRENTLY mv_phan_khuc_khach_hang;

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

-- TODO (Duy - Bước 4): Sau khi các thành viên hoàn tất 03, 04, 05, tổng hợp toàn bộ ca kiểm thử vào tệp này và chạy tuần tự 01 -> 07 trên CSDL trống.
-- 4. Benchmark View thường vs Materialized View (Khanh)
