USE medicita_ips;
DROP PROCEDURE IF EXISTS sp_registrar_paciente;
DELIMITER $$
CREATE PROCEDURE sp_registrar_paciente(p_tipo VARCHAR(12),p_numero VARCHAR(25),p_nombre VARCHAR(90),p_apellido VARCHAR(90),p_nacimiento DATE,p_sexo VARCHAR(12),p_direccion VARCHAR(90),p_ciudad VARCHAR(90),p_email VARCHAR(120),p_telefono VARCHAR(22),OUT p_paciente_id BIGINT)
BEGIN
DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
START TRANSACTION;
IF EXISTS(SELECT 1 FROM patients WHERE doc_type=p_tipo AND doc_no=p_numero) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Documento repetido'; END IF;
INSERT INTO patients(doc_type,doc_no,first_name,last_name,birth_date,sex,address,city,email) VALUES(p_tipo,p_numero,p_nombre,p_apellido,p_nacimiento,p_sexo,p_direccion,p_ciudad,p_email);
SET p_paciente_id=LAST_INSERT_ID(); INSERT INTO patient_phones(patient_id,phone,is_primary) VALUES(p_paciente_id,p_telefono,1); COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_cancelar_cita;
DELIMITER $$
CREATE PROCEDURE sp_cancelar_cita(p_cita BIGINT,p_motivo BIGINT,p_responsable VARCHAR(90),p_fecha DATETIME)
BEGIN
DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
START TRANSACTION;
IF NOT EXISTS(SELECT 1 FROM cancellation_reasons WHERE id=p_motivo) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Falta motivo válido'; END IF;
UPDATE appointments SET status='CANCELADA',reason_id=p_motivo,actor=p_responsable,changed_at=p_fecha WHERE id=p_cita AND status IN ('PROGRAMADA','CONFIRMADA');
IF ROW_COUNT()<>1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se puede cancelar esta cita'; END IF;
COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_agendar_cita;
DELIMITER $$
CREATE PROCEDURE sp_agendar_cita(p_paciente BIGINT,p_medico BIGINT,p_especialidad BIGINT,p_consultorio BIGINT,p_tipo_cita BIGINT,p_inicio DATETIME,p_responsable VARCHAR(90),OUT p_cita_id BIGINT)
BEGIN
DECLARE v_min INT; DECLARE v_end DATETIME; DECLARE v_lock BIGINT; DECLARE v_site BIGINT;
DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
START TRANSACTION;
SELECT id INTO v_lock FROM doctors WHERE id=p_medico FOR UPDATE;
SELECT site_id INTO v_site FROM rooms WHERE id=p_consultorio FOR UPDATE;
SELECT minutes INTO v_min FROM appointment_types WHERE id=p_tipo_cita;
SET v_end=TIMESTAMPADD(MINUTE,v_min,p_inicio);
IF v_min IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Tipo de cita desconocido'; END IF;
IF NOT EXISTS(SELECT 1 FROM doctor_specialties WHERE doctor_id=p_medico AND specialty_id=p_especialidad) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Especialidad no habilitada'; END IF;
IF NOT EXISTS(SELECT 1 FROM doctor_sites WHERE doctor_id=p_medico AND site_id=v_site) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Sede no habilitada'; END IF;
IF NOT fn_medico_disponible(p_medico,p_inicio,v_min) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Médico no disponible'; END IF;
IF NOT EXISTS(SELECT 1 FROM schedules WHERE doctor_id=p_medico AND room_id=p_consultorio AND weekday_no=WEEKDAY(p_inicio) AND starts<=TIME(p_inicio) AND ends>=TIME(v_end)) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Horario no corresponde al consultorio'; END IF;
IF EXISTS(SELECT 1 FROM appointments WHERE room_id=p_consultorio AND status<>'CANCELADA' AND starts_at<v_end AND ends_at>p_inicio) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Consultorio ocupado'; END IF;
INSERT INTO appointments(patient_id,doctor_id,specialty_id,room_id,type_id,starts_at,ends_at,actor,changed_at) VALUES(p_paciente,p_medico,p_especialidad,p_consultorio,p_tipo_cita,p_inicio,v_end,p_responsable,CURRENT_TIMESTAMP);
SET p_cita_id=LAST_INSERT_ID(); INSERT INTO appointment_history(appointment_id,new_status,actor,changed_at) VALUES(p_cita_id,'PROGRAMADA',p_responsable,CURRENT_TIMESTAMP); COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_facturar_atencion;
DELIMITER $$
CREATE PROCEDURE sp_facturar_atencion(p_atencion BIGINT,p_fecha DATE,OUT p_factura_id BIGINT)
BEGIN
DECLARE v_date DATE; DECLARE v_patient BIGINT; DECLARE v_plan BIGINT; DECLARE v_ins BIGINT; DECLARE v_n INT; DECLARE v_total DECIMAL(12,2); DECLARE v_pct DECIMAL(5,2);
DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
START TRANSACTION;
SELECT DATE(e.seen_at),a.patient_id INTO v_date,v_patient FROM encounters e JOIN appointments a ON a.id=e.appointment_id WHERE e.id=p_atencion FOR UPDATE;
IF v_patient IS NULL OR p_fecha<v_date THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Atención o fecha de emisión inválida'; END IF;
IF (SELECT COUNT(*) FROM encounter_diagnoses WHERE encounter_id=p_atencion AND is_primary)=0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Falta diagnóstico principal al facturar'; END IF;
IF EXISTS(SELECT 1 FROM invoices WHERE encounter_id=p_atencion) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Atención ya facturada'; END IF;
SELECT COUNT(*),MAX(plan_id),MAX(insurer_id) INTO v_n,v_plan,v_ins FROM affiliations WHERE patient_id=v_patient AND starts_on<=v_date AND (ends_on IS NULL OR ends_on>=v_date);
IF v_n>1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Afiliaciones superpuestas'; END IF;
IF v_n=0 THEN SELECT id INTO v_plan FROM plans WHERE code='PARTICULAR'; END IF;
SELECT copay_pct INTO v_pct FROM plans WHERE id=v_plan;
INSERT INTO invoices(encounter_id,insurer_id,plan_id,issued_on,total,patient_share,insurer_share,status) VALUES(p_atencion,v_ins,v_plan,p_fecha,0,0,0,'PENDIENTE'); SET p_factura_id=LAST_INSERT_ID();
INSERT INTO invoice_items(invoice_id,service_id,quantity,unit_price) SELECT p_factura_id,service_id,quantity,fn_tarifa_vigente(service_id,v_plan,v_date) FROM encounter_services WHERE encounter_id=p_atencion;
IF ROW_COUNT()=0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La atención no tiene servicios'; END IF;
SELECT SUM(quantity*unit_price) INTO v_total FROM invoice_items WHERE invoice_id=p_factura_id;
UPDATE invoices SET total=v_total,patient_share=ROUND(v_total*v_pct/100,2),insurer_share=v_total-ROUND(v_total*v_pct/100,2) WHERE id=p_factura_id; COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_reporte_produccion;
DELIMITER $$
CREATE PROCEDURE sp_reporte_produccion(p_desde DATE,p_hasta DATE)
BEGIN
DECLARE v_done BOOLEAN DEFAULT FALSE; DECLARE v_doc BIGINT; DECLARE v_cur CURSOR FOR SELECT id FROM doctors ORDER BY id;
DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done=TRUE;
IF p_desde IS NULL OR p_hasta IS NULL OR p_hasta<p_desde THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Intervalo inválido'; END IF;
DROP TEMPORARY TABLE IF EXISTS tmp_production;
CREATE TEMPORARY TABLE tmp_production(doctor_id BIGINT,visits INT,billed DECIMAL(12,2),average_per_visit DECIMAL(12,2));
OPEN v_cur; read_loop: LOOP FETCH v_cur INTO v_doc; IF v_done THEN LEAVE read_loop; END IF;
INSERT INTO tmp_production SELECT v_doc,COUNT(*),COALESCE(SUM(f.total),0),COALESCE(ROUND(SUM(f.total)/NULLIF(COUNT(*),0),2),0) FROM encounters e JOIN appointments a ON a.id=e.appointment_id LEFT JOIN invoices f ON f.encounter_id=e.id AND f.status<>'ANULADA' WHERE a.doctor_id=v_doc AND e.seen_at>=p_desde AND e.seen_at<DATE_ADD(p_hasta,INTERVAL 1 DAY);
END LOOP; CLOSE v_cur; SELECT * FROM tmp_production ORDER BY doctor_id; DROP TEMPORARY TABLE tmp_production;
END$$
DELIMITER ;
CALL sp_registrar_paciente('CC','QA','Eva','Ensayo','1990-01-01','F','Sector demo','Girón',NULL,'SIM-QA',@pid);
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Documento duplicado
 CALL sp_registrar_paciente('CC','QA','Eva','Ensayo','1990-01-01','F','Sector demo','Girón',NULL,'SIM-QA',@pid);
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Documento duplicado' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
CALL sp_agendar_cita(@pid,1,1,1,1,'2026-12-03 08:00','operador.demo',@cid);
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Reserva superpuesta
 CALL sp_agendar_cita(@pid,1,1,1,1,'2026-12-03 08:00','operador.demo',@cid);
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Reserva superpuesta' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
CALL sp_cancelar_cita(@cid,1,'operador.demo','2026-12-02');
-- T3 aún no está instalado: registrar la transición de esta prueba inicial.
INSERT INTO appointment_history(appointment_id,old_status,new_status,actor,changed_at) SELECT id,'PROGRAMADA',status,actor,changed_at FROM appointments WHERE id=@cid;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Ya cancelada
 CALL sp_cancelar_cita(@cid,1,'operador.demo','2026-12-02');
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Ya cancelada' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Doble facturación
 CALL sp_facturar_atencion(1,'2026-11-30',@fid);
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Doble facturación' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
CALL sp_reporte_produccion('2026-11-01','2026-11-30');
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Rango invertido
 CALL sp_reporte_produccion('2026-12-01','2026-11-01');
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Rango invertido' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
