'use strict';

const path = require('path');
const Database = require('better-sqlite3');

const DB_PATH = path.join(__dirname, 'novel.db');
const db = new Database(DB_PATH);

db.pragma('journal_mode = WAL');

db.exec(`
  CREATE TABLE IF NOT EXISTS users (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    username      TEXT    NOT NULL UNIQUE,
    password_hash TEXT    NOT NULL,
    created_at    TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
  );

  CREATE TABLE IF NOT EXISTS comments (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    novel_id   INTEGER NOT NULL,
    user_id    INTEGER NOT NULL,
    username   TEXT    NOT NULL,
    content    TEXT    NOT NULL,
    created_at TEXT    NOT NULL DEFAULT (datetime('now','localtime')),
    FOREIGN KEY (user_id) REFERENCES users(id)
  );

  CREATE INDEX IF NOT EXISTS idx_comments_novel ON comments(novel_id);

  CREATE TABLE IF NOT EXISTS bookshelf (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id    INTEGER NOT NULL,
    novel_id   INTEGER NOT NULL,
    created_at TEXT    NOT NULL DEFAULT (datetime('now','localtime')),
    UNIQUE (user_id, novel_id),
    FOREIGN KEY (user_id) REFERENCES users(id)
  );

  CREATE INDEX IF NOT EXISTS idx_bookshelf_user ON bookshelf(user_id);
`);

// Reader extension: keep existing users, comments and bookshelf unchanged.
db.exec(`
  CREATE TABLE IF NOT EXISTS novels (
    id INTEGER PRIMARY KEY,
    slug TEXT NOT NULL UNIQUE,
    title TEXT NOT NULL,
    author TEXT NOT NULL,
    category TEXT NOT NULL,
    word_count INTEGER NOT NULL,
    description TEXT NOT NULL,
    cover_start TEXT NOT NULL,
    cover_end TEXT NOT NULL
  );
  CREATE TABLE IF NOT EXISTS chapters (
    novel_id INTEGER NOT NULL REFERENCES novels(id) ON DELETE CASCADE,
    chapter_no INTEGER NOT NULL CHECK(chapter_no > 0),
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    PRIMARY KEY (novel_id, chapter_no)
  );
`);

module.exports = db;
