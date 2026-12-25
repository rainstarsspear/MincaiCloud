'use strict'
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),crypto=require('node:crypto')
const root=process.env.MC_QUEUE||'/exchange'
const at=x=>path.join(root,x)
const clean=x=>typeof x==='string'&&x.trim().length&&!/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}§]/u.test(x)
function get(f){try{return JSON.parse(fs.readFileSync(at(f),'utf8'))}catch{return null}}
function put(f,data){const tmp=f+'.'+crypto.randomUUID()+'.tmp';fs.writeFileSync(at(tmp),JSON.stringify(data));fs.renameSync(at(tmp),at(f))}
async function run(ctx,m){
 const s=ctx.settings||{},session=get('session'),now=Date.now()
 if(!session||now-session.time>5000||!session.name)return {}
 const {run,name}=session,room=(s.groupId||'').trim()
 function report(note,ready=false){put('status',{run,room,time:Date.now(),note,ready});return {}}
 if(s.enabled!==true||name!==s.groupName)return m?{}:report(s.enabled?'插件和控制台的群名不一致':'请在插件设置开启互通')
 if(m){
  if(m.platform!=='wechat'||m.chatType!=='group'||m.chatTitle!==name||!/^[\w-]{1,110}@chatroom$/.test(m.chatId)||!clean(m.text))return {}
  if(!room&&m.text.trim()==='#互通识别'){put('identify',{run,room:m.chatId});return {}}
  if(!session.reverse||room!==m.chatId||!clean(m.msgId)||!clean(m.senderId)||m.senderId==='unknown')return {}
  const text=m.text.trim()
  if(!text||text.length>220||text.startsWith('[MC]')||text==='#互通识别'||m.isSelf===true||m.fromSelf===true||/^\[(?:图片|语音|动画表情|视频|文件|位置|链接|表情包|小程序|拍一拍|Image|Voice|Video|File)\]/i.test(text))return {}
  const who=clean(m.senderName)?m.senderName.slice(0,24):'群成员'
  const id=crypto.createHash('sha256').update(run+'\n'+m.msgId).digest('hex')
  const seen=(get('seen')||[]);if(seen.includes(id))return {}
  put('seen',[...seen.slice(-511),id])
  if(fs.readdirSync(root).filter(f=>f.startsWith('wx-'+run)).length<10)
    put('wx-'+run+'-'+now+'-'+id+'.json',{time:now,room,text:'[微信] '+who+'：'+text})
  return {}
 }
 if(!room){
  const found=get('identify')
  return report(found?.run===run?'群 ID 为 '+found.room+'，核对后填入插件':'请另一位成员在群内发送 #互通识别')
 }
 if(!/^[\w-]{1,110}@chatroom$/.test(room))return report('群 ID 格式错误')
 let state
 try{state=await ctx.host.call('bridge.status@1',{})}catch{return report('请授权桥接状态查询')}
 if(!state?.online)return report('鲸鲸微信桥接离线')
 if(get('session')?.run!==run||Date.now()-session.time>5000)return {}
 const files=fs.readdirSync(root).filter(f=>f.startsWith('mc-'+run)&&f.endsWith('.json')).sort()
 for(const f of files){
  const item=get(f)
  try{fs.unlinkSync(at(f))}catch{continue}
  if(!item||item.room!==room||now-item.time>15000||!clean(item.text)||!item.text.startsWith('[MC] <')||item.text.length>310)continue
  try{
   const res=await ctx.host.call('message.send@1',{chatId:room,chatType:'group',delivery:'text',name,text:item.text})
   return report(res?.status==='queued'?'微信已排队，送达未确认':'微信提交结果未知，未重试',true)
  }catch{return report('微信提交失败，请检查授权')}
 }
 return report('鲸鲸在线 · 正在监听新聊天',true)
}
exports.providers={'task.tick@1':(_,ctx)=>run(ctx),'chat.received@1':(obj,ctx)=>obj.localWechat===true&&obj.message?run(ctx,obj.message):{}}


