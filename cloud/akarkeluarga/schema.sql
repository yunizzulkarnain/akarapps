-- AkarKeluarga cloud database (Cloudflare D1, name "akarkeluarga").
-- Apply with: wrangler d1 execute akarkeluarga --remote --file=schema.sql
-- (or the D1 console). Safe to run again.

-- A family tree. One person can own a few and be invited to others.
CREATE TABLE IF NOT EXISTS trees (
  id      TEXT    PRIMARY KEY,
  name    TEXT    NOT NULL,
  owner   TEXT    NOT NULL,           -- Google email
  created INTEGER NOT NULL
);

-- Who may open a tree. role: 'owner' or 'editor' (both can edit people;
-- only the owner can invite or remove members).
CREATE TABLE IF NOT EXISTS members (
  tree  TEXT NOT NULL,
  email TEXT NOT NULL,
  role  TEXT NOT NULL,
  added INTEGER NOT NULL,
  PRIMARY KEY (tree, email)
);
CREATE INDEX IF NOT EXISTS members_email ON members (email);

-- People and couples, one row each, stored as JSON (same idea as AkarCash).
CREATE TABLE IF NOT EXISTS items (
  tree    TEXT    NOT NULL,
  kind    TEXT    NOT NULL,           -- 'person' | 'couple'
  id      TEXT    NOT NULL,
  updated INTEGER NOT NULL,           -- device's update time (ms); newest wins
  deleted INTEGER NOT NULL DEFAULT 0,
  by      TEXT    NOT NULL,           -- email of who saved it last
  data    TEXT    NOT NULL,
  seq     INTEGER NOT NULL,           -- change number within the tree
  PRIMARY KEY (tree, kind, id)
);
CREATE INDEX IF NOT EXISTS items_seq ON items (tree, seq);

-- Logged-in devices. Only a SHA-256 hash of each token is stored.
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT    PRIMARY KEY,
  user       TEXT    NOT NULL,
  device     TEXT,
  created    INTEGER NOT NULL
);
