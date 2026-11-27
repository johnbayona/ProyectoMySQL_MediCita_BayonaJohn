DROP DATABASE IF EXISTS medicita_ips;
CREATE DATABASE medicita_ips;
USE medicita_ips;

CREATE TABLE sites (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE,
  city VARCHAR(90) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE rooms (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  site_id BIGINT NOT NULL,
  FOREIGN KEY (site_id) REFERENCES sites(id),
  room_number VARCHAR(10) NOT NULL,
  UNIQUE(site_id,room_number)
) ENGINE=InnoDB;

CREATE TABLE specialties (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE doctors (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  registration VARCHAR(20) NOT NULL UNIQUE,
  first_name VARCHAR(90) NOT NULL,
  last_name VARCHAR(90) NOT NULL,
  email VARCHAR(120) NOT NULL UNIQUE,
  active BOOLEAN NOT NULL
) ENGINE=InnoDB;

CREATE TABLE doctor_specialties (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  specialty_id BIGINT NOT NULL,
  FOREIGN KEY (specialty_id) REFERENCES specialties(id),
  UNIQUE(doctor_id,specialty_id)
) ENGINE=InnoDB;

CREATE TABLE doctor_sites (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  site_id BIGINT NOT NULL,
  FOREIGN KEY (site_id) REFERENCES sites(id),
  UNIQUE(doctor_id,site_id)
) ENGINE=InnoDB;

CREATE TABLE schedules (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  room_id BIGINT NOT NULL,
  FOREIGN KEY (room_id) REFERENCES rooms(id),
  weekday_no TINYINT NOT NULL,
  starts TIME NOT NULL,
  ends TIME NOT NULL,
  CHECK(weekday_no BETWEEN 0 AND 6 AND ends>starts)
) ENGINE=InnoDB;

CREATE TABLE absences (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  starts_on DATE NOT NULL,
  ends_on DATE NOT NULL,
  reason VARCHAR(90) NOT NULL,
  CHECK(ends_on>=starts_on)
) ENGINE=InnoDB;

CREATE TABLE patients (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doc_type VARCHAR(12) NOT NULL,
  doc_no VARCHAR(25) NOT NULL,
  first_name VARCHAR(90) NOT NULL,
  last_name VARCHAR(90) NOT NULL,
  birth_date DATE NOT NULL,
  sex VARCHAR(12) NOT NULL,
  address VARCHAR(90) NOT NULL,
  city VARCHAR(90) NOT NULL,
  email VARCHAR(120),
  UNIQUE(doc_type,doc_no)
) ENGINE=InnoDB;

CREATE TABLE patient_phones (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  patient_id BIGINT NOT NULL,
  FOREIGN KEY (patient_id) REFERENCES patients(id),
  phone VARCHAR(22) NOT NULL,
  is_primary BOOLEAN NOT NULL,
  primary_slot BIGINT GENERATED ALWAYS AS (IF(is_primary,patient_id,NULL)) STORED,
  UNIQUE(primary_slot),
  UNIQUE(patient_id,phone)
) ENGINE=InnoDB;

CREATE TABLE emergency_contacts (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  patient_id BIGINT NOT NULL,
  FOREIGN KEY (patient_id) REFERENCES patients(id),
  name VARCHAR(90) NOT NULL,
  phone VARCHAR(22) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE insurers (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE plans (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(20) NOT NULL UNIQUE,
  copay_pct DECIMAL(5,2) NOT NULL,
  CHECK(copay_pct BETWEEN 0 AND 100)
) ENGINE=InnoDB;

CREATE TABLE affiliations (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  patient_id BIGINT NOT NULL,
  FOREIGN KEY (patient_id) REFERENCES patients(id),
  insurer_id BIGINT NOT NULL,
  FOREIGN KEY (insurer_id) REFERENCES insurers(id),
  plan_id BIGINT NOT NULL,
  FOREIGN KEY (plan_id) REFERENCES plans(id),
  starts_on DATE NOT NULL,
  ends_on DATE,
  active BOOLEAN NOT NULL,
  CHECK(ends_on IS NULL OR ends_on>=starts_on)
) ENGINE=InnoDB;

CREATE TABLE appointment_types (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE,
  minutes INT NOT NULL,
  CHECK(minutes>0)
) ENGINE=InnoDB;

CREATE TABLE cancellation_reasons (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE appointments (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  patient_id BIGINT NOT NULL,
  FOREIGN KEY (patient_id) REFERENCES patients(id),
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  specialty_id BIGINT NOT NULL,
  FOREIGN KEY (specialty_id) REFERENCES specialties(id),
  room_id BIGINT NOT NULL,
  FOREIGN KEY (room_id) REFERENCES rooms(id),
  type_id BIGINT NOT NULL,
  FOREIGN KEY (type_id) REFERENCES appointment_types(id),
  starts_at DATETIME NOT NULL,
  ends_at DATETIME NOT NULL,
  status ENUM('PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA','NO_ASISTIO') NOT NULL DEFAULT 'PROGRAMADA',
  reason_id BIGINT NULL,
  FOREIGN KEY (reason_id) REFERENCES cancellation_reasons(id),
  actor VARCHAR(90) NOT NULL,
  changed_at DATETIME NOT NULL,
  CHECK(ends_at>starts_at),
  CHECK((status='CANCELADA')=(reason_id IS NOT NULL)),
  FOREIGN KEY(doctor_id,specialty_id) REFERENCES doctor_specialties(doctor_id,specialty_id),
  INDEX(doctor_id,starts_at),
  INDEX(room_id,starts_at)
) ENGINE=InnoDB;

CREATE TABLE appointment_history (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  appointment_id BIGINT NOT NULL,
  FOREIGN KEY (appointment_id) REFERENCES appointments(id),
  old_status ENUM('PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA','NO_ASISTIO'),
  new_status ENUM('PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA','NO_ASISTIO') NOT NULL,
  actor VARCHAR(90) NOT NULL,
  changed_at DATETIME NOT NULL
) ENGINE=InnoDB;

CREATE TABLE reminders (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  appointment_id BIGINT NOT NULL,
  FOREIGN KEY (appointment_id) REFERENCES appointments(id),
  channel ENUM('SMS','CORREO','WHATSAPP') NOT NULL,
  status ENUM('PENDIENTE','ENVIADO','FALLIDO') NOT NULL,
  scheduled_on DATE NOT NULL,
  UNIQUE(appointment_id)
) ENGINE=InnoDB;

CREATE TABLE surveys (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  appointment_id BIGINT NOT NULL,
  FOREIGN KEY (appointment_id) REFERENCES appointments(id),
  score TINYINT NOT NULL,
  comment VARCHAR(240),
  UNIQUE(appointment_id),
  CHECK(score BETWEEN 1 AND 5)
) ENGINE=InnoDB;

CREATE TABLE encounters (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  appointment_id BIGINT NOT NULL,
  FOREIGN KEY (appointment_id) REFERENCES appointments(id),
  seen_at DATETIME NOT NULL,
  UNIQUE(appointment_id)
) ENGINE=InnoDB;

CREATE TABLE vital_signs (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  systolic INT NOT NULL,
  diastolic INT NOT NULL,
  heart_rate INT NOT NULL,
  temperature DECIMAL(4,1) NOT NULL,
  weight_kg DECIMAL(5,2) NOT NULL,
  height_cm DECIMAL(5,2) NOT NULL,
  UNIQUE(encounter_id),
  CHECK(systolic BETWEEN 60 AND 260 AND diastolic BETWEEN 30 AND 160 AND diastolic<systolic AND heart_rate BETWEEN 20 AND 250 AND temperature BETWEEN 30 AND 45 AND weight_kg>0 AND height_cm>0)
) ENGINE=InnoDB;

CREATE TABLE diagnoses (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(10) NOT NULL UNIQUE,
  name VARCHAR(90) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE encounter_diagnoses (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  diagnosis_id BIGINT NOT NULL,
  FOREIGN KEY (diagnosis_id) REFERENCES diagnoses(id),
  is_primary BOOLEAN NOT NULL,
  primary_slot BIGINT GENERATED ALWAYS AS (IF(is_primary,encounter_id,NULL)) STORED,
  UNIQUE(encounter_id,diagnosis_id),
  UNIQUE(primary_slot)
) ENGINE=InnoDB;

CREATE TABLE services (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  cups VARCHAR(12) NOT NULL UNIQUE,
  name VARCHAR(90) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE encounter_services (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  service_id BIGINT NOT NULL,
  FOREIGN KEY (service_id) REFERENCES services(id),
  quantity INT NOT NULL,
  CHECK(quantity>0),
  UNIQUE(encounter_id,service_id)
) ENGINE=InnoDB;

CREATE TABLE ingredients (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE medications (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE,
  ingredient_id BIGINT NOT NULL,
  FOREIGN KEY (ingredient_id) REFERENCES ingredients(id)
) ENGINE=InnoDB;

CREATE TABLE patient_allergies (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  patient_id BIGINT NOT NULL,
  FOREIGN KEY (patient_id) REFERENCES patients(id),
  ingredient_id BIGINT NOT NULL,
  FOREIGN KEY (ingredient_id) REFERENCES ingredients(id),
  UNIQUE(patient_id,ingredient_id)
) ENGINE=InnoDB;

CREATE TABLE prescriptions (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  issued_on DATE NOT NULL
) ENGINE=InnoDB;

CREATE TABLE prescription_items (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  prescription_id BIGINT NOT NULL,
  FOREIGN KEY (prescription_id) REFERENCES prescriptions(id),
  medication_id BIGINT NOT NULL,
  FOREIGN KEY (medication_id) REFERENCES medications(id),
  dose VARCHAR(90) NOT NULL,
  frequency VARCHAR(90) NOT NULL,
  days INT NOT NULL,
  CHECK(days>0)
) ENGINE=InnoDB;

CREATE TABLE lab_tests (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(90) NOT NULL UNIQUE,
  unit VARCHAR(15) NOT NULL,
  low_value DECIMAL(10,2) NOT NULL,
  high_value DECIMAL(10,2) NOT NULL,
  CHECK(high_value>=low_value)
) ENGINE=InnoDB;

CREATE TABLE lab_orders (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  ordered_on DATE NOT NULL
) ENGINE=InnoDB;

CREATE TABLE lab_order_items (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  order_id BIGINT NOT NULL,
  FOREIGN KEY (order_id) REFERENCES lab_orders(id),
  test_id BIGINT NOT NULL,
  FOREIGN KEY (test_id) REFERENCES lab_tests(id),
  result_value DECIMAL(10,2),
  UNIQUE(order_id,test_id)
) ENGINE=InnoDB;

CREATE TABLE rates (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  service_id BIGINT NOT NULL,
  FOREIGN KEY (service_id) REFERENCES services(id),
  plan_id BIGINT NOT NULL,
  FOREIGN KEY (plan_id) REFERENCES plans(id),
  starts_on DATE NOT NULL,
  ends_on DATE,
  price DECIMAL(12,2) NOT NULL,
  CHECK(ends_on IS NULL OR ends_on>starts_on),
  CHECK(price>=0),
  UNIQUE(service_id,plan_id,starts_on)
) ENGINE=InnoDB;

CREATE TABLE invoices (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  encounter_id BIGINT NOT NULL,
  FOREIGN KEY (encounter_id) REFERENCES encounters(id),
  insurer_id BIGINT NULL,
  FOREIGN KEY (insurer_id) REFERENCES insurers(id),
  plan_id BIGINT NOT NULL,
  FOREIGN KEY (plan_id) REFERENCES plans(id),
  issued_on DATE NOT NULL,
  total DECIMAL(12,2) NOT NULL,
  patient_share DECIMAL(12,2) NOT NULL,
  insurer_share DECIMAL(12,2) NOT NULL,
  status ENUM('PENDIENTE','PARCIAL','PAGADA','VENCIDA','ANULADA') NOT NULL,
  void_date DATE,
  void_reason VARCHAR(200),
  UNIQUE(encounter_id),
  CHECK(total>=0 AND patient_share>=0 AND insurer_share>=0 AND total=patient_share+insurer_share)
) ENGINE=InnoDB;

CREATE TABLE invoice_items (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  invoice_id BIGINT NOT NULL,
  FOREIGN KEY (invoice_id) REFERENCES invoices(id),
  service_id BIGINT NOT NULL,
  FOREIGN KEY (service_id) REFERENCES services(id),
  quantity INT NOT NULL,
  unit_price DECIMAL(12,2) NOT NULL,
  CHECK(quantity>0 AND unit_price>=0),
  UNIQUE(invoice_id,service_id)
) ENGINE=InnoDB;

CREATE TABLE payments (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  invoice_id BIGINT NOT NULL,
  FOREIGN KEY (invoice_id) REFERENCES invoices(id),
  amount DECIMAL(12,2) NOT NULL,
  paid_on DATE NOT NULL,
  payer ENUM('PACIENTE','ASEGURADORA') NOT NULL DEFAULT 'PACIENTE',
  method ENUM('EFECTIVO','TARJETA','TRANSFERENCIA','PSE') NOT NULL,
  CHECK(amount>0)
) ENGINE=InnoDB;

CREATE TABLE monthly_production (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  month_start DATE NOT NULL,
  visits INT NOT NULL,
  billed DECIMAL(12,2) NOT NULL,
  UNIQUE(doctor_id,month_start)
) ENGINE=InnoDB;

CREATE TABLE doctor_accounts (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  doctor_id BIGINT NOT NULL,
  FOREIGN KEY (doctor_id) REFERENCES doctors(id),
  login_name VARCHAR(32) NOT NULL UNIQUE
) ENGINE=InnoDB;
