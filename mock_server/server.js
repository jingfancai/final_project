const fs = require('node:fs');
const path = require('node:path');
const jsonServer = require('json-server');
const parser = require('body-parser');

function validDates({startDate = '', endDate = ''}) {
  // Older records may have dates only in their subtitle.
  if (startDate === '' && endDate === '') return true;
  return [startDate, endDate].every(value => {
    if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const date = new Date(value);
    return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value;
  }) && startDate <= endDate;
}

function validPhoto(value) {
  return typeof value === 'string' && value.length > 0 &&
    value.length % 4 === 0 && /^[A-Za-z0-9+/]+={0,2}$/.test(value);
}

function createServer(file = path.join(__dirname, '.data', 'trips.json')) {
  if (!fs.existsSync(file)) {
    fs.mkdirSync(path.dirname(file), {recursive: true});
    const {items, notes} = require('./db.json');
    const rows = items.map(item => ({
      ...item, revision: 0, plans: [], photos: [],
      notes: notes.filter(note => note.itemId === item.id)
    }));
    fs.writeFileSync(file, JSON.stringify({items: rows}), {flag:'wx', mode:0o600});
  }
  const app = jsonServer.create();
  const router = jsonServer.router(file);
  // Publish a complete snapshot only after the temporary file is written.
  router.db.write = () => {
    const tmp = file + '.tmp';
    try {
      fs.writeFileSync(tmp, JSON.stringify(router.db.getState()), {mode:0o600});
      fs.renameSync(tmp, file);
    } catch {
      router.db.read();
      // json-server 0.17 sends err.stack to the client, including local paths.
      const failure = new Error('여행을 저장하지 못했어요.');
      failure.stack = failure.message;
      throw failure;
    }
  };
  const pending = new Set();
  const trips = () => router.db.get('items').value();
  app.use((req,res,next) => {
    const origin = req.get('Origin');
    if (origin && !/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin) &&
        origin !== process.env.WEB_ORIGIN && origin !== 'http://' + req.get('Host')) {
      return res.sendStatus(403);
    }
    next();
  });
  app.use(jsonServer.defaults({logger:false}));
  app.use(jsonServer.rewriter({'/api/*':'/$1'}));
  app.use(parser.json({limit:'48mb'}));
  app.use((err, req, res, next) => {
    if (err.type === 'entity.parse.failed') return res.sendStatus(400);
    if (err.type === 'entity.too.large') return res.sendStatus(413);
    next(err);
  });
  app.get('/notes', (req,res) => {
    const notes = trips().flatMap(row => row.notes || []);
    res.json(req.query.itemId == null ? notes : notes.filter(n => n.itemId === Number(req.query.itemId)));
  });
  app.use((req,res,next) => {
    if (req.method === 'GET') return next();
    if (req.method !== 'DELETE' && !req.is('application/json')) return res.sendStatus(415);
    const creating = req.method === 'POST' && req.path === '/items';
    if (!creating && (!/^\/items\/\d+$/.test(req.path) ||
        !['PATCH','PUT','DELETE'].includes(req.method))) return res.sendStatus(405);
    const body = req.body || {};
    const id = creating ? body.id : Number(req.path.split('/')[2]);
    const old = trips().find(row => row.id === id);
    if (pending.has(id)) return res.sendStatus(409);
    if (creating && old) return res.sendStatus(409);
    if (!creating && !old) return res.sendStatus(404);
    const revision = req.query.revision;
    if (old && revision != null && Number(revision) !== old.revision) return res.sendStatus(409);
    if (req.method !== 'DELETE') {
      if (Array.isArray(body) || ('id' in body && body.id !== id)) return res.sendStatus(400);
      const row = req.method === 'PATCH' ? {...old,...body} : body;
      if (typeof row.title !== 'string' || !row.title.trim() ||
          typeof row.subtitle !== 'string' || typeof row.image !== 'string' ||
          (id != null && (!Number.isSafeInteger(id) || id <= 0)) ||
          ['photos','plans','notes'].some(key => row[key] != null && !Array.isArray(row[key])) ||
          (row.photos || []).length > 10 ||
          (row.photos || []).some(photo => !validPhoto(photo)) ||
          ['favorite','deleted'].some(key => key in row && typeof row[key] !== 'boolean') ||
          !validDates(row)) return res.sendStatus(400);
      body.revision = old ? old.revision + 1 : 0;
    }
    pending.add(id);
    res.once('close', () => pending.delete(id));
    next();
  });
  app.use(router);
  return app;
}
module.exports = createServer;
if (require.main === module) {
  const host = process.env.HOST || '127.0.0.1';
  const port = Number(process.env.PORT || 3000);
  createServer().listen(port, host, () => console.log('Travel Booklet', host, port));
}
