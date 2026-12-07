-- ============================================================================
-- Tệp: 04_procedures.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Bảo, Huy
-- Mô tả: >= 3 PROCEDURE gọi bằng CALL, bao gồm:
--   - Tham số IN, INOUT/OUT, ít nhất 1 tham số có giá trị mặc định.
--   - Biến cục bộ, IF/LOOP, xử lý lỗi bằng RAISE EXCEPTION và khối EXCEPTION.
--   - Thủ tục làm mới MV dùng REFRESH MATERIALIZED VIEW CONCURRENTLY có ghi log.
-- Quy ước bắt buộc ngay trên mỗi lệnh CREATE PROCEDURE:
--   -- Tac gia: <Ho va ten>
--   -- Quy tac nghiep vu: R...
--   -- Mo ta: ...
-- Lưu ý PostgreSQL 18: REFRESH MATERIALIZED VIEW CONCURRENTLY không được chạy
-- bên trong transaction block hoặc khối BEGIN ... EXCEPTION.
-- ============================================================================

-- TODO (Bảo): Thủ tục 1 - sp_lam_moi_bao_cao (làm mới MV + ghi nhat_ky_lam_moi_mv)

-- ============================================================================
-- Thủ tục 2 (Huy): sp_tao_don_hang
-- Phối hợp Trigger (src/06_triggers.sql):
--   - Trigger 1 (trg_kiem_tra_chi_tiet_don - Tấn, BEFORE INSERT): kiểm tra hợp
--     lệ dòng chi tiết và khóa dòng sản phẩm (R5), KHÔNG trừ tồn kho.
--   - Trigger 2 (trg_cap_nhat_tong_tien_don - Duy, AFTER INSERT): TỰ ĐỘNG trừ
--     san_pham.ton_kho và tính lại tam_tinh, chiet_khau, tong_tien trên don_hang (R7).
--   -> Do đó sp_tao_don_hang chỉ khóa & kiểm tra trước tồn kho (hỗ trợ gộp sản
--      phẩm trùng trong JSONB), chèn don_hang + chi_tiet_don_hang, KHÔNG tự trừ
--      san_pham.ton_kho để tránh trừ kho hai lần.
-- Định dạng JSONB đầu vào p_danh_sach_mat_hang:
--   '[{"ma_san_pham": "SP001", "so_luong": 2}, {"ma_san_pham": "SP002", "so_luong": 1}]'
-- ============================================================================

-- Tac gia: Huy
-- Quy tac nghiep vu: R1, R2, R3, R4, R5, R6, R7
-- Mo ta: Thu tuc tao don hang moi tu ma khach hang, ma chi nhanh va danh sach mat hang JSONB; gop ma san pham trung, khoa dong san pham kiem tra ton kho (FOR UPDATE), chen chi tiet de trigger dong bo ton_kho va tong_tien, tra ve ma_don_hang va tong_tien qua tham so OUT.
CREATE OR REPLACE PROCEDURE sp_tao_don_hang(
    IN  p_ma_khach_hang           VARCHAR(30),
    IN  p_ma_chi_nhanh            VARCHAR(20),
    IN  p_danh_sach_mat_hang      JSONB,
    OUT p_ma_don_hang             VARCHAR(30),
    OUT p_tong_tien               NUMERIC(16, 2),
    IN  p_phuong_thuc_thanh_toan  VARCHAR(30) DEFAULT 'tien_mat',
    IN  p_trang_thai              VARCHAR(20) DEFAULT 'moi_tao',
    IN  p_ghi_chu                 TEXT        DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_khach_hang_id    INTEGER;
    v_trang_thai_kh    VARCHAR(20);
    v_chi_nhanh_id     INTEGER;
    v_trang_thai_cn    VARCHAR(20);
    v_don_hang_id      BIGINT;
    v_ma_don_hang      VARCHAR(30);

    v_item             JSONB;
    v_ma_sp            VARCHAR(30);
    v_sp_id            INTEGER;
    v_so_luong_text    TEXT;
    v_so_luong         INTEGER;
    v_pos              INTEGER;

    v_arr_sp_id        INTEGER[] := ARRAY[]::INTEGER[];
    v_arr_sl           INTEGER[] := ARRAY[]::INTEGER[];
    v_arr_sp_locked_id INTEGER[] := ARRAY[]::INTEGER[];
    v_arr_sl_locked    INTEGER[] := ARRAY[]::INTEGER[];
    v_arr_gia          NUMERIC(14, 2)[] := ARRAY[]::NUMERIC(14, 2)[];

    v_sp_rec           RECORD;
    v_idx              INTEGER;
BEGIN
    -- 1. Kiểm tra tính hợp lệ của các tham số đầu vào
    IF p_ma_khach_hang IS NULL OR BTRIM(p_ma_khach_hang) = '' THEN
        RAISE EXCEPTION 'Ma khach hang khong duoc de trong.';
    END IF;

    IF p_ma_chi_nhanh IS NULL OR BTRIM(p_ma_chi_nhanh) = '' THEN
        RAISE EXCEPTION 'Ma chi nhanh khong duoc de trong.';
    END IF;

    IF p_danh_sach_mat_hang IS NULL
       OR jsonb_typeof(p_danh_sach_mat_hang) <> 'array'
       OR jsonb_array_length(p_danh_sach_mat_hang) = 0 THEN
        RAISE EXCEPTION 'Danh sach mat hang phai la mang JSONB khong rong.';
    END IF;

    IF p_phuong_thuc_thanh_toan IS NULL
       OR p_phuong_thuc_thanh_toan NOT IN ('tien_mat', 'chuyen_khoan', 'the', 'vi_dien_tu') THEN
        RAISE EXCEPTION 'Phuong thuc thanh toan "%" khong hop le.', COALESCE(p_phuong_thuc_thanh_toan, 'NULL');
    END IF;

    IF p_trang_thai IS NULL
       OR p_trang_thai NOT IN ('moi_tao', 'dang_xu_ly', 'hoan_tat') THEN
        RAISE EXCEPTION 'Trang thai khoi tao don hang "%" khong hop le (chi chap nhan moi_tao, dang_xu_ly, hoan_tat).',
            COALESCE(p_trang_thai, 'NULL');
    END IF;

    -- 2. Kiểm tra khách hàng tồn tại và đang hoạt động (R3)
    SELECT kh.khach_hang_id, kh.trang_thai
    INTO v_khach_hang_id, v_trang_thai_kh
    FROM khach_hang kh
    WHERE kh.ma_khach_hang = BTRIM(p_ma_khach_hang);

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ma khach hang "%" khong ton tai.', p_ma_khach_hang;
    END IF;

    IF v_trang_thai_kh <> 'hoat_dong' THEN
        RAISE EXCEPTION 'Khach hang "%" hien khong o trang thai hoat_dong (trang_thai=%).',
            p_ma_khach_hang, v_trang_thai_kh;
    END IF;

    -- 3. Kiểm tra chi nhánh tồn tại và đang hoạt động
    SELECT cn.chi_nhanh_id, cn.trang_thai
    INTO v_chi_nhanh_id, v_trang_thai_cn
    FROM chi_nhanh cn
    WHERE cn.ma_chi_nhanh = BTRIM(p_ma_chi_nhanh);

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ma chi nhanh "%" khong ton tai.', p_ma_chi_nhanh;
    END IF;

    IF v_trang_thai_cn <> 'dang_hoat_dong' THEN
        RAISE EXCEPTION 'Chi nhanh "%" hien khong o trang thai dang_hoat_dong (trang_thai=%).',
            p_ma_chi_nhanh, v_trang_thai_cn;
    END IF;

    -- 4. Duyệt danh sách mặt hàng JSONB: kiểm tra từng phần tử và gộp sản phẩm trùng mã (R1)
    FOR v_item IN
        SELECT value
        FROM jsonb_array_elements(p_danh_sach_mat_hang)
    LOOP
        IF jsonb_typeof(v_item) <> 'object' THEN
            RAISE EXCEPTION 'Moi phan tu trong danh sach mat hang phai la doi tuong JSONB.';
        END IF;

        v_ma_sp := BTRIM(COALESCE(v_item->>'ma_san_pham', ''));
        IF v_ma_sp = '' THEN
            RAISE EXCEPTION 'Thieu hoac rong truong ma_san_pham trong danh sach mat hang.';
        END IF;

        v_so_luong_text := BTRIM(COALESCE(v_item->>'so_luong', ''));
        IF jsonb_typeof(v_item->'so_luong') <> 'number' OR v_so_luong_text !~ '^-?\d+$' THEN
            RAISE EXCEPTION 'So luong cua san pham "%" phai la so nguyen hop le.', v_ma_sp;
        END IF;

        v_so_luong := v_so_luong_text::INTEGER;
        IF v_so_luong <= 0 THEN
            RAISE EXCEPTION 'So luong dat cua san pham "%" phai lon hon 0 (gia tri nhan duoc: %).',
                v_ma_sp, v_so_luong;
        END IF;

        SELECT sp.san_pham_id
        INTO v_sp_id
        FROM san_pham sp
        WHERE sp.ma_san_pham = v_ma_sp;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Ma san pham "%" khong ton tai.', v_ma_sp;
        END IF;

        v_pos := array_position(v_arr_sp_id, v_sp_id);
        IF v_pos IS NULL THEN
            v_arr_sp_id := array_append(v_arr_sp_id, v_sp_id);
            v_arr_sl    := array_append(v_arr_sl, v_so_luong);
        ELSE
            v_arr_sl[v_pos] := v_arr_sl[v_pos] + v_so_luong;
        END IF;
    END LOOP;

    -- 5. Khóa các dòng sản phẩm theo thứ tự san_pham_id tăng dần (FOR UPDATE) để chống race condition
    PERFORM 1
    FROM san_pham sp
    WHERE sp.san_pham_id = ANY(v_arr_sp_id)
    ORDER BY sp.san_pham_id
    FOR UPDATE;

    -- 6. Kiểm tra trạng thái dang_ban và tồn kho sau khi đã gộp số lượng và khóa dòng (R2, R5)
    FOR v_sp_rec IN
        SELECT
            sp.san_pham_id,
            sp.ma_san_pham,
            sp.ten_san_pham,
            sp.don_gia,
            sp.ton_kho,
            sp.trang_thai,
            t.tong_sl
        FROM unnest(v_arr_sp_id, v_arr_sl) AS t(sp_id, tong_sl)
        JOIN san_pham sp ON sp.san_pham_id = t.sp_id
        ORDER BY sp.san_pham_id
    LOOP
        IF v_sp_rec.trang_thai <> 'dang_ban' THEN
            RAISE EXCEPTION 'San pham "%" (%) hien khong o trang thai dang_ban (trang_thai=%).',
                v_sp_rec.ten_san_pham, v_sp_rec.ma_san_pham, v_sp_rec.trang_thai;
        END IF;

        IF v_sp_rec.tong_sl > v_sp_rec.ton_kho THEN
            RAISE EXCEPTION 'San pham "%" (%) khong du ton kho: tong yeu cau %, ton hien tai %.',
                v_sp_rec.ten_san_pham, v_sp_rec.ma_san_pham, v_sp_rec.tong_sl, v_sp_rec.ton_kho;
        END IF;

        v_arr_sp_locked_id := array_append(v_arr_sp_locked_id, v_sp_rec.san_pham_id);
        v_arr_sl_locked    := array_append(v_arr_sl_locked, v_sp_rec.tong_sl);
        v_arr_gia          := array_append(v_arr_gia, v_sp_rec.don_gia);
    END LOOP;

    -- 7. Tạo đơn hàng và các dòng chi tiết (trigger R5 & R7 sẽ tự trừ tồn kho và tính tổng tiền)
    v_don_hang_id := nextval(pg_get_serial_sequence('don_hang', 'don_hang_id'));
    v_ma_don_hang := 'DH' || LPAD(v_don_hang_id::TEXT, 6, '0');

    INSERT INTO don_hang (
        don_hang_id,
        ma_don_hang,
        chi_nhanh_id,
        khach_hang_id,
        trang_thai,
        phuong_thuc_thanh_toan,
        tam_tinh,
        chiet_khau,
        tong_tien,
        ghi_chu
    ) VALUES (
        v_don_hang_id,
        v_ma_don_hang,
        v_chi_nhanh_id,
        v_khach_hang_id,
        p_trang_thai,
        p_phuong_thuc_thanh_toan,
        0,
        0,
        0,
        p_ghi_chu
    );

    FOR v_idx IN 1 .. array_length(v_arr_sp_locked_id, 1) LOOP
        INSERT INTO chi_tiet_don_hang (
            don_hang_id,
            san_pham_id,
            so_luong,
            don_gia_luc_ban
        ) VALUES (
            v_don_hang_id,
            v_arr_sp_locked_id[v_idx],
            v_arr_sl_locked[v_idx],
            v_arr_gia[v_idx]
        );
    END LOOP;

    -- 8. Đọc lại mã đơn hàng và tổng tiền đã được trigger trg_cap_nhat_tong_tien_don tính toán
    SELECT dh.ma_don_hang, dh.tong_tien
    INTO p_ma_don_hang, p_tong_tien
    FROM don_hang dh
    WHERE dh.don_hang_id = v_don_hang_id;

EXCEPTION
    WHEN raise_exception THEN
        -- Hoàn tác toàn bộ thay đổi trong khối BEGIN ... EXCEPTION và giữ nguyên lỗi nghiệp vụ rõ ràng
        RAISE;
    WHEN OTHERS THEN
        RAISE EXCEPTION 'Tao don hang that bai (SQLSTATE=%): %', SQLSTATE, SQLERRM;
END;
$$;

-- TODO (Bảo): Thủ tục 3 - sp_chot_bao_cao_ky (tham số mặc định, OUT)
