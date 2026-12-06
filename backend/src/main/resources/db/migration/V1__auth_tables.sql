-- V1: tenancy and authentication tables
-- See docs/er-diagram.md sections 4.1 for the design.

-- ---------------------------------------------------------------
-- tenants: one row per customer company using Triagely
-- ---------------------------------------------------------------
CREATE TABLE tenants (
    id                 BIGINT       NOT NULL AUTO_INCREMENT,
    slug               VARCHAR(50)  NOT NULL,
    name               VARCHAR(150) NOT NULL,
    ticket_prefix      VARCHAR(10)  NOT NULL,
    ai_triage_enabled  BOOLEAN      NOT NULL DEFAULT TRUE,
    status             VARCHAR(20)  NOT NULL DEFAULT 'ACTIVE',
    created_at         DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at         DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6)
                                    ON UPDATE CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uq_tenants_slug (slug),
    UNIQUE KEY uq_tenants_ticket_prefix (ticket_prefix),
    CONSTRAINT chk_tenants_status CHECK (status IN ('ACTIVE', 'SUSPENDED'))
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4;

-- ---------------------------------------------------------------
-- users: admins, agents and customers. Each belongs to ONE tenant.
-- ---------------------------------------------------------------
CREATE TABLE users (
    id                  BIGINT       NOT NULL AUTO_INCREMENT,
    tenant_id           BIGINT       NOT NULL,
    email               VARCHAR(255) NOT NULL,
    password_hash       VARCHAR(100) NOT NULL,
    full_name           VARCHAR(120) NOT NULL,
    role                VARCHAR(20)  NOT NULL,
    active              BOOLEAN      NOT NULL DEFAULT TRUE,
    failed_login_count  INT          NOT NULL DEFAULT 0,
    locked_until        DATETIME(6)  NULL,
    last_login_at       DATETIME(6)  NULL,
    created_at          DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at          DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6)
                                     ON UPDATE CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    -- the same email may exist in two different companies, but not twice in one
    UNIQUE KEY uq_users_tenant_email (tenant_id, email),
    -- lets other tables use a tenant-safe foreign key (id + tenant_id)
    UNIQUE KEY uq_users_id_tenant (id, tenant_id),
    KEY idx_users_tenant_role_active (tenant_id, role, active),
    CONSTRAINT fk_users_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
    CONSTRAINT chk_users_role CHECK (role IN ('ADMIN', 'AGENT', 'CUSTOMER'))
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4;

-- ---------------------------------------------------------------
-- refresh_tokens: only a SHA-256 hash of each token is stored
-- ---------------------------------------------------------------
CREATE TABLE refresh_tokens (
    id              BIGINT      NOT NULL AUTO_INCREMENT,
    user_id         BIGINT      NOT NULL,
    token_hash      CHAR(64)    NOT NULL,
    expires_at      DATETIME(6) NOT NULL,
    revoked_at      DATETIME(6) NULL,
    replaced_by_id  BIGINT      NULL,
    created_at      DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uq_refresh_tokens_hash (token_hash),
    KEY idx_refresh_tokens_user (user_id),
    KEY idx_refresh_tokens_expires (expires_at),
    CONSTRAINT fk_refresh_tokens_user
        FOREIGN KEY (user_id) REFERENCES users (id),
    CONSTRAINT fk_refresh_tokens_replaced_by
        FOREIGN KEY (replaced_by_id) REFERENCES refresh_tokens (id)
) ENGINE = InnoDB
  DEFAULT CHARSET = utf8mb4;
