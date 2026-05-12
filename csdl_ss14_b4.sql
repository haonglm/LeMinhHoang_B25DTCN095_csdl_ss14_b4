use rikkeiclinicdb;

-- cần 3 tham số là p_patient_id, p_payment_amount, p_status_message 
-- có 2 chiến lược:
-- Đặc điểm     | Chiến lược 1: Dùng Exception                                |Chiến lược 2: Validation
-- Cơ chế       | Chạy lệnh UPDATE ngay, đợi lỗi hệ thống phát ra mới xử lý   | Kiểm tra số dư và số tiền đầu vào trước khi thực hiện bất kỳ lệnh UPDATE nào
-- Ưu điểm      | Code ngắn gọn, ít logic kiểm tra                            | Tuyệt đối an toàn. Tránh được việc thực thi các lệnh ghi dữ liệu không cần thiết
-- Nhược điểm   | Khó bắt được các lỗi logic nghiệp vụ                        | Code dài hơn một chút do phải viết thêm các câu lệnh IF
-- Tính ứng dụng| Phù hợp với các lỗi hệ thống thuần túy                      | Tối ưu cho tài chính, ngăn chặn sai sót từ người dùng và logic nghiệp vụ

-- em sẽ chọn chiến lược 2 để đảm bảo tính minh bạch và an toàn nhất cho tiền của bệnh nhân

-- *) thiết kế luồng xử lý
-- 1.khởi tạo Bắt đầu giao dịch bằng lệnh START TRANSACTION
-- 2.Kiểm tra đầu vào: Nếu số tiền thanh toán <= 0, hủy giao dịch và báo lỗi "Số tiền không hợp lệ".
-- 3.Đối chiếu dữ liệu: Lấy số dư ví của bệnh nhân. Nếu số dư < số tiền thanh toán, hủy giao dịch và báo lỗi "Số dư không đủ".
-- 4.Thực thi đồng bộ:
-- 		Trừ tiền trong bảng Wallets.
--  	Giảm trừ công nợ trong bảng Patient_Invoices.
-- 5.Xác nhận: Nếu không có lỗi nào phát sinh, thực hiện COMMIT để lưu vĩnh viễn.
-- 6.Nếu gặp lỗi bất ngờ hoặc vi phạm logic, thực hiện ROLLBACK.

DROP PROCEDURE IF EXISTS ProcessPayment;
DELIMITER //
CREATE PROCEDURE ProcessPayment(
    IN p_patient_id INT,
    IN p_payment_amount DECIMAL(18,2),
    OUT p_status_message VARCHAR(255)
)
BEGIN
    DECLARE v_balance DECIMAL(18,2);
    -- Bắt đầu giao dịch
    START TRANSACTION;

    -- Kiểm tra lỗi dữ liệu đầu vào (Số tiền âm)
    IF p_payment_amount <= 0 THEN
        SET p_status_message = 'Thất bại: Số tiền thanh toán phải lớn hơn 0';
        ROLLBACK;
    ELSE
        -- Truy xuất số dư ví hiện tại
        SELECT balance INTO v_balance FROM Wallets WHERE patient_id = p_patient_id;

        -- Kiểm tra logic "Cháy ví"
        IF v_balance < p_payment_amount THEN
            SET p_status_message = 'Thất bại: Số dư ví không đủ để thanh toán';
            ROLLBACK;
        ELSE
            -- Thực thi cập nhật đồng bộ
            -- Trừ tiền ví
            UPDATE Wallets 
            SET balance = balance - p_payment_amount 
            WHERE patient_id = p_patient_id;

            -- Giảm công nợ
            UPDATE Patient_Invoices 
            SET total_due = total_due - p_payment_amount,
                last_updated = CURRENT_TIMESTAMP
            WHERE patient_id = p_patient_id;

            -- Xác nhận giao dịch thành công
            COMMIT;
            SET p_status_message = 'Thành công: Đã thanh toán viện phí';
        END IF;
    END IF;
END //
DELIMITER ;

-- TRƯỜNG HỢP 1: Giao dịch hợp lệ 
SET @msg1 = '';
CALL ProcessPayment(1, 200000.00, @msg1);
SELECT @msg1 AS 'Case_1_Result';

-- Kiểm tra ví còn 300k, nợ còn 1tr3
SELECT balance FROM Wallets WHERE patient_id = 1;
SELECT total_due FROM Patient_Invoices WHERE patient_id = 1;

-- TRƯỜNG HỢP 2: Chặn lỗi khi số dư không đủ
SET @msg2 = '';
CALL ProcessPayment(1, 1000000.00, @msg2);
SELECT @msg2 AS 'Case_2_Result';

-- Kiểm tra ví vẫn giữ nguyên 300k từ Case 1
SELECT balance FROM Wallets WHERE patient_id = 1;

-- TRƯỜNG HỢP 3: lỗi truyền số tiền âm
SET @msg3 = '';
CALL ProcessPayment(1, -50000.00, @msg3);
SELECT @msg3 AS 'Case_3_Result';