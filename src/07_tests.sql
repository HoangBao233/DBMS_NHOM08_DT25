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
-- 1. Kiểm thử Thủ tục (Bảo, Huy)
-- 2. Kiểm thử Hàm (Trường, Tài, Khanh)
-- 3. Kiểm thử Trigger (Tấn, Duy)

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

-- TODO (Duy): Bổ sung ca kiểm thử cho trg_cap_nhat_tong_tien_don và trg_chan_xoa_don_da_hoan_tat.
-- 4. Benchmark View thường vs Materialized View (Khanh)
