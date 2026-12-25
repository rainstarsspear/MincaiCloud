'use strict'
const fs=require('node:fs'),tls=require('node:tls'),crypto=require('node:crypto'),net=require('node:net')
const handle=require('./queue.cjs')
function launch(cfg){
 const {host,port,name,pair}=cfg
 if(!/^[a-zA-Z0-9.-]+$/.test(host)||!Number.isInteger(port)||port<1||port>65535||!name||name.length>60||/[\p{Cc}\p{Cf}§]/u.test(name)||!/^[a-f0-9]{64}\.[a-f0-9]{64}$/.test(pair))throw Error('配置格式错误')
 const [pin,key]=pair.split('.')
 let conn=null,ok=false,role='',buf='',pending=[],last='',retry,stopped=false
 const report=s=>{if(last!==s){last=s;console.log(s)}}
 function connect(){
  if(stopped)return
  report('正在连接游戏服务器')
  const c=conn=tls.connect({host,port,servername:net.isIP(host)?undefined:host,minVersion:'TLSv1.2',rejectUnauthorized:false},()=>{
   // Self-signed game certificate is authenticated with the pinned SHA-256 digest before sending any data.
   const cert=c.getPeerCertificate()
   if(!cert.raw||crypto.createHash('sha256').update(cert.raw).digest('hex')!==pin){
    report('证书不匹配，未发送配对码');return c.destroy()
   }
   c.write(key+'\n'+name+'\n')
  })
  c.setTimeout(10000,()=>c.destroy())
  c.setEncoding('utf8')
  c.on('error',e=>report('连接错误 '+e.code))
  c.on('close',()=>{
   conn=null;role='';ok=false;buf='';pending=[]
   if(!stopped){console.log('连接已关闭，15 秒后重连');retry=setTimeout(connect,15000)}
  })
  c.on('data',data=>{
   buf+=data
   if(buf.length>32768)return c.destroy()
   while(buf.includes('\n')){
    const n=buf.indexOf('\n'),line=buf.slice(0,n).replace(/\r$/,'');buf=buf.slice(n+1)
    if(!ok){if(line!=='ok')return c.destroy();ok=true;report('游戏端已配对');continue}
    if(line==='ping'){c.write('ping\n');continue}
    if(line==='reject')return c.destroy()
    if(line==='idle'){role='';pending=[];continue}
    const [op,id,body]=line.split('\t')
    if(op==='lead'&&/^\d{1,9}$/.test(id)){role=id;pending=[];continue}
    if(op==='say'&&role&&id===role&&body?.startsWith('[MC] <')&&pending.length<5)pending.push(body.slice(5))
   }
  })
 }
 let live=false
 function tick(start=false){
  const r=handle(start?{type:'start',name,reverse:true}:{type:'poll',lines:pending.splice(0),canWrite:!!(ok&&role)})
  if(r.error)throw Error(r.error)
  report(r.state+(ok?(role?' · 双向接通':' · 游戏已配对'):' · 等待游戏端'))
  if(ok&&r.ready){
   conn.write('ready\n')
   if(role&&r.message)conn.write('wx\t'+role+'\tcloud\t'+r.message+'\n')
  }else if(ok&&live){role='';conn.write('lost\n')}
  live=ok&&r.ready
 }
 tick(true);connect()
 const timer=setInterval(tick,1250)
 return ()=>{stopped=true;clearInterval(timer);clearTimeout(retry);conn?.destroy()}
}
module.exports=launch
if(require.main===module){
 const cfg=JSON.parse(fs.readFileSync('/run/mincai.json','utf8'))
 const stop=launch(cfg);process.on('SIGTERM',stop)
}
