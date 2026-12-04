-- AkarCash cloud database (Cloudflare D1, name "akarcash").
-- Apply with: wrangler d1 execute akarcash --remote --file=schema.sql
-- (or the D1 console). Safe to run again.

-- Every account, category and entry, one row each, stored as JSON.
-- Notes inside "data" are encrypted on the phone before upload.
CREATE TABLE IF NOT EXISTS items (
  user    TEXT    NOT NULL,           -- Google email of the owner
  kind    TEXT    NOT NULL,           -- 'account' | 'category' | 'entry' | 'bill'
  id      TEXT    NOT NULL,           -- same id as on the phone
  updated INTEGER NOT NULL,           -- phone's update time (ms); newest wins
  deleted INTEGER NOT NULL DEFAULT 0, -- 1 = deleted (kept so other devices learn it)
  data    TEXT    NOT NULL,           -- the item as JSON
  seq     INTEGER NOT NULL,           -- change number; devices ask "what changed after N?"
  PRIMARY KEY (user, kind, id)
);
CREATE INDEX IF NOT EXISTS items_seq ON items (user, seq);

-- Logged-in devices. Only a SHA-256 hash of each token is stored.
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT    PRIMARY KEY,
  user       TEXT    NOT NULL,
  device     TEXT,
  created    INTEGER NOT NULL
);

-- Small per-user settings, e.g. the salt used to make the notes key.
CREATE TABLE IF NOT EXISTS meta (
  user  TEXT NOT NULL,
  key   TEXT NOT NULL,
  value TEXT NOT NULL,
  PRIMARY KEY (user, key)
);

-- Crash reports sent by the app (Android crashes, ANRs, Flutter errors).
CREATE TABLE IF NOT EXISTS crashes (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  user     TEXT    NOT NULL,
  time     INTEGER NOT NULL,           -- when it happened on the phone (ms)
  kind     TEXT    NOT NULL,           -- java, native, anr, flutter, ...
  version  TEXT,
  device   TEXT,
  text     TEXT    NOT NULL,           -- error + stack trace + breadcrumbs
  received INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS crashes_received ON crashes (received);

-- Emails labelled "AkarCash" in Gmail (bank statements etc.), sent by the
-- Apps Script in cloud/akarcash/gmail-inbox/. Attachments are in R2.
CREATE TABLE IF NOT EXISTS inbox (
  user    TEXT    NOT NULL,
  id      TEXT    NOT NULL,            -- Gmail message id
  date    INTEGER NOT NULL,
  sender  TEXT,
  subject TEXT,
  trust   TEXT    NOT NULL,            -- bank, forwarded, new-sender, unverified, suspicious
  auth    TEXT,                        -- Gmail's DKIM/DMARC results (JSON)
  body    TEXT,
  files   TEXT,                        -- [{n, name, type, size}]
  status  TEXT    NOT NULL,            -- new, done, ignored
  created INTEGER NOT NULL,
  PRIMARY KEY (user, id)
);

-- AI chats per user per day (to stay inside the free Workers AI allowance).
CREATE TABLE IF NOT EXISTS ai_usage (
  user  TEXT    NOT NULL,
  day   TEXT    NOT NULL,              -- YYYY-MM-DD (UTC)
  count INTEGER NOT NULL,
  PRIMARY KEY (user, day)
);
