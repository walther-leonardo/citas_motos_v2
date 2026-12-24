-- Ejecutar una vez en TiDB v2 de desarrollo, tras 004_call_attribution.sql,
-- antes de activar el importador histórico. No borra citas ni horarios.
-- Las nuevas citas siguen requiriendo hora, nombre, placa y teléfono en el API.
ALTER TABLE appointments MODIFY COLUMN scheduled_time TIME NULL;
ALTER TABLE appointments MODIFY COLUMN plate VARCHAR(64) NOT NULL;
ALTER TABLE appointments MODIFY COLUMN customer_name VARCHAR(255) NOT NULL;
ALTER TABLE appointments
    ADD COLUMN legacy_id_lg BIGINT UNSIGNED NULL,
    ADD COLUMN legacy_document_number_raw TEXT NULL;
ALTER TABLE appointments ADD UNIQUE KEY uq_appointments_legacy_id_lg (legacy_id_lg);
