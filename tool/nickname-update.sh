#!/usr/bin/env bash
set -euo pipefail
cd /opt/mincai
c=mincai-lite-whale-girl-1
mode=${1:-apply}
case "$mode" in apply|rollback|check) ;; *) exit 2;; esac
bridge(){ docker exec -i -u 1000:1000 -w /opt/whale-girl "$c" python3 -B -; }
if [[ "$mode" != check ]]; then
python3 - "$mode" <<'RELAY'
import hashlib,sys,os
from pathlib import Path
plans=[]
for name,expected in [('queue.cjs','a4725c38a45e384c1ffe9312701c07bd00c3a4b410d69f588ab54635510f217b'),('relay.cjs','9bbd5aa3a5f1dd1fe2a786ca733d74aa97236c97f1a047d24bb9ab1a32f2853b')]:
    p=Path(name)
    backup=Path(name+'.before-nicks')
    if p.is_symlink() or backup.is_symlink(): sys.exit('Unexpected symlink')
    old=backup.read_bytes() if backup.exists() else p.read_bytes()
    if hashlib.sha256(old).hexdigest()!=expected: sys.exit('Unknown file '+name)
    s=old.decode()
    if name=='relay.cjs':
        s=s.replace('setInterval(tick,1250)','setInterval(tick,300)')
    else:
        s=s.replace('now-last>=1300','now-last>=250')
        s=s.replace('function handle(m){',r'''function displayMessage(f,text){
 const match=/^\[微信\] [^：]{1,24}：(.+)$/u.exec(text)
 if(!match)return ''
 const key=f.slice(-69,-5)
 const meta=read('nick-'+key)
 if(meta)try{fs.unlinkSync(at('nick-'+key))}catch{}
 let who='群成员'
 if(meta?.run===run && meta.room===room && /^[a-f0-9]{64}$/.test(meta.member)){
   const file='alias-'+meta.member
   const valid=n=>clean(n)&&n.length<=24&&!/^(wxid_|gh_)|@chatroom|[：:<>\[\]]/iu.test(n)
   const cmd=match[1].match(/^#互通昵称(?:\s+(.*))?$/u)
   if(cmd){
     const n=(cmd[1]||'').trim()
     if(n==='重置'){if(read(file))fs.unlinkSync(at(file))}
     else if(valid(n))put(file,{name:n})
     return ''
   }
   const custom=read(file)?.name
   if(valid(custom))who=custom
   else if(valid(meta.nick))who=meta.nick
 }
 if(/^#互通昵称(?:\s|$)/u.test(match[1]))return ''
 return '[微信] '+who+'：'+match[1]
}
function handle(m){''')
        s=s.replace('message=item.text;last=now;break','message=displayMessage(f,item.text);if(message){last=now;break}')
        s=s.replace(' put(\'session\',{time:now,run,name,reverse})',""" if(!owner||owner.run!==run||now-owner.time>=1200)put('session',{time:now,run,name,reverse})""")
    new=s.encode()
    if p.read_bytes() not in (old,new): sys.exit('Local changes: '+name)
    plans.append((p,backup,old,old if sys.argv[1]=='rollback' else new))
for p,backup,old,new in plans:
    if not backup.exists():
        with backup.open('xb') as out: out.write(old)
    if p.read_bytes()!=new:
        tmp=Path(str(p)+'.nick.tmp')
        with tmp.open('xb') as out: out.write(new)
        tmp.chmod(0o644)
        os.replace(str(tmp),str(p))
RELAY
docker exec -i -u 0 -w /opt/whale-girl "$c" python3 -B - "$mode" <<'BRIDGE'
import sys,os,hashlib,tempfile
from pathlib import Path
plans=[]
for name,expected in [('catalog','3a589c8785def9f61b780290c880d3ce280fd67c9207abba1bd2c57e3dc8372a'),('daemon','9586e928f8e2b868e8bb44d82409e501d30c713c7b39f3d54574ed972abdfefd')]:
    p=Path('bridge_linux/'+name+'.py')
    backup=Path(str(p)+'.before-nicks')
    if p.is_symlink() or backup.is_symlink(): sys.exit('Unexpected symlink')
    old=backup.read_bytes() if backup.exists() else p.read_bytes()
    if hashlib.sha256(old).hexdigest()!=expected: sys.exit('Unknown version '+name)
    s=old.decode()
    def edit(a,b):
        global s
        if s.count(a)!=1: sys.exit('Source mismatch '+name)
        s=s.replace(a,b)
    if name=='catalog':
        edit('                    rows[username] = {','''                    public_nick = _row_value(row, ("nick_name", "nickname", "NickName")) or rows.get(username, {}).get("mincaiNick", "")
                    rows[username] = {
                        "mincaiNick": public_nick,''')
    else:
        edit('def sync_contacts(',r'''def mincai_display(username, sender, msg_id, names):
    try:
        root=Path('/exchange')
        status=json.loads((root/'status').read_text())
        if not status.get('ready') or status.get('room')!=username or not username.endswith('@chatroom'):
            return
        run=status['run']
        key=hashlib.sha256((run+'\n'+msg_id[:200]).encode()).hexdigest()
        member=hashlib.sha256((username+'\n'+sender).encode()).hexdigest()
        nick=names.get(sender,'').strip()
        if nick.casefold()==sender.casefold(): nick=''
        _write_private_json(root/('nick-'+key),dict(run=run,room=username,member=member,nick=nick[:24]))
        for f in root.glob('nick-'+'[a-f0-9]'*64):
            if time.time()-f.stat().st_mtime>60: f.unlink(missing_ok=True)
    except (OSError,ValueError,TypeError,AttributeError,KeyError):
        pass


def sync_contacts(''')
        edit('    refresh_request: int = 0,','    refresh_request: int = 0,\n    mincai_names=None,')
        edit('    for row in contacts_from_workdir(workdir):','    if mincai_names is not None: mincai_names.clear()\n    for row in contacts_from_workdir(workdir):\n        if mincai_names is not None and row.get("mincaiNick"): mincai_names[row["username"]]=row["mincaiNick"]')
        edit('    contacts_synced = False','    mincai_names = {}\n    contacts_synced = False')
        edit('                    refresh_request=int(heartbeat_result','                    mincai_names=mincai_names,\n                    refresh_request=int(heartbeat_result')
        edit('                            result = _post("/webhook/wechat", payload, token=token)','                            mincai_display(username,sender,msg_id,mincai_names)\n                            result = _post("/webhook/wechat", payload, token=token)')
    new=s.encode()
    compile(new,str(p),'exec')
    if p.read_bytes() not in (old,new): sys.exit('Local changes: '+name)
    plans.append((p,backup,old,old if sys.argv[1]=='rollback' else new))
for p,backup,old,new in plans:
    if not backup.exists():
        with backup.open('xb') as out: out.write(old)
    if p.read_bytes()!=new:
        with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as out: out.write(new)
        os.chmod(out.name,0o644)
        os.replace(out.name,p)
BRIDGE
docker compose -p mincai-lite -f compose.yaml stop relay
sleep 6
docker compose -p mincai-lite -f compose.yaml up -d --no-deps --no-build --force-recreate relay
echo '正在重启桥接，微信主程序保持运行'
bridge <<'START'
from bridge_linux.cli import _runtime_client
_runtime_client(timeout=90).request('restart-bridge')
START
fi
bridge <<'VERIFY'
from bridge_linux.cli import _runtime_client
from pathlib import Path
import json,time,os
client=_runtime_client(timeout=60)
for i in range(91):
    try: d=json.loads(Path('/run/whale-girl/whale-girl/bridge-ready.json').read_text())
    except (OSError,ValueError): d={}
    if d.get('atspi') and d.get('database') and time.time()-d.get('at',0)<15: break
    if i%10==0: print('等待桥接',i*2,'秒',d.get('state'),flush=True)
    time.sleep(2)
else: raise SystemExit('请稍后运行 bash nickname-update.sh check')
os.environ['DISPLAY']=client.request('status')['session']['display']
from bridge_linux.navigator import AtspiNavigationAdapter
nav=AtspiNavigationAdapter()
name=json.loads(Path('/exchange/session').read_text())['name']
if not name or nav.visible_titles().count(name)!=1 or nav.selected_row()!=name:
    raise SystemExit('当前窗口未选中唯一目标群，已暂停恢复')
state=client.request('control-status')
if not state['autoAllowed']:
    if state['owner'] or state['recoveryReason']!='bridge_restart': raise SystemExit('请检查手动控制状态')
    state=client.request('control-recover')
print('autoAllowed:',state['autoAllowed'],'sendEnabled:',d.get('sendEnabled'))
VERIFY
