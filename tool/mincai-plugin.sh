#!/usr/bin/env bash
set -euo pipefail
action=${1:-install}
name=''
room=''
case "$action" in
  install|status|disable) ;;
  enable)
    read -rp '输入与 lite.sh config 完全相同的微信群名：' name
    echo '4 级完整权限：允许插件以容器内微信用户身份访问文件和网络、接收所有聊天事件、定时运行、查询桥接状态、发送文字。'
    echo '代码按群名和群 ID 筛选转发。仅在信任插件且已告知群成员时继续。'
    read -rp '确认授权请输入 YES，其他输入取消：' consent
    [[ "$consent" == YES ]] || exit 1
    ;;
  bind)
    read -rp '请输入已核对的完整群 ID（含 @chatroom）：' room
    [[ "$room" =~ ^[a-zA-Z0-9_-]{1,110}@chatroom$ ]] || exit 1
    ;;
  *) echo '支持 install / status / enable / bind / disable'; exit 2 ;;
esac
docker exec -i -u 1000:1000 -w /opt/whale-girl mincai-lite-whale-girl-1 node - "$action" "$name" "$room" <<'NODE'
'use strict'
const fs=require('node:fs'),path=require('node:path'),os=require('node:os')
const hash=b=>require('node:crypto').createHash('sha256').update(b).digest('hex')
const [action,name,room]=process.argv.slice(2)
const id='mincai-cloud', zip=Buffer.from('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','base64')
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'mincai-'))
try {
 const pkg=JSON.parse(fs.readFileSync('package.json','utf8'))
 if(pkg.platform!=='docker'||pkg.version!=='0.1.0'||pkg.updateEpoch!==0)throw Error('不匹配的 Docker 版本，已停止')
 const files={
  'linux/scripts/plugin-manager.js':'066b630ac593ff05c169fbd68b1196fb53518960afa463884cb51278ec39f75b',
  'src/services/pluginProtocol.js':'4b2a44d1c01d933f38def172eac60267b248ead459af470a859839099f16b50c',
  'src/services/pluginProtocolRegistry.json':'b9eea9cf88be45689db11e00a5a2c9a5bbccba1e2eebf553c49aa3234c69411c'
 }
 for(const [file,digest] of Object.entries(files)){
  const bytes=fs.readFileSync(file)
  if(hash(bytes)!==digest)throw Error('不匹配的鲸鲸文件 '+file)
  const out=path.join(tmp,file)
  fs.mkdirSync(path.dirname(out),{recursive:true})
  fs.writeFileSync(out,bytes)
 }
 // d710f886 source package metadata before the Docker platform staging step.
 fs.writeFileSync(path.join(tmp,'package.json'),JSON.stringify({version:'4.6.4',updateEpoch:1,type:'commonjs'}))
 const mgr=require(path.join(tmp,'linux/scripts/plugin-manager.js')).createPluginManager()
 function call(operation,extra={}){
  const r=mgr.request({operation,id,...extra})
  if(!r.ok)throw Error(operation+' '+r.error.code+' '+r.error.message)
  return r.result
 }
 const archive=path.join(mgr.paths.pluginsDir,id+'.zip')
 const list=()=>call('list').plugins.find(p=>p.id===id)
 if(action==='install'&&!fs.existsSync(archive)){
  const zipPath=path.join(tmp,'mincai.zip')
  fs.writeFileSync(zipPath,zip)
  call('install',{source:'local',zipPath})
 }
 if(!fs.existsSync(archive)||hash(fs.readFileSync(archive))!==hash(zip))throw Error('未安装或已有不同版本，未覆盖')
 if(!list())throw Error('插件列表校验失败')
 if(action==='enable'){
  if(!name?.trim()||name!==name.trim()||name.length>60)throw Error('群名为空、过长或含首尾空格')
  const old=call('settings.read').settings
  if(old.groupId&&old.groupName!==name)throw Error('已绑定其他群，未修改')
  call('settings.write',{settings:{groupName:name,groupId:old.groupId||'',enabled:true}})
  call('enable',{fullAccessApproved:true,approvedCalls:['message.send@1','bridge.status@1'],approvedProviders:['chat.received@1','task.tick@1']})
 }
 if(action==='bind'){
  const old=call('settings.read').settings
  if(!list().effectiveEnabled||!old.groupName||!old.enabled)throw Error('请先启用插件')
  if(!/^[a-zA-Z0-9_-]{1,110}@chatroom$/.test(room))throw Error('群 ID 格式错误')
  call('settings.write',{settings:{...old,groupId:room}})
 }
 if(action==='disable')call('disable')
 const p=list()
 console.log(JSON.stringify({ok:true,id,version:p.version,effectiveEnabled:p.effectiveEnabled,bound:!!call('settings.read').settings.groupId}))
} catch(e){console.error(e.message);process.exitCode=1}
finally{fs.rmSync(tmp,{recursive:true,force:true})}
NODE
