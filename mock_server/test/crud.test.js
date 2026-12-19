const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const createServer = require('../server');

test('local json-server persists nested data across restarts and rejects stale writes', async t => {
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(),'booklet-'));
  const file = path.join(dir,'db.json');
  let server, base;
  async function start() {
    server = createServer(file).listen(0,'127.0.0.1');
    await require('node:events').once(server,'listening');
    base = 'http://127.0.0.1:' + server.address().port;
  }
  const stop = () => new Promise(resolve => {server.close(resolve); server.closeAllConnections();});
  t.after(async () => {await stop(); fs.rmSync(dir,{recursive:true});});
  const call = (route, method='GET', body) => fetch(base+route,{method,
    headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
  await start();
  assert.deepEqual(await (await call('/notes?itemId=1')).json(), require('../db.json').notes.filter(n=>n.itemId===1));
  const data = {id:10001,title:'테스트',subtitle:'',image:'',photos:Array.from({length:10},(_,i)=>Buffer.from([i]).toString('base64')),
    notes:[{itemId:10001,id:1,text:'메모',date:'2026-01-01'}], plans:[{completed:true}],
    place:{latitude:37,longitude:127,geoId:123}};
  const url='/items/10001';
  const posts = await Promise.all([call('/items','POST',data),call('/items','POST',data)]);
  assert.deepEqual(posts.map(r=>r.status).sort(),[201,409]);
  assert.equal((await call('/items','POST',data)).status,409);
  assert.equal((await (await call(url)).json()).title,data.title);
  assert.equal((await call(url,'PATCH',{photos:[...data.photos,'AQI=']})).status,400);
  assert.deepEqual((await (await call(url)).json()).photos,data.photos);
  assert.equal((await call(url,'PATCH',{favorite:true})).status,200);
  assert.equal((await call(url+'?revision=0','DELETE')).status,409);
  assert.equal((await call(url,'PUT',{...data,title:'수정',review:'여행 후기',favorite:true})).status,200);
  await stop();
  await assert.rejects(call(url));
  await start();
  const saved = await (await call('/api'+url)).json();
  assert.deepEqual(saved,{...data,title:'수정',review:'여행 후기',favorite:true,revision:2});
  assert.equal((await call(url+'?revision=2','DELETE')).status,200);
  await stop(); await start();
  assert.equal((await call(url)).status,404);
  assert.deepEqual(await (await call('/notes?itemId=10001')).json(),[]);
  assert.equal((await call('/items','POST',{title:' '})).status,400);
});

test('a fresh Node process reads only committed trips',async t=>{
  const {spawn}=require('node:child_process');
  const {once}=require('node:events');
  const dir=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'booklet-restart-'));
  const file=path.join(dir,'db.json');
  let child;
  async function start(){
    child=spawn(process.execPath,['-e',`
      const server=require('./server')(process.argv[1]).listen(0,'127.0.0.1',
        ()=>process.send(server.address().port));
    `,file],{cwd:path.join(__dirname,'..'),stdio:['ignore','ignore','inherit','ipc']});
    const [port]=await once(child,'message');
    return 'http://127.0.0.1:'+port+'/items';
  }
  async function stop(){
    const exited=once(child,'exit');
    child.kill();
    await exited;
  }
  t.after(async()=>{if(child && child.signalCode==null)await stop();fs.rmSync(dir,{recursive:true});});
  const url=await start();
  const data={id:1797606413123000,title:'여행',subtitle:'',image:'',photos:['AQI=']};
  const res=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(data)});
  assert.equal(res.status,201);
  await stop();
  const next=await start();
  const rows=await (await fetch(next)).json();
  assert.deepEqual(rows.find(r=>r.id===data.id),{...data,revision:0});
  assert.equal((await fetch(next+'/'+data.id,{method:'DELETE'})).status,200);
  await stop();
  const final=await start();
  assert.equal((await fetch(final+'/'+data.id)).status,404);
});
