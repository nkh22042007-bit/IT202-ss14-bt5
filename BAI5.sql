

DROP PROCEDURE IF EXISTS proc_automated_hospital_admission;



-- KIẾM GIƯỜNG TRỐNG TRONG 1 KHOA
DELIMITER //
CREATE PROCEDURE find_empty_bed(p_dept_id INT, OUT p_Found_empty_bed INT)
BEGIN
	SELECT bed_id INTO p_Found_empty_bed
    FROM beds 
    WHERE dept_id = p_dept_id AND patient_id IS NULL 
    LIMIT 1;
END //
DELIMITER ;

CALL find_empty_bed(2, @p_Found_empty_bed);

SELECT @p_Found_empty_bed 'EMPTY_BED';


-- TỰ ĐỘNG HÓA QUY TRÌNH NHẬP VIỆN
DELIMITER //
CREATE PROCEDURE proc_automated_hospital_admission(p_patient_id INT, p_employee_id INT, p_admission_time TIMESTAMP, p_dept_id INT, OUT p_result_message VARCHAR(255))
BEGIN
	-- khai báo các biến local
    DECLARE v_empty_bed INT;
	DECLARE v_patient_staying INT DEFAULT 0;
    DECLARE v_dept_exists INT DEFAULT 0;
    DECLARE v_new_appointment_id INT;
    
    -- bắt đầu transaction
    START TRANSACTION;
    
    -- KIỂM TRA KHOA CÓ TỒN TẠI KHÔNG
    SELECT COUNT(dept_id) INTO v_dept_exists
    FROM departments
    WHERE dept_id = p_dept_id;
    
    IF v_dept_exists = 0 THEN
		ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Từ chối: Khoa không tồn tại';
	END IF;
    
    -- KIỂM TRA BỆNH NHÂN CÓ ĐANG NẰM GIƯỜNG NÀO KHÔNG
    SELECT COUNT(patient_id) INTO v_patient_staying 
    FROM beds
    WHERE patient_id = p_patient_id;
    
    IF v_patient_staying > 0 THEN
		ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Từ chối: bệnh nhân hiện đang lưu trú';
	END IF;
    
    -- KIỂM TRA KHOA CÓ CÒN GIƯỜNG HAY KHÔNG
    CALL find_empty_bed(p_dept_id, v_empty_bed);
    
    IF v_empty_bed IS NULL THEN
    ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Từ chối: Khoa hiện đã hết giường ';
	END IF;
	
    
    -- tạo appointment_id tự động
    SELECT IFNULL(MAX(appointment_id), 0) + 1
	INTO v_new_appointment_id
	FROM appointments;
        
    -- TẠO LỊCH KHÁM MỚI	
    -- tạo lịch khám mới
	INSERT INTO appointments(
		appointment_id,
		patient_id, 
		doctor_id, 
		appointment_date, 
		status
	)
	VALUES(
		v_new_appointment_id,
		p_patient_id, 
		p_employee_id, 
		p_admission_time, 
		'ADMITTED'
	);
    
    -- gán giường bệnh mới cho bệnh nhân
    
    UPDATE beds
    SET patient_id = p_patient_id
    WHERE bed_id = v_empty_bed;
    
    COMMIT;
    
    SET p_result_message = CONCAT(
        'Nhập viện thành công. Mã lịch khám: ',
        v_new_appointment_id,
        ', Mã giường: ',
        v_empty_bed
    );
    
    
END //

DELIMITER ;

-- ==============================================================
-- TEST CASE 1: NHẬP VIỆN THÀNH CÔNG
-- Bệnh nhân số 3 (chưa có giường) + Bác sĩ 201 (Dr. Hoàng Minh) + Khoa 1 (đang còn giường)
-- ==============================================================
CALL proc_automated_hospital_admission(3, 201, NOW(), 1, @message);
SELECT @message AS result_message;


-- ==============================================================
-- TEST CASE 2: BẪY KHOA KHÔNG TỒN TẠI
-- Dùng mã khoa 999 (chắc chắn không có trong bệnh viện)
-- ==============================================================
CALL proc_automated_hospital_admission(4, 201, NOW(), 999, @message);
SELECT @message AS result_message;


-- ==============================================================
-- TEST CASE 3: BẪY BỆNH NHÂN ĐANG NỘI TRÚ
-- Lấy lại chính Bệnh nhân số 3 (người vừa nhập viện thành công ở Test Case 1) 
-- bắt đi nhập viện thêm một lần nữa để test bẫy!
-- ==============================================================
CALL proc_automated_hospital_admission(3, 201, NOW(), 1, @message);
SELECT @message AS result_message;


-- ==============================================================
-- TEST CASE 4: BẪY HẾT GIƯỜNG TRỐNG
-- Dùng mã Khoa 2 (khoa này tui thấy ở dòng log 36 trong máy ông đã báo hết giường)
-- ==============================================================
CALL proc_automated_hospital_admission(5, 201, NOW(), 2, @message);
SELECT @message AS result_message;