PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    full_name   TEXT NOT NULL,
    username    TEXT NOT NULL UNIQUE,
    pin_hash    TEXT NOT NULL,
    salt        TEXT NOT NULL,
    role        TEXT NOT NULL CHECK (role IN ('customer','merchant','admin')),
    created_at  TEXT NOT NULL,
    status      TEXT NOT NULL DEFAULT 'active'
);

CREATE TABLE IF NOT EXISTS wallets (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id        INTEGER NOT NULL REFERENCES users(id),
    currency_code  TEXT NOT NULL CHECK (currency_code IN ('XAF','USD','EUR','NGN')),
    balance        TEXT NOT NULL DEFAULT '0',
    UNIQUE (user_id, currency_code)
);

CREATE TABLE IF NOT EXISTS exchange_rates (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    from_currency  TEXT NOT NULL,
    to_currency    TEXT NOT NULL,
    rate           TEXT NOT NULL,
    effective_at   TEXT NOT NULL,
    updated_by     INTEGER REFERENCES users(id)
);
CREATE INDEX IF NOT EXISTS idx_rates_pair
    ON exchange_rates(from_currency, to_currency, effective_at);

CREATE TABLE IF NOT EXISTS transactions (
    id                 INTEGER PRIMARY KEY AUTOINCREMENT,
    sender_user_id     INTEGER NOT NULL REFERENCES users(id),
    receiver_user_id   INTEGER NOT NULL REFERENCES users(id),
    transaction_type   TEXT NOT NULL CHECK (transaction_type IN ('P2P','MERCHANT')),
    source_amount      TEXT,
    source_currency    TEXT,
    target_amount      TEXT,
    target_currency    TEXT,
    exchange_rate_used TEXT,
    percentage_fee     TEXT,
    fixed_fee          TEXT,
    total_fee          TEXT,
    tax_rate           TEXT,
    tax_amount         TEXT,
    commission_rate    TEXT,
    commission_amount  TEXT,
    sender_debit       TEXT,
    receiver_credit    TEXT,
    status             TEXT NOT NULL,
    created_at         TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tx_sender
     on transaction (sender_user_id, created_at);