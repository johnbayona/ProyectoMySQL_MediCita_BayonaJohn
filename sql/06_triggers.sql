USE medicita_ips;
DROP TRIGGER IF EXISTS trg_vital_signs_before_insert;
DELIMITER $$
CREATE TRIGGER trg_vital_signs_before_insert BEFORE INSERT ON vital_signs FOR EACH ROW BEGIN IF NOT(NEW.systolic BETWEEN 60 AND 260 AND NEW.diastolic BETWEEN 30 AND 160 AND NEW.diastolic<NEW.systolic AND NEW.temperature BETWEEN 30 AND 45 AND NEW.heart_rate BETWEEN 20 AND 250) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Signos vitales fuera de rango'; END IF;
END$$
DELIMITER ;
DROP TRIGGER IF EXISTS trg_invoices_before_delete;
DELIMITER $$
CREATE TRIGGER trg_invoices_before_delete BEFORE DELETE ON invoices FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Las facturas no se borran: anúlela'$$
DELIMITER ;
DROP TRIGGER IF EXISTS trg_appointments_after_update;
DELIMITER $$
CREATE TRIGGER trg_appointments_after_update AFTER UPDATE ON appointments FOR EACH ROW BEGIN
IF NEW.status<>OLD.status THEN INSERT INTO appointment_history(appointment_id,old_status,new_status,changed_at,actor) VALUES(NEW.id,OLD.status,NEW.status,NEW.changed_at,NEW.actor); END IF; END$$
DELIMITER ;
DROP TRIGGER IF EXISTS trg_payments_after_insert;
DELIMITER $$
CREATE TRIGGER trg_payments_after_insert AFTER INSERT ON payments FOR EACH ROW BEGIN
DECLARE v_total DECIMAL(12,2); DECLARE v_patient DECIMAL(12,2); DECLARE v_ins DECIMAL(12,2); DECLARE v_p DECIMAL(12,2); DECLARE v_i DECIMAL(12,2); DECLARE v_state VARCHAR(12);
SELECT total,patient_share,insurer_share,status INTO v_total,v_patient,v_ins,v_state FROM invoices WHERE id=NEW.invoice_id FOR UPDATE;
SELECT COALESCE(SUM(IF(payer='PACIENTE',amount,0)),0),COALESCE(SUM(IF(payer='ASEGURADORA',amount,0)),0) INTO v_p,v_i FROM payments WHERE invoice_id=NEW.invoice_id;
IF v_state='ANULADA' OR v_p>v_patient OR v_i>v_ins THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Abono supera la parte debida o factura anulada'; END IF;
UPDATE invoices SET status=IF(v_p+v_i=v_total,'PAGADA',IF(v_state='VENCIDA','VENCIDA','PARCIAL')) WHERE id=NEW.invoice_id; END$$
DELIMITER ;
DROP TRIGGER IF EXISTS trg_prescription_items_before_insert;
DELIMITER $$
CREATE TRIGGER trg_prescription_items_before_insert BEFORE INSERT ON prescription_items FOR EACH ROW BEGIN
IF EXISTS(SELECT 1 FROM prescriptions f JOIN encounters e ON e.id=f.encounter_id JOIN appointments a ON a.id=e.appointment_id JOIN patient_allergies g ON g.patient_id=a.patient_id JOIN medications m ON m.ingredient_id=g.ingredient_id WHERE f.id=NEW.prescription_id AND m.id=NEW.medication_id) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Alergia al principio activo: fórmula rechazada'; END IF;
END$$
DELIMITER ;
CALL sp_agendar_cita(11,1,1,1,1,'2026-11-13 10:00','recepcion.demo',@ca);
UPDATE appointments SET status='ATENDIDA',actor='medico.demo',changed_at='2026-11-13 10:20' WHERE id=@ca;
SELECT * FROM appointment_history WHERE appointment_id=@ca ORDER BY id;
INSERT INTO encounters(appointment_id,seen_at) VALUES(@ca,'2026-11-13 10:00'); SET @ee=LAST_INSERT_ID();
INSERT INTO encounter_diagnoses(encounter_id,diagnosis_id,is_primary) VALUES(@ee,1,1);
INSERT INTO encounter_services(encounter_id,service_id,quantity) VALUES(@ee,1,1);
CALL sp_facturar_atencion(@ee,'2026-11-30',@ff);
SELECT id,total,patient_share,insurer_share FROM invoices WHERE id=@ff;
INSERT INTO vital_signs(encounter_id,systolic,diastolic,heart_rate,temperature,weight_kg,height_cm) VALUES(@ee,125,80,72,36.5,70,170);
START TRANSACTION;
INSERT INTO payments(invoice_id,amount,paid_on,method) VALUES(@ff,1000,'2026-11-30','PSE');
SELECT status,fn_saldo_factura(@ff) saldo FROM invoices WHERE id=@ff;
ROLLBACK;
START TRANSACTION;
INSERT INTO prescription_items(prescription_id,medication_id,dose,frequency,days) VALUES(1,3,'Simulada','Diaria',1);
ROLLBACK;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Sistólica inválida
 INSERT INTO vital_signs(encounter_id,systolic,diastolic,heart_rate,temperature,weight_kg,height_cm) VALUES(@ee,1200,80,72,36.5,70,170);
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Sistólica inválida' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Borrado prohibido
 DELETE FROM invoices WHERE id=4;
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Borrado prohibido' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Abono a anulada
 INSERT INTO payments(invoice_id,amount,paid_on,method) VALUES(4,1,'2026-11-30','PSE');
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Abono a anulada' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Alergia por principio
 INSERT INTO prescription_items(prescription_id,medication_id,dose,frequency,days) VALUES(1,1,'Simulada','Diaria',1);
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Alergia por principio' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
