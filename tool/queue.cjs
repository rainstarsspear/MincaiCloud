'use strict'
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),crypto=require('node:crypto')
const root=process.env.MC_QUEUE||'/exchange'
const at=f=>path.join(root,f),run=crypto.randomUUID()
const clean=s=>typeof s==='string'&&s.trim()===s&&s.length>0&&!/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}§]/u.test(s)
function read(f){try{return JSON.parse(fs.readFileSync(at(f),'utf8'))}catch{return null}}
function put(f,obj){const tmp=f+'.'+run+'.tmp';fs.writeFileSync(at(tmp),JSON.stringify(obj));fs.renameSync(at(tmp),at(f))}
function reply(data){return data}
let active=false,room='',name='',reverse=false,last=0
function handle(m){
 const now=Date.now(),owner=read('session')
 if(m.type==='start'&&!active){
  if(owner&&now-owner.time<5000)return reply({error:'另一个控制台正在转发，请先停止并等待 5 秒'})
  if(!clean(m.name)||m.name.length>60)return reply({error:'请填写准确群名'})
  name=m.name;reverse=m.reverse===true;active=true
  for(const f of fs.readdirSync(root))if(/^(mc|wx)-[\da-f-]+\.json$/.test(f)&&now-fs.statSync(at(f)).mtimeMs>60000)fs.unlinkSync(at(f))
 }else if(!active||owner?.run!==run||now-owner.time>8000)return reply({error:'已暂停，请重新开启'})
 put('session',{time:now,run,name,reverse})
 const status=read('status'),fresh=status?.run===run&&now-status.time<6000
 if(fresh&&status.ready){
  if(room&&room!==status.room)return reply({error:'插件群 ID 已变，停止后重新核对'})
  room=status.room
 }
 const ready=!!(fresh&&status.ready&&room)
 let message='',dropped=0
 if(ready&&Array.isArray(m.lines)){
  const rows=m.lines.slice(0,5)
  for(const line of rows){
   if(!clean(line)||line.length>300||!/^<[\w一-龥]{1,32}> .+$/u.test(line))continue
   if(fs.readdirSync(root).filter(f=>f.startsWith('mc-'+run)).length>=10){dropped++;continue}
   put('mc-'+run+'-'+now+'-'+crypto.randomUUID()+'.json',{run,room,time:now,text:'[MC] '+line})
  }
 }
 if(ready&&reverse&&m.canWrite&&now-last>=1300){
  for(const f of fs.readdirSync(root).filter(x=>x.startsWith('wx-'+run)&&x.endsWith('.json')).sort()){
   const item=read(f);fs.unlinkSync(at(f))
   if(item?.room===room&&now-item.time<12000&&clean(item.text)&&item.text.length<=260){message=item.text;last=now;break}
  }
 }
 return reply({ready,message,dropped,state:fresh?status.note:'等待鲸鲸插件，请检查内核、插件和授权'})
}
fs.mkdirSync(root,{recursive:true})
if(require.main!==module){module.exports=handle}else{
function send(data){const b=Buffer.from(JSON.stringify(data)),h=Buffer.alloc(4);h.writeUInt32LE(b.length);process.stdout.write(Buffer.concat([h,b]))}
let buffer=Buffer.alloc(0)
process.stdin.on('data',chunk=>{
 buffer=Buffer.concat([buffer,chunk])
 while(buffer.length>=4){
  const n=buffer.readUInt32LE()
  if(n>65536)process.exit(1)
  if(buffer.length<4+n)break
  try{send(handle(JSON.parse(buffer.subarray(4,4+n).toString())))}catch{send({error:'本机通信失败，请关闭其他实例后重试'})}
  buffer=buffer.subarray(4+n)
 }
})
process.stdin.on('end',()=>{if(read('session')?.run===run)put('session',{time:0,run})})
}
