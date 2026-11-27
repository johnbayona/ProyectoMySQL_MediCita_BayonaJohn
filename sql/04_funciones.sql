USE medicita_ips;
DROP FUNCTION IF EXISTS fn_edad;
DELIMITER $$
CREATE FUNCTION fn_edad(p_fecha_nacimiento DATE,p_fecha_ref DATE) RETURNS INT DETERMINISTIC NO SQL
RETURN TIMESTAMPDIFF(YEAR,p_fecha_nacimiento,p_fecha_ref)$$
DELIMITER ;
DROP FUNCTION IF EXISTS fn_imc;
DELIMITER $$
CREATE FUNCTION fn_imc(p_peso_kg DECIMAL(6,2),p_talla_cm DECIMAL(6,2)) RETURNS DECIMAL(6,2) DETERMINISTIC NO SQL
RETURN ROUND(p_peso_kg/NULLIF(POW(p_talla_cm/100,2),0),2)$$
DELIMITER ;
DROP FUNCTION IF EXISTS fn_tarifa_vigente;
DELIMITER $$
CREATE FUNCTION fn_tarifa_vigente(p_servicio BIGINT,p_plan BIGINT,p_fecha DATE) RETURNS DECIMAL(12,2) NOT DETERMINISTIC READS SQL DATA
BEGIN DECLARE v_n INT; DECLARE v_price DECIMAL(12,2);
SELECT COUNT(*),MAX(price) INTO v_n,v_price FROM rates WHERE service_id=p_servicio AND plan_id=p_plan AND starts_on<=p_fecha AND (ends_on IS NULL OR ends_on>=p_fecha);
IF v_n<>1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No existe una tarifa única vigente'; END IF;
RETURN v_price; END$$
DELIMITER ;
DROP FUNCTION IF EXISTS fn_saldo_factura;
DELIMITER $$
CREATE FUNCTION fn_saldo_factura(p_factura BIGINT) RETURNS DECIMAL(12,2) NOT DETERMINISTIC READS SQL DATA
RETURN (SELECT IF(status='ANULADA',0,total-COALESCE((SELECT SUM(amount) FROM payments WHERE invoice_id=f.id),0)) FROM invoices f WHERE id=p_factura)$$
DELIMITER ;
DROP FUNCTION IF EXISTS fn_medico_disponible;
DELIMITER $$
CREATE FUNCTION fn_medico_disponible(p_medico BIGINT,p_inicio DATETIME,p_duracion_min INT) RETURNS BOOLEAN NOT DETERMINISTIC READS SQL DATA
BEGIN DECLARE v_end DATETIME; SET v_end=TIMESTAMPADD(MINUTE,p_duracion_min,p_inicio);
RETURN p_duracion_min>0 AND DATE(v_end)=DATE(p_inicio) AND EXISTS(SELECT 1 FROM schedules WHERE doctor_id=p_medico AND weekday_no=WEEKDAY(p_inicio) AND starts<=TIME(p_inicio) AND ends>=TIME(v_end)) AND NOT EXISTS(SELECT 1 FROM absences WHERE doctor_id=p_medico AND DATE(p_inicio) BETWEEN starts_on AND ends_on) AND NOT EXISTS(SELECT 1 FROM appointments WHERE doctor_id=p_medico AND status<>'CANCELADA' AND starts_at<v_end AND ends_at>p_inicio); END$$
DELIMITER ;
SELECT fn_edad('2000-12-01','2026-11-30') edad_25,fn_imc(70,175) imc_22_86,fn_imc(70,0) debe_ser_null,fn_tarifa_vigente(1,1,'2026-11-01') tarifa_166000,fn_saldo_factura(4) anulada_cero,fn_medico_disponible(1,'2026-12-01 09:20',20) consecutiva_1,fn_medico_disponible(1,'2026-12-01 09:10',20) cruce_0;
DROP PROCEDURE IF EXISTS qa_expected;
DELIMITER $$
CREATE PROCEDURE qa_expected() BEGIN
 DECLARE v_seen BOOLEAN DEFAULT FALSE;
 BEGIN DECLARE CONTINUE HANDLER FOR 1644 SET v_seen=TRUE;
 -- ⚠️ ESPERADO: ERROR 1644 Tarifa ausente
 SET @bad=fn_tarifa_vigente(1,1,'2025-01-01');
 END;
 IF NOT v_seen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La prueba negativa no falló'; END IF;
 SELECT 'Tarifa ausente' AS prueba, 1644 AS error_capturado;
END$$
DELIMITER ;
CALL qa_expected();
DROP PROCEDURE qa_expected;
