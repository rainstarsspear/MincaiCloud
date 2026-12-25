const fs=require('node:fs'),tls=require('node:tls'),assert=require('node:assert/strict'),crypto=require('node:crypto'),path=require('node:path')
const wait=require('node:timers/promises').setTimeout
process.env.MC_QUEUE=fs.mkdtempSync(path.join(__dirname,'simulation-'))
const pfx=Buffer.from(fs.readFileSync(0,'utf8').trim(),'base64')
const pin=crypto.createHash('sha256').update(tls.createSecureContext({pfx}).context.getCertificate()).digest('hex')
const secret=crypto.randomBytes(32).toString('hex'),name='民财の世界',room='123@chatroom'
const sent=[],received=[]
const p=require('./plugin/plugin.js').providers
const ctx={settings:{groupId:room,groupName:name,enabled:true},host:{call:async(k,x)=>k==='bridge.status@1'?{online:true}:(sent.push(x),{status:'queued'})}}
const tick=()=>p['task.tick@1']({},ctx)
const rx=(text,extra={})=>p['chat.received@1']({localWechat:true,message:{platform:'wechat',chatType:'group',chatId:room,chatTitle:name,senderId:'a',senderName:'雨',msgId:'m1',text,...extra}},ctx)
let lead=false,stop,sock
const server=tls.createServer({pfx},c=>{
 sock=c
 require('node:readline').createInterface({input:c}).on('line',s=>{
  received.push(s)
  if(received.length===2){assert(received[0]===secret&&s===name);c.write('ok\nping\n')}
  if(s==='ready'&&!lead){lead=true;c.write('lead\t3\nsay\t2\t[MC] <Alex> 旧\nsay\t3\t[MC] <RainStarsSpear> 111\n')}
 })
})
async function run(){
 try{
  stop=require('./relay.cjs')({host:'127.0.0.1',port:server.address().port,name,pair:pin+'.'+secret})
  await tick();await wait(1750)
  await rx('错群',{chatId:'999@chatroom'});await rx('私聊',{chatType:'private'});await rx('[MC] 回声')
  await rx('大家好');await rx('大家好');await wait(1300)
  await tick();await tick()
  assert.equal(sent.length,1);assert.equal(sent[0].text,'[MC] <RainStarsSpear> 111')
  assert.deepEqual(received.filter(s=>s.startsWith('wx\t')),['wx\t3\tcloud\t[微信] 雨：大家好'])
  console.log('PASS TLS pairing, leadership, game > group, group > game, scope, echo and duplicate filtering')
 } finally {stop?.();sock?.destroy();server.close()}
}
server.listen(0,'127.0.0.1',run)
