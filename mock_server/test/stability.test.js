const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {once} = require('node:events');
const createServer = require('../server');

async function fixture(t) {
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'trip-test-'));
  const file = path.join(dir, 'db.json');
  const item = {id: 1, revision: 0, title: '여행', subtitle: '', image: '',
    startDate: '2024-02-29', endDate: '2024-03-01'};
  fs.writeFileSync(file, JSON.stringify({items: [item]}));
  const server = createServer(file).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    fs.rmSync(dir, {recursive: true});
  });
  const url = 'http://127.0.0.1:' + server.address().port + '/items/1';
  const patch = (data, revision = 0) => fetch(url + '?revision=' + revision, {
    method: 'PATCH', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(data)
  });
  return {patch, file, item, read: async () => (await fetch(url)).json()};
}

for (const [name, data] of Object.entries({
  calendar: {startDate: '2024-02-30'}, partial: {endDate: ''},
  reverse: {endDate: '2024-02-28'}, blank: {title: ' '},
  favorite: {favorite: 1}, identity: {id: 2}, photos: {photos: [false]}
})) {
  test('invalid ' + name + ' leaves revision and data untouched', async t => {
    const {patch, read, item} = await fixture(t);
    assert.equal((await patch(data)).status, 400);
    assert.deepEqual(await read(), item);
  });
}

test('concurrent edits produce one winner and a retryable conflict', async t => {
  const {patch, read} = await fixture(t);
  const results = await Promise.all(['A', 'B'].map(title => patch({title})));
  assert.deepEqual(results.map(r => r.status).sort(), [200, 409]);
  assert.equal((await read()).revision, 1);
  assert.equal((await patch({favorite: true}, 1)).status, 200);
  assert.equal((await read()).favorite, true);
});

test('disk error rolls back memory and allows retry', async t => {
  const {patch, read, item, file} = await fixture(t);
  fs.mkdirSync(file + '.tmp');
  const failed = await patch({title: '실패'});
  assert.equal(failed.status, 500);
  assert.doesNotMatch(await failed.text(), /trip-test-|node_modules|server\.js/);
  assert.deepEqual(await read(), item);
  fs.rmdirSync(file + '.tmp');
  assert.equal((await patch({title: '재시도'})).status, 200);
  assert.equal(JSON.parse(fs.readFileSync(file)).items[0].title, '재시도');
});

test('server rows preserve the inputs for year, day and unique city counts', async t => {
  const {patch, item, read} = await fixture(t);
  // Independent reference totals, not a substitute for Flutter's TripHistory.
  const response = await patch({countryCode: 'KR', destination: 'Seoul'});
  const base = new URL('/items', response.url);
  const send = (id, startDate, endDate, countryCode, destination) =>
    fetch(base, {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({...item, id, startDate, endDate, countryCode, destination})});
  assert.equal((await send(2, '2024-03-01', '2024-03-01', 'KR', 'Seoul')).status, 201);
  assert.equal((await send(3, '2025-01-01', '2025-01-04', 'JP', 'Tokyo')).status, 201);
  assert.equal((await send(4, '2025-02-01', '2025-02-03', 'IT', 'Rome')).status, 201);
  async function totals(year) {
    const today = '2025-01-02';
    const rows = (await (await fetch(base)).json()).filter(r =>
      r.startDate <= today && r.startDate.startsWith(year));
    const days = rows.reduce((sum, r) => sum + 1 +
      (Date.parse(r.endDate < today ? r.endDate : today) - Date.parse(r.startDate)) / 86400000, 0);
    return [rows.length, days, new Set(rows.map(r => r.countryCode)).size,
      new Set(rows.map(r => r.countryCode + '/' + r.destination)).size];
  }
  assert.deepEqual(await totals(''), [3, 5, 2, 2]);
  assert.deepEqual(await totals('2024'), [2, 3, 1, 1]);
  assert.equal((await patch({destination: 'Busan'}, (await read()).revision)).status, 200);
  assert.deepEqual(await totals('2024'), [2, 3, 1, 2]);
  assert.equal((await fetch(base + '/1?revision=2', {method: 'DELETE'})).status, 200);
  assert.deepEqual(await totals(''), [2, 3, 2, 2]);
});
