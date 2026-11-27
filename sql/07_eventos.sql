USE medicita_ips;
-- En la instancia de práctica el instalador debe activar event_scheduler antes.
SELECT @@event_scheduler;
-- Preparar una afiliación expirada para observar E3.
UPDATE affiliations SET active=1 WHERE ends_on='2026-09-30';
DROP EVENT IF EXISTS evt_marcar_inasistencias_diario;
DELIMITER $$
CREATE EVENT evt_marcar_inasistencias_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ON COMPLETION PRESERVE DO BEGIN DECLARE v_cut DATE DEFAULT '2026-11-30';
UPDATE appointments SET status='NO_ASISTIO',changed_at=v_cut,actor='evento.diario' WHERE status IN ('PROGRAMADA','CONFIRMADA') AND starts_at<v_cut; END$$
DELIMITER ;
DROP EVENT IF EXISTS evt_generar_recordatorios_diario;
DELIMITER $$
CREATE EVENT evt_generar_recordatorios_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ON COMPLETION PRESERVE DO BEGIN DECLARE v_cut DATE DEFAULT '2026-11-30';
INSERT INTO reminders(appointment_id,channel,status,scheduled_on) SELECT a.id,'SMS','PENDIENTE',v_cut FROM appointments a WHERE a.starts_at>=v_cut+INTERVAL 1 DAY AND a.starts_at<v_cut+INTERVAL 2 DAY AND a.status IN ('PROGRAMADA','CONFIRMADA') AND NOT EXISTS(SELECT 1 FROM reminders r WHERE r.appointment_id=a.id); END$$
DELIMITER ;
DROP EVENT IF EXISTS evt_vencer_afiliaciones_diario;
DELIMITER $$
CREATE EVENT evt_vencer_afiliaciones_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ON COMPLETION PRESERVE DO BEGIN DECLARE v_cut DATE DEFAULT '2026-11-30';
UPDATE affiliations SET active=0 WHERE ends_on<v_cut AND active; END$$
DELIMITER ;
DROP EVENT IF EXISTS evt_marcar_facturas_vencidas_diario;
DELIMITER $$
CREATE EVENT evt_marcar_facturas_vencidas_diario ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ON COMPLETION PRESERVE DO BEGIN DECLARE v_cut DATE DEFAULT '2026-11-30';
UPDATE invoices SET status='VENCIDA' WHERE status IN ('PENDIENTE','PARCIAL') AND issued_on<v_cut-INTERVAL 30 DAY; END$$
DELIMITER ;
DROP EVENT IF EXISTS evt_resumen_produccion_mensual;
DELIMITER $$
CREATE EVENT evt_resumen_produccion_mensual ON SCHEDULE EVERY 1 MONTH STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ON COMPLETION PRESERVE DO BEGIN DECLARE v_month DATE DEFAULT '2026-12-01'; DECLARE v_start DATE; SET v_start=v_month-INTERVAL 1 MONTH;
INSERT INTO monthly_production(doctor_id,month_start,visits,billed)
SELECT d.id,v_start,COUNT(e.id),COALESCE(SUM(f.total),0) FROM doctors d LEFT JOIN appointments a ON a.doctor_id=d.id LEFT JOIN encounters e ON e.appointment_id=a.id AND e.seen_at>=v_start AND e.seen_at<v_month LEFT JOIN invoices f ON f.encounter_id=e.id AND f.status<>'ANULADA' GROUP BY d.id
ON DUPLICATE KEY UPDATE visits=VALUES(visits),billed=VALUES(billed); END$$
DELIMITER ;
SELECT SLEEP(4);
SELECT EVENT_NAME,LAST_EXECUTED FROM information_schema.EVENTS WHERE EVENT_SCHEMA=DATABASE();
SELECT * FROM appointment_history WHERE actor='evento.diario';
SELECT * FROM reminders WHERE scheduled_on='2026-11-30';
SELECT * FROM affiliations WHERE ends_on='2026-09-30';
SELECT id,status FROM invoices WHERE status='VENCIDA';
SELECT * FROM monthly_production WHERE month_start='2026-11-01';
ALTER EVENT evt_marcar_inasistencias_diario DISABLE;
ALTER EVENT evt_generar_recordatorios_diario DISABLE;
ALTER EVENT evt_vencer_afiliaciones_diario DISABLE;
ALTER EVENT evt_marcar_facturas_vencidas_diario DISABLE;
ALTER EVENT evt_resumen_produccion_mensual DISABLE;
