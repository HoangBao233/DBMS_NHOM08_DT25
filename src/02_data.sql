-- ============================================================================
-- Tệp: 02_data.sql
-- Đề tài: DT25 – Báo cáo quản trị bằng Materialized View (Quản lý doanh thu bán hàng)
-- Hệ quản trị: PostgreSQL 18
-- Phụ trách chính: Tấn
-- Mô tả: Nạp dữ liệu mẫu:
--   - Bảng danh mục: 10 chi nhánh, 20 danh mục sản phẩm, 100 sản phẩm, 2.000 khách hàng.
--   - Bảng giao dịch: 100.000 đơn hàng và 250.000 chi tiết đơn hàng sinh bằng
--     generate_series, phân bố đều theo thời gian (2024–2026), chi nhánh và trạng thái.
-- Lưu ý: Phụ thuộc vào 01_schema.sql. Chạy tốt nhất trong một transaction.
-- ============================================================================

SET client_encoding = 'UTF8';

BEGIN;

-- Dọn dữ liệu cũ (nếu chạy lại) và đặt lại bộ đếm IDENTITY
TRUNCATE TABLE
    nhat_ky_lam_moi_mv,
    chi_tiet_don_hang,
    don_hang,
    san_pham,
    khach_hang,
    danh_muc,
    chi_nhanh
RESTART IDENTITY CASCADE;

-- ----------------------------------------------------------------------------
-- 1. Nạp 10 chi nhánh trải đều 3 miền Bắc – Trung – Nam
-- ----------------------------------------------------------------------------
INSERT INTO chi_nhanh (
    chi_nhanh_id, ma_chi_nhanh, ten_chi_nhanh, khu_vuc, tinh_thanh, dia_chi, so_dien_thoai, trang_thai, ngay_khai_truong
) VALUES
    (1,  'CN01', 'Chi nhanh Ha Noi - Hoan Kiem',    'Mien Bac',   'Ha Noi',      '18 Trang Tien, Hoan Kiem, Ha Noi',          '02438251001', 'dang_hoat_dong', DATE '2020-03-15'),
    (2,  'CN02', 'Chi nhanh Ha Noi - Cau Giay',     'Mien Bac',   'Ha Noi',      '120 Xuan Thuy, Cau Giay, Ha Noi',           '02437681002', 'dang_hoat_dong', DATE '2021-01-10'),
    (3,  'CN03', 'Chi nhanh Hai Phong - Ngo Quyen', 'Mien Bac',   'Hai Phong',   '45 Le Hong Phong, Ngo Quyen, Hai Phong',    '02253851003', 'dang_hoat_dong', DATE '2021-06-20'),
    (4,  'CN04', 'Chi nhanh Da Nang - Hai Chau',    'Mien Trung', 'Da Nang',     '88 Nguyen Van Linh, Hai Chau, Da Nang',     '02363821004', 'dang_hoat_dong', DATE '2020-09-01'),
    (5,  'CN05', 'Chi nhanh Hue - Thanh Pho Hue',   'Mien Trung', 'Thua Thien Hue', '27 Hung Vuong, Phu Hoi, TP Hue',         '02343831005', 'dang_hoat_dong', DATE '2022-02-14'),
    (6,  'CN06', 'Chi nhanh Khanh Hoa - Nha Trang', 'Mien Trung', 'Khanh Hoa',   '64 Thai Nguyen, Phuoc Tan, Nha Trang',      '02583811006', 'dang_hoat_dong', DATE '2022-07-05'),
    (7,  'CN07', 'Chi nhanh TP.HCM - Quan 1',       'Mien Nam',   'TP. Ho Chi Minh', '135 Nguyen Hue, Ben Nghe, Quan 1',      '02838291007', 'dang_hoat_dong', DATE '2019-11-11'),
    (8,  'CN08', 'Chi nhanh TP.HCM - Thu Duc',      'Mien Nam',   'TP. Ho Chi Minh', '240 Vo Van Ngan, Binh Tho, Thu Duc',    '02838961008', 'dang_hoat_dong', DATE '2021-04-18'),
    (9,  'CN09', 'Chi nhanh Binh Duong - Thu Dau Mot', 'Mien Nam','Binh Duong',  '312 Dai lo Binh Duong, Phu Hoa, TDM',       '02743841009', 'dang_hoat_dong', DATE '2022-10-01'),
    (10, 'CN10', 'Chi nhanh Can Tho - Ninh Kieu',   'Mien Nam',   'Can Tho',     '95 Hoa Binh, Tan An, Ninh Kieu, Can Tho',   '02923811010', 'dang_hoat_dong', DATE '2023-01-20');

-- ----------------------------------------------------------------------------
-- 2. Nạp 20 danh mục sản phẩm (đáp ứng >= 20 dòng danh mục)
-- ----------------------------------------------------------------------------
INSERT INTO danh_muc (danh_muc_id, ma_danh_muc, ten_danh_muc, mo_ta, trang_thai) VALUES
    (1,  'DM01', 'Dien thoai thong minh',   'Dien thoai di dong chinh hang cac phan khuc',         'dang_kinh_doanh'),
    (2,  'DM02', 'May tinh xach tay',       'Laptop van phong, doanh nhan va do hoa',             'dang_kinh_doanh'),
    (3,  'DM03', 'May tinh bang',           'Tablet hoc tap, giai tri va ve ky thuat',            'dang_kinh_doanh'),
    (4,  'DM04', 'Man hinh may tinh',       'Man hinh Full HD, 2K, 4K va tan so quet cao',        'dang_kinh_doanh'),
    (5,  'DM05', 'Ban phim & Chuot',        'Ban phim co, chuot khong day va bo van phong',       'dang_kinh_doanh'),
    (6,  'DM06', 'Tai nghe & Loa',          'Tai nghe Bluetooth, chong on va loa di dong',        'dang_kinh_doanh'),
    (7,  'DM07', 'Thiet bi luu tru',        'O cung SSD, HDD di dong va the nho toc do cao',      'dang_kinh_doanh'),
    (8,  'DM08', 'Thiet bi mang',           'Router Wi-Fi, bo phat Mesh va switch mang',          'dang_kinh_doanh'),
    (9,  'DM09', 'Dong ho thong minh',      'Smartwatch theo doi suc khoe va the thao',           'dang_kinh_doanh'),
    (10, 'DM10', 'Phu kien sac & Cap',      'Cu sac nhanh PD, pin du phong va cap ket noi',       'dang_kinh_doanh'),
    (11, 'DM11', 'May in & Thiet bi VP',    'May in laser, may scan va may huy tai lieu',         'dang_kinh_doanh'),
    (12, 'DM12', 'Camera an ninh',          'Camera IP trong nha, ngoai troi va hanh trinh',       'dang_kinh_doanh'),
    (13, 'DM13', 'Gia dung thong minh',     'Robot hut bui, may loc khong khi va cam bien',       'dang_kinh_doanh'),
    (14, 'DM14', 'Linh kien PC',            'RAM, CPU, bo nguon va tan nhiet may tinh',           'dang_kinh_doanh'),
    (15, 'DM15', 'Thiet bi trinh chieu',    'May chieu mini, man chieu va but trinh chieu',       'dang_kinh_doanh'),
    (16, 'DM16', 'Balo & Tui chong soc',    'Balo laptop chong tham va tui dung phu kien',        'dang_kinh_doanh'),
    (17, 'DM17', 'Phan mem ban quyen',      'He dieu hanh, bo Office va phan mem bao mat',        'dang_kinh_doanh'),
    (18, 'DM18', 'Thiet bi choi game',      'Tay cam choi game, vo lang va ghe cong thai hoc',    'dang_kinh_doanh'),
    (19, 'DM19', 'Thiet bi hoi nghi',       'Webcam 4K, micro da huong va bang tuong tac',        'dang_kinh_doanh'),
    (20, 'DM20', 'Vat tu tieu hao',         'Muc in, giay in nhiet va bo ve sinh thiet bi',       'dang_kinh_doanh');

-- ----------------------------------------------------------------------------
-- 3. Nạp 100 sản phẩm bằng generate_series (5 sản phẩm / danh mục)
-- ----------------------------------------------------------------------------
INSERT INTO san_pham (
    san_pham_id, danh_muc_id, ma_san_pham, ten_san_pham, don_vi_tinh, gia_von, don_gia, ton_kho, trang_thai
)
SELECT
    i AS san_pham_id,
    ((i - 1) % 20) + 1 AS danh_muc_id,
    'SP' || LPAD(i::TEXT, 3, '0') AS ma_san_pham,
    dm.ten_danh_muc || ' - Mau ' || (((i - 1) / 20) + 1)::TEXT || ' (Ma ' || LPAD(i::TEXT, 3, '0') || ')' AS ten_san_pham,
    CASE
        WHEN ((i - 1) % 20) + 1 IN (16, 17, 20) THEN 'Hop'
        ELSE 'Cai'
    END AS don_vi_tinh,
    (ROUND((150 + ((i * 37) % 1800)) * 1000 * 0.72, -3))::NUMERIC(14, 2) AS gia_von,
    ((150 + ((i * 37) % 1800)) * 1000)::NUMERIC(14, 2) AS don_gia,
    250 + ((i * 29) % 750) AS ton_kho,
    'dang_ban' AS trang_thai
FROM generate_series(1, 100) AS i
JOIN danh_muc dm ON dm.danh_muc_id = ((i - 1) % 20) + 1;

-- ----------------------------------------------------------------------------
-- 4. Nạp 2.000 khách hàng bằng generate_series
-- ----------------------------------------------------------------------------
INSERT INTO khach_hang (
    khach_hang_id, ma_khach_hang, ho_ten, so_dien_thoai, email, tinh_thanh, hang_khach_hang, ngay_dang_ky, trang_thai
)
SELECT
    i AS khach_hang_id,
    'KH' || LPAD(i::TEXT, 5, '0') AS ma_khach_hang,
    (ARRAY['Nguyen', 'Tran', 'Le', 'Pham', 'Hoang', 'Huynh', 'Phan', 'Vu', 'Vo', 'Dang'])[1 + (i % 10)]
        || ' '
        || (ARRAY['Van', 'Thi', 'Minh', 'Hoang', 'Quoc', 'Ngoc', 'Thanh', 'Anh', 'Duc', 'Gia'])[1 + ((i / 10) % 10)]
        || ' '
        || (ARRAY['An', 'Binh', 'Chi', 'Dung', 'Giang', 'Huy', 'Khang', 'Linh', 'Nam', 'Phuc', 'Quynh', 'Son', 'Tam', 'Thao', 'Trang', 'Tuan'])[1 + ((i / 100) % 16)] AS ho_ten,
    '09' || LPAD((10000000 + i)::TEXT, 8, '0') AS so_dien_thoai,
    'khachhang' || LPAD(i::TEXT, 5, '0') || '@dt25sales.vn' AS email,
    (ARRAY['Ha Noi', 'TP. Ho Chi Minh', 'Da Nang', 'Hai Phong', 'Can Tho', 'Binh Duong', 'Khanh Hoa', 'Thua Thien Hue'])[1 + (i % 8)] AS tinh_thanh,
    CASE
        WHEN i % 20 = 0            THEN 'kim_cuong' -- 5%
        WHEN i % 10 IN (1, 2)      THEN 'vang'      -- 20%
        WHEN i % 4 = 3             THEN 'bac'       -- 25%
        ELSE 'thuong'                               -- 50%
    END AS hang_khach_hang,
    DATE '2022-01-01' + ((i * 3) % 1460) AS ngay_dang_ky,
    'hoat_dong' AS trang_thai
FROM generate_series(1, 2000) AS i;

-- ----------------------------------------------------------------------------
-- 5. Sinh 100.000 đơn hàng (bảng giao dịch >= 100.000 dòng) bằng generate_series
--    Thời gian trải đều 35 tháng (01/2024 -> 11/2026), mỗi đơn cách 15 phút
-- ----------------------------------------------------------------------------
INSERT INTO don_hang (
    don_hang_id, ma_don_hang, chi_nhanh_id, khach_hang_id, ngay_dat,
    trang_thai, phuong_thuc_thanh_toan, tam_tinh, chiet_khau, tong_tien, ghi_chu, ngay_cap_nhat
)
SELECT
    i AS don_hang_id,
    'DH' || LPAD(i::TEXT, 6, '0') AS ma_don_hang,
    ((i * 3) % 10) + 1 AS chi_nhanh_id,
    ((i * 17) % 2000) + 1 AS khach_hang_id,
    TIMESTAMPTZ '2024-01-01 08:00:00+07' + ((i - 1) * INTERVAL '15 minutes') AS ngay_dat,
    CASE
        WHEN (i * 7) % 20 <= 14 THEN 'hoan_tat'   -- 75%
        WHEN (i * 7) % 20 <= 16 THEN 'dang_xu_ly' -- 10%
        WHEN (i * 7) % 20 = 17  THEN 'moi_tao'    -- 5%
        ELSE 'da_huy'                             -- 10%
    END AS trang_thai,
    (ARRAY['tien_mat', 'chuyen_khoan', 'the', 'vi_dien_tu'])[1 + ((i * 11) % 4)] AS phuong_thuc_thanh_toan,
    0 AS tam_tinh,
    0 AS chiet_khau,
    0 AS tong_tien,
    'Du lieu giao dich khoi tao tu dong DT25' AS ghi_chu,
    TIMESTAMPTZ '2024-01-01 08:00:00+07' + ((i - 1) * INTERVAL '15 minutes') + INTERVAL '30 minutes' AS ngay_cap_nhat
FROM generate_series(1, 100000) AS i;

-- ----------------------------------------------------------------------------
-- 6. Sinh 250.000 chi tiết đơn hàng (2 hoặc 3 sản phẩm khác nhau / mỗi đơn)
--    Công thức ((don_hang_id * 7 + j * 13) % 100) + 1 bảo đảm không trùng sản phẩm
-- ----------------------------------------------------------------------------
INSERT INTO chi_tiet_don_hang (don_hang_id, san_pham_id, so_luong, don_gia_luc_ban)
SELECT
    d.don_hang_id,
    sp.san_pham_id,
    ((d.don_hang_id + gs.j * 3) % 5)::INTEGER + 1 AS so_luong,
    sp.don_gia AS don_gia_luc_ban
FROM don_hang d
CROSS JOIN LATERAL generate_series(0, 1 + (d.don_hang_id % 2)::INTEGER) AS gs(j)
JOIN san_pham sp
    ON sp.san_pham_id = ((d.don_hang_id * 7 + gs.j * 13) % 100)::INTEGER + 1;

-- ----------------------------------------------------------------------------
-- 7. Cập nhật tam_tinh, chiet_khau, tong_tien cho 100.000 đơn hàng theo chi tiết
-- ----------------------------------------------------------------------------
WITH tong_hop AS (
    SELECT
        ct.don_hang_id,
        SUM(ct.thanh_tien) AS tong_tam_tinh
    FROM chi_tiet_don_hang ct
    GROUP BY ct.don_hang_id
)
UPDATE don_hang dh
SET
    tam_tinh = th.tong_tam_tinh,
    chiet_khau = ROUND(
        th.tong_tam_tinh * CASE kh.hang_khach_hang
            WHEN 'kim_cuong' THEN 0.08
            WHEN 'vang'      THEN 0.05
            WHEN 'bac'       THEN 0.02
            ELSE 0.00
        END,
        2
    ),
    tong_tien = th.tong_tam_tinh - ROUND(
        th.tong_tam_tinh * CASE kh.hang_khach_hang
            WHEN 'kim_cuong' THEN 0.08
            WHEN 'vang'      THEN 0.05
            WHEN 'bac'       THEN 0.02
            ELSE 0.00
        END,
        2
    )
FROM tong_hop th, khach_hang kh
WHERE dh.don_hang_id = th.don_hang_id
  AND kh.khach_hang_id = dh.khach_hang_id;

-- ----------------------------------------------------------------------------
-- 8. Đồng bộ lại giá trị bộ đếm IDENTITY cho toàn bộ các bảng
-- ----------------------------------------------------------------------------
SELECT setval(pg_get_serial_sequence('chi_nhanh', 'chi_nhanh_id'), COALESCE((SELECT MAX(chi_nhanh_id) FROM chi_nhanh), 1), true);
SELECT setval(pg_get_serial_sequence('danh_muc', 'danh_muc_id'), COALESCE((SELECT MAX(danh_muc_id) FROM danh_muc), 1), true);
SELECT setval(pg_get_serial_sequence('san_pham', 'san_pham_id'), COALESCE((SELECT MAX(san_pham_id) FROM san_pham), 1), true);
SELECT setval(pg_get_serial_sequence('khach_hang', 'khach_hang_id'), COALESCE((SELECT MAX(khach_hang_id) FROM khach_hang), 1), true);
SELECT setval(pg_get_serial_sequence('don_hang', 'don_hang_id'), COALESCE((SELECT MAX(don_hang_id) FROM don_hang), 1), true);
SELECT setval(pg_get_serial_sequence('chi_tiet_don_hang', 'chi_tiet_id'), COALESCE((SELECT MAX(chi_tiet_id) FROM chi_tiet_don_hang), 1), true);
SELECT setval(pg_get_serial_sequence('nhat_ky_lam_moi_mv', 'nhat_ky_id'), 1, false);

COMMIT;

-- Cập nhật thống kê cho bộ tối ưu truy vấn PostgreSQL 18 (chạy ngoài transaction nếu cần, hoặc sau COMMIT)
ANALYZE;
