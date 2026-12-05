# Danh mục 30 đề tài báo cáo cuối kỳ – Hệ quản trị CSDL (31241283)

## Giả định cần xác nhận

30 đề tài dưới đây dành cho 30 nhóm, mỗi nhóm chọn một đề tài riêng, đánh giá tập trung vào CLO2–CLO4 và có lồng ghép CLO1. Các giả định sau cần thầy xác nhận trước khi giao đề:

1. Quy mô và thời gian: 5–7 sinh viên/nhóm
2. Môi trường: PostgreSQL 18, công cụ pgAdmin 4 hoặc psql. Mã nguồn viết bằng SQL và PL/pgSQL.
3. Hạn nộp, kênh nộp và lịch báo cáo: Theo lịch thi
4. Phần Yêu cầu báo cáo đề xuất thời lượng 20 phút/nhóm.

Các đề tài được chia thành 4 nhóm trọng tâm: DT01–DT08 (thủ tục lưu trữ), DT09–DT16 (hàm), DT17–DT24 (bẫy sự kiện), DT25–DT30 (tích hợp và quản trị). Mọi đề tài đều phải đáp ứng cùng một phần lõi kỹ thuật để khối lượng giữa các nhóm tương đương. Phần trọng tâm riêng là nơi nhóm đi sâu.

## Phần lõi kỹ thuật bắt buộc cho mọi đề tài

Mỗi nhóm xây dựng một CSDL hoàn chỉnh trên PostgreSQL 18 cho bài toán của đề tài, tối thiểu gồm các thành phần sau.

| Thành phần | CLO | Yêu cầu tối thiểu |
| :--- | :--- | :--- |
| Lược đồ và dữ liệu | CLO1 | $\ge 6$ bảng có khóa chính, khóa ngoại, NOT NULL, CHECK. Bảng danh mục $\ge 20$ dòng, bảng giao dịch $\ge 200$ dòng (có thể sinh bằng `generate_series`). |
| Truy vấn và khung nhìn | CLO1 | $\ge 6$ truy vấn phục vụ nghiệp vụ, bao phủ JOIN, truy vấn lồng, GROUP BY/HAVING, phép toán tập hợp, CTE. $\ge 2$ khung nhìn, trong đó 1 materialized view. |
| Thủ tục lưu trữ | CLO2 | $\ge 3$ PROCEDURE gọi bằng CALL. Có tham số IN và INOUT/OUT, ít nhất 1 tham số có giá trị mặc định, biến cục bộ, IF/LOOP, xử lý lỗi bằng RAISE EXCEPTION và khối EXCEPTION. |
| Hàm do người dùng định nghĩa | CLO3 | $\ge 3$ FUNCTION không tính hàm trigger: 1 hàm trả về giá trị vô hướng, 1 hàm trả về bảng (RETURNS TABLE hoặc SETOF), khai báo đúng IMMUTABLE/STABLE/VOLATILE. |
| Bẫy sự kiện | CLO4 | $\ge 3$ trigger, bao phủ cả INSERT, UPDATE, DELETE và cả BEFORE, AFTER. Ít nhất 1 trigger dùng OLD/NEW để chặn vi phạm quy tắc nghiệp vụ. |
| Kiểm thử | CLO2–4 | Mỗi thủ tục, hàm, trigger có $\ge 2$ ca kiểm thử: 1 ca hợp lệ và 1 ca vi phạm, ghi lệnh, kết quả mong đợi và kết quả thực tế. |
| Sao lưu | CLO1 | 1 tệp sao lưu tạo bằng `pg_dump -Fc`, phục hồi được bằng `pg_restore` vào CSDL trống. |

Phần trọng tâm của từng đề tài có thể dùng chính các đối tượng trong phần lõi, không cần viết thêm một bộ riêng. Mỗi thành viên phải là tác giả chính của ít nhất 1 thủ tục, hàm hoặc trigger.

## Danh mục 30 đề tài

Cột “Sản phẩm và minh chứng” chỉ ghi phần riêng của đề tài. Mọi nhóm đều nộp thêm gói chung nêu ở mục Yêu cầu báo cáo chung.

| Mã | Tên đề tài | Nội dung học phần / CLO | Câu hỏi hoặc nhiệm vụ trọng tâm | Phạm vi và công việc bắt buộc | Sản phẩm và minh chứng riêng |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **DT01** | Bán hàng siêu thị mini | Ch. 5 / CLO2 (+CLO3, CLO4) | Làm thế nào để lập một hóa đơn nhiều mặt hàng mà nếu một mặt hàng thiếu tồn kho thì toàn bộ hóa đơn bị hủy? | Phạm vi: hàng hóa, khách hàng, hóa đơn, chi tiết hóa đơn, tồn kho. (1) Thủ tục lập hóa đơn nhận danh sách mặt hàng (mảng hoặc JSONB), trừ kho; (2) thủ tục hủy hóa đơn và hoàn kho; (3) hàm doanh thu theo khoảng ngày. | Bảng tồn kho trước và sau 3 kịch bản: đủ hàng, thiếu 1 mặt hàng, hủy hóa đơn. |
| **DT02** | Đặt phòng khách sạn | Ch. 5 / CLO2 (+CLO3, CLO4) | Thủ tục đặt phòng phát hiện và từ chối đúng mọi trường hợp trùng lịch như thế nào? | Phạm vi: loại phòng, phòng, khách, phiếu đặt, dịch vụ, thanh toán. (1) Thủ tục đặt phòng kiểm tra khoảng ngày giao nhau; (2) thủ tục nhận, trả phòng và tính tiền; (3) hàm liệt kê phòng trống theo khoảng ngày. | Bảng $\ge 6$ ca trùng lịch (lồng nhau, chồm đầu, chồm cuối, trùng khít...) kèm kết quả. |
| **DT03** | Thư viện trường đại học | Ch. 5 / CLO2 (+CLO3, CLO4) | Xây dựng bộ thủ tục mượn, trả, gia hạn sách áp dụng đủ quy định thư viện. | Phạm vi: đầu sách, bản sao, độc giả, phiếu mượn, phiếu phạt. (1) Thủ tục mượn giới hạn số sách và chặn độc giả còn nợ phạt; (2) thủ tục trả sách tính tiền phạt quá hạn; (3) thủ tục gia hạn có tham số số ngày mặc định. | Bảng quy tắc nghiệp vụ (R1, R2...) đối chiếu với thủ tục và ca kiểm thử tương ứng. |
| **DT04** | Đăng ký học phần | Ch. 5 / CLO2 (+CLO1, CLO4) | Thủ tục đăng ký học phần kiểm tra học phần học trước, sĩ số và trùng lịch theo thứ tự nào để thông báo lỗi rõ ràng? | Mở rộng lược đồ `quan_ly_sinh_vien` của học phần với lớp học phần, lịch học, học phần học trước. (1) Thủ tục đăng ký; (2) thủ tục hủy đăng ký trong thời hạn; (3) truy vấn đệ quy liệt kê chuỗi học phần học trước. | Thông báo lỗi cho từng loại vi phạm; ảnh chụp hoặc log kết quả CALL. |
| **DT05** | Ngân hàng mini: chuyển khoản | Ch. 1, 5 / CLO2 (+CLO4) | Thủ tục chuyển khoản bảo đảm tính ACID như thế nào khi có lỗi giữa chừng? | Phạm vi: khách hàng, tài khoản, giao dịch, hạn mức ngày. (1) Thủ tục chuyển khoản dùng `SELECT ... FOR UPDATE`, kiểm tra số dư và hạn mức; (2) thủ tục nạp, rút tiền; (3) hàm sao kê tài khoản theo kỳ. | Kịch bản gây lỗi giữa chừng và minh chứng tổng số dư hệ thống không đổi. |
| **DT06** | Quản lý kho vật tư nhiều kho | Ch. 5 / CLO2 (+CLO3, CLO4) | Thiết kế thủ tục nhập, xuất, chuyển kho và kiểm kê sao cho số tồn luôn khớp với chứng từ. | Phạm vi: kho, vật tư, phiếu nhập, phiếu xuất, phiếu chuyển, phiếu kiểm kê. (1) Thủ tục chuyển kho giữa hai kho; (2) thủ tục kiểm kê ghi nhận chênh lệch; (3) hàm thẻ kho (nhập xuất tồn) của một vật tư. | Truy vấn đối soát tồn kho với tổng chứng từ, kết quả bằng 0 sau mọi kịch bản. |
| **DT07** | Bán vé xem phim | Ch. 5 / CLO2 (+CLO3, CLO4) | Làm thế nào để giữ ghế tạm thời, xác nhận thanh toán và tự giải phóng ghế quá hạn giữ? | Phạm vi: phòng chiếu, ghế, phim, suất chiếu, vé. (1) Thủ tục giữ ghế có thời hạn; (2) thủ tục xác nhận thanh toán; (3) thủ tục dọn ghế quá hạn, có COMMIT theo từng lô. | Sơ đồ trạng thái ghế và log chạy thủ tục dọn trên $\ge 500$ ghế. |
| **DT08** | Chốt điểm và xét học bổng | Ch. 5 / CLO2 (+CLO1, CLO3) | Xây dựng thủ tục xét học bổng theo học kỳ với tiêu chí nhận qua tham số. | Dựa trên lược đồ `quan_ly_sinh_vien`. (1) Thủ tục chốt điểm học kỳ; (2) thủ tục xét học bổng với ngưỡng điểm, số tín chỉ tối thiểu, số suất có giá trị mặc định; (3) xử lý trường hợp đồng điểm. | Danh sách kết quả với 2 bộ tham số khác nhau và giải thích chênh lệch. |
| **DT09** | Tính lương nhân viên | Ch. 6 / CLO3 (+CLO2) | Xây dựng bộ hàm tính lương mà mức lương cơ sở, phụ cấp và biểu thuế lấy từ bảng tham số, không viết cứng trong mã. | Phạm vi: nhân viên, ngạch bậc, chấm công, bảng tham số, bảng lương. (1) Hàm tính thuế lũy tiến từng phần; (2) hàm tính thực lĩnh; (3) thủ tục lập bảng lương tháng. | Bảng đối chiếu kết quả hàm với tính tay cho $\ge 5$ nhân viên; ghi nguồn biểu thuế đã dùng. |
| **DT10** | Thống kê kết quả học tập | Ch. 6 / CLO3 (+CLO1) | Viết hàm tính điểm trung bình tích lũy hệ 10 và hệ 4, xếp loại và xếp hạng sinh viên. | Dựa trên lược đồ `quan_ly_sinh_vien`. (1) Hàm quy đổi điểm chữ và hệ 4; (2) hàm tính điểm tích lũy, chỉ lấy lần học cao nhất; (3) hàm trả về bảng xếp hạng theo lớp dùng `RANK`. | Bảng quy đổi điểm nhóm đã dùng, ghi nguồn quy chế; ca kiểm thử học lại, học cải thiện. |
| **DT11** | Khuyến mãi thương mại điện tử | Ch. 6 / CLO3 (+CLO2, CLO4) | Hàm tính giá cuối cùng khi áp dụng đồng thời nhiều chương trình khuyến mãi và mã giảm giá xử lý thứ tự ưu tiên ra sao? | Phạm vi: sản phẩm, chương trình khuyến mãi, mã giảm giá, giỏ hàng, đơn hàng. (1) Hàm tính giá sau khuyến mãi theo quy tắc cộng dồn hoặc không cộng dồn; (2) hàm kiểm tra mã giảm giá hợp lệ; (3) hàm trả về chi tiết giỏ hàng. | Bảng $\ge 8$ ca kết hợp khuyến mãi kèm giá mong đợi và giá trả về. |
| **DT12** | Danh mục và cây tổ chức nhiều cấp | Ch. 2, 6 / CLO3 (+CLO1) | Làm thế nào để truy xuất cây con, đường dẫn và độ sâu của một nút trong dữ liệu phân cấp? | Phạm vi: đơn vị tổ chức hoặc danh mục sản phẩm $\ge 4$ cấp, bảng tự tham chiếu. (1) Hàm trả về cây con dùng `WITH RECURSIVE`; (2) hàm trả về đường dẫn từ gốc; (3) trigger chặn tạo chu trình khi đổi nút cha. | Kết quả trên cây $\ge 50$ nút; ca kiểm thử tạo chu trình bị chặn. |
| **DT13** | Phí vận chuyển và ngày giao hàng | Ch. 6 / CLO3 (+CLO2) | Xây dựng hàm tính phí và ước lượng ngày giao theo khối lượng, vùng và loại dịch vụ. | Phạm vi: vùng, bảng giá cước, đơn vận, ngày nghỉ. (1) Hàm tính phí theo bậc khối lượng; (2) hàm tính ngày giao bỏ qua Chủ nhật và ngày nghỉ trong bảng; (3) thủ tục tạo đơn vận dùng hai hàm trên. | Ca kiểm thử biên tại các bậc khối lượng và qua dịp nghỉ lễ. |
| **DT14** | Lịch hẹn phòng khám | Ch. 6 / CLO3 (+CLO2, CLO4) | Làm thế nào để một hàm trả về các khung giờ còn trống của bác sĩ trong một ngày? | Phạm vi: bác sĩ, chuyên khoa, ca làm việc, bệnh nhân, lịch hẹn. (1) Hàm sinh khung giờ bằng `generate_series` và loại khung đã đặt; (2) thủ tục đặt, hủy lịch; (3) trigger chặn đặt ngoài ca làm việc. Dữ liệu bệnh nhân là dữ liệu giả lập. | Kết quả hàm cho 3 bác sĩ có lịch khác nhau trong cùng một ngày. |
| **DT15** | Thi trắc nghiệm trực tuyến | Ch. 6 / CLO3 (+CLO2) | Xây dựng hàm sinh đề ngẫu nhiên theo ma trận chủ đề và độ khó, và hàm chấm điểm bài thi. | Phạm vi: ngân hàng câu hỏi $\ge 100$ câu, đề thi, bài làm, câu trả lời. (1) Hàm sinh đề theo ma trận; (2) hàm chấm điểm; (3) hàm thống kê tỉ lệ trả lời đúng từng câu. | 5 đề sinh ra cùng ma trận, kèm truy vấn chứng minh đề đúng ma trận. |
| **DT16** | Hiệu năng hàm SQL và PL/pgSQL (đề tài thực nghiệm) | Ch. 4, 6 / CLO3 (+CLO1) | Ngôn ngữ viết hàm (SQL hay PL/pgSQL) và khai báo IMMUTABLE/STABLE/VOLATILE ảnh hưởng thế nào đến thời gian truy vấn? | Lược đồ `quan_ly_sinh_vien` với 100.000 dòng sinh bằng `generate_series`. (1) Viết cùng 3 hàm bằng hai ngôn ngữ; (2) đo bằng `EXPLAIN ANALYZE`, mỗi cấu hình chạy $\ge 5$ lần; (3) phân tích nguyên nhân chênh lệch. | Bảng số liệu đo, cấu hình máy, kịch bản tái lập được thí nghiệm. |
| **DT17** | Nhật ký kiểm toán dùng chung | Ch. 7 / CLO4 (+CLO3) | Làm thế nào để một hàm trigger duy nhất ghi lại mọi thay đổi (ai, lúc nào, trước, sau) cho nhiều bảng? | Bài toán tuỳ chọn $\ge 6$ bảng. (1) Hàm trigger ghi OLD, NEW dạng JSONB, dùng `TG_TABLE_NAME`, `TG_OP`; (2) gắn cho $\ge 4$ bảng; (3) hàm tra cứu lịch sử một bản ghi và so sánh trước, sau. | Nhật ký sau 10 thao tác hỗn hợp; đo thời gian INSERT 10.000 dòng khi bật và tắt trigger. |
| **DT18** | Tồn kho tự động | Ch. 7 / CLO4 (+CLO2) | Bộ trigger nào giữ số tồn luôn đúng khi chi tiết phiếu nhập, xuất bị thêm, sửa hoặc xóa? | Phạm vi: hàng hóa, phiếu nhập, phiếu xuất và chi tiết. (1) Trigger AFTER INSERT, UPDATE, DELETE cập nhật tồn; (2) trigger BEFORE chặn tồn âm; (3) xử lý UPDATE đổi mã hàng trong chi tiết. | Truy vấn đối soát tồn với chứng từ sau mỗi loại thao tác. |
| **DT19** | Quản lý ký túc xá | Ch. 7 / CLO4 (+CLO2) | Trigger bảo đảm sức chứa phòng, quy định giới tính phòng và số chỗ trống như thế nào? | Phạm vi: tòa nhà, phòng, sinh viên, hợp đồng, hóa đơn điện nước. (1) Trigger BEFORE INSERT kiểm tra sức chứa và giới tính; (2) trigger AFTER cập nhật số chỗ trống; (3) thủ tục chuyển phòng kích hoạt đúng các trigger. | Ca kiểm thử phòng đầy, phòng khác giới tính, chuyển phòng hợp lệ. |
| **DT20** | Lịch sử giá theo thời gian | Ch. 7 / CLO4 (+CLO3) | Làm thế nào để tra được giá của một sản phẩm tại bất kỳ thời điểm nào trong quá khứ? | Phạm vi: sản phẩm, lịch sử giá (hiệu lực từ – đến), đơn hàng. (1) Trigger ghi lịch sử và đóng khoảng hiệu lực cũ khi đổi giá; (2) hàm trả về giá tại thời điểm $t$; (3) ràng buộc hoặc trigger chặn hai khoảng hiệu lực chồng nhau. | Dòng thời gian giá của 3 sản phẩm và kết quả tra cứu tại 5 thời điểm. |
| **DT21** | Xóa mềm và cập nhật qua khung nhìn | Ch. 3, 7 / CLO4 (+CLO1) | Trigger INSTEAD OF cho phép thêm, sửa, xóa một khung nhìn nhiều bảng và biến DELETE thành xóa mềm như thế nào? | Bài toán tuỳ chọn có quan hệ cha con. (1) Khung nhìn JOIN $\ge 2$ bảng và 3 trigger INSTEAD OF; (2) trigger BEFORE DELETE chuyển thành đánh dấu xóa; (3) thủ tục khôi phục bản ghi đã xóa mềm. | So sánh hành vi cập nhật khung nhìn trước và sau khi có trigger, kèm thông báo lỗi gốc. |
| **DT22** | Khóa điểm số và nhật ký sửa điểm | Ch. 7 / CLO4 (+CLO2) | Trigger chặn sửa điểm sau khi học kỳ khóa sổ và bắt buộc ghi lý do khi sửa điểm hợp lệ như thế nào? | Dựa trên bảng `diem`, `hoc_ky` của lược đồ `quan_ly_sinh_vien`. (1) Trigger BEFORE UPDATE, DELETE kiểm tra trạng thái khóa sổ; (2) trigger AFTER ghi nhật ký sửa điểm; (3) thủ tục phúc khảo mở khóa có kiểm soát. | Ca kiểm thử sửa điểm trước và sau khóa sổ; giải thích tương tác với cột sinh `diem_tk`. |
| **DT23** | Chấm công và trigger mức câu lệnh | Ch. 7 / CLO4 (+CLO1) | Khi nạp dữ liệu chấm công hàng loạt, trigger mức câu lệnh với bảng chuyển tiếp khác trigger mức dòng ra sao về kết quả và thời gian? | Phạm vi: nhân viên, ca làm, chấm công, tổng hợp công tháng. (1) Trigger `FOR EACH ROW` cập nhật tổng hợp; (2) trigger `FOR EACH STATEMENT` dùng `REFERENCING NEW TABLE`; (3) đo thời gian nạp 50.000 dòng với mỗi cách. | Bảng số liệu đo và truy vấn chứng minh hai cách cho cùng kết quả. |
| **DT24** | Event trigger kiểm soát thay đổi cấu trúc | Ch. 7 / CLO4 (+CLO3) | Làm thế nào để ghi nhận mọi lệnh DDL và chặn DROP TABLE ngoài khung giờ bảo trì trong một CSDL? | Bài toán tuỳ chọn $\ge 6$ bảng. (1) Event trigger `ddl_command_end` ghi nhật ký DDL qua `pg_event_trigger_ddl_commands()`; (2) event trigger `sql_drop` hoặc `ddl_command_start` chặn DROP có điều kiện; (3) bảng so sánh event trigger với trigger trên bảng. | Nhật ký DDL sau $> 10$ lệnh CREATE, ALTER, DROP; ca DROP bị chặn. |
| **DT25** | Báo cáo quản trị bằng materialized view | Ch. 3, 5 / CLO1, CLO2 (+CLO3) | Khi nào nên dùng materialized view thay cho khung nhìn thường, và làm mới nó thế nào cho an toàn? | Bài toán doanh thu hoặc tuyển sinh với $\ge 100.000$ dòng giao dịch. (1) 3 materialized view tổng hợp và 3 khung nhìn thường tương ứng; (2) thủ tục `REFRESH CONCURRENTLY` (cần chỉ mục duy nhất) có ghi nhật ký lần làm mới; (3) đo thời gian truy vấn hai cách. | Bảng đo thời gian và độ trễ dữ liệu; khuyến nghị tần suất làm mới có lập luận. |
| **DT26** | Phân quyền và bảo mật mức dòng | Ch. 1, 6 / CLO1, CLO3 (+CLO2) | Làm thế nào để sinh viên chỉ xem điểm của mình và giảng viên chỉ nhập điểm lớp mình dạy? | Dựa trên lược đồ `quan_ly_sinh_vien`. (1) Tạo vai trò và GRANT theo nguyên tắc quyền tối thiểu; (2) bật Row-Level Security và viết `CREATE POLICY`; (3) hàm `SECURITY DEFINER` có đặt `search_path`, so sánh với `SECURITY INVOKER`. | Ma trận vai trò $\times$ đối tượng $\times$ quyền; log đăng nhập bằng từng vai trò cho thấy truy cập được phép và bị từ chối. |
| **DT27** | Sao lưu, phục hồi và diễn tập sự cố | Ch. 4 / CLO1 (+CLO2, CLO4) | Sau sự cố xóa nhầm dữ liệu, nhóm khôi phục về đúng thời điểm trước sự cố bằng cách nào và mất bao lâu? | CSDL của nhóm (phần lõi) trên máy cá nhân hoặc máy ảo. (1) Xây dựng phương án sao lưu: `pg_dump`, `pg_basebackup` và lưu trữ WAL; (2) diễn tập PITR về thời điểm trước lệnh xóa; (3) so sánh thời gian phục hồi và lượng dữ liệu mất của từng phương án. | Nhật ký diễn tập có mốc thời gian; truy vấn minh chứng dữ liệu sau phục hồi đúng thời điểm đích. |
| **DT28** | Bảo trì và tối ưu truy vấn | Ch. 2, 4 / CLO1 (+CLO2, CLO3) | Với 5 truy vấn chậm nhất của hệ thống, chỉ mục, viết lại truy vấn và VACUUM/ANALYZE cải thiện bao nhiêu? | CSDL $\ge 500.000$ dòng sinh bằng `generate_series`. (1) Xác định truy vấn chậm bằng `EXPLAIN ANALYZE`; (2) tối ưu từng truy vấn và đo lại; (3) thủ tục bảo trì định kỳ ghi nhật ký trạng thái bảng (`pg_stat_user_tables`). | Kế hoạch thực thi trước và sau, bảng thời gian đo với $\ge 5$ lần chạy. |
| **DT29** | Giao dịch đồng thời và mức cô lập | Ch. 1, 5 / CLO2 (+CLO1) | Hai người cùng đặt chỗ cuối cùng thì mỗi mức cô lập cho kết quả gì, và thủ tục cần xử lý ra sao? | Bài toán đặt chỗ (xe khách, sự kiện...). (1) Tái hiện bằng 2 phiên `psql` ở `READ COMMITTED`, `REPEATABLE READ`, `SERIALIZABLE`; (2) thủ tục đặt chỗ xử lý lỗi serialization failure và thử lại có giới hạn; (3) so sánh với cách khóa bằng `SELECT FOR UPDATE`. | Bảng dòng thời gian hai phiên cho từng mức cô lập; ảnh chụp hoặc log từng bước. |
| **DT30** | Chuyển đổi T-SQL sang PL/pgSQL | Ch. 5–7 / CLO2, CLO3, CLO4 | Những cấu trúc nào của thủ tục, hàm, trigger trong SQL Server phải viết lại khác đi khi chuyển sang PostgreSQL 18? | Bộ mã T-SQL mẫu do giảng viên cung cấp **[CẦN BỔ SUNG]**, gồm $\ge 3$ thủ tục, 3 hàm, 3 trigger. (1) Chuyển đổi và chạy được trên PostgreSQL 18; (2) bảng đối chiếu cú pháp và hành vi (`OUTPUT`, `inserted`/`deleted`, `TRY...CATCH`...); (3) kiểm thử kết quả tương đương trên cùng dữ liệu. | Bảng đối chiếu $\ge 15$ cấu trúc có dẫn tài liệu PostgreSQL 18; bảng kết quả hai hệ thống. |

*Với DT30, phần lõi về thủ tục, hàm, trigger được tính bằng chính các đối tượng đã chuyển đổi.*

---

## Yêu cầu báo cáo chung

Mỗi nhóm nộp một báo cáo viết, một thư mục mã nguồn chạy được và trình bày có demo trực tiếp. Hạn nộp và kênh nộp: `itedu.com.vn`, nộp vào ngày thi cuối kỳ sau khi báo cáo xong.

### Cấu trúc báo cáo viết

Khổ A4, Times New Roman 13, 20–35 trang chưa kể phụ lục. Mã nguồn dài đặt ở phụ lục, thân bài chỉ trích đoạn chính.

1. **Bìa và bảng phân công:** mã và tên đề tài, danh sách thành viên, bảng phân công (mẫu bên dưới).
2. **Phân tích bài toán:** mô tả nghiệp vụ, danh sách quy tắc nghiệp vụ đánh số R1, R2...
3. **Thiết kế CSDL:** sơ đồ ERD, lược đồ quan hệ, ràng buộc toàn vẹn.
4. **Cài đặt:** truy vấn và khung nhìn (CLO1), thủ tục (CLO2), hàm (CLO3), trigger (CLO4). Mỗi đối tượng ghi mục đích, quy tắc R nào được hiện thực, đoạn mã chính và bảng kiểm thử.
5. **Nội dung trọng tâm:** trả lời câu hỏi trọng tâm của đề tài bằng lập luận, số liệu hoặc bảng đối chiếu, kèm minh chứng riêng đã nêu trong danh mục.
6. **Kết luận:** kết quả đạt được, hạn chế, hướng mở rộng.
7. **Tài liệu tham khảo và phụ lục:** ghi rõ mục tài liệu PostgreSQL 18 đã dùng; phụ lục mã nguồn đầy đủ.

### Gói nộp bài

Mỗi nhóm nộp một tệp `NhomXX_DTyy.zip` ($XX = \text{số nhóm}$, $yy = \text{mã đề tài}$, ví dụ `Nhom07_DT12.zip`) bao gồm:

* Báo cáo dạng PDF.
* Thư mục `src/` gồm `01_schema.sql`, `02_data.sql`, `03_queries_views.sql`, `04_procedures.sql`, `05_functions.sql`, `06_triggers.sql`, `07_tests.sql` và `README.md` hướng dẫn chạy theo thứ tự. Chạy tuần tự trên CSDL trống phải không lỗi.
* Tệp sao lưu `.backup` tạo bằng `pg_dump -Fc`.
* Slide trình bày và nhật ký làm việc nhóm.

### Thuyết trình (15 phút trình bày + 5 phút vấn đáp)

* 10 phút trình bày, 5 phút demo trực tiếp trên PostgreSQL 18 hoặc một chương trình hoàn chỉnh, 5 phút vấn đáp.
* Mọi thành viên đều trình bày một phần. Giảng viên hỏi mỗi thành viên ít nhất 1 câu về đối tượng do chính họ viết, ví dụ giải thích một dòng mã hoặc sửa nhanh một điều kiện.

### Ghi nhận phần việc của từng thành viên

* Bảng phân công trong báo cáo, có xác nhận của cả nhóm.
* Mỗi thủ tục, hàm, trigger có chú thích `-- Tac gia: <họ tên>` ngay trên lệnh `CREATE`.
* Nhật ký nhóm ghi tối thiểu mỗi tuần một lần: ngày, nội dung, người thực hiện. Nếu dùng Git, nộp kèm lịch sử commit.

| Thành viên (MSSV) | Phần việc và đối tượng phụ trách | Mục báo cáo phụ trách | Mức đóng góp nhóm thống nhất (%) |
| :--- | :--- | :--- | :--- |
| Nguyễn Văn A (...) | Ví dụ: thủ tục `sp_lap_hoa_don`, trigger `trg_chan_ton_am` | Mục 4.2, 5 | 25 |

---

## Rubric chung (thang 10)

Tổng 10 điểm gồm 9 điểm phần nhóm và 1 điểm cá nhân. Các tiêu chí CLO2–4 dùng ba mức của rubric RH3 trong đề cương: phát biểu được cú pháp, viết và thực thi được đối tượng đơn giản, viết và thực thi được đối tượng phức tạp.

| # | Tiêu chí | CLO | Điểm tối đa | Mức tốt ($\ge 80\%$ điểm) | Mức đạt (50–79%) | Chưa đạt ($< 50\%$) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | Thiết kế CSDL, truy vấn và khung nhìn | CLO1 | 1,5 | Đủ phần lõi; ràng buộc phản ánh đúng quy tắc nghiệp vụ; truy vấn và khung nhìn cho kết quả đúng và phục vụ nghiệp vụ | Đủ số lượng; còn thiếu ràng buộc hoặc 1–2 truy vấn sai | Thiếu bảng, khóa hoặc nhiều truy vấn sai |
| 2 | Thủ tục lưu trữ | CLO2 | 1,5 | $\ge 3$ thủ tục chạy đúng, có ít nhất 1 thủ tục phức tạp (nhiều bước, xử lý lỗi, bảo đảm toàn vẹn giao dịch) | Thủ tục đơn giản chạy đúng; chưa xử lý lỗi hoặc chưa dùng tham số mặc định, INOUT | Chỉ trình bày được cú pháp; thủ tục lỗi hoặc không chạy |
| 3 | Hàm do người dùng định nghĩa | CLO3 | 1,5 | $\ge 3$ hàm chạy đúng, có hàm trả về bảng và ít nhất 1 hàm phức tạp; khai báo IMMUTABLE/STABLE/VOLATILE có giải thích | Hàm đơn giản chạy đúng; thiếu hàm trả về bảng hoặc khai báo không phù hợp | Chỉ trình bày được cú pháp; hàm lỗi hoặc trả kết quả sai |
| 4 | Bẫy sự kiện | CLO4 | 1,5 | $\ge 3$ trigger bao phủ INSERT, UPDATE, DELETE và BEFORE, AFTER; chặn đúng vi phạm bằng OLD/NEW; không gây lặp vô hạn | Trigger đơn giản chạy đúng; chưa bao phủ đủ sự kiện hoặc bỏ sót trường hợp UPDATE | Chỉ trình bày được cú pháp; trigger lỗi hoặc làm sai dữ liệu |
| 5 | Giải quyết câu hỏi trọng tâm | CLO theo đề tài | 1,5 | Trả lời trực tiếp câu hỏi; đủ minh chứng riêng; số liệu hoặc lập luận tái lập được | Trả lời một phần; minh chứng chưa đủ hoặc chưa tái lập được | Không trả lời câu hỏi trọng tâm hoặc thiếu minh chứng |
| 6 | Kiểm thử và khả năng tái lập | CLO2–4 | 0,5 | Script chạy tuần tự không lỗi; tệp sao lưu phục hồi được; đủ 2 ca kiểm thử mỗi đối tượng | Chạy được sau chỉnh sửa nhỏ; thiếu một số ca kiểm thử | Không chạy được hoặc không có kiểm thử |
| 7 | Báo cáo viết và trình bày | — | 1,0 | Đúng cấu trúc; thuật ngữ nhất quán; có nguồn; demo thành công, đúng thời lượng | Đủ nội dung nhưng trình bày rời rạc hoặc demo lỗi nhỏ | Thiếu chương, sao chép không ghi nguồn hoặc demo thất bại |
| 8 | Đóng góp và vấn đáp cá nhân (chấm riêng từng người) | CLO2–4 | 1,0 | Là tác giả đối tượng được ghi nhận; giải thích và sửa được mã của mình | Giải thích được nhưng chưa sửa được mã | Không giải thích được phần mình đứng tên |

$$\text{Điểm cá nhân} = \text{điểm tiêu chí 1–7 của nhóm} \times \text{hệ số đóng góp} + \text{điểm tiêu chí 8}.$$

Đề xuất hệ số đóng góp bằng 1,0 mặc định, giảm xuống 0,5–0,8 khi bảng phân công, chú thích tác giả và vấn đáp cho thấy thành viên đóng góp rõ rệt ít hơn. Nếu sinh viên không giải thích được bất kỳ phần mã hoặc cấu hình nào mình khai là tác giả, hoặc tỷ lệ đóng góp dưới 10%, GV giới hạn điểm cá nhân tối đa 5,0.