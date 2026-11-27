USE medicita_ips;
SET @c=DATE('2026-11-30');
-- Q01 Pacientes nacidos antes de 1960. Técnica: filtro y orden.
SELECT doc_type,doc_no,CONCAT_WS(' ',first_name,last_name) nombre,birth_date FROM patients WHERE birth_date<'1960-01-01' ORDER BY birth_date,id;

-- Q02 Médicos activos. Técnica: filtro.
SELECT first_name,last_name,registration,email FROM doctors WHERE active ORDER BY last_name,id;

-- Q03 Primera semana de diciembre. Técnica: intervalo semiabierto.
SELECT * FROM appointments WHERE starts_at>='2026-12-01' AND starts_at<'2026-12-08' ORDER BY starts_at,id;

-- Q04 Exámenes en mg/dL. Técnica: filtro.
SELECT name,unit,low_value,high_value FROM lab_tests WHERE unit='mg/dL';

-- Q05 Carga por estado. Técnica: agrupación.
SELECT status,COUNT(*) citas FROM appointments GROUP BY status ORDER BY citas DESC,status;

-- Q06 Facturas altas de noviembre. Técnica: filtro.
SELECT id,issued_on,total FROM invoices WHERE issued_on>='2026-11-01' AND issued_on<'2026-12-01' AND total>150000 ORDER BY total DESC,id;

-- Q07 Pacientes sin correo. Técnica: IS NULL.
SELECT doc_type,doc_no,first_name,last_name FROM patients WHERE email IS NULL;

-- Q08 Cinco servicios particulares más costosos. Técnica: orden y límite; plan 4 según la carga.
SELECT service_id,price FROM rates WHERE plan_id=4 AND starts_on<=@c AND (ends_on IS NULL OR ends_on>=@c) ORDER BY price DESC,service_id LIMIT 5;

-- Q09 Agenda del 1 de diciembre. Técnica: JOIN.
SELECT TIME(a.starts_at) hora,CONCAT_WS(' ',p.first_name,p.last_name) paciente,CONCAT_WS(' ',d.first_name,d.last_name) medico,x.name especialidad,r.room_number,s.name sede FROM appointments a JOIN patients p ON p.id=a.patient_id JOIN doctors d ON d.id=a.doctor_id JOIN specialties x ON x.id=a.specialty_id JOIN rooms r ON r.id=a.room_id JOIN sites s ON s.id=r.site_id WHERE a.starts_at>='2026-12-01' AND a.starts_at<'2026-12-02' ORDER BY a.starts_at,a.id;

-- Q10 Afiliaciones al corte. Técnica: JOIN temporal.
SELECT p.first_name,p.last_name,i.name,l.code,f.starts_on,f.ends_on FROM affiliations f JOIN patients p ON p.id=f.patient_id JOIN insurers i ON i.id=f.insurer_id JOIN plans l ON l.id=f.plan_id WHERE f.starts_on<=@c AND (f.ends_on IS NULL OR f.ends_on>=@c);

-- Q11 Habilitaciones combinadas. Técnica: dos puentes.
SELECT d.last_name,x.name especialidad,s.name sede FROM doctors d JOIN doctor_specialties a ON a.doctor_id=d.id JOIN specialties x ON x.id=a.specialty_id JOIN doctor_sites b ON b.doctor_id=d.id JOIN sites s ON s.id=b.site_id;

-- Q12 Diagnósticos principales de noviembre. Técnica: JOIN.
SELECT e.seen_at,p.last_name paciente,d.last_name medico,c.code,c.name FROM encounters e JOIN appointments a ON a.id=e.appointment_id JOIN patients p ON p.id=a.patient_id JOIN doctors d ON d.id=a.doctor_id JOIN encounter_diagnoses h ON h.encounter_id=e.id JOIN diagnoses c ON c.id=h.diagnosis_id WHERE h.is_primary AND e.seen_at>='2026-11-01' AND e.seen_at<'2026-12-01';

-- Q13 Detalle de fórmulas. Técnica: JOIN.
SELECT f.issued_on,p.last_name paciente,d.last_name medico,m.name medicamento,g.name principio,t.dose,t.frequency,t.days FROM encounters e JOIN appointments a ON a.id=e.appointment_id JOIN patients p ON p.id=a.patient_id JOIN doctors d ON d.id=a.doctor_id JOIN prescriptions f ON f.encounter_id=e.id JOIN prescription_items t ON t.prescription_id=f.id JOIN medications m ON m.id=t.medication_id JOIN ingredients g ON g.id=m.ingredient_id;

-- Q14 Resultados fuera del rango. Técnica: JOIN y comparación.
SELECT p.last_name,t.name,b.result_value,t.unit,t.low_value,t.high_value FROM encounters e JOIN appointments a ON a.id=e.appointment_id JOIN patients p ON p.id=a.patient_id JOIN doctors d ON d.id=a.doctor_id JOIN lab_orders o ON o.encounter_id=e.id JOIN lab_order_items b ON b.order_id=o.id JOIN lab_tests t ON t.id=b.test_id WHERE b.result_value NOT BETWEEN t.low_value AND t.high_value;

-- Q15 Cancelaciones trazables. Técnica: JOIN.
SELECT a.id,r.name motivo,h.actor,h.changed_at FROM appointments a JOIN appointment_history h ON h.appointment_id=a.id JOIN cancellation_reasons r ON r.id=a.reason_id WHERE h.new_status='CANCELADA';

-- Q16 Tres atenciones o más por especialidad y mes. Técnica: GROUP BY y HAVING.
SELECT x.name,DATE_FORMAT(e.seen_at,'%Y-%m') mes,COUNT(*) atenciones FROM encounters e JOIN appointments a ON a.id=e.appointment_id JOIN specialties x ON x.id=a.specialty_id GROUP BY x.id,x.name,mes HAVING COUNT(*)>=3;

-- Q17 Activos sin reserva en diciembre. Técnica: anti-join.
SELECT d.id,d.last_name FROM doctors d LEFT JOIN appointments a ON a.doctor_id=d.id AND a.starts_at>='2026-12-01' AND a.starts_at<'2027-01-01' WHERE d.active AND a.id IS NULL;

-- Q18 Porcentaje de inasistencia. Técnica: LEFT JOIN y agregación.
SELECT s.name,ROUND(100*SUM(IF(a.status='NO_ASISTIO',1,0))/NULLIF(COUNT(a.id),0),2) porcentaje FROM sites s LEFT JOIN rooms r ON r.site_id=s.id LEFT JOIN appointments a ON a.room_id=r.id AND a.starts_at<@c GROUP BY s.id,s.name ORDER BY porcentaje DESC;

-- Q19 Cartera por aseguradora. Técnica: preagrupar pagos por factura y pagador.
SELECT i.name,COALESCE(SUM(f.insurer_share),0) facturado,COALESCE(SUM(b.paid),0) abonado,COALESCE(SUM(f.insurer_share-COALESCE(b.paid,0)),0) saldo FROM insurers i LEFT JOIN invoices f ON f.insurer_id=i.id AND f.status<>'ANULADA' LEFT JOIN (SELECT invoice_id,SUM(amount) paid FROM payments WHERE payer='ASEGURADORA' GROUP BY invoice_id) b ON b.invoice_id=f.id GROUP BY i.id,i.name;

-- Q20 Satisfacción con dos o más encuestas. Técnica: HAVING.
SELECT d.last_name,ROUND(AVG(s.score),2) promedio,COUNT(*) encuestas FROM surveys s JOIN appointments a ON a.id=s.appointment_id JOIN doctors d ON d.id=a.doctor_id GROUP BY d.id,d.last_name HAVING COUNT(*)>=2 ORDER BY promedio DESC,d.id;

-- Q21 Pacientes sobre el promedio. Técnica: subconsulta de conteos.
WITH c AS (SELECT p.id,p.last_name,COUNT(a.id) n FROM patients p LEFT JOIN appointments a ON a.patient_id=p.id GROUP BY p.id,p.last_name) SELECT * FROM c WHERE n>(SELECT AVG(n) FROM c);

-- Q22 Médicos del paciente más atendido. Técnica: máximo con empates.
WITH c AS (SELECT a.patient_id,COUNT(*) n FROM encounters e JOIN appointments a ON a.id=e.appointment_id GROUP BY a.patient_id) SELECT DISTINCT d.id,d.last_name FROM encounters e JOIN appointments a ON a.id=e.appointment_id JOIN patients p ON p.id=a.patient_id JOIN doctors d ON d.id=a.doctor_id WHERE a.patient_id IN (SELECT patient_id FROM c WHERE n=(SELECT MAX(n) FROM c));

-- Q23 Consultorios nunca usados. Técnica: NOT EXISTS.
SELECT * FROM rooms r WHERE NOT EXISTS(SELECT 1 FROM appointments a WHERE a.room_id=r.id);

-- Q24 Pacientes con alergia y fórmula. Técnica: doble EXISTS.
SELECT p.id,p.last_name FROM patients p WHERE EXISTS(SELECT 1 FROM patient_allergies k WHERE k.patient_id=p.id) AND EXISTS(SELECT 1 FROM prescriptions f JOIN encounters e ON e.id=f.encounter_id JOIN appointments a ON a.id=e.appointment_id WHERE a.patient_id=p.id);

-- Q25 Mayor producción por especialidad. Técnica: máximo correlacionado.
WITH c AS (SELECT a.specialty_id,a.doctor_id,COUNT(*) n FROM encounters e JOIN appointments a ON a.id=e.appointment_id GROUP BY a.specialty_id,a.doctor_id) SELECT x.name,d.last_name,c.n FROM c JOIN doctors d ON d.id=c.doctor_id JOIN specialties x ON x.id=c.specialty_id WHERE c.n=(SELECT MAX(b.n) FROM c b WHERE b.specialty_id=c.specialty_id);

-- Q26 Factura mayor al promedio de su aseguradora. Técnica: subconsulta correlacionada.
SELECT f.id,f.insurer_id,f.total FROM invoices f WHERE f.status<>'ANULADA' AND f.total>(SELECT AVG(b.total) FROM invoices b WHERE b.insurer_id=f.insurer_id AND b.status<>'ANULADA');

-- Q27 Participación de cada sede en noviembre. Técnica: subconsulta en FROM y suma global.
SELECT s.name,b.billed,ROUND(100*b.billed/NULLIF(SUM(b.billed) OVER(),0),2) porcentaje FROM (SELECT r.site_id,SUM(f.total) billed FROM invoices f JOIN encounters e ON e.id=f.encounter_id JOIN appointments a ON a.id=e.appointment_id JOIN rooms r ON r.id=a.room_id WHERE f.status<>'ANULADA' AND e.seen_at>='2026-11-01' AND e.seen_at<'2026-12-01' GROUP BY r.site_id) b JOIN sites s ON s.id=b.site_id;

-- Q28 Última cita hasta fin del día de corte. Técnica: ROW_NUMBER y subconsulta.
SELECT p.id,p.last_name,b.starts_at,DATEDIFF(@c,b.starts_at) dias FROM patients p LEFT JOIN (SELECT patient_id,starts_at,ROW_NUMBER() OVER(PARTITION BY patient_id ORDER BY starts_at DESC,id DESC) rn FROM appointments WHERE starts_at<DATE_ADD(@c,INTERVAL 1 DAY)) b ON b.patient_id=p.id AND b.rn=1;

-- Q29 Hipertensión y última sistólica ≥140. Técnica: EXISTS y ranking.
WITH v AS (SELECT a.patient_id,t.systolic,e.seen_at,ROW_NUMBER() OVER(PARTITION BY a.patient_id ORDER BY e.seen_at DESC,e.id DESC) rn FROM vital_signs t JOIN encounters e ON e.id=t.encounter_id JOIN appointments a ON a.id=e.appointment_id) SELECT * FROM v WHERE rn=1 AND systolic>=140 AND EXISTS(SELECT 1 FROM encounter_diagnoses h JOIN diagnoses c ON c.id=h.diagnosis_id JOIN encounters e ON e.id=h.encounter_id JOIN appointments a ON a.id=e.appointment_id WHERE a.patient_id=v.patient_id AND c.code='I10');

-- Q30 Tres diagnósticos por sede. Técnica: subconsulta y orden estable.
WITH c AS (SELECT r.site_id,k.code,COUNT(*) n FROM encounter_diagnoses h JOIN diagnoses k ON k.id=h.diagnosis_id JOIN encounters e ON e.id=h.encounter_id JOIN appointments a ON a.id=e.appointment_id JOIN rooms r ON r.id=a.room_id GROUP BY r.site_id,k.code) SELECT * FROM (SELECT c.*,ROW_NUMBER() OVER(PARTITION BY site_id ORDER BY n DESC,code) posicion FROM c) b WHERE posicion<=3 ORDER BY site_id,posicion;
