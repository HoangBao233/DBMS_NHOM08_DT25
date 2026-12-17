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

SET client_encoding = 'UTF8';

-- ============================================================================
-- Thủ tục 1 (Bảo): sp_lam_moi_bao_cao
-- Trọng tâm DT25 (R10, R11):
--   - Hỗ trợ làm mới 1 Materialized View chỉ định (ví dụ 'mv_doanh_thu_thang')
--     hoặc toàn bộ 3 Materialized View báo cáo khi p_ten_mv IS NULL / 'TAT_CA'.
--   - Hỗ trợ 3 chế độ theo R11: 'CONCURRENTLY' (mặc định), 'THUONG', 'KHOI_TAO'.
--   - Kiểm tra tồn tại MV, trạng thái đã nạp dữ liệu (relispopulated) và chỉ mục
--     duy nhất hợp lệ (UNIQUE INDEX không chứa WHERE) trước khi chạy CONCURRENTLY.
--   - Ghi đầy đủ nhật ký vào bảng nhat_ky_lam_moi_mv (thời điểm bắt đầu, kết thúc,
--     thời gian thực thi ms, số dòng, trạng thái 'thanh_cong', thông báo).
-- ============================================================================

-- Tac gia: Hoàng Bảo
-- Quy tac nghiep vu: R10, R11
-- Mo ta: Thu tuc lam moi 1 hoac toan bo Materialized View bao cao theo che do CONCURRENTLY/THUONG/KHOI_TAO, kiem tra UNIQUE INDEX truoc khi lam moi va ghi nhan nhat ky vao nhat_ky_lam_moi_mv.
CREATE OR REPLACE PROCEDURE sp_lam_moi_bao_cao(
    IN    p_ten_mv          VARCHAR(100) DEFAULT NULL,
    IN    p_che_do_lam_moi  VARCHAR(30)  DEFAULT 'CONCURRENTLY',
    INOUT p_so_mv_lam_moi   INTEGER      DEFAULT 0,
    INOUT p_thong_bao       TEXT         DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_che_do_chuan  VARCHAR(30) := UPPER(BTRIM(COALESCE(p_che_do_lam_moi, '')));
    v_ten_mv_nhap   VARCHAR(100) := LOWER(BTRIM(COALESCE(p_ten_mv, '')));
    v_ds_mv         TEXT[];
    v_mv            TEXT;
    v_ton_tai_mv    BOOLEAN;
    v_da_nap_dl     BOOLEAN;
    v_co_ux         BOOLEAN;
    v_log_id        BIGINT;
    v_bat_dau       TIMESTAMPTZ;
    v_ket_thuc      TIMESTAMPTZ;
    v_thoi_gian_ms  NUMERIC(12, 3);
    v_so_dong       BIGINT;
    v_chi_tiet_kq   TEXT := '';
BEGIN
    -- 1. Kiểm tra chế độ làm mới hợp lệ theo R11
    IF v_che_do_chuan NOT IN ('CONCURRENTLY', 'THUONG', 'KHOI_TAO') THEN
        RAISE EXCEPTION 'Che do lam moi "%" khong hop le (chi chap nhan: CONCURRENTLY, THUONG, KHOI_TAO).',
            COALESCE(p_che_do_lam_moi, 'NULL');
    END IF;

    -- 2. Xác định danh sách Materialized View cần làm mới
    IF p_ten_mv IS NULL OR v_ten_mv_nhap IN ('', 'all', 'tat_ca') THEN
        v_ds_mv := ARRAY[
            'mv_doanh_thu_thang',
            'mv_hieu_suat_san_pham',
            'mv_phan_khuc_khach_hang'
        ];
    ELSE
        v_ds_mv := ARRAY[v_ten_mv_nhap];
    END IF;

    -- 3. Kiểm tra trước toàn bộ MV và điều kiện chạy CONCURRENTLY (tránh hỏng giữa chừng)
    FOREACH v_mv IN ARRAY v_ds_mv LOOP
        SELECT
            EXISTS (
                SELECT 1
                FROM pg_matviews m
                WHERE m.schemaname = 'public'
                  AND m.matviewname = v_mv
            ),
            COALESCE(
                (
                    SELECT c.relispopulated
                    FROM pg_class c
                    JOIN pg_namespace n ON n.oid = c.relnamespace
                    WHERE n.nspname = 'public'
                      AND c.relname = v_mv
                      AND c.relkind = 'm'
                ),
                FALSE
            )
        INTO v_ton_tai_mv, v_da_nap_dl;

        IF NOT v_ton_tai_mv THEN
            RAISE EXCEPTION 'Materialized View "%" khong ton tai trong schema public.', v_mv;
        END IF;

        IF v_che_do_chuan = 'CONCURRENTLY' THEN
            IF NOT v_da_nap_dl THEN
                RAISE EXCEPTION 'Materialized View "%" chua duoc nap du lieu (WITH NO DATA), khong the REFRESH CONCURRENTLY; hay chay che do KHOI_TAO truoc.',
                    v_mv;
            END IF;

            SELECT EXISTS (
                SELECT 1
                FROM pg_index idx
                JOIN pg_class tc ON tc.oid = idx.indrelid
                JOIN pg_namespace n ON n.oid = tc.relnamespace
                WHERE n.nspname = 'public'
                  AND tc.relname = v_mv
                  AND tc.relkind = 'm'
                  AND idx.indisunique = TRUE
                  AND idx.indpred IS NULL
            ) INTO v_co_ux;

            IF NOT v_co_ux THEN
                RAISE EXCEPTION 'Materialized View "%" chua co UNIQUE INDEX hop le (khong chua WHERE), khong the chay REFRESH MATERIALIZED VIEW CONCURRENTLY.',
                    v_mv;
            END IF;
        END IF;
    END LOOP;

    -- 4. Thực hiện làm mới từng MV trong danh sách và ghi nhận vào nhat_ky_lam_moi_mv
    p_so_mv_lam_moi := 0;

    FOREACH v_mv IN ARRAY v_ds_mv LOOP
        v_bat_dau := clock_timestamp();

        INSERT INTO nhat_ky_lam_moi_mv (
            ten_mv,
            che_do_lam_moi,
            thoi_diem_bat_dau,
            trang_thai,
            nguoi_thuc_hien,
            thong_bao
        ) VALUES (
            v_mv,
            v_che_do_chuan,
            v_bat_dau,
            'dang_chay',
            CURRENT_USER,
            'Bat dau lam moi Materialized View bang che do ' || v_che_do_chuan
        )
        RETURNING nhat_ky_id INTO v_log_id;

        IF v_che_do_chuan = 'CONCURRENTLY' THEN
            EXECUTE format('REFRESH MATERIALIZED VIEW CONCURRENTLY public.%I', v_mv);
        ELSE
            EXECUTE format('REFRESH MATERIALIZED VIEW public.%I', v_mv);
        END IF;

        EXECUTE format('SELECT COUNT(*) FROM public.%I', v_mv) INTO v_so_dong;

        v_ket_thuc := GREATEST(v_bat_dau, clock_timestamp());
        v_thoi_gian_ms := ROUND((EXTRACT(EPOCH FROM (v_ket_thuc - v_bat_dau)) * 1000.0)::NUMERIC, 3);

        UPDATE nhat_ky_lam_moi_mv
        SET
            thoi_diem_ket_thuc = v_ket_thuc,
            thoi_gian_ms       = v_thoi_gian_ms,
            so_dong            = v_so_dong,
            trang_thai         = 'thanh_cong',
            thong_bao          = format('Lam moi %s thanh cong: %s dong trong %s ms',
                                        v_mv, v_so_dong, v_thoi_gian_ms)
        WHERE nhat_ky_id = v_log_id;

        p_so_mv_lam_moi := p_so_mv_lam_moi + 1;
        IF v_chi_tiet_kq <> '' THEN
            v_chi_tiet_kq := v_chi_tiet_kq || '; ';
        END IF;
        v_chi_tiet_kq := v_chi_tiet_kq || format('%s (%s dong, %s ms)', v_mv, v_so_dong, v_thoi_gian_ms);
    END LOOP;

    p_thong_bao := format('Hoan tat lam moi %s Materialized View [%s]: %s',
                          p_so_mv_lam_moi, v_che_do_chuan, v_chi_tiet_kq);

    RAISE NOTICE '%', p_thong_bao;
END;
$$;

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

-- ============================================================================
-- Thủ tục 3 (Bảo): sp_chot_bao_cao_ky
-- Mục đích (CLO2):
--   - Chốt và đối soát số liệu doanh thu, lợi nhuận gộp ước tính theo kỳ
--     [p_tu_ngay, p_den_ngay] cho 1 chi nhánh hoặc toàn hệ thống.
--   - Kiểm tra tính toàn vẹn dữ liệu đơn hoàn tất (tong_tien khớp tam_tinh - chiet_khau).
--   - Có tham số IN mặc định, tham số OUT và INOUT, biến cục bộ, IF/LOOP,
--     xử lý lỗi bằng RAISE EXCEPTION và khối EXCEPTION.
-- ============================================================================

-- Tac gia: Hoàng Bảo
-- Quy tac nghiep vu: R4, R6, R7, R10
-- Mo ta: Thu tuc chot va doi soat bao cao doanh thu theo ky [p_tu_ngay, p_den_ngay] cho mot chi nhanh hoac toan he thong; kiem tra tinh toan ven don hoan tat, duyet tung chi nhanh bang LOOP de tinh tong so don, doanh thu, loi nhuan gop va chi nhanh dan dau.
CREATE OR REPLACE PROCEDURE sp_chot_bao_cao_ky(
    OUT   p_so_don_hoan_tat     BIGINT,
    OUT   p_tong_doanh_thu      NUMERIC(18, 2),
    OUT   p_tong_loi_nhuan_gop  NUMERIC(18, 2),
    IN    p_tu_ngay             DATE           DEFAULT DATE '2025-01-01',
    IN    p_den_ngay            DATE           DEFAULT CURRENT_DATE,
    IN    p_ma_chi_nhanh        VARCHAR(20)    DEFAULT NULL,
    INOUT p_chi_nhanh_dan_dau   VARCHAR(150)   DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ma_cn_chuan   VARCHAR(20) := NULLIF(UPPER(BTRIM(COALESCE(p_ma_chi_nhanh, ''))), '');
    v_chi_nhanh_id  INTEGER     := NULL;
    v_so_don_lech   BIGINT      := 0;
    v_dt_cao_nhat   NUMERIC(18, 2) := -1;
    v_rec           RECORD;
BEGIN
    -- 1. Kiểm tra khoảng ngày hợp lệ
    IF p_tu_ngay IS NULL OR p_den_ngay IS NULL OR p_tu_ngay > p_den_ngay THEN
        RAISE EXCEPTION 'Khoang ngay chot bao cao khong hop le: p_tu_ngay (%) phai nho hon hoac bang p_den_ngay (%).',
            p_tu_ngay, p_den_ngay;
    END IF;

    -- 2. Nếu lọc theo chi nhánh thì kiểm tra tồn tại
    IF v_ma_cn_chuan IS NOT NULL THEN
        SELECT cn.chi_nhanh_id
        INTO v_chi_nhanh_id
        FROM chi_nhanh cn
        WHERE cn.ma_chi_nhanh = v_ma_cn_chuan;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Ma chi nhanh "%" khong ton tai trong he thong.', p_ma_chi_nhanh;
        END IF;
    END IF;

    -- 3. Kiểm tra tính toàn vẹn dữ liệu đơn hoàn tất trong kỳ (R4, R7)
    SELECT COUNT(*)
    INTO v_so_don_lech
    FROM don_hang dh
    WHERE dh.trang_thai = 'hoan_tat'
      AND (v_chi_nhanh_id IS NULL OR dh.chi_nhanh_id = v_chi_nhanh_id)
      AND dh.ngay_dat >= p_tu_ngay::TIMESTAMPTZ
      AND dh.ngay_dat <  (p_den_ngay + 1)::TIMESTAMPTZ
      AND dh.tong_tien <> GREATEST(0, dh.tam_tinh - dh.chiet_khau);

    IF v_so_don_lech > 0 THEN
        RAISE EXCEPTION 'Phat hien % don hang hoan tat bi lech tong_tien so voi (tam_tinh - chiet_khau) trong ky [%, %].',
            v_so_don_lech, p_tu_ngay, p_den_ngay;
    END IF;

    -- 4. Khởi tạo giá trị tổng hợp và duyệt từng chi nhánh trong phạm vi báo cáo
    p_so_don_hoan_tat    := 0;
    p_tong_doanh_thu     := 0;
    p_tong_loi_nhuan_gop := 0;
    p_chi_nhanh_dan_dau  := 'Chua co don hoan tat';

    FOR v_rec IN
        WITH gia_von_theo_don AS (
            SELECT
                ct.don_hang_id,
                COALESCE(SUM(ct.so_luong * sp.gia_von), 0)::NUMERIC(18, 2) AS gia_von_don
            FROM chi_tiet_don_hang ct
            JOIN san_pham sp ON sp.san_pham_id = ct.san_pham_id
            GROUP BY ct.don_hang_id
        )
        SELECT
            cn.ma_chi_nhanh,
            cn.ten_chi_nhanh,
            COUNT(dh.don_hang_id)::BIGINT AS so_don,
            COALESCE(SUM(dh.tong_tien), 0)::NUMERIC(18, 2) AS doanh_thu,
            (COALESCE(SUM(dh.tong_tien), 0) - COALESCE(SUM(gv.gia_von_don), 0))::NUMERIC(18, 2) AS loi_nhuan_gop
        FROM chi_nhanh cn
        LEFT JOIN don_hang dh
            ON dh.chi_nhanh_id = cn.chi_nhanh_id
           AND dh.trang_thai = 'hoan_tat'
           AND dh.ngay_dat >= p_tu_ngay::TIMESTAMPTZ
           AND dh.ngay_dat <  (p_den_ngay + 1)::TIMESTAMPTZ
        LEFT JOIN gia_von_theo_don gv
            ON gv.don_hang_id = dh.don_hang_id
        WHERE (v_chi_nhanh_id IS NULL OR cn.chi_nhanh_id = v_chi_nhanh_id)
        GROUP BY cn.chi_nhanh_id, cn.ma_chi_nhanh, cn.ten_chi_nhanh
        ORDER BY doanh_thu DESC, cn.ma_chi_nhanh ASC
    LOOP
        p_so_don_hoan_tat    := p_so_don_hoan_tat + v_rec.so_don;
        p_tong_doanh_thu     := p_tong_doanh_thu + v_rec.doanh_thu;
        p_tong_loi_nhuan_gop := p_tong_loi_nhuan_gop + v_rec.loi_nhuan_gop;

        IF v_rec.so_don > 0 AND v_rec.doanh_thu > v_dt_cao_nhat THEN
            v_dt_cao_nhat       := v_rec.doanh_thu;
            p_chi_nhanh_dan_dau := v_rec.ma_chi_nhanh || ' - ' || v_rec.ten_chi_nhanh;
        END IF;
    END LOOP;

    RAISE NOTICE 'Chot bao cao ky [% -> %]: % don, doanh thu=%, loi nhuan gop=%, dan dau=%',
        p_tu_ngay, p_den_ngay, p_so_don_hoan_tat, p_tong_doanh_thu, p_tong_loi_nhuan_gop, p_chi_nhanh_dan_dau;

EXCEPTION
    WHEN raise_exception THEN
        RAISE;
    WHEN OTHERS THEN
        RAISE EXCEPTION 'Chot bao cao ky that bai (SQLSTATE=%): %', SQLSTATE, SQLERRM;
END;
$$;
