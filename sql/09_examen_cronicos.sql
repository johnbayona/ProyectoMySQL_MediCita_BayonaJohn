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
