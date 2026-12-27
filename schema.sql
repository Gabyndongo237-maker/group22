DROP DATABASE IF EXISTS digital_wallet;
CREATE DATABASE digital_wallet
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE digital_wallet;

-- 1. DEVISES
CREATE TABLE currencies (
    code CHAR(3) PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    decimal_places TINYINT NOT NULL,
    CONSTRAINT chk_decimal_places CHECK (decimal_places BETWEEN 0 AND 4)
) ENGINE=InnoDB;

INSERT INTO currencies (code, name, decimal_places) VALUES
    ('XAF', 'Franc CFA BEAC', 0),
    ('USD', 'Dollar americain', 2),
    ('EUR', 'Euro', 2);

-- 2. UTILISATEURS
CREATE TABLE users (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email_or_username VARCHAR(150) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    user_role ENUM('CUSTOMER','ADMIN','MERCHANT') NOT NULL DEFAULT 'CUSTOMER',
    status ENUM('ACTIVE','INACTIVE','BLOCKED') NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_user_role_status (user_role, status)
) ENGINE=InnoDB;

-- Administrateur système (reçoit frais, taxes, commissions)
-- Remplacez le hash par un vrai hash bcrypt/argon2 généré par l'application
INSERT INTO users (full_name, email_or_username, password_hash, user_role)
VALUES ('System Admin', 'system_admin', 'CHANGE_ME_HASH', 'ADMIN');

-- 3. PORTEFEUILLES
CREATE TABLE wallets (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    currency_code CHAR(3) NOT NULL,
    balance DECIMAL(19,4) NOT NULL DEFAULT 0.0000,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_wallet_user FOREIGN KEY (user_id) REFERENCES users(id),
    CONSTRAINT fk_wallet_currency FOREIGN KEY (currency_code) REFERENCES currencies(code),
    CONSTRAINT uq_user_currency UNIQUE (user_id, currency_code),
    CONSTRAINT chk_wallet_balance CHECK (balance >= 0)
) ENGINE=InnoDB;

-- Portefeuille XAF de l'administrateur système
INSERT INTO wallets (user_id, currency_code) VALUES (1, 'XAF');

-- 4. TAUX DE CHANGE
CREATE TABLE exchange_rates (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    from_currency CHAR(3) NOT NULL,
    to_currency CHAR(3) NOT NULL,
    rate DECIMAL(19,8) NOT NULL,
    effective_at DATETIME NOT NULL,
    updated_by BIGINT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_rate_from FOREIGN KEY (from_currency) REFERENCES currencies(code),
    CONSTRAINT fk_rate_to FOREIGN KEY (to_currency) REFERENCES currencies(code),
    CONSTRAINT fk_rate_admin FOREIGN KEY (updated_by) REFERENCES users(id),
    CONSTRAINT chk_rate_positive CHECK (rate > 0),
    CONSTRAINT chk_different_currencies CHECK (from_currency <> to_currency),
    CONSTRAINT uq_rate UNIQUE (from_currency, to_currency, effective_at)
) ENGINE=InnoDB;

-- 5. FRAIS ET TAXES
CREATE TABLE fee_settings (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    percentage_fee DECIMAL(7,4) NOT NULL DEFAULT 2.5000,
    fixed_fee_xaf DECIMAL(19,4) NOT NULL DEFAULT 100.0000,
    tax_rate DECIMAL(7,4) NOT NULL DEFAULT 19.2500,
    commission_rate DECIMAL(7,4) NOT NULL DEFAULT 1.0000,
    effective_from DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_by BIGINT NULL,
    CONSTRAINT fk_fee_admin FOREIGN KEY (updated_by) REFERENCES users(id),
    CONSTRAINT chk_percentage_fee CHECK (percentage_fee BETWEEN 0 AND 100),
    CONSTRAINT chk_fixed_fee CHECK (fixed_fee_xaf >= 0),
    CONSTRAINT chk_tax_rate CHECK (tax_rate BETWEEN 0 AND 100),
    CONSTRAINT chk_commission_rate CHECK (commission_rate BETWEEN 0 AND 100),
    INDEX idx_fee_effective (effective_from)
) ENGINE=InnoDB;

INSERT INTO fee_settings (percentage_fee, fixed_fee_xaf, tax_rate, commission_rate, updated_by)
VALUES (2.5, 100, 19.25, 1.0, 1);

-- 6. TRANSACTIONS
CREATE TABLE transactions (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    transaction_type ENUM('TRANSFER','MERCHANT_PAYMENT') NOT NULL,

    sender_user_id BIGINT NOT NULL,
    receiver_user_id BIGINT NOT NULL,
    sender_wallet_id BIGINT NOT NULL,
    receiver_wallet_id BIGINT NOT NULL,

    source_amount DECIMAL(19,4) NOT NULL,
    source_currency CHAR(3) NOT NULL,
    target_amount DECIMAL(19,4) NOT NULL,
    target_currency CHAR(3) NOT NULL,
    exchange_rate_used DECIMAL(19,8) NOT NULL DEFAULT 1,

    percentage_fee DECIMAL(7,4) NOT NULL,
    fixed_fee DECIMAL(19,4) NOT NULL,
    total_fee DECIMAL(19,4) NOT NULL,
    tax_rate DECIMAL(7,4) NOT NULL,
    tax_amount DECIMAL(19,4) NOT NULL,
    commission_rate DECIMAL(7,4) NOT NULL DEFAULT 0,
    commission_amount DECIMAL(19,4) NOT NULL DEFAULT 0,

    sender_debit DECIMAL(19,4) NOT NULL,
    receiver_credit DECIMAL(19,4) NOT NULL,

    status ENUM('PENDING','COMPLETED','FAILED','CANCELLED') NOT NULL DEFAULT 'PENDING',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_tx_sender FOREIGN KEY (sender_user_id) REFERENCES users(id),
    CONSTRAINT fk_tx_receiver FOREIGN KEY (receiver_user_id) REFERENCES users(id),
    CONSTRAINT fk_tx_sender_wallet FOREIGN KEY (sender_wallet_id) REFERENCES wallets(id),
    CONSTRAINT fk_tx_receiver_wallet FOREIGN KEY (receiver_wallet_id) REFERENCES wallets(id),
    CONSTRAINT fk_tx_source_cur FOREIGN KEY (source_currency) REFERENCES currencies(code),
    CONSTRAINT fk_tx_target_cur FOREIGN KEY (target_currency) REFERENCES currencies(code),

    CONSTRAINT chk_not_self CHECK (sender_user_id <> receiver_user_id),
    CONSTRAINT chk_source_amount CHECK (source_amount > 0),
    CONSTRAINT chk_target_amount CHECK (target_amount >= 0),
    CONSTRAINT chk_exchange_rate CHECK (exchange_rate_used > 0),
    CONSTRAINT chk_tx_fees CHECK (
        percentage_fee >= 0 AND fixed_fee >= 0 AND total_fee >= 0
        AND tax_amount >= 0 AND commission_amount >= 0),
    CONSTRAINT chk_debit_credit CHECK (sender_debit >= source_amount AND receiver_credit >= 0),

    INDEX idx_tx_sender (sender_user_id, created_at),
    INDEX idx_tx_receiver (receiver_user_id, created_at),
    INDEX idx_tx_sender_wallet (sender_wallet_id),
    INDEX idx_tx_receiver_wallet (receiver_wallet_id),
    INDEX idx_tx_date (created_at),
    INDEX idx_tx_status (status)
) ENGINE=InnoDB;

-- 7. JOURNAL D'AUDIT
CREATE TABLE audit_logs (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NULL,
    action VARCHAR(60) NOT NULL,
    entity VARCHAR(40) NOT NULL,
    entity_id BIGINT NULL,
    details JSON NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES users(id),
    INDEX idx_audit_entity (entity, entity_id)
) ENGINE=InnoDB;

-- 8. TRIGGER DE COHÉRENCE
DELIMITER $$
CREATE TRIGGER trg_tx_validate BEFORE INSERT ON transactions
FOR EACH ROW
BEGIN
    DECLARE s_user BIGINT; DECLARE s_cur CHAR(3);
    DECLARE r_user BIGINT; DECLARE r_cur CHAR(3);
    DECLARE r_role VARCHAR(10);

    SELECT user_id, currency_code INTO s_user, s_cur FROM wallets WHERE id = NEW.sender_wallet_id;
    SELECT user_id, currency_code INTO r_user, r_cur FROM wallets WHERE id = NEW.receiver_wallet_id;

    IF s_user <> NEW.sender_user_id OR s_cur <> NEW.source_currency THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Portefeuille emetteur incoherent';
    END IF;
    IF r_user <> NEW.receiver_user_id OR r_cur <> NEW.target_currency THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Portefeuille destinataire incoherent';
    END IF;
    IF NEW.transaction_type = 'MERCHANT_PAYMENT' THEN
        SELECT user_role INTO r_role FROM users WHERE id = NEW.receiver_user_id;
        IF r_role <> 'MERCHANT' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Le destinataire doit etre un marchand';
        END IF;
    END IF;
END$$
DELIMITER ;