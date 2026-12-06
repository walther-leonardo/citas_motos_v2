-- Ejecutar UNA VEZ en TiDB de desarrollo después de 001_initial_schema.sql.
-- Conserva todas las citas anteriores; los campos nuevos comienzan vacíos.
CREATE TABLE campaigns (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    name VARCHAR(160) NOT NULL,
    sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id),
    UNIQUE KEY uq_campaigns_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE booking_settings (
    id TINYINT UNSIGNED NOT NULL,
    require_call_direction BOOLEAN NOT NULL DEFAULT FALSE,
    require_campaign BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT INTO booking_settings (id, require_call_direction, require_campaign)
VALUES (1, FALSE, FALSE);

ALTER TABLE appointments
    ADD COLUMN call_direction VARCHAR(10) NULL,
    ADD COLUMN campaign_id BIGINT UNSIGNED NULL,
    ADD COLUMN campaign_snapshot VARCHAR(160) NULL;

ALTER TABLE appointments
    ADD KEY idx_appointments_campaign (campaign_id),
    ADD KEY idx_appointments_call_direction (call_direction);

ALTER TABLE appointments
    ADD CONSTRAINT fk_appointments_campaign
        FOREIGN KEY (campaign_id) REFERENCES campaigns (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT;
