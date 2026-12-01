/* 1. DDL */
USE medicita_ips;
DROP EVENT IF EXISTS evt_alertar_sin_control_diario;
DROP TABLE IF EXISTS program_alerts,control_measurements,program_controls,program_enrollments,program_goals;
CREATE TABLE program_goals (
 id BIGINT AUTO_INCREMENT PRIMARY KEY, program ENUM('HIPERTENSION','DIABETES') NOT NULL, indicator ENUM('SISTOLICA','DIASTOLICA','GLUCOSA','HBA1C','IMC','LDL') NOT NULL,
 lower_bound DECIMAL(8,2), upper_bound DECIMAL(8,2), unit VARCHAR(12) NOT NULL,
 UNIQUE(program,indicator), CHECK(lower_bound IS NOT NULL OR upper_bound IS NOT NULL),
 CHECK(upper_bound>lower_bound)
) ENGINE=InnoDB;
CREATE TABLE program_enrollments (
 id BIGINT AUTO_INCREMENT PRIMARY KEY, patient_id BIGINT NOT NULL, doctor_id BIGINT NOT NULL,
 program ENUM('HIPERTENSION','DIABETES') NOT NULL, enrolled_on DATE NOT NULL, interval_days INT NOT NULL,
 status ENUM('ACTIVA','EGRESADA') NOT NULL DEFAULT 'ACTIVA', discharged_on DATE, discharge_reason VARCHAR(120),
 FOREIGN KEY(patient_id) REFERENCES patients(id), FOREIGN KEY(doctor_id) REFERENCES doctors(id),
 UNIQUE(patient_id,program), CHECK(interval_days IN (30,60,90)),
 CHECK((status='ACTIVA' AND discharged_on IS NULL AND discharge_reason IS NULL) OR
 (status='EGRESADA' AND discharged_on IS NOT NULL AND discharged_on>=enrolled_on AND discharge_reason IS NOT NULL AND CHAR_LENGTH(TRIM(discharge_reason))>0))
) ENGINE=InnoDB;
CREATE TABLE program_controls (
 id BIGINT AUTO_INCREMENT PRIMARY KEY, enrollment_id BIGINT NOT NULL, encounter_id BIGINT UNIQUE,
 scheduled_on DATE NOT NULL, control_type ENUM('ENFERMERIA','MEDICINA') NOT NULL,
 status ENUM('PROGRAMADO','REALIZADO','INCUMPLIDO','CANCELADO') NOT NULL DEFAULT 'PROGRAMADO',
 performed_at DATETIME, note VARCHAR(240), FOREIGN KEY(enrollment_id) REFERENCES program_enrollments(id),
 FOREIGN KEY(encounter_id) REFERENCES encounters(id), UNIQUE(enrollment_id,scheduled_on),
 CHECK((status='REALIZADO')=(performed_at IS NOT NULL))
) ENGINE=InnoDB;
CREATE TABLE control_measurements (
 id BIGINT AUTO_INCREMENT PRIMARY KEY, control_id BIGINT NOT NULL, indicator ENUM('SISTOLICA','DIASTOLICA','GLUCOSA','HBA1C','IMC','LDL') NOT NULL,
 reading DECIMAL(8,2) NOT NULL, FOREIGN KEY(control_id) REFERENCES program_controls(id),
 UNIQUE(control_id,indicator), CHECK(reading>0)
) ENGINE=InnoDB;
CREATE TABLE program_alerts (
 id BIGINT AUTO_INCREMENT PRIMARY KEY, enrollment_id BIGINT NOT NULL, measurement_id BIGINT UNIQUE,
 alert_type ENUM('FUERA_DE_META','SIN_CONTROL') NOT NULL, opened_at DATETIME NOT NULL,
 detail VARCHAR(240) NOT NULL, status ENUM('ABIERTA','GESTIONADA') NOT NULL DEFAULT 'ABIERTA',
 managed_at DATETIME, management_note VARCHAR(240),
 open_slot BIGINT GENERATED ALWAYS AS (IF(status='ABIERTA' AND alert_type='SIN_CONTROL',enrollment_id,NULL)) STORED UNIQUE,
 FOREIGN KEY(enrollment_id) REFERENCES program_enrollments(id), FOREIGN KEY(measurement_id) REFERENCES control_measurements(id),
 CHECK((alert_type='FUERA_DE_META')=(measurement_id IS NOT NULL)),
 CHECK((status='GESTIONADA')=(managed_at IS NOT NULL)),
 CHECK(status<>'GESTIONADA' OR (managed_at>=opened_at AND management_note IS NOT NULL AND CHAR_LENGTH(TRIM(management_note))>0))
) ENGINE=InnoDB;
-- Padrón simulado explícito: el modelo original no contiene patients.active.
CREATE OR REPLACE VIEW v_chronic_active_roster AS SELECT id FROM patients
 WHERE doc_type='CC' AND doc_no IN ('F-1','F-2','F-3','F-4','F-5','F-6','F-7','F-8','F-9','F-10','F-11');
/* 2. DML */
SET @cutoff='2026-11-30';
INSERT INTO program_goals(program,indicator,lower_bound,upper_bound,unit) VALUES

('HIPERTENSION','SISTOLICA',NULL,139,'mmHg'),
('HIPERTENSION','DIASTOLICA',NULL,89,'mmHg'),
('HIPERTENSION','IMC',18.5,24.9,'kg/m²'),
('HIPERTENSION','LDL',NULL,129,'mg/dL'),
('DIABETES','SISTOLICA',NULL,139,'mmHg'),
('DIABETES','DIASTOLICA',NULL,89,'mmHg'),
('DIABETES','IMC',18.5,24.9,'kg/m²'),
('DIABETES','LDL',NULL,99,'mg/dL'),
('DIABETES','GLUCOSA',80,130,'mg/dL'),
('DIABETES','HBA1C',NULL,6.9,'%');

-- Primera atención de la carga limpia para cada candidato. No se cambia el diagnóstico principal.
INSERT INTO encounter_diagnoses(encounter_id,diagnosis_id,is_primary)
SELECT e.id,d.id,0 FROM encounters e JOIN appointments a ON a.id=e.appointment_id
JOIN diagnoses d ON d.code=CASE WHEN a.patient_id<=6 THEN 'I10' ELSE 'E11' END
WHERE e.id BETWEEN 1 AND 11 AND NOT EXISTS
 (SELECT 1 FROM encounter_diagnoses x WHERE x.encounter_id=e.id AND x.diagnosis_id=d.id);
INSERT INTO encounter_diagnoses(encounter_id,diagnosis_id,is_primary)
SELECT e.id,d.id,0 FROM encounters e JOIN diagnoses d ON d.code='E11'
WHERE e.id=1 AND NOT EXISTS(SELECT 1 FROM encounter_diagnoses x WHERE x.encounter_id=e.id AND x.diagnosis_id=d.id);
INSERT INTO program_enrollments(patient_id,doctor_id,program,enrolled_on,interval_days,status,discharged_on,discharge_reason)
SELECT id,id,IF(id<=6,'HIPERTENSION','DIABETES'),'2026-10-19',IF(id=8,60,30),
 IF(id=10,'EGRESADA','ACTIVA'),IF(id=10,'2026-11-27',NULL),IF(id=10,'Traslado',NULL)
FROM doctors WHERE id BETWEEN 1 AND 10 AND active=1 ORDER BY id;
INSERT INTO program_enrollments(patient_id,doctor_id,program,enrolled_on,interval_days)
VALUES(1,2,'DIABETES','2026-10-20',90);
-- Los IDs de inscripción 1–10 corresponden a la carga ordenada sobre tablas nuevas.
INSERT INTO program_controls(enrollment_id,encounter_id,scheduled_on,control_type,status,performed_at)
VALUES(1,1,'2026-10-19','MEDICINA','REALIZADO','2026-10-19 08:00:00'),
(2,NULL,'2026-11-12','ENFERMERIA','INCUMPLIDO',NULL),
(2,NULL,'2026-11-25','ENFERMERIA','PROGRAMADO',NULL),
(3,NULL,'2026-11-15','ENFERMERIA','CANCELADO',NULL),
(1,NULL,'2026-12-04','ENFERMERIA','PROGRAMADO',NULL),
(2,NULL,'2026-12-05','MEDICINA','PROGRAMADO',NULL);
INSERT INTO program_controls(enrollment_id,scheduled_on,control_type,status,performed_at)
SELECT id,'2026-11-20','ENFERMERIA','REALIZADO','2026-11-20 09:00:00' FROM program_enrollments WHERE patient_id BETWEEN 3 AND 10;
INSERT INTO control_measurements(control_id,indicator,reading)
SELECT id,'SISTOLICA',150 FROM program_controls WHERE scheduled_on='2026-11-20';
INSERT INTO control_measurements(control_id,indicator,reading)
SELECT id,'DIASTOLICA',92 FROM program_controls WHERE scheduled_on='2026-11-20';
INSERT INTO control_measurements(control_id,indicator,reading)
SELECT id,'IMC',24.9 FROM program_controls WHERE scheduled_on='2026-11-20';
INSERT INTO control_measurements(control_id,indicator,reading)
SELECT id,'SISTOLICA',139 FROM program_controls WHERE encounter_id=1;

INSERT INTO program_alerts(enrollment_id,measurement_id,alert_type,opened_at,detail)
SELECT e.id,m.id,'FUERA_DE_META',c.performed_at,CONCAT(m.indicator,': ',m.reading,'; mín ',COALESCE(CAST(g.lower_bound AS CHAR),'—'),'; máx ',COALESCE(CAST(g.upper_bound AS CHAR),'—'),' ',g.unit) FROM control_measurements m JOIN program_controls c ON c.id=m.control_id
JOIN program_enrollments e ON e.id=c.enrollment_id
JOIN program_goals g ON g.program=e.program AND g.indicator=m.indicator WHERE (m.reading<g.lower_bound OR m.reading>g.upper_bound);

SET @case_alert=(SELECT MIN(id) FROM program_alerts);
SELECT id,status FROM program_alerts WHERE id=@case_alert;
UPDATE program_alerts SET status='GESTIONADA',managed_at='2026-11-21 08:00:00',management_note='Llamada simulada: se confirmó seguimiento.' WHERE id=@case_alert;

DROP PROCEDURE IF EXISTS qa_chronic_seed;
DELIMITER $$
CREATE PROCEDURE qa_chronic_seed() BEGIN DECLARE v_message TEXT;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1062 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1062 Meta duplicada
 INSERT INTO program_goals(program,indicator,upper_bound,unit) VALUES('HIPERTENSION','LDL',129,'mg/dL');
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Meta duplicada' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 3819 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 3819 Valor cero
 INSERT INTO control_measurements(control_id,indicator,reading) SELECT id,'LDL',0 FROM program_controls WHERE encounter_id=1;
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Valor cero' AS prueba,v_message AS rechazo;
 END;
END$$
DELIMITER ;
CALL qa_chronic_seed();
DROP PROCEDURE qa_chronic_seed;

/* 3. DQL */
-- 1. Llamadas de diciembre: LEFT JOIN conserva pacientes sin teléfono principal.
SELECT c.scheduled_on fecha_control,CONCAT_WS(' ',p.first_name,p.last_name) paciente,ph.phone telefono_principal,e.program programa,c.control_type tipo_control,CONCAT_WS(' ',d.first_name,d.last_name) medico_tratante
FROM program_controls c JOIN program_enrollments e ON e.id=c.enrollment_id JOIN patients p ON p.id=e.patient_id
LEFT JOIN patient_phones ph ON ph.patient_id=p.id AND ph.is_primary=1 JOIN doctors d ON d.id=e.doctor_id
WHERE c.scheduled_on>='2026-12-01' AND c.scheduled_on<'2027-01-01' AND c.status='PROGRAMADO' ORDER BY fecha_control,paciente;
-- 2. Mediciones que incumplen en noviembre: comparación estricta contra la meta de su programa.
SELECT DATE(c.performed_at) fecha,CONCAT_WS(' ',p.first_name,p.last_name) paciente,e.program programa,m.indicator indicador,m.reading valor,g.lower_bound meta_minima,g.upper_bound meta_maxima
FROM control_measurements m JOIN program_controls c ON c.id=m.control_id
JOIN program_enrollments e ON e.id=c.enrollment_id
JOIN program_goals g ON g.program=e.program AND g.indicator=m.indicator JOIN patients p ON p.id=e.patient_id WHERE (m.reading<g.lower_bound OR m.reading>g.upper_bound) AND c.status='REALIZADO' AND c.performed_at>='2026-11-01' AND c.performed_at<'2026-12-01' ORDER BY fecha,paciente,indicador;
-- 3. Cumplimiento por tratante: agregar solo controles exigibles.
SELECT CONCAT_WS(' ',d.first_name,d.last_name) medico_tratante,COUNT(*) controles_debidos,SUM(c.status='REALIZADO') realizados,SUM(c.status<>'REALIZADO') no_realizados,
ROUND(100*SUM(c.status='REALIZADO')/COUNT(*),2) porcentaje_cumplimiento
FROM program_controls c JOIN program_enrollments e ON e.id=c.enrollment_id JOIN doctors d ON d.id=e.doctor_id
WHERE c.status<>'CANCELADO' AND c.scheduled_on<=@cutoff GROUP BY d.id ORDER BY porcentaje_cumplimiento,medico_tratante;
-- 4. Candidatos sin inscripción previa: excluir también egresados mediante NOT EXISTS.
SELECT p.doc_no documento,CONCAT_WS(' ',p.first_name,p.last_name) paciente,IF(d.code='I10','HIPERTENSION','DIABETES') programa_sugerido,MAX(DATE(t.seen_at)) ultimo_diagnostico
FROM encounter_diagnoses x JOIN diagnoses d ON d.id=x.diagnosis_id JOIN encounters t ON t.id=x.encounter_id JOIN appointments a ON a.id=t.appointment_id JOIN patients p ON p.id=a.patient_id
WHERE d.code IN ('I10','E11') AND DATE(t.seen_at)<=@cutoff AND NOT EXISTS(SELECT 1 FROM program_enrollments e WHERE e.patient_id=p.id AND e.program=IF(d.code='I10','HIPERTENSION','DIABETES'))
GROUP BY p.id,d.code ORDER BY paciente,programa_sugerido;
-- 5. Atrasos: subconsulta calcula la última realización hasta el corte; NULL conserva el caso sin controles.
SELECT CONCAT_WS(' ',p.first_name,p.last_name) paciente,e.program programa,e.interval_days intervalo_dias,u.last_visit ultimo_control,
DATEDIFF(@cutoff,COALESCE(u.last_visit,e.enrolled_on)) dias_sin_control,DATEDIFF(@cutoff,COALESCE(u.last_visit,e.enrolled_on))-e.interval_days dias_de_atraso
FROM program_enrollments e JOIN patients p ON p.id=e.patient_id LEFT JOIN
(SELECT enrollment_id,MAX(DATE(performed_at)) last_visit FROM program_controls WHERE status='REALIZADO' AND DATE(performed_at)<=@cutoff GROUP BY enrollment_id) u ON u.enrollment_id=e.id
WHERE e.status='ACTIVA' AND DATEDIFF(@cutoff,COALESCE(u.last_visit,e.enrolled_on))>e.interval_days ORDER BY dias_de_atraso DESC,paciente;
-- 6. Unir tomas de ambas fuentes y numerarlas por paciente; en empate horario preferir programa y mayor id.
WITH readings AS (
 SELECT e.patient_id,c.performed_at ts,'PROGRAMA' src,m.reading val,m.id rid FROM control_measurements m JOIN program_controls c ON c.id=m.control_id JOIN program_enrollments e ON e.id=c.enrollment_id WHERE m.indicator='SISTOLICA' AND c.status='REALIZADO'
 UNION ALL SELECT a.patient_id,t.seen_at,'CONSULTA',v.systolic,v.id FROM vital_signs v JOIN encounters t ON t.id=v.encounter_id JOIN appointments a ON a.id=t.appointment_id
), ranked AS (SELECT readings.*,ROW_NUMBER() OVER(PARTITION BY patient_id ORDER BY ts DESC,(src='PROGRAMA') DESC,rid DESC) rn FROM readings WHERE DATE(ts)<=@cutoff)
SELECT CONCAT_WS(' ',p.first_name,p.last_name) paciente,r.ts ultima_toma,r.src origen,r.val sistolica,g.upper_bound meta_maxima,CASE WHEN r.val IS NULL THEN NULL WHEN r.val>g.upper_bound THEN 'FUERA_DE_META' ELSE 'EN_META' END estado
FROM program_enrollments e JOIN patients p ON p.id=e.patient_id LEFT JOIN ranked r ON r.patient_id=p.id AND r.rn=1
JOIN program_goals g ON g.program=e.program AND g.indicator='SISTOLICA' WHERE e.program='HIPERTENSION' AND e.status='ACTIVA' AND e.enrolled_on<=@cutoff
ORDER BY (r.val>g.upper_bound) DESC,sistolica DESC,paciente;

/* 4. DQL avanzado */
DROP FUNCTION IF EXISTS fn_dias_sin_control;
DELIMITER $$
CREATE FUNCTION fn_dias_sin_control(p_inscripcion BIGINT,p_fecha DATE)
RETURNS INT NOT DETERMINISTIC READS SQL DATA
BEGIN
 RETURN (SELECT DATEDIFF(p_fecha,COALESCE((SELECT MAX(DATE(c.performed_at)) FROM program_controls c
 WHERE c.enrollment_id=e.id AND c.status='REALIZADO' AND DATE(c.performed_at)<=p_fecha),e.enrolled_on))
 FROM program_enrollments e WHERE e.id=p_inscripcion);
END$$
DELIMITER ;
-- Esperado: 42,42,10,27,NULL respectivamente.
SELECT fn_dias_sin_control(1,'2026-11-30') atrasado,fn_dias_sin_control(2,'2026-11-30') nunca,
fn_dias_sin_control(3,'2026-11-30') al_dia,fn_dias_sin_control(3,'2026-11-15') antes,fn_dias_sin_control(-1,'2026-11-30') inexistente;
DROP PROCEDURE IF EXISTS sp_inscribir_paciente_cronico;
DELIMITER $$
CREATE PROCEDURE sp_inscribir_paciente_cronico(IN p_paciente BIGINT,IN p_programa VARCHAR(40),IN p_medico BIGINT,IN p_fecha DATE,IN p_intervalo_dias INT,OUT p_inscripcion_id BIGINT)
SQL SECURITY DEFINER
BEGIN
 DECLARE v_id BIGINT;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET p_inscripcion_id=NULL; RESIGNAL; END;
 SET p_inscripcion_id=NULL;
 START TRANSACTION;
 IF p_programa IS NULL OR BINARY p_programa NOT IN ('HIPERTENSION','DIABETES') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Programa no válido'; END IF;
 IF p_intervalo_dias IS NULL OR p_intervalo_dias NOT IN(30,60,90) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Intervalo no válido'; END IF;
 IF p_fecha IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Falta fecha de inscripción'; END IF;
 SELECT id INTO v_id FROM patients WHERE id=p_paciente FOR UPDATE;
 IF v_id IS NULL OR NOT EXISTS(SELECT 1 FROM v_chronic_active_roster WHERE id=p_paciente) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Paciente inexistente o inactivo'; END IF;
 IF NOT EXISTS(SELECT 1 FROM doctors WHERE id=p_medico AND active=1) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Médico inexistente o inactivo'; END IF;
 IF NOT EXISTS(SELECT 1 FROM encounters t JOIN appointments a ON a.id=t.appointment_id JOIN encounter_diagnoses x ON x.encounter_id=t.id JOIN diagnoses d ON d.id=x.diagnosis_id
 WHERE a.patient_id=p_paciente AND DATE(t.seen_at)<=p_fecha AND d.code=IF(p_programa='HIPERTENSION','I10','E11')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No consta diagnóstico confirmado hasta esa fecha'; END IF;
 IF EXISTS(SELECT 1 FROM program_enrollments WHERE patient_id=p_paciente AND program=p_programa) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Inscripción existente'; END IF;
 INSERT INTO program_enrollments(patient_id,doctor_id,program,enrolled_on,interval_days) VALUES(p_paciente,p_medico,p_programa,p_fecha,p_intervalo_dias);
 SET v_id=LAST_INSERT_ID();
 INSERT INTO program_controls(enrollment_id,scheduled_on,control_type) VALUES(v_id,DATE_ADD(p_fecha,INTERVAL p_intervalo_dias DAY),'ENFERMERIA');
 COMMIT; SET p_inscripcion_id=v_id;
END$$
DELIMITER ;
CALL sp_inscribir_paciente_cronico(11,'DIABETES',1,'2026-11-30',30,@new_id);
-- Esperado: inscripción activa y primer control 30/12.
SELECT e.id,e.status,c.scheduled_on,c.control_type FROM program_enrollments e JOIN program_controls c ON c.enrollment_id=e.id WHERE e.id=@new_id;

DROP PROCEDURE IF EXISTS qa_chronic_admission;
DELIMITER $$
CREATE PROCEDURE qa_chronic_admission() BEGIN DECLARE v_message TEXT;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Programa
 CALL sp_inscribir_paciente_cronico(11,'OTRO',1,'2026-11-30',30,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Programa' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Intervalo
 CALL sp_inscribir_paciente_cronico(11,'DIABETES',1,'2026-11-30',45,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Intervalo' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Paciente fuera del padrón
 CALL sp_inscribir_paciente_cronico(12,'DIABETES',1,'2026-11-30',30,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Paciente fuera del padrón' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Médico no habilitado
 CALL sp_inscribir_paciente_cronico(11,'DIABETES',99999,'2026-11-30',30,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Médico no habilitado' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Diagnóstico posterior
 CALL sp_inscribir_paciente_cronico(11,'DIABETES',1,'2026-09-01',30,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Diagnóstico posterior' AS prueba,v_message AS rechazo;
 END;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Inscripción repetida
 CALL sp_inscribir_paciente_cronico(11,'DIABETES',1,'2026-11-30',30,@bad);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Inscripción repetida' AS prueba,v_message AS rechazo;
 END;
END$$
DELIMITER ;
CALL qa_chronic_admission();
DROP PROCEDURE qa_chronic_admission;

DROP TRIGGER IF EXISTS trg_control_measurements_after_insert;
DELIMITER $$
CREATE TRIGGER trg_control_measurements_after_insert AFTER INSERT ON control_measurements FOR EACH ROW
BEGIN
 DECLARE v_status VARCHAR(20); DECLARE v_at DATETIME; DECLARE v_enrollment BIGINT; DECLARE v_program VARCHAR(20);
 DECLARE v_min,v_max DECIMAL(8,2); DECLARE v_unit VARCHAR(12);
 SELECT c.status,c.performed_at,e.id,e.program INTO v_status,v_at,v_enrollment,v_program
 FROM program_controls c JOIN program_enrollments e ON e.id=c.enrollment_id WHERE c.id=NEW.control_id FOR SHARE;
 IF v_status<>'REALIZADO' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El control debe estar realizado'; END IF;
 SELECT MAX(lower_bound),MAX(upper_bound),MAX(unit) INTO v_min,v_max,v_unit FROM program_goals WHERE program=v_program AND indicator=NEW.indicator;
 IF NEW.reading<v_min OR NEW.reading>v_max THEN
 INSERT INTO program_alerts(enrollment_id,measurement_id,alert_type,opened_at,detail)
 VALUES(v_enrollment,NEW.id,'FUERA_DE_META',v_at,CONCAT(NEW.indicator,': ',NEW.reading,'; mín ',COALESCE(CAST(v_min AS CHAR),'—'),'; máx ',COALESCE(CAST(v_max AS CHAR),'—'),' ',v_unit));
 END IF;
END$$
DELIMITER ;
-- El enlace clínico opcional corresponde al paciente inscrito.
DROP TRIGGER IF EXISTS trg_chronic_control_before_insert;
DELIMITER $$
CREATE TRIGGER trg_chronic_control_before_insert BEFORE INSERT ON program_controls FOR EACH ROW
BEGIN
 IF NEW.encounter_id IS NOT NULL AND NOT EXISTS(
 SELECT 1 FROM encounters t JOIN appointments a ON a.id=t.appointment_id
 JOIN program_enrollments e ON e.patient_id=a.patient_id
 WHERE t.id=NEW.encounter_id AND e.id=NEW.enrollment_id AND NEW.control_type='MEDICINA')
 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Atención ajena al paciente o control no médico'; END IF;
END$$
DELIMITER ;
-- Impide invalidar mediciones ya aceptadas.
DROP TRIGGER IF EXISTS trg_chronic_control_before_update;
DELIMITER $$
CREATE TRIGGER trg_chronic_control_before_update BEFORE UPDATE ON program_controls FOR EACH ROW
BEGIN
 IF (NEW.status<>'REALIZADO' OR NOT(NEW.performed_at<=>OLD.performed_at)) AND EXISTS(SELECT 1 FROM control_measurements WHERE control_id=OLD.id) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Control con mediciones: conservar estado y hora'; END IF;
END$$
DELIMITER ;
INSERT INTO program_controls(enrollment_id,scheduled_on,control_type) VALUES(3,'2026-11-28','ENFERMERIA');
SET @demo=LAST_INSERT_ID();

DROP PROCEDURE IF EXISTS qa_chronic_measure;
DELIMITER $$
CREATE PROCEDURE qa_chronic_measure() BEGIN DECLARE v_message TEXT;
 BEGIN
 DECLARE v_failed BOOLEAN DEFAULT FALSE;
 BEGIN
 DECLARE CONTINUE HANDLER FOR 1644 BEGIN GET DIAGNOSTICS CONDITION 1 v_message=MESSAGE_TEXT; SET v_failed=TRUE; END;
 -- ⚠️ ESPERADO: ERROR 1644 Control programado
 INSERT INTO control_measurements(control_id,indicator,reading) VALUES(@demo,'LDL',140);
 END;
 IF NOT v_failed THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se produjo el rechazo esperado'; END IF;
 SELECT 'Control programado' AS prueba,v_message AS rechazo;
 END;
END$$
DELIMITER ;
CALL qa_chronic_measure();
DROP PROCEDURE qa_chronic_measure;

UPDATE program_controls SET status='REALIZADO',performed_at='2026-11-28 10:00:00' WHERE id=@demo;
INSERT INTO control_measurements(control_id,indicator,reading) VALUES(@demo,'LDL',140),(@demo,'IMC',18.5),(@demo,'GLUCOSA',155);
-- Evidencia trigger: solo LDL tiene alerta; IMC toca mínimo y glucosa carece de meta.
SELECT m.indicator,m.reading,a.alert_type,a.detail FROM control_measurements m LEFT JOIN program_alerts a ON a.measurement_id=m.id WHERE m.control_id=@demo ORDER BY m.id;
DROP EVENT IF EXISTS evt_alertar_sin_control_diario;
DELIMITER $$
CREATE EVENT evt_alertar_sin_control_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND DO
BEGIN
 DECLARE v_cut DATE DEFAULT '2026-11-30';
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
 START TRANSACTION;
 UPDATE program_controls SET status='INCUMPLIDO' WHERE status='PROGRAMADO' AND scheduled_on<v_cut;
 INSERT INTO program_alerts(enrollment_id,alert_type,opened_at,detail)
 SELECT e.id,'SIN_CONTROL',v_cut,CONCAT(fn_dias_sin_control(e.id,v_cut),' días sin control; intervalo ',e.interval_days)
 FROM program_enrollments e WHERE e.status='ACTIVA' AND e.enrolled_on<=v_cut AND fn_dias_sin_control(e.id,v_cut)>e.interval_days
 AND NOT EXISTS(SELECT 1 FROM program_alerts a WHERE a.open_slot=e.id);
 COMMIT;
END$$
DELIMITER ;
SELECT SLEEP(4);
SET @first_run=(SELECT LAST_EXECUTED FROM information_schema.EVENTS WHERE EVENT_SCHEMA=DATABASE() AND EVENT_NAME='evt_alertar_sin_control_diario');
SET @first_count=(SELECT COUNT(*) FROM program_alerts WHERE open_slot IS NOT NULL);
ALTER EVENT evt_alertar_sin_control_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ENABLE;
SELECT SLEEP(4);
-- Esperado: dos ejecuciones distintas, mismo total positivo y cero programados vencidos.
SELECT @first_run primera,LAST_EXECUTED segunda,@first_count alertas_primera,
 (SELECT COUNT(*) FROM program_alerts WHERE open_slot IS NOT NULL) alertas_segunda,
 (SELECT COUNT(*) FROM program_controls WHERE status='PROGRAMADO' AND scheduled_on<'2026-11-30') vencidos_sin_marcar
 FROM information_schema.EVENTS WHERE EVENT_SCHEMA=DATABASE() AND EVENT_NAME='evt_alertar_sin_control_diario';
ALTER EVENT evt_alertar_sin_control_diario DISABLE;
