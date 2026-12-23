import express from 'express';
import pg from 'pg';

const db = new pg.Pool({ connectionTimeoutMillis: 3000 }); // reads PG* env vars
db.on('error', e => console.error('db', e.message));
const app = express();
app.use(express.json({ limit: '10kb' }));

const run = fn => (req, res) => fn(req, res).catch(e => {
  console.error(e.message);
  res.status(500).json({ error: 'server error' });
});

app.get('/healthz', (_, res) => res.send('ok'));
app.get('/readyz', run(async (_, res) => { await db.query('SELECT 1'); res.send('ready'); }));
app.get('/api/items', run(async (_, res) =>
  res.json((await db.query('SELECT id, title FROM items ORDER BY id DESC LIMIT 100')).rows)));
app.post('/api/items', run(async (req, res) => {
  const title = String(req.body?.title ?? '').trim().slice(0, 200);
  if (!title) return res.status(400).json({ error: 'title required' });
  const r = await db.query('INSERT INTO items(title) VALUES($1) RETURNING id, title', [title]);
  res.status(201).json(r.rows[0]);
}));

const server = app.listen(3000);
process.on('SIGTERM', () => server.close(() => db.end()));
