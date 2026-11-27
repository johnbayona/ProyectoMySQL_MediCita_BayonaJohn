USE medicita_ips;
DROP PROCEDURE IF EXISTS sp_anular_factura;
DELIMITER $$
CREATE PROCEDURE sp_anular_factura(p_factura BIGINT,p_fecha DATE,p_motivo VARCHAR(200))
BEGIN
DECLARE v_state VARCHAR(12); DECLARE v_issue DATE;
DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
START TRANSACTION;
SELECT status,issued_on INTO v_state,v_issue FROM invoices WHERE id=p_factura FOR UPDATE;
IF v_state IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Factura inexistente'; END IF;
IF v_state='ANULADA' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Factura ya anulada'; END IF;
IF p_motivo IS NULL OR TRIM(p_motivo)='' OR p_fecha IS NULL OR p_fecha<v_issue THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Indique fecha y motivo válidos'; END IF;
IF EXISTS(SELECT 1 FROM payments WHERE invoice_id=p_factura) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Factura con abonos'; END IF;
UPDATE invoices SET status='ANULADA',void_date=p_fecha,void_reason=p_motivo WHERE id=p_factura; COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Factura con abonos
 CALL sp_anular_factura(2,'2026-11-30','Ensayo');
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Factura con abonos' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
SET @ultima=(SELECT MAX(id) FROM invoices);
CALL sp_anular_factura(@ultima,'2026-11-30','Cierre de prueba sin abonos');

-- Entradas controladas auxiliares: no cuentan entre P1–P5.
DROP PROCEDURE IF EXISTS sp_guardar_encuesta;
DELIMITER $$
CREATE PROCEDURE sp_guardar_encuesta(p_cita BIGINT,p_nota INT,p_comentario VARCHAR(240))
BEGIN
 IF NOT EXISTS(SELECT 1 FROM appointments WHERE id=p_cita AND status='ATENDIDA') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo se encuesta una cita atendida'; END IF;
 INSERT INTO surveys(appointment_id,score,comment) VALUES(p_cita,p_nota,p_comentario);
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_alta_afiliacion;
DELIMITER $$
CREATE PROCEDURE sp_alta_afiliacion(p_paciente BIGINT,p_aseguradora BIGINT,p_plan BIGINT,p_inicio DATE,p_fin DATE)
BEGIN
 DECLARE v_lock BIGINT;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
 START TRANSACTION;
 SELECT id INTO v_lock FROM patients WHERE id=p_paciente FOR UPDATE;
 IF EXISTS(SELECT 1 FROM affiliations WHERE patient_id=p_paciente AND starts_on<=COALESCE(p_fin,'9999-12-31') AND COALESCE(ends_on,'9999-12-31')>=p_inicio) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Vigencias superpuestas'; END IF;
 INSERT INTO affiliations(patient_id,insurer_id,plan_id,starts_on,ends_on,active) VALUES(p_paciente,p_aseguradora,p_plan,p_inicio,p_fin,p_inicio<='2026-11-30' AND (p_fin IS NULL OR p_fin>='2026-11-30')); COMMIT;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS sp_alta_tarifa;
DELIMITER $$
CREATE PROCEDURE sp_alta_tarifa(p_servicio BIGINT,p_plan BIGINT,p_inicio DATE,p_fin DATE,p_precio DECIMAL(12,2))
BEGIN
 DECLARE v_lock BIGINT;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
 START TRANSACTION;
 SELECT id INTO v_lock FROM services WHERE id=p_servicio FOR UPDATE;
 IF EXISTS(SELECT 1 FROM rates WHERE service_id=p_servicio AND plan_id=p_plan AND starts_on<=COALESCE(p_fin,'9999-12-31') AND COALESCE(ends_on,'9999-12-31')>=p_inicio) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Vigencias superpuestas'; END IF;
 INSERT INTO rates(service_id,plan_id,starts_on,ends_on,price) VALUES(p_servicio,p_plan,p_inicio,p_fin,p_precio); COMMIT;
END$$
DELIMITER ;
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_my_agenda AS SELECT a.* FROM appointments a JOIN doctor_accounts u ON u.doctor_id=a.doctor_id WHERE u.login_name=SUBSTRING_INDEX(USER(),'@',1);
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_billing_visits AS SELECT e.id encounter_id,e.seen_at,a.patient_id,a.doctor_id FROM encounters e JOIN appointments a ON a.id=e.appointment_id;
DROP USER IF EXISTS 'mc_recepcion'@'localhost';
DROP ROLE IF EXISTS 'rol_recepcion';
CREATE ROLE 'rol_recepcion';
CREATE USER 'mc_recepcion'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT 'rol_recepcion' TO 'mc_recepcion'@'localhost';
SET DEFAULT ROLE 'rol_recepcion' TO 'mc_recepcion'@'localhost';
DROP USER IF EXISTS 'mc_medico'@'localhost';
DROP ROLE IF EXISTS 'rol_medico';
CREATE ROLE 'rol_medico';
CREATE USER 'mc_medico'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT 'rol_medico' TO 'mc_medico'@'localhost';
SET DEFAULT ROLE 'rol_medico' TO 'mc_medico'@'localhost';
DROP USER IF EXISTS 'mc_facturacion'@'localhost';
DROP ROLE IF EXISTS 'rol_facturacion';
CREATE ROLE 'rol_facturacion';
CREATE USER 'mc_facturacion'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT 'rol_facturacion' TO 'mc_facturacion'@'localhost';
SET DEFAULT ROLE 'rol_facturacion' TO 'mc_facturacion'@'localhost';
DROP USER IF EXISTS 'mc_auditor'@'localhost';
DROP ROLE IF EXISTS 'rol_auditor';
CREATE ROLE 'rol_auditor';
CREATE USER 'mc_auditor'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT 'rol_auditor' TO 'mc_auditor'@'localhost';
SET DEFAULT ROLE 'rol_auditor' TO 'mc_auditor'@'localhost';
DROP USER IF EXISTS 'mc_admin_bd'@'localhost';
DROP ROLE IF EXISTS 'rol_admin_bd';
CREATE ROLE 'rol_admin_bd';
CREATE USER 'mc_admin_bd'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT 'rol_admin_bd' TO 'mc_admin_bd'@'localhost';
SET DEFAULT ROLE 'rol_admin_bd' TO 'mc_admin_bd'@'localhost';
GRANT SELECT ON medicita_ips.patients TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.patient_phones TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.emergency_contacts TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.doctors TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.appointments TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.sites TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.rooms TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.specialties TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.appointment_types TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.cancellation_reasons TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.doctor_specialties TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.doctor_sites TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.schedules TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.absences TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.plans TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.insurers TO 'rol_recepcion';
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_registrar_paciente TO 'rol_recepcion';
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_agendar_cita TO 'rol_recepcion';
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_cancelar_cita TO 'rol_recepcion';
GRANT SELECT ON medicita_ips.patients TO 'rol_medico';
GRANT SELECT ON medicita_ips.v_my_agenda TO 'rol_medico';
GRANT SELECT ON medicita_ips.diagnoses TO 'rol_medico';
GRANT SELECT ON medicita_ips.services TO 'rol_medico';
GRANT SELECT ON medicita_ips.medications TO 'rol_medico';
GRANT SELECT ON medicita_ips.ingredients TO 'rol_medico';
GRANT SELECT ON medicita_ips.patient_allergies TO 'rol_medico';
GRANT SELECT ON medicita_ips.lab_tests TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.encounters TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.vital_signs TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.encounter_diagnoses TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.encounter_services TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.prescriptions TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.prescription_items TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.lab_orders TO 'rol_medico';
GRANT SELECT, INSERT ON medicita_ips.lab_order_items TO 'rol_medico';
GRANT UPDATE(result_value) ON medicita_ips.lab_order_items TO 'rol_medico';
GRANT SELECT ON medicita_ips.v_billing_visits TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.rates TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.invoices TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.invoice_items TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.payments TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.plans TO 'rol_facturacion';
GRANT SELECT ON medicita_ips.services TO 'rol_facturacion';
GRANT INSERT ON medicita_ips.payments TO 'rol_facturacion';
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_anular_factura TO 'rol_facturacion';
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_facturar_atencion TO 'rol_facturacion';
GRANT SELECT(id,first_name,last_name,birth_date,sex) ON medicita_ips.patients TO 'rol_auditor';
GRANT SELECT(id,patient_id,is_primary) ON medicita_ips.patient_phones TO 'rol_auditor';
GRANT SELECT(id,patient_id) ON medicita_ips.emergency_contacts TO 'rol_auditor';
GRANT SELECT ON medicita_ips.sites TO 'rol_auditor';
GRANT SELECT ON medicita_ips.rooms TO 'rol_auditor';
GRANT SELECT ON medicita_ips.specialties TO 'rol_auditor';
GRANT SELECT ON medicita_ips.doctors TO 'rol_auditor';
GRANT SELECT ON medicita_ips.doctor_specialties TO 'rol_auditor';
GRANT SELECT ON medicita_ips.doctor_sites TO 'rol_auditor';
GRANT SELECT ON medicita_ips.schedules TO 'rol_auditor';
GRANT SELECT ON medicita_ips.absences TO 'rol_auditor';
GRANT SELECT ON medicita_ips.insurers TO 'rol_auditor';
GRANT SELECT ON medicita_ips.plans TO 'rol_auditor';
GRANT SELECT ON medicita_ips.affiliations TO 'rol_auditor';
GRANT SELECT ON medicita_ips.appointment_types TO 'rol_auditor';
GRANT SELECT ON medicita_ips.cancellation_reasons TO 'rol_auditor';
GRANT SELECT ON medicita_ips.appointments TO 'rol_auditor';
GRANT SELECT ON medicita_ips.appointment_history TO 'rol_auditor';
GRANT SELECT ON medicita_ips.reminders TO 'rol_auditor';
GRANT SELECT ON medicita_ips.surveys TO 'rol_auditor';
GRANT SELECT ON medicita_ips.encounters TO 'rol_auditor';
GRANT SELECT ON medicita_ips.vital_signs TO 'rol_auditor';
GRANT SELECT ON medicita_ips.diagnoses TO 'rol_auditor';
GRANT SELECT ON medicita_ips.encounter_diagnoses TO 'rol_auditor';
GRANT SELECT ON medicita_ips.services TO 'rol_auditor';
GRANT SELECT ON medicita_ips.encounter_services TO 'rol_auditor';
GRANT SELECT ON medicita_ips.ingredients TO 'rol_auditor';
GRANT SELECT ON medicita_ips.medications TO 'rol_auditor';
GRANT SELECT ON medicita_ips.patient_allergies TO 'rol_auditor';
GRANT SELECT ON medicita_ips.prescriptions TO 'rol_auditor';
GRANT SELECT ON medicita_ips.prescription_items TO 'rol_auditor';
GRANT SELECT ON medicita_ips.lab_tests TO 'rol_auditor';
GRANT SELECT ON medicita_ips.lab_orders TO 'rol_auditor';
GRANT SELECT ON medicita_ips.lab_order_items TO 'rol_auditor';
GRANT SELECT ON medicita_ips.rates TO 'rol_auditor';
GRANT SELECT ON medicita_ips.invoices TO 'rol_auditor';
GRANT SELECT ON medicita_ips.invoice_items TO 'rol_auditor';
GRANT SELECT ON medicita_ips.payments TO 'rol_auditor';
GRANT SELECT ON medicita_ips.monthly_production TO 'rol_auditor';
GRANT SELECT ON medicita_ips.doctor_accounts TO 'rol_auditor';
GRANT ALL PRIVILEGES ON medicita_ips.* TO 'rol_admin_bd';
SHOW GRANTS FOR 'mc_recepcion'@'localhost' USING 'rol_recepcion';
-- Nueva sesión mc_recepcion: USE medicita_ips; SELECT CURRENT_USER(), CURRENT_ROLE();
-- Permitida: SELECT COUNT(*) FROM appointments;
-- ⚠️ ESPERADO: ERROR 1142 permiso denegado. Ejecutar únicamente en esa sesión: SELECT * FROM vital_signs;
-- Error observado: registrar localmente, no simulado.
SHOW GRANTS FOR 'mc_medico'@'localhost' USING 'rol_medico';
-- Nueva sesión mc_medico: USE medicita_ips; SELECT CURRENT_USER(), CURRENT_ROLE();
-- Permitida: SELECT * FROM v_my_agenda;
-- ⚠️ ESPERADO: ERROR 1142 permiso denegado. Ejecutar únicamente en esa sesión: SELECT * FROM invoices;
-- Error observado: registrar localmente, no simulado.
SHOW GRANTS FOR 'mc_facturacion'@'localhost' USING 'rol_facturacion';
-- Nueva sesión mc_facturacion: USE medicita_ips; SELECT CURRENT_USER(), CURRENT_ROLE();
-- Permitida: SELECT * FROM v_billing_visits;
-- ⚠️ ESPERADO: ERROR 1142 permiso denegado. Ejecutar únicamente en esa sesión: UPDATE invoices SET status=status WHERE id=1;
-- Error observado: registrar localmente, no simulado.
SHOW GRANTS FOR 'mc_auditor'@'localhost' USING 'rol_auditor';
-- Nueva sesión mc_auditor: USE medicita_ips; SELECT CURRENT_USER(), CURRENT_ROLE();
-- Permitida: SELECT id,first_name FROM patients;
-- ⚠️ ESPERADO: ERROR 1143 permiso denegado. Ejecutar únicamente en esa sesión: SELECT doc_no FROM patients;
-- Error observado: registrar localmente, no simulado.
SHOW GRANTS FOR 'mc_admin_bd'@'localhost' USING 'rol_admin_bd';
-- Nueva sesión mc_admin_bd: USE medicita_ips; SELECT CURRENT_USER(), CURRENT_ROLE();
-- Permitida: SELECT COUNT(*) FROM patients;
-- ⚠️ ESPERADO: ERROR 1142 permiso denegado. Ejecutar únicamente en esa sesión: SELECT * FROM mysql.user;
-- Error observado: registrar localmente, no simulado.
-- Limpieza opcional: ejecutar SOLO después de capturar las pruebas.
-- DROP USER IF EXISTS 'mc_recepcion'@'localhost';
-- DROP ROLE IF EXISTS 'rol_recepcion';
-- DROP USER IF EXISTS 'mc_medico'@'localhost';
-- DROP ROLE IF EXISTS 'rol_medico';
-- DROP USER IF EXISTS 'mc_facturacion'@'localhost';
-- DROP ROLE IF EXISTS 'rol_facturacion';
-- DROP USER IF EXISTS 'mc_auditor'@'localhost';
-- DROP ROLE IF EXISTS 'rol_auditor';
-- DROP USER IF EXISTS 'mc_admin_bd'@'localhost';
-- DROP ROLE IF EXISTS 'rol_admin_bd';
