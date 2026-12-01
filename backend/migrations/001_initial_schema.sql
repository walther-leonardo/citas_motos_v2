-- Citas Motos v2: esquema inicial compatible con MySQL/TiDB.
-- Requiere una versión TiDB que aplique llaves foráneas (GA desde TiDB 8.5).
-- Ejecutar en la base de datos de v2. No contiene credenciales ni datos reales.
-- Antes de abrir escrituras: importar historial, consultar MAX(id) y fijar AUTO_INCREMENT
-- por encima de ese máximo. No mezclar escrituras de la aplicación con la importación.

CREATE TABLE branches (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    code VARCHAR(16) NOT NULL,
    name VARCHAR(100) NOT NULL,
    timezone_name VARCHAR(64) NOT NULL DEFAULT 'America/Lima',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uq_branches_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE roles (
    id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    name VARCHAR(32) NOT NULL,
    description VARCHAR(160) NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_roles_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE app_users (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    username VARCHAR(80) NOT NULL,
    display_name VARCHAR(160) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role_id SMALLINT UNSIGNED NOT NULL,
    must_change_password BOOLEAN NOT NULL DEFAULT TRUE,
    can_export BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at DATETIME(6) NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_app_users_username (username),
    KEY idx_app_users_role (role_id),
    CONSTRAINT fk_app_users_role
        FOREIGN KEY (role_id) REFERENCES roles (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE service_level_1 (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    name VARCHAR(120) NOT NULL,
    sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id),
    UNIQUE KEY uq_service_level_1_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE service_level_2 (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    service_level_1_id BIGINT UNSIGNED NOT NULL,
    name VARCHAR(160) NOT NULL,
    sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id),
    UNIQUE KEY uq_service_level_2_parent_name (service_level_1_id, name),
    KEY idx_service_level_2_parent (service_level_1_id),
    CONSTRAINT fk_service_level_2_level_1
        FOREIGN KEY (service_level_1_id) REFERENCES service_level_1 (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE service_level_3 (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    service_level_2_id BIGINT UNSIGNED NOT NULL,
    name VARCHAR(180) NOT NULL,
    sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id),
    UNIQUE KEY uq_service_level_3_parent_name (service_level_2_id, name),
    KEY idx_service_level_3_parent (service_level_2_id),
    CONSTRAINT fk_service_level_3_level_2
        FOREIGN KEY (service_level_2_id) REFERENCES service_level_2 (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE branch_schedule_versions (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    branch_id INT UNSIGNED NOT NULL,
    valid_from DATE NOT NULL,
    valid_to DATE NULL,
    interval_minutes SMALLINT UNSIGNED NOT NULL DEFAULT 20,
    capacity_per_interval SMALLINT UNSIGNED NOT NULL DEFAULT 2,
    created_by_user_id BIGINT UNSIGNED NULL,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uq_schedule_branch_start (branch_id, valid_from),
    KEY idx_schedule_branch_dates (branch_id, valid_from, valid_to),
    CONSTRAINT fk_schedule_branch
        FOREIGN KEY (branch_id) REFERENCES branches (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_schedule_created_by
        FOREIGN KEY (created_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE branch_schedule_days (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    schedule_version_id BIGINT UNSIGNED NOT NULL,
    weekday TINYINT UNSIGNED NOT NULL COMMENT '1=lunes ... 7=domingo',
    is_open BOOLEAN NOT NULL DEFAULT FALSE,
    opens_at TIME NULL,
    closes_at TIME NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_schedule_version_weekday (schedule_version_id, weekday),
    CONSTRAINT fk_schedule_days_version
        FOREIGN KEY (schedule_version_id) REFERENCES branch_schedule_versions (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE branch_date_closures (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    branch_id INT UNSIGNED NOT NULL,
    closure_date DATE NOT NULL,
    reason VARCHAR(240) NULL,
    created_by_user_id BIGINT UNSIGNED NULL,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uq_branch_closure_date (branch_id, closure_date),
    CONSTRAINT fk_branch_closure_branch
        FOREIGN KEY (branch_id) REFERENCES branches (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_branch_closure_user
        FOREIGN KEY (created_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE appointments (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    branch_id INT UNSIGNED NOT NULL,
    scheduled_date DATE NOT NULL,
    scheduled_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'scheduled',

    plate VARCHAR(24) NOT NULL,
    customer_name VARCHAR(180) NOT NULL,
    document_number VARCHAR(24) NULL,
    phone VARCHAR(40) NOT NULL,
    email VARCHAR(254) NULL,

    vehicle_model VARCHAR(120) NULL,
    vehicle_type VARCHAR(80) NULL,
    legacy_nveh VARCHAR(255) NULL,

    service_level_3_id BIGINT UNSIGNED NULL,
    service_level_1_snapshot VARCHAR(120) NULL,
    service_level_2_snapshot VARCHAR(160) NULL,
    service_level_3_snapshot VARCHAR(180) NULL,
    comments TEXT NULL,

    created_date DATE NOT NULL,
    created_time TIME NULL,
    created_by_user_id BIGINT UNSIGNED NULL,
    legacy_created_by_name VARCHAR(100) NULL,

    cancelled_at DATETIME(6) NULL,
    cancellation_reason VARCHAR(500) NULL,
    cancelled_by_user_id BIGINT UNSIGNED NULL,

    rescheduled_from_appointment_id BIGINT UNSIGNED NULL,
    updated_at DATETIME(6) NULL,
    updated_by_user_id BIGINT UNSIGNED NULL,

    legacy_scheduled_date_text VARCHAR(32) NULL,
    legacy_scheduled_time_text VARCHAR(32) NULL,
    legacy_created_date_text VARCHAR(32) NULL,
    legacy_branch_name VARCHAR(100) NULL,

    PRIMARY KEY (id),
    KEY idx_appointments_planner (branch_id, scheduled_date, scheduled_time, status),
    KEY idx_appointments_created_date (created_date),
    KEY idx_appointments_plate (plate),
    KEY idx_appointments_document (document_number),
    KEY idx_appointments_phone (phone),
    KEY idx_appointments_name (customer_name),
    KEY idx_appointments_service (service_level_3_id),
    KEY idx_appointments_rescheduled_from (rescheduled_from_appointment_id),
    CONSTRAINT fk_appointments_branch
        FOREIGN KEY (branch_id) REFERENCES branches (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointments_service_level_3
        FOREIGN KEY (service_level_3_id) REFERENCES service_level_3 (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointments_created_by
        FOREIGN KEY (created_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointments_cancelled_by
        FOREIGN KEY (cancelled_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointments_updated_by
        FOREIGN KEY (updated_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointments_rescheduled_from
        FOREIGN KEY (rescheduled_from_appointment_id) REFERENCES appointments (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE slot_holds (
    id CHAR(36) NOT NULL,
    branch_id INT UNSIGNED NOT NULL,
    scheduled_date DATE NOT NULL,
    scheduled_time TIME NOT NULL,
    created_by_user_id BIGINT UNSIGNED NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY idx_slot_holds_capacity (branch_id, scheduled_date, scheduled_time, expires_at),
    KEY idx_slot_holds_expiration (expires_at),
    CONSTRAINT fk_slot_holds_branch
        FOREIGN KEY (branch_id) REFERENCES branches (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_slot_holds_user
        FOREIGN KEY (created_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE appointment_audit (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    appointment_id BIGINT UNSIGNED NOT NULL,
    actor_user_id BIGINT UNSIGNED NULL,
    action_type VARCHAR(32) NOT NULL,
    changed_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    previous_values JSON NULL,
    new_values JSON NULL,
    PRIMARY KEY (id),
    KEY idx_appointment_audit_appointment (appointment_id, changed_at),
    KEY idx_appointment_audit_actor (actor_user_id, changed_at),
    CONSTRAINT fk_appointment_audit_appointment
        FOREIGN KEY (appointment_id) REFERENCES appointments (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_appointment_audit_actor
        FOREIGN KEY (actor_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE api_clients (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    name VARCHAR(120) NOT NULL,
    token_hash CHAR(64) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_by_user_id BIGINT UNSIGNED NULL,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    last_used_at DATETIME(6) NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_api_clients_token_hash (token_hash),
    CONSTRAINT fk_api_clients_created_by
        FOREIGN KEY (created_by_user_id) REFERENCES app_users (id)
        ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Datos base acordados. Los horarios se configuran desde Administración;
-- no se inventan horas de apertura/cierre por sede.
INSERT IGNORE INTO roles (id, name, description) VALUES
    (1, 'operator', 'Agendar y gestionar citas'),
    (2, 'supervisor', 'Administrar horarios, catálogo y exportaciones autorizadas'),
    (3, 'superadmin', 'Administrar usuarios y consultar costos');

INSERT IGNORE INTO branches (id, code, name, timezone_name, is_active) VALUES
    (1, 'PAN', 'Panama', 'America/Lima', TRUE),
    (2, 'SM', 'San Miguel', 'America/Lima', TRUE),
    (3, 'SM_MML', 'SM MML', 'America/Lima', TRUE),
    (4, 'SUR', 'Surquillo', 'America/Lima', TRUE);

INSERT IGNORE INTO service_level_1 (id, name, sort_order, is_active) VALUES
    (1, 'Mecánica', 1, TRUE),
    (2, 'B&P', 2, TRUE),
    (3, 'Otros', 3, TRUE),
    (4, 'PDI', 4, TRUE);

-- Regla de servicio obligatorio en nuevas citas:
-- El API debe validar que service_level_3_id y los tres snapshots estén presentes,
-- y que Nivel 3 pertenezca a Nivel 2, que a su vez pertenezca a Nivel 1.
-- La nulabilidad del FK/snapshots permite importar fielmente registros legacy.
-- Los comentarios permanecen opcionales.

-- Capacidad se confirma dentro de transacciones breves. El backend debe bloquear
-- la fila de la sede (SELECT id FROM branches WHERE id=? FOR UPDATE) antes de
-- contar citas activas y holds vigentes de esa sede/hora. Así se evita exceder
-- capacity_per_interval con solicitudes concurrentes. El mismo protocolo se usa
-- para crear/consumir holds, cancelar y reprogramar.
