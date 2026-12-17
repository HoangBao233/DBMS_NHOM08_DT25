-- ============================================================================
-- Tệp: 06_triggers.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách: Tấn, Duy
-- Mô tả: >= 3 trigger bao phủ đủ INSERT, UPDATE, DELETE và cả BEFORE, AFTER.
--        Ít nhất 1 trigger dùng OLD/NEW để chặn vi phạm quy tắc nghiệp vụ.
-- Quy ước bắt buộc ngay trên mỗi lệnh CREATE FUNCTION (hàm trigger) và CREATE TRIGGER:
--   -- Tac gia: <Ho va ten>
--   -- Quy tac nghiep vu: R...
--   -- Mo ta: ...
-- ============================================================================

SET client_encoding = 'UTF8';

-- ----------------------------------------------------------------------------
-- Trigger 1: trg_kiem_tra_chi_tiet_don (BEFORE INSERT OR UPDATE)
-- Lưu ý phối hợp: Trigger này CHỈ kiểm tra tính hợp lệ (R5), KHÔNG trừ
-- ton_kho và KHÔNG cập nhật tong_tien để tránh xung đột/trừ trùng với Trigger 2
-- (AFTER INSERT OR UPDATE OR DELETE) của Duy và thủ tục sp_tao_don_hang của Huy.
-- ----------------------------------------------------------------------------

-- Tac gia: Tấn
-- Quy tac nghiep vu: R5
-- Mo ta: Ham trigger kiem tra chi tiet don hang truoc khi INSERT/UPDATE: don hang chua huy, san pham dang ban, so_luong > 0, don_gia_luc_ban > 0 va khong vuot ton_kho (su dung NEW/OLD).
CREATE OR REPLACE FUNCTION fn_trg_kiem_tra_chi_tiet_don()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_trang_thai_don VARCHAR(20);
    v_ten_sp         VARCHAR(200);
    v_ton_kho        INTEGER;
    v_trang_thai_sp  VARCHAR(20);
    v_so_luong_tang  INTEGER;
BEGIN
    -- 1. Kiểm tra đơn hàng tồn tại và chưa ở trạng thái 'da_huy'
    SELECT trang_thai
    INTO v_trang_thai_don
    FROM don_hang
    WHERE don_hang_id = NEW.don_hang_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Don hang id=% khong ton tai.', NEW.don_hang_id;
    END IF;

    IF v_trang_thai_don = 'da_huy' THEN
        RAISE EXCEPTION 'Khong the them hoac cap nhat chi tiet cho don hang id=% da o trang thai da_huy.', NEW.don_hang_id;
    END IF;

    -- 2. Kiểm tra số lượng > 0
    IF NEW.so_luong IS NULL OR NEW.so_luong <= 0 THEN
        RAISE EXCEPTION 'So luong san pham phai lon hon 0 (gia tri nhan duoc: %).', NEW.so_luong;
    END IF;

    -- 3. Kiểm tra đơn giá lúc bán > 0
    IF NEW.don_gia_luc_ban IS NULL OR NEW.don_gia_luc_ban <= 0 THEN
        RAISE EXCEPTION 'Don gia luc ban phai lon hon 0 (gia tri nhan duoc: %).', NEW.don_gia_luc_ban;
    END IF;

    -- 4. Khóa đọc/cập nhật bản ghi sản phẩm để kiểm tra trạng thái & tồn kho an toàn đồng thời
    SELECT ten_san_pham, ton_kho, trang_thai
    INTO v_ten_sp, v_ton_kho, v_trang_thai_sp
    FROM san_pham
    WHERE san_pham_id = NEW.san_pham_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'San pham id=% khong ton tai.', NEW.san_pham_id;
    END IF;

    IF TG_OP = 'INSERT' AND v_trang_thai_sp <> 'dang_ban' THEN
        RAISE EXCEPTION 'San pham "%" (id=%) hien khong o trang thai dang_ban (trang_thai=%).',
            v_ten_sp, NEW.san_pham_id, v_trang_thai_sp;
    END IF;

    IF TG_OP = 'UPDATE' AND NEW.san_pham_id <> OLD.san_pham_id AND v_trang_thai_sp <> 'dang_ban' THEN
        RAISE EXCEPTION 'San pham moi "%" (id=%) hien khong o trang thai dang_ban (trang_thai=%).',
            v_ten_sp, NEW.san_pham_id, v_trang_thai_sp;
    END IF;

    -- 5. Kiểm tra tồn kho dựa trên NEW và OLD
    IF TG_OP = 'INSERT' THEN
        IF NEW.so_luong > v_ton_kho THEN
            RAISE EXCEPTION 'So luong dat (%) cho san pham "%" (id=%) vuot qua ton kho hien tai (%).',
                NEW.so_luong, v_ten_sp, NEW.san_pham_id, v_ton_kho;
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.san_pham_id = OLD.san_pham_id THEN
            v_so_luong_tang := NEW.so_luong - OLD.so_luong;
            IF v_so_luong_tang > 0 AND v_so_luong_tang > v_ton_kho THEN
                RAISE EXCEPTION 'So luong tang them (% = % - %) cho san pham "%" (id=%) vuot qua ton kho con lai (%).',
                    v_so_luong_tang, NEW.so_luong, OLD.so_luong, v_ten_sp, NEW.san_pham_id, v_ton_kho;
            END IF;
        ELSE
            IF NEW.so_luong > v_ton_kho THEN
                RAISE EXCEPTION 'So luong dat (%) cho san pham moi "%" (id=%) vuot qua ton kho hien tai (%).',
                    NEW.so_luong, v_ten_sp, NEW.san_pham_id, v_ton_kho;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_kiem_tra_chi_tiet_don ON chi_tiet_don_hang;

-- Tac gia: Tấn
-- Quy tac nghiep vu: R5
-- Mo ta: Trigger BEFORE INSERT OR UPDATE tren chi_tiet_don_hang chan so_luong <= 0, don_gia_luc_ban <= 0, san pham ngung ban hoac dat vuot ton kho.
CREATE TRIGGER trg_kiem_tra_chi_tiet_don
BEFORE INSERT OR UPDATE ON chi_tiet_don_hang
FOR EACH ROW
EXECUTE FUNCTION fn_trg_kiem_tra_chi_tiet_don();

-- ----------------------------------------------------------------------------
-- Trigger 2: trg_cap_nhat_tong_tien_don (AFTER INSERT OR UPDATE OR DELETE)
-- Lưu ý phối hợp: Trigger 1 (trg_kiem_tra_chi_tiet_don - BEFORE) chỉ kiểm tra
-- hợp lệ và khóa dòng sản phẩm; Trigger 2 (AFTER) thực hiện đồng bộ tồn kho
-- và tính lại tam_tinh, chiet_khau, tong_tien trên don_hang.
-- ----------------------------------------------------------------------------

-- Tac gia: Nguyễn Khánh Duy
-- Quy tac nghiep vu: R7
-- Mo ta: Ham trigger dong bo ton_kho san pham va tinh lai tam_tinh, chiet_khau, tong_tien, ngay_cap_nhat cua don_hang sau khi INSERT/UPDATE/DELETE tren chi_tiet_don_hang.
CREATE OR REPLACE FUNCTION fn_trg_cap_nhat_tong_tien_don()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ds_don_hang_id BIGINT[];
    v_dh_id          BIGINT;
    v_hang_kh        VARCHAR(20);
    v_tam_tinh       NUMERIC(16, 2);
    v_chiet_khau     NUMERIC(16, 2);
BEGIN
    -- 1. Đồng bộ tồn kho sản phẩm theo loại thao tác
    IF TG_OP = 'INSERT' THEN
        UPDATE san_pham
        SET ton_kho = ton_kho - NEW.so_luong
        WHERE san_pham_id = NEW.san_pham_id;

        v_ds_don_hang_id := ARRAY[NEW.don_hang_id];

    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.san_pham_id = OLD.san_pham_id THEN
            IF NEW.so_luong <> OLD.so_luong THEN
                UPDATE san_pham
                SET ton_kho = ton_kho - (NEW.so_luong - OLD.so_luong)
                WHERE san_pham_id = NEW.san_pham_id;
            END IF;
        ELSE
            UPDATE san_pham
            SET ton_kho = ton_kho + OLD.so_luong
            WHERE san_pham_id = OLD.san_pham_id;

            UPDATE san_pham
            SET ton_kho = ton_kho - NEW.so_luong
            WHERE san_pham_id = NEW.san_pham_id;
        END IF;

        IF NEW.don_hang_id = OLD.don_hang_id THEN
            v_ds_don_hang_id := ARRAY[NEW.don_hang_id];
        ELSE
            v_ds_don_hang_id := ARRAY[OLD.don_hang_id, NEW.don_hang_id];
        END IF;

    ELSIF TG_OP = 'DELETE' THEN
        UPDATE san_pham
        SET ton_kho = ton_kho + OLD.so_luong
        WHERE san_pham_id = OLD.san_pham_id;

        v_ds_don_hang_id := ARRAY[OLD.don_hang_id];
    END IF;

    -- 2. Tính lại tam_tinh, chiet_khau, tong_tien cho các đơn hàng bị ảnh hưởng
    --    (Nếu đơn hàng đã bị xóa do ON DELETE CASCADE thì SELECT sẽ không tìm thấy và tự bỏ qua)
    FOREACH v_dh_id IN ARRAY v_ds_don_hang_id LOOP
        SELECT kh.hang_khach_hang
        INTO v_hang_kh
        FROM don_hang dh
        JOIN khach_hang kh ON kh.khach_hang_id = dh.khach_hang_id
        WHERE dh.don_hang_id = v_dh_id;

        IF FOUND THEN
            SELECT COALESCE(SUM(ct.thanh_tien), 0)
            INTO v_tam_tinh
            FROM chi_tiet_don_hang ct
            WHERE ct.don_hang_id = v_dh_id;

            v_chiet_khau := ROUND(
                v_tam_tinh * CASE v_hang_kh
                    WHEN 'kim_cuong' THEN 0.08
                    WHEN 'vang'      THEN 0.05
                    WHEN 'bac'       THEN 0.02
                    ELSE 0.00
                END,
                2
            );

            UPDATE don_hang
            SET
                tam_tinh      = v_tam_tinh,
                chiet_khau    = v_chiet_khau,
                tong_tien     = GREATEST(0, v_tam_tinh - v_chiet_khau),
                ngay_cap_nhat = CURRENT_TIMESTAMP
            WHERE don_hang_id = v_dh_id;
        END IF;
    END LOOP;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_cap_nhat_tong_tien_don ON chi_tiet_don_hang;

-- Tac gia: Nguyễn Khánh Duy
-- Quy tac nghiep vu: R7
-- Mo ta: Trigger AFTER INSERT OR UPDATE OR DELETE tren chi_tiet_don_hang cap nhat tong_tien don hang va ton_kho san pham.
CREATE TRIGGER trg_cap_nhat_tong_tien_don
AFTER INSERT OR UPDATE OR DELETE ON chi_tiet_don_hang
FOR EACH ROW
EXECUTE FUNCTION fn_trg_cap_nhat_tong_tien_don();

-- ----------------------------------------------------------------------------
-- Trigger 3: trg_chan_xoa_don_da_hoan_tat (BEFORE DELETE)
-- ----------------------------------------------------------------------------

-- Tac gia: Nguyễn Khánh Duy
-- Quy tac nghiep vu: R8
-- Mo ta: Ham trigger su dung OLD de chan xoa cung don hang co trang_thai = 'hoan_tat', yeu cau chuyen sang 'da_huy'.
CREATE OR REPLACE FUNCTION fn_trg_chan_xoa_don_da_hoan_tat()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.trang_thai = 'hoan_tat' THEN
        RAISE EXCEPTION
            'Khong duoc phep xoa cung don hang "%" (id=%) da o trang thai hoan_tat. Vui long cap nhat trang_thai = ''da_huy'' thay vi DELETE.',
            OLD.ma_don_hang, OLD.don_hang_id;
    END IF;

    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_chan_xoa_don_da_hoan_tat ON don_hang;

-- Tac gia: Nguyễn Khánh Duy
-- Quy tac nghiep vu: R8
-- Mo ta: Trigger BEFORE DELETE tren don_hang chan thao tac xoa cung chung tu da hoan tat.
CREATE TRIGGER trg_chan_xoa_don_da_hoan_tat
BEFORE DELETE ON don_hang
FOR EACH ROW
EXECUTE FUNCTION fn_trg_chan_xoa_don_da_hoan_tat();
