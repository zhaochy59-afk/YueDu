'use strict';
const fs = require('fs');
const path = require('path');
const db = require('./db');
const source = path.resolve(process.argv[2] || 'D:\\NovelData\\public-books');
const root = path.join(source, 'books');
// Keep 三国演义's original ID (23), reserve new IDs outside the old 1–30 range.
const specs = [
  { id: 101, slug: 'hongloumeng', colors: ['#A84A4D', '#70383F'] },
  { id: 23, slug: 'sanguoyanyi', colors: ['#9A7747', '#57462E'] },
  { id: 102, slug: 'shuihuzhuan', colors: ['#496658', '#263F38'] },
  { id: 103, slug: 'xiyouji', colors: ['#B9813F', '#764A2B'] },
];
function readJson(file) { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')); }
function requireText(value, label) {
  if (typeof value !== 'string' || !value.trim()) throw new Error('Missing text: ' + label);
  return value;
}
function safeRelative(base, rel) {
  const resolved = path.resolve(base, requireText(rel, 'path'));
  const sub = path.relative(base, resolved);
  if (!sub || sub === '..' || sub.startsWith('..' + path.sep) || path.isAbsolute(sub)) throw new Error('Invalid path: ' + rel);
  return resolved;
}
function loadBook(spec) {
  const base = path.join(root, spec.slug);
  const meta = readJson(path.join(root, spec.slug + '.json'));
  const toc = readJson(safeRelative(root, meta.tocUrl));
  if (!Array.isArray(toc.chapters) || !toc.chapters.length) throw new Error('Empty TOC: ' + spec.slug);
  const urls = new Set();
  const chapters = toc.chapters.map((item, index) => {
    const file = safeRelative(base, item.url);
    if (urls.has(file)) throw new Error('Duplicate chapter: ' + file);
    urls.add(file);
    const title = requireText(item.title, file + ':title');
    const content = requireText(readJson(file).content, file + ':content');
    // Preserve full original chapter text (including heading and line breaks).
    return { no: index + 1, title, content };
  });
  const wordCount = chapters.reduce((sum, ch) => sum + [...ch.content.replace(/\s/gu, '')].length, 0);
  return { ...spec, title: requireText(meta.name, spec.slug + ':name'), author: requireText(meta.author, spec.slug + ':author'),
    category: '古典小说', description: requireText(meta.intro, spec.slug + ':intro'), wordCount, chapters };
}
try {
  // Parse all files before writing any book rows; the transaction avoids partial imports.
  const books = specs.map(loadBook);
  const upsert = db.prepare(`INSERT INTO novels(id,slug,title,author,category,word_count,description,cover_start,cover_end)
    VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET slug=excluded.slug,title=excluded.title,author=excluded.author,
    category=excluded.category,word_count=excluded.word_count,description=excluded.description,cover_start=excluded.cover_start,cover_end=excluded.cover_end`);
  const clear = db.prepare('DELETE FROM chapters WHERE novel_id=?');
  const insert = db.prepare('INSERT INTO chapters(novel_id,chapter_no,title,content) VALUES (?,?,?,?)');
  db.transaction(() => {
    for (const b of books) {
      upsert.run(b.id,b.slug,b.title,b.author,b.category,b.wordCount,b.description,...b.colors);
      clear.run(b.id);
      for (const c of b.chapters) insert.run(b.id,c.no,c.title,c.content);
    }
  })();
  for (const b of books) console.log(`${b.title} | id=${b.id} | chapters=${b.chapters.length} | chars=${b.wordCount}`);
  console.log('Import complete. Total chapters: ' + books.reduce((n,b)=>n+b.chapters.length,0));
} catch (err) {
  console.error('Import failed:', err.message);
  process.exitCode = 1;
} finally { db.close(); }
