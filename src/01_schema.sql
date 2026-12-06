-- ============================================================================
-- Tệp: 01_schema.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách chính: Tấn
-- Mô tả: Tạo lược đồ CSDL gồm 7 bảng có PK, FK, NOT NULL, CHECK, UNIQUE,
--        chỉ mục phục vụ truy vấn/báo cáo và bảng nhat_ky_lam_moi_mv cho DT25.
-- Quy ước đặt tên: snake_case, tiếng Việt không dấu.
-- Lưu ý: Chạy tuần tự trên CSDL trống từ 01 -> 07 phải không lỗi.
-- ============================================================================

SET client_encoding = 'UTF8';

-- ============================================================================
-- DANH SÁCH QUY TẮC NGHIỆP VỤ (R1 .. R12) ĐỂ CÁC THÀNH VIÊN BÁM THEO
-- ============================================================================
-- R1  (Định danh duy nhất): Mã chi nhánh (ma_chi_nhanh), mã/tên danh mục
--     (ma_danh_muc, ten_danh_muc), mã sản phẩm (ma_san_pham), mã khách hàng
--     (ma_khach_hang, so_dien_thoai, email) và mã đơn hàng (ma_don_hang) là
--     duy nhất; mỗi sản phẩm chỉ xuất hiện tối đa 1 dòng trong cùng 1 đơn hàng
--     (UNIQUE (don_hang_id, san_pham_id) trên chi_tiet_don_hang).
-- R2  (Giá & tồn kho sản phẩm): gia_von >= 0, don_gia > 0, ton_kho >= 0;
--     trạng thái sản phẩm thuộc {'dang_ban', 'ngung_ban'}.
-- R3  (Hạng & trạng thái khách hàng): hang_khach_hang thuộc
--     {'thuong', 'bac', 'vang', 'kim_cuong'}; trạng thái khách hàng thuộc
--     {'hoat_dong', 'ngung_hoat_dong'}.
-- R4  (Trạng thái & giá trị đơn hàng): trang_thai đơn hàng thuộc
--     {'moi_tao', 'dang_xu_ly', 'hoan_tat', 'da_huy'};
--     phuong_thuc_thanh_toan thuộc {'tien_mat', 'chuyen_khoan', 'the', 'vi_dien_tu'};
--     tam_tinh >= 0, chiet_khau >= 0, tong_tien >= 0.
-- R5  (Kiểm tra chi tiết đơn hàng - Tấn: trg_kiem_tra_chi_tiet_don, BEFORE INSERT/UPDATE):
--     - Đơn hàng phải tồn tại và chưa ở trạng thái 'da_huy'.
--     - Sản phẩm phải tồn tại; khi thêm mới (hoặc đổi sang sản phẩm khác khi
--       UPDATE) phải có trang_thai = 'dang_ban'.
--     - so_luong > 0 và don_gia_luc_ban > 0.
--     - Không vượt tồn kho: khi INSERT yêu cầu so_luong <= san_pham.ton_kho;
--       khi UPDATE cùng sản phẩm, phần tăng thêm (NEW.so_luong - OLD.so_luong)
--       không vượt quá ton_kho hiện còn; khi UPDATE đổi sản phẩm mới,
--       NEW.so_luong <= ton_kho của sản phẩm mới.
--     - Ghi chú phối hợp: Trigger 1 (BEFORE) CHỈ kiểm tra hợp lệ, KHÔNG tự trừ
--       ton_kho hay cập nhật tong_tien (việc đồng bộ do Trigger 2 AFTER của Duy
--       và/hoặc thủ tục sp_tao_don_hang của Huy phụ trách, tránh trừ kho 2 lần).
-- R6  (Thành tiền dòng chi tiết): thanh_tien trên chi_tiet_don_hang là cột sinh
--     tự động GENERATED ALWAYS AS (so_luong * don_gia_luc_ban) STORED.
--     Thành viên KHÔNG truyền giá trị vào cột thanh_tien khi INSERT/UPDATE.
-- R7  (Đồng bộ tổng tiền & tồn kho - Duy: trg_cap_nhat_tong_tien_don, AFTER):
--     Khi INSERT/UPDATE/DELETE trên chi_tiet_don_hang, tính lại tong_tien (và
--     tam_tinh) của don_hang và đồng bộ san_pham.ton_kho tương ứng.
-- R8  (Bảo vệ chứng từ hoàn tất - Duy: trg_chan_xoa_don_da_hoan_tat, BEFORE DELETE):
--     Không cho phép xóa cứng (DELETE) đơn hàng có trang_thai = 'hoan_tat';
--     nếu cần hủy giao dịch phải cập nhật trạng thái sang 'da_huy'.
-- R9  (Chiết khấu theo bậc/hạng - Trường: fn_tinh_chiet_khau, IMMUTABLE):
--     Tính mức/số tiền chiết khấu hợp lệ theo giá trị đơn và hang_khach_hang.
-- R10 (Báo cáo tổng hợp & MV - Trường, Tài, Huy):
--     Chỉ tính doanh thu thực nhận trên các đơn hàng không bị hủy (thường lọc
--     trang_thai = 'hoan_tat'); mỗi Materialized View (mv_*) phải có UNIQUE INDEX
--     (ux_*) không chứa mệnh đề WHERE để hỗ trợ REFRESH ... CONCURRENTLY.
-- R11 (Nhật ký làm mới MV - Bảo: sp_lam_moi_bao_cao):
--     Mỗi lần làm mới MV phải ghi nhận bản ghi vào nhat_ky_lam_moi_mv với
--     thoi_diem_bat_dau, thoi_diem_ket_thuc >= thoi_diem_bat_dau, che_do_lam_moi
--     thuộc {'CONCURRENTLY', 'THUONG', 'KHOI_TAO'}, trang_thai thuộc
--     {'dang_chay', 'thanh_cong', 'that_bai'} và so_dong >= 0 khi thành công.
-- R12 (Đo độ trễ dữ liệu MV - Khanh: fn_tra_cuu_do_tre_mv):
--     So sánh mốc thời gian giao dịch mới nhất trong don_hang (ngay_dat /
--     ngay_cap_nhat) với thoi_diem_ket_thuc của lần làm mới 'thanh_cong' gần
--     nhất trong nhat_ky_lam_moi_mv để xác định độ trễ (staleness) của MV.
-- ============================================================================

DROP TABLE IF EXISTS nhat_ky_lam_moi_mv CASCADE;
DROP TABLE IF EXISTS chi_tiet_don_hang CASCADE;
DROP TABLE IF EXISTS don_hang CASCADE;
DROP TABLE IF EXISTS san_pham CASCADE;
DROP TABLE IF EXISTS khach_hang CASCADE;
DROP TABLE IF EXISTS danh_muc CASCADE;
DROP TABLE IF EXISTS chi_nhanh CASCADE;

-- ----------------------------------------------------------------------------
-- 1. Bảng chi_nhanh: Danh mục chi nhánh bán hàng
-- ----------------------------------------------------------------------------
CREATE TABLE chi_nhanh (
    chi_nhanh_id     INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    ma_chi_nhanh     VARCHAR(20)  NOT NULL UNIQUE,
    ten_chi_nhanh    VARCHAR(150) NOT NULL,
    khu_vuc          VARCHAR(50)  NOT NULL,
    tinh_thanh       VARCHAR(80)  NOT NULL,
    dia_chi          VARCHAR(255) NOT NULL,
    so_dien_thoai    VARCHAR(20),
    trang_thai       VARCHAR(20)  NOT NULL DEFAULT 'dang_hoat_dong',
    ngay_khai_truong DATE         NOT NULL,
    CONSTRAINT chk_chi_nhanh_khu_vuc
        CHECK (khu_vuc IN ('Mien Bac', 'Mien Trung', 'Mien Nam')),
    CONSTRAINT chk_chi_nhanh_trang_thai
        CHECK (trang_thai IN ('dang_hoat_dong', 'tam_ngung'))
);

-- ----------------------------------------------------------------------------
-- 2. Bảng danh_muc: Danh mục nhóm sản phẩm (>= 20 dòng dữ liệu mẫu)
-- ----------------------------------------------------------------------------
CREATE TABLE danh_muc (
    danh_muc_id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    ma_danh_muc VARCHAR(20)  NOT NULL UNIQUE,
    ten_danh_muc VARCHAR(120) NOT NULL UNIQUE,
    mo_ta       TEXT,
    trang_thai  VARCHAR(20)  NOT NULL DEFAULT 'dang_kinh_doanh',
    CONSTRAINT chk_danh_muc_trang_thai
        CHECK (trang_thai IN ('dang_kinh_doanh', 'ngung_kinh_doanh'))
);

-- ----------------------------------------------------------------------------
-- 3. Bảng san_pham: Danh mục sản phẩm (có don_gia, gia_von, ton_kho)
-- ----------------------------------------------------------------------------
CREATE TABLE san_pham (
    san_pham_id  INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    danh_muc_id  INTEGER        NOT NULL,
    ma_san_pham  VARCHAR(30)    NOT NULL UNIQUE,
    ten_san_pham VARCHAR(200)   NOT NULL,
    don_vi_tinh  VARCHAR(30)    NOT NULL DEFAULT 'Cai',
    gia_von      NUMERIC(14, 2) NOT NULL,
    don_gia      NUMERIC(14, 2) NOT NULL,
    ton_kho      INTEGER        NOT NULL DEFAULT 0,
    trang_thai   VARCHAR(20)    NOT NULL DEFAULT 'dang_ban',
    ngay_tao     TIMESTAMPTZ    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_san_pham_danh_muc
        FOREIGN KEY (danh_muc_id) REFERENCES danh_muc (danh_muc_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_san_pham_gia_von
        CHECK (gia_von >= 0),
    CONSTRAINT chk_san_pham_don_gia
        CHECK (don_gia > 0),
    CONSTRAINT chk_san_pham_ton_kho
        CHECK (ton_kho >= 0),
    CONSTRAINT chk_san_pham_trang_thai
        CHECK (trang_thai IN ('dang_ban', 'ngung_ban'))
);

-- ----------------------------------------------------------------------------
-- 4. Bảng khach_hang: Thông tin và phân hạng khách hàng
-- ----------------------------------------------------------------------------
CREATE TABLE khach_hang (
    khach_hang_id   INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    ma_khach_hang   VARCHAR(30)  NOT NULL UNIQUE,
    ho_ten          VARCHAR(150) NOT NULL,
    so_dien_thoai   VARCHAR(20)  UNIQUE,
    email           VARCHAR(150) UNIQUE,
    tinh_thanh      VARCHAR(80)  NOT NULL,
    hang_khach_hang VARCHAR(20)  NOT NULL DEFAULT 'thuong',
    ngay_dang_ky    DATE         NOT NULL DEFAULT CURRENT_DATE,
    trang_thai      VARCHAR(20)  NOT NULL DEFAULT 'hoat_dong',
    CONSTRAINT chk_khach_hang_hang
        CHECK (hang_khach_hang IN ('thuong', 'bac', 'vang', 'kim_cuong')),
    CONSTRAINT chk_khach_hang_trang_thai
        CHECK (trang_thai IN ('hoat_dong', 'ngung_hoat_dong'))
);

-- ----------------------------------------------------------------------------
-- 5. Bảng don_hang: Bảng giao dịch đơn hàng (>= 100.000 dòng)
-- ----------------------------------------------------------------------------
CREATE TABLE don_hang (
    don_hang_id            BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    ma_don_hang            VARCHAR(30)    NOT NULL UNIQUE,
    chi_nhanh_id           INTEGER        NOT NULL,
    khach_hang_id          INTEGER        NOT NULL,
    ngay_dat               TIMESTAMPTZ    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    trang_thai             VARCHAR(20)    NOT NULL DEFAULT 'moi_tao',
    phuong_thuc_thanh_toan VARCHAR(30)    NOT NULL DEFAULT 'tien_mat',
    tam_tinh               NUMERIC(16, 2) NOT NULL DEFAULT 0,
    chiet_khau             NUMERIC(16, 2) NOT NULL DEFAULT 0,
    tong_tien              NUMERIC(16, 2) NOT NULL DEFAULT 0,
    ghi_chu                TEXT,
    ngay_cap_nhat          TIMESTAMPTZ    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_don_hang_chi_nhanh
        FOREIGN KEY (chi_nhanh_id) REFERENCES chi_nhanh (chi_nhanh_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_don_hang_khach_hang
        FOREIGN KEY (khach_hang_id) REFERENCES khach_hang (khach_hang_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_don_hang_trang_thai
        CHECK (trang_thai IN ('moi_tao', 'dang_xu_ly', 'hoan_tat', 'da_huy')),
    CONSTRAINT chk_don_hang_phuong_thuc_tt
        CHECK (phuong_thuc_thanh_toan IN ('tien_mat', 'chuyen_khoan', 'the', 'vi_dien_tu')),
    CONSTRAINT chk_don_hang_tam_tinh
        CHECK (tam_tinh >= 0),
    CONSTRAINT chk_don_hang_chiet_khau
        CHECK (chiet_khau >= 0),
    CONSTRAINT chk_don_hang_tong_tien
        CHECK (tong_tien >= 0)
);

-- ----------------------------------------------------------------------------
-- 6. Bảng chi_tiet_don_hang: Chi tiết sản phẩm trong từng đơn hàng
-- ----------------------------------------------------------------------------
CREATE TABLE chi_tiet_don_hang (
    chi_tiet_id     BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    don_hang_id     BIGINT         NOT NULL,
    san_pham_id     INTEGER        NOT NULL,
    so_luong        INTEGER        NOT NULL,
    don_gia_luc_ban NUMERIC(14, 2) NOT NULL,
    thanh_tien      NUMERIC(16, 2) GENERATED ALWAYS AS (so_luong * don_gia_luc_ban) STORED,
    CONSTRAINT fk_chi_tiet_don_hang
        FOREIGN KEY (don_hang_id) REFERENCES don_hang (don_hang_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_chi_tiet_san_pham
        FOREIGN KEY (san_pham_id) REFERENCES san_pham (san_pham_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT uq_chi_tiet_don_hang_sp
        UNIQUE (don_hang_id, san_pham_id),
    CONSTRAINT chk_chi_tiet_so_luong
        CHECK (so_luong > 0),
    CONSTRAINT chk_chi_tiet_don_gia
        CHECK (don_gia_luc_ban > 0)
);

-- ----------------------------------------------------------------------------
-- 7. Bảng nhat_ky_lam_moi_mv: Nhật ký làm mới Materialized View (phục vụ DT25)
-- ----------------------------------------------------------------------------
CREATE TABLE nhat_ky_lam_moi_mv (
    nhat_ky_id        BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    ten_mv            VARCHAR(100) NOT NULL,
    che_do_lam_moi    VARCHAR(30)  NOT NULL DEFAULT 'CONCURRENTLY',
    thoi_diem_bat_dau TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    thoi_diem_ket_thuc TIMESTAMPTZ,
    thoi_gian_ms      NUMERIC(12, 3),
    so_dong           BIGINT,
    trang_thai        VARCHAR(20)  NOT NULL,
    nguoi_thuc_hien   VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    thong_bao         TEXT,
    CONSTRAINT chk_nhat_ky_mv_che_do
        CHECK (che_do_lam_moi IN ('CONCURRENTLY', 'THUONG', 'KHOI_TAO')),
    CONSTRAINT chk_nhat_ky_mv_trang_thai
        CHECK (trang_thai IN ('dang_chay', 'thanh_cong', 'that_bai')),
    CONSTRAINT chk_nhat_ky_mv_thoi_gian_ms
        CHECK (thoi_gian_ms IS NULL OR thoi_gian_ms >= 0),
    CONSTRAINT chk_nhat_ky_mv_so_dong
        CHECK (so_dong IS NULL OR so_dong >= 0),
    CONSTRAINT chk_nhat_ky_mv_thoi_diem
        CHECK (thoi_diem_ket_thuc IS NULL OR thoi_diem_ket_thuc >= thoi_diem_bat_dau)
);

-- ============================================================================
-- CHỈ MỤC PHỤC VỤ TRUY VẤN NGHIỆP VỤ & THỦ TỤC/TRIGGER
-- ============================================================================
CREATE INDEX idx_san_pham_danh_muc
    ON san_pham (danh_muc_id);

CREATE INDEX idx_khach_hang_hang
    ON khach_hang (hang_khach_hang);

CREATE INDEX idx_don_hang_ngay_dat
    ON don_hang (ngay_dat);

CREATE INDEX idx_don_hang_chi_nhanh_ngay
    ON don_hang (chi_nhanh_id, ngay_dat);

CREATE INDEX idx_don_hang_khach_hang
    ON don_hang (khach_hang_id);

CREATE INDEX idx_don_hang_trang_thai
    ON don_hang (trang_thai);

CREATE INDEX idx_chi_tiet_don_hang_don_hang
    ON chi_tiet_don_hang (don_hang_id);

CREATE INDEX idx_chi_tiet_don_hang_san_pham
    ON chi_tiet_don_hang (san_pham_id);

CREATE INDEX idx_nhat_ky_mv_ten_ket_thuc
    ON nhat_ky_lam_moi_mv (ten_mv, thoi_diem_ket_thuc DESC);
