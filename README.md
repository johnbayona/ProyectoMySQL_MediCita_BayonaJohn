# MediCita IPS · Agenda, atención y cartera
Objetivo: reunir agenda, atención y facturación de Cabecera, Cañaveral, Girón Centro y Piedecuesta sin perder la trazabilidad entre una cita, lo atendido y lo cobrado. Implementación para laboratorio con datos ficticios. Las evidencias personales y las pruebas nativas quedan por ejecutar.

## Reglas corroboradas
| Regla | ¿Se confirma? | Evidencia (quién lo dijo) | Corrección |
|---|---|---|---|
| RP-01 Documento único por tipo | Sí | Hernán Rueda: el número puede coincidir entre tipos. | Clave de negocio: tipo + número. |
| RP-02 Un teléfono | No | Rueda: varios, uno principal. | Una fila por teléfono; distinguir «como máximo uno principal» de «debe existir uno». |
| RP-03 Una especialidad | No | Marcela Ortiz: Salazar es internista y cardióloga. | Relación médico–especialidad N:M. |
| RP-04 Varias sedes | Sí | Ortiz: Pabón rota sin depender de su especialidad. | Separar sede habilitada y especialidad habilitada. |
| RP-05 Duración según tipo | Sí | Rueda: el tipo define 20, 30 o 40 minutos. | Comprobar el intervalo completo. |
| RP-06 Sin cruce de médico | Sí | Rueda: ni médico ni consultorio admiten cruces. | Verificar los dos recursos por separado. |
| RP-07 Horario y novedades | Sí | Ortiz describe día, sede, consultorio y ausencia; Rueda exige horario. | Validar la franja concreta y cualquier intersección con una novedad. |
| RP-08 Cancelar sin motivo | No | Rueda: toda cancelación lleva motivo de la lista. | Exigir referencia a motivo válido. |
| RP-09 Historial de estados | Sí | Rueda pide anterior, nuevo, cuándo y quién. | Registrar cada transición, no solo el estado final. |
| RP-10 Varias afiliaciones vigentes | No | Rueda: guarda historial, solo una vigente. | Prevenir periodos superpuestos por paciente; sin vigente, particular. |
| RP-11 Varios diagnósticos, uno principal | Sí | Ortiz: uno o varios, uno principal. | Exigir exactamente uno al completar la atención y evitar repetir código. |
| RP-12 Alergia impide formular | Sí | Ortiz: se registra por principio activo, no por marca. | Cruzar paciente, principio y medicamento antes de aceptar el renglón. |
| RP-13 Precio universal | No | Liliana Prada: depende del plan y de la fecha del servicio. | Buscar vigencia aplicable y copiar el precio a la factura. |
| RP-14 Borrar factura errada | No | Prada: las facturas nunca se borran. | Anular conservando documento; el DCL exige motivo, fecha y ausencia de abonos. |
| RP-15 Pagada al completar abonos | Sí | Prada: pueden existir varios pagos de distintos medios. | Comparar suma abonada con total; no inferir pago por contar abonos. |

## Reglas adicionales explícitas y trazabilidad propuesta
Los casos siguientes sirven para revisar el diseño y las rutas de escritura indicadas más abajo.
| Entrevista | Requisito → objeto candidato | Caso de aceptación |
|---|---|---|
| Ortiz | Registro médico y correo institucional → doctors; horario semanal por consultorio y ausencias fechadas → schedules, absences | Buscar profesional por registro; rechazar cita en otra sede a esa hora o durante vacaciones. |
| Ortiz | Atención con seis signos, diagnósticos CIE-10 y procedimientos CUPS → vital_signs, encounter_diagnoses, encounter_services | Rechazar sistólica 1200 o temperatura 5; conservar dos diagnósticos distintos con un único principal. |
| Ortiz | Fórmula con medicamentos, dosis, frecuencia y días → prescriptions, prescription_items, patient_allergies | Otra marca con el mismo principio también se rechaza. |
| Ortiz | Orden multiexamen, unidad, mínimo, máximo y resultado → lab_orders, lab_order_items, lab_tests | En un rango ficticio [10,20], 20 está dentro y 21 fuera. |
| Rueda | Identidad, nombres, apellidos, nacimiento, sexo, dirección, ciudad, correo opcional y contactos de emergencia → patients, patient_phones, emergency_contacts | Admitir paciente sin correo con dos teléfonos y dos contactos. |
| Rueda | Plan y aseguradora históricos → affiliations; particular por ausencia de afiliación | Seleccionar el plan en la fecha atendida, aunque haya cambiado después. |
| Rueda | Cita nace PROGRAMADA; estados y responsable de cada cambio → appointments, appointment_history, cancellation_reasons | Cancelar confirmada con motivo deja una transición fechada; sin motivo no cambia. |
| Rueda | Recordatorio un día antes por SMS, correo o WhatsApp y seguimiento del envío → reminders | Distinguir pendiente de enviado y fallido; no duplicar al repetir evento. |
| Rueda | Una encuesta por cita atendida, de 1 a 5, comentario opcional → surveys | Aceptar 5 sin comentario; rechazar segunda encuesta y cita no atendida. |
| Prada | Un documento por atención, renglones con cantidad y precio histórico, copago y parte aseguradora → invoices, invoice_items, rates, plans | Cambiar tarifa futura no altera factura anterior; particular debe el 100 %. |
| Prada | Abonos positivos por medio, estados, antigüedad y anulación → payments, invoices, sp_anular_factura | Una factura incompleta a 30 días no vence aún; a 31 sí. No borrar. |
| Prada | Producción mensual automática por médico → monthly_production y evento mensual | Dos servicios de una misma atención suman valor sin contar dos atenciones. |

## Tensiones y decisiones abiertas
- «Mínimo 10 registros en cada tabla» frente a «Planes: CONTRIBUTIVO, SUBSIDIADO, PREPAGADA y PARTICULAR […] úsalos tal cual». Respetar cuatro planes y las cuatro sedes. Pedir confirmación de la excepción de planes; no multiplicar estados ni ciudades ficticias para forzar cupos.
- «Una tabla (1–8)» frente a «5 servicios con la tarifa vigente […] para el plan PARTICULAR». Si se admiten identificadores, consultar solo tarifas con el ID de plan previamente resuelto. Si se exigen nombres legibles, proponer JOIN y documentar la excepción. Confirmar salida con el instructor.
- «1FN–4FN» y análisis de claves compuestas frente a «id BIGINT AUTO_INCREMENT PRIMARY KEY en todas las tablas». Conservar id físico y restricciones UNIQUE sobre claves candidatas compuestas. Un id artificial no elimina por sí solo dependencias.
- F-5 recibe médico, inicio y duración; P-3 además exige sede/consultorio correcto. F-5 responde disponibilidad general; P-3 verifica también horario del consultorio solicitado y que esté libre. Confirmar estrategia de serialización de reservas simultáneas.
- «Una atención genera una factura» y rechazo de doble facturación: UNIQUE impide dos, no obliga a crear la primera. Admitir atención temporalmente sin facturar; confirmar cuándo se exige el cierre. Igual distinción para principal clínico y teléfono principal.
- Fechas/estados: el corte de negocio es 2026-11-30, no el reloj del servidor. E-5 prueba noviembre como cierre al 1 de diciembre. Declarar qué significa «anterior al corte» en cada consulta; no mover la fecha de negocio para disparar las pruebas.
- Supuestos por confirmar: intervalos de citas [inicio, fin) para admitir consecutivas; vigencia por día con fin inclusivo; qué transiciones no descritas se permiten; tratamiento de abonos superiores al saldo y de abonos parciales sobre facturas ya vencidas; si se admiten medicamentos con varios principios. No imponer estas decisiones como palabras de los entrevistados.
- «Sin ayudas» y «diagrama […] HECHO A MANO»: foto, ingeniería inversa, capturas y conclusiones personales quedan pendientes de trabajo real. No se crean archivos de imagen vacíos.


## Instalación reproducible
Usar servidor **MySQL 8.0.18 o superior, rama 8**, en un laboratorio vacío; no usar MariaDB ni servidores institucionales. El script 01 elimina toda base preexistente llamada medicita_ips. El script 08 recrea cinco usuarios y roles de laboratorio: no usar una instancia compartida. Datos y códigos de servicios simulados, sin validez clínica ni comercial.
1. Desde Workbench, abrir una conexión de instalador con permisos de crear esquema, rutinas, vistas, triggers, eventos, usuarios y roles y conceder los privilegios usados. Comprobar con SELECT VERSION(), @@event_scheduler, @@sql_mode; habilitar el programador en la instancia de práctica antes de 07. Si la creación de funciones falla por política del binlog, revisar con quien administra el laboratorio; no modificar servidores ajenos.
2. Abrir y ejecutar **archivos completos** en orden: 01_ddl, 02_dml, 03_dql, 04_funciones, 05_procedimientos, 06_triggers, 07_eventos y 08_dcl. Para cada uno: File → Open SQL Script; quitar selecciones parciales; ejecutar el script completo. Usar UTF-8. Alternativa con mysql: abrir mysql -u root -p --default-character-set=utf8mb4 y usar SOURCE C:/MediCita/sql/01_ddl.sql (adaptar ruta sin espacios); repetir para 02–08. No usar --force. La salida de los errores esperados se obtiene mediante manejadores del código exacto: cualquier otro error detiene la prueba. Usar conexión nueva al pasar de una prueba de rol a otra.
3. En 08, guardar en privado las contraseñas aleatorias que devuelve CREATE USER. Nunca incluirlas en capturas ni Git. Si MySQL exige política adicional de contraseñas o privilegios de instalación, documentar el error real. El bloque final de limpieza es manual y está comentado para que no borre las cuentas antes de ensayarlas.
4. Para repetir de cero, rehacer 01–08 únicamente en la instancia desechable. No ejecutar 05 dos veces sobre la misma carga: los casos positivos insertan filas de ensayo. Los eventos tienen fecha de negocio fija en la prueba y se desactivan al final; no son tareas de producción.

## Normalización y diagramas
1FN: separar los teléfonos evita listas en una celda. 2FN: el correo depende del médico, no del par médico–especialidad. 3FN: el municipio de una sede se obtiene desde sites, no se copia en rooms. 4FN: Pabón puede ejercer dos especialidades en dos sedes de forma independiente. Dos puentes de pares únicos permiten recuperar las cuatro combinaciones sin escribir cuatro autorizaciones. El horario concreta dónde trabaja cada día.
Completar **diagramas/00_diagrama_er.jpg** con la foto propia y **diagramas/00_diagrama_logico.png** con la exportación de la base creada por 01. Desde Workbench: Database → Reverse Engineer → conexión → medicita_ips → seleccionar las tablas → finalizar; abrir el EER, distribuir por módulos y exportar en PNG. Comparar las 40 tablas y sus claves con el dibujo. Registrar aquí cualquier diferencia real y su motivo.

## Reglas implementadas y alcance
- DDL: CHECK para signos, montos, calificaciones y fechas; UNIQUE para documentos compuestos, ítems y factura por atención. Columnas generadas con UNIQUE admiten muchos secundarios pero solo un principal; sp_registrar_paciente crea el primero en una transacción. El diagnóstico principal se exige al facturar. Supuesto: el contacto de emergencia se completa después del alta inicial.
- sp_agendar_cita bloquea primero el médico y luego el consultorio, llama F5 y verifica la franja en el consultorio exacto. Intervalos [inicio,fin): 09:00–09:20 y 09:20–09:40 son consecutivos. F5 por sí sola no conoce el consultorio.
- sp_cancelar_cita restringe las transiciones de cancelación; T3 registra cambios, no reescribe la cita. T5 contrasta principios activos. Se modela un principio por medicamento, supuesto para el taller. No se concede UPDATE sobre renglones de fórmulas al médico.
- sp_alta_afiliacion y sp_alta_tarifa bloquean al paciente/servicio y controlan cruces de periodos inclusivos. sp_guardar_encuesta exige atención previa. Son apoyos de administración en 08. La carga inicial de 02 se hace antes de los triggers; un administrador con acceso directo debe respetar esas rutas. El mínimo de contactos y la creación eventual de factura requieren seguimiento de proceso.
- Precio por fecha de atención, no por fecha de emisión. Se copia al detalle. Pagos identificados por obligado: Q19 compara saldo de la aseguradora contra SU parte, sin sumar de nuevo una factura por cada abono. T4 conserva VENCIDA al recibir un abono insuficiente y pasa a PAGADA al completar. Abonos por encima de la parte del obligado se rechazan. sp_anular_factura no admite pagos previos.
- Corte para eventos diarios: 30/11/2026. Para «anterior al corte» se usa antes de las 00:00 de ese día; «hasta el corte» incluye el día completo. El resumen usa noviembre como mes cerrado. Estados y fechas del escenario no dependen de la fecha actual del equipo. En las altas, se distingue la hora real del registro de la fecha simulada de la cita.
- Catálogos cerrados: 4 sedes y 4 planes. Los copagos distintos del particular, precios, registros y datos clínicos son simulados. En Q08 se usa plan 4 según el orden reproducible de la carga. No se asume ese identificador fuera del laboratorio.

## Funciones
|Función|Características|Razón|
|---|---|---|
|fn_edad|DETERMINISTIC, NO SQL|Calcula años cumplidos a la fecha recibida.|
|fn_imc|DETERMINISTIC, NO SQL|Solo usa peso y talla; talla nula o cero devuelve NULL.|
|fn_tarifa_vigente|NOT DETERMINISTIC, READS SQL DATA|Cambiar tarifas puede cambiar la respuesta; exige exactamente una.|
|fn_saldo_factura|NOT DETERMINISTIC, READS SQL DATA|Depende de factura y abonos; anulada devuelve cero.|
|fn_medico_disponible|NOT DETERMINISTIC, READS SQL DATA|Horarios, reservas y novedades pueden cambiar.|

## Roles y permisos
Recepción: consulta administrativa y altas/reservas/cancelaciones por procedimiento. Médico: agenda filtrada por usuario conectado en v_my_agenda, lectura de pacientes y escritura clínica, sin borrar ni facturar. Facturación: vista no clínica, facturación y anulación mediante procedimiento, INSERT de abonos y sin UPDATE directo de facturas. Auditor: lectura sin documento, dirección, correo ni teléfonos del paciente ni contacto de emergencia; se limitan también las tablas auxiliares. Admin: todos los privilegios dentro de medicita_ips; ninguno global por este rol. Privilegio del instalador y rol admin no son equivalentes. Restricción de agenda por usuario: una cuenta local por médico, sin cuentas proxy ni acceso directo a appointments.

## Seis evidencias pendientes de captura en MySQL
|Archivo sugerido en diagramas/|Acción y qué debe verse|
|---|---|
|01_agenda.png|Tras 02, ejecutar SET @c=DATE('2026-11-30') y Q09 de 03: seis citas del 1 de diciembre con médico, hora y sede.|
|02_cartera.png|Q19: diez aseguradoras, con facturado, abonado y saldo; revisar una con abonos múltiples.|
|03_hipertension.png|Q29: último registro del paciente simulado 1, sistólica 145, una fila.|
|04_procedimiento.png|Tras 05: CALL sp_reporte_produccion('2026-11-01','2026-11-30'); diez médicos con atenciones, monto y promedio.|
|05_trigger.png|En 06: resultado de SELECT historial para @ca o rechazo capturado «Alergia por principio». Mostrar consulta y resultado.|
|06_evento.png|En 07: LAST_EXECUTED no nulo y diez filas de monthly_production para 2026-11-01. Si no se ejecutó, no presentar la consulta vacía como evidencia.|
Añadir vínculos Markdown a los archivos cuando existan. Registrar errores reales de los cinco usuarios en los espacios de 08, sin contraseñas.

## Conclusiones técnicas y estado de verificación
La agenda depende de intervalos, no solo de fechas de inicio. Guardar el importe histórico y agregar pagos antes de unirlos a la factura evita dos errores distintos de cartera. La trazabilidad separa el estado actual de los cambios anteriores. Completar después de la prueba local: ¿qué resultado observaste?, ¿qué regla lo explica?, ¿hubo diferencias?
Comprobación auxiliar: carga y 30 consultas evaluadas sobre un modelo relacional en memoria con adaptaciones de dialecto; todas obtuvieron filas. Esto no certifica compilación, permisos ni eventos de MySQL. Pendientes: ejecución nativa, diagrama manual, diagrama inverso, seis capturas y ensayos de roles. No se han publicado archivos ni simulado evidencia.
