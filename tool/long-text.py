# Run from the Docker host. Modes: apply, rollback, verify
import sys, subprocess, time, json, os, tempfile, hashlib
from pathlib import Path
mode=sys.argv[1] if len(sys.argv)>1 else 'verify'
container='mincai-lite-whale-girl-1'
compose=['docker','compose','-p','mincai-lite','-f','compose.yaml']
def need(ok,msg):
    if not ok: raise SystemExit(msg)
def inside(script,*args,root=False,stdin=None):
    return subprocess.check_output(['docker','exec','-i','-u','0' if root else '1000:1000','-w','/opt/whale-girl',container,'python3','-B','-c',script,*args],input=stdin,timeout=95)
def digest(data): return hashlib.sha256(data).hexdigest()
def edit(s,a,b):
    need(s.count(a)==1,'版本不匹配，停止')
    return s.replace(a,b)
decoder=r'''
def _mincai_frame(row):
    for field in ('message_content','compress_content'):
        raw = row[field]
        if isinstance(raw, bytes) and len(raw)<=131072 and raw.startswith(bytes.fromhex('28b52ffd')):
            return raw
    return None

'''
helper=r'''
def _mincai_body(frame, sender):
    if not frame or len(frame)>131072:
        return ''
    import ctypes as C
    try:
        unpack=C.CDLL('libzstd.so.1').ZSTD_decompress
        unpack.argtypes=[C.c_void_p,C.c_size_t,C.c_char_p,C.c_size_t]
        unpack.restype=C.c_size_t
        buf=C.create_string_buffer(131072)
        size=unpack(buf,len(buf),frame,len(frame))
        if not 0<size<=len(buf): return ''
        text=buf.raw[:size].decode('utf-8')
        if '\x00' in text: return ''
        parsed=parse_group_content(text,sender)
        if parsed.sender_username!=sender: return ''
        body=parsed.body.strip()
        if not body or len(body.encode('utf-16-le'))>16384: return ''
        return body
    except (UnicodeError,OSError,AttributeError,ValueError):
        return ''

'''
# Only the selected group's inbound scan needs the optional frame.
def patch_db(s):
    s=edit(s,'def read_messages(',decoder+'def read_messages(')
    s=edit(s,'    strict: bool = False,\n) -> list[dict]:\n    import re','    strict: bool = False,\n    mincai_frames: bool = False,\n) -> list[dict]:\n    import re')
    return edit(s,'                    "content": content,\n                    "sort_seq":', '''                    "content": content,
                    **({"_mincai_frame": _mincai_frame(row)} if mincai_frames and mtype=="文本" and content=="[文本]" else {}),
                    "sort_seq":''')
def patch_daemon(s):
    s=edit(s,'def mincai_display(username, sender, msg_id, names):',helper+'def mincai_display(username, sender, msg_id, names, frame):')
    s=edit(s,'messages = read_messages(workdir, username, limit=50, strict=True)','messages = read_messages(workdir, username, limit=50, strict=True, mincai_frames=True)')
    s=edit(s,'mincai_display(username,sender,msg_id,mincai_names)','mincai_display(username,sender,msg_id,mincai_names,message.get("_mincai_frame"))')
    return edit(s,"        _write_private_json(root/('nick-'+key),dict(run=run,room=username,member=member,nick=nick[:24]))",'''        meta=dict(run=run,room=username,member=member,nick=nick[:24])
        if frame and sender and sender!='unknown' and 0<=time.time()-status.get('time',0)/1000<6:
            sess=json.loads((root/'session').read_text())
            if sess.get('run')==run and sess.get('reverse') and 0<=time.time()-sess.get('time',0)/1000<5:
                body=_mincai_body(frame,sender)
                if body: meta.update(longBody=body,longAt=int(time.time()*1000))
        _write_private_json(root/('nick-'+key),meta)''')
splitter=r'''
let remainder=[],cleanupAt=0
function sweepLong(now){
 if(now<cleanupAt)return
 cleanupAt=now+15000
 try{
  for(const f of fs.readdirSync(root)){
   if(!/^nick-[0-9a-f]{64}$/.test(f))continue
   const m=read(f)
   if(m?.longAt && now-m.longAt>60000)try{fs.unlinkSync(at(f))}catch{}
  }
 }catch{}
}
function longLines(who,body){
 if(typeof body!=='string'||body.length>8192)return []
 body=body.replace(/\r\n|[\n\r\t\u2028\u2029]/gu,' ').trim()
 if(!clean(body)||body.startsWith('[MC]')||/^#互通(?:识别|昵称)(?:\s|$)/u.test(body)||/^\[(?:图片|语音|动画表情|视频|文件|位置|链接|表情包|小程序|拍一拍|Image|Voice|Video|File)\]/iu.test(body))return []
 const prefix='[微信] '+who+'：'
 if(body.length<=220)return [prefix+body]
 const parts=[]
 let part=''
 for(const {segment} of new Intl.Segmenter('zh',{granularity:'grapheme'}).segment(body)){
   if(segment.length>210)return []
   if(part.length+segment.length>210){
     parts.push(part)
     part=''
   }
   part+=segment
 }
 if(part)parts.push(part)
 return parts.map((p,i)=>prefix+p+' ['+(i+1)+'/'+parts.length+']')
}
'''
def patch_queue(s):
    s=edit(s,'function displayMessage(f,text){',splitter+'function displayMessage(f,text){')
    s=edit(s,'   else if(valid(meta.nick))who=meta.nick',r'''   else if(valid(meta.nick))who=meta.nick
   if(match[1]==='[文本]' && meta.longBody && Date.now()>=meta.longAt && Date.now()-meta.longAt<12000){
     const lines=longLines(who,meta.longBody)
     if(!lines.length||lines.some(l=>l.length>260||!clean(l)))return ''
     remainder=lines.slice(1)
     return lines[0]
   }''')
    return edit(s,"  for(const f of fs.readdirSync(root).filter(x=>x.startsWith('wx-'+run)", """  if(remainder.length){message=remainder.shift();last=now}
  else for(const f of fs.readdirSync(root).filter(x=>x.startsWith('wx-'+run)""").replace(" let message='',dropped=0"," sweepLong(now)\n if(!ready||!reverse||!m.canWrite)remainder=[]\n let message='',dropped=0")

spec={
 'queue.cjs':('03b5d9138bada6ba480629cccfd33276756b54bd3d340138637ed77ba13efbd3',patch_queue),
 'bridge_linux/db.py':('93e139e71413367f9074084266b23bd58d60df184750eebb8e5281ef3ec61d7b',patch_db),
 'bridge_linux/daemon.py':('59fbed139128af1f86cdbcc096979678206091ec6b89d04217dbb2bbb95aa9c7',patch_daemon)
}
preflight="""
import json,time
from pathlib import Path
from bridge_linux.cli import _runtime_client
def read(p): return json.loads(Path(p).read_bytes())
r=_runtime_client(timeout=15).request('control-status')
if r['owner'] or not r['autoAllowed'] or r['recoveryRequired']: raise SystemExit('桥接不在自动状态，停止')
j=read('/data/wechat-linux-ui-jobs.json')
if j.get('paused') or any(x['status'] not in ('cancelled','failed','confirmed') for x in j['jobs'].values()): raise SystemExit('微信队列有未决任务，未重启。请保留原始状态。')
b=Path('/data/wechat-linux-bridge-outbox.json')
if b.exists() and any(x.get('status') in ('uncertain','sending') for x in read(b)['items'].values()): raise SystemExit('发件箱有未决任务')
if any(x['status'] in ('claimed','pending','sending') for x in read('/data/reminders.json')['items'] if x.get('pluginId')=='mincai-cloud'): raise SystemExit('MC 消息尚未处理完，稍后再试')
"""
queue_probe="""
import hashlib,json,time,os,sys,tempfile
from collections import Counter
from pathlib import Path
from bridge_linux.cli import _runtime_client
from bridge_linux.ui_jobs import UiJobStore,_job_id
path=Path('/data/wechat-linux-ui-jobs.json')
def audit():
    raw=path.read_bytes()
    j=json.loads(raw)
    jobs=j['jobs']
    ctrl=_runtime_client(timeout=15).request('control-status')
    items=json.loads(Path('/data/reminders.json').read_bytes())['items']
    mc=[r for r in items if r.get('pluginId')=='mincai-cloud']
    b=Path('/data/wechat-linux-bridge-outbox.json')
    box=json.loads(b.read_bytes())['items'] if b.exists() else {}
    counts=Counter(x['status'] for x in jobs.values())
    boxcounts=Counter(x['status'] for x in box.values())
    blocked=bool(j.get('paused') or ctrl['owner'] or not ctrl['autoAllowed'] or ctrl['recoveryRequired'])
    busy=any(counts[t] for t in ('pending','claimed','sending')) or boxcounts['sending'] or any(i['status'] in ('claimed','pending','sending') for i in mc)
    other=set(counts)-{'confirmed','cancelled','failed','uncertain','pending','claimed','sending'}
    details=[]
    eligible=True
    for k,v in jobs.items():
        if v['status']!='uncertain':continue
        stamp=float(v.get('submittedAt') or 0)
        matches=[i for i in mc if i.get('id') and _job_id(v['targetId'],'reminder:'+str(i['id']))==k]
        ok=(len(matches)==1 and matches[0]['status']=='unconfirmed' and v.get('reason')=='no_matching_new_self_message'
            and v.get('id')==k and not v.get('owner') and 0<stamp<=time.time())
        eligible=eligible and ok
        details.append([time.strftime('%Y-%m-%d %H:%M:%S',time.localtime(stamp)),k[-8:],ok])
    kind='blocked' if blocked or other or boxcounts['uncertain'] else 'busy' if busy else 'review' if details and eligible else 'unknown' if details else 'clear'
    return dict(kind=kind,ui=dict(counts),box=dict(boxcounts),paused=bool(j.get('paused')),auto=ctrl['autoAllowed'],
                details=details,epoch=ctrl['epoch'],tag=hashlib.sha256(raw).hexdigest()),raw
if len(sys.argv)==1:
    print(json.dumps(audit()[0]))
else:
    store=UiJobStore(path=path)
    with store._locked():
        result,raw=audit()
        expected=json.loads(sys.stdin.buffer.read())
        state=store._state
        if result!=expected or result['kind']!='review' or state!={'paused':False,'pauseReason':'',**json.loads(raw)}:
            sys.exit('任务或控制状态已变化，未取消')
        with tempfile.NamedTemporaryFile(dir=path.parent,prefix='mc-long-history-',suffix='.bak',delete=False) as f:
            f.write(raw)
            f.flush()
            os.fsync(f.fileno())
        if Path(f.name).read_bytes()!=raw:sys.exit('备份核验失败')
        print('原始任务备份',f.name,flush=True)
        for job in state['jobs'].values():
            if job['status']=='uncertain':
                job.update(status='cancelled',reason='operator_cancel_no_retry_long_text',updatedAt=time.time())
    if json.loads(path.read_bytes())!=state:sys.exit('队列已变化，请检查状态')
    print('已作废所列历史任务，不补发。')
"""
def wait_queue():
    for n in range(13):
        info=json.loads(inside(queue_probe))
        print('微信任务',info['ui'],'发件箱',info['box'],'暂停',info['paused'],'自动转发',info['auto'])
        if info['kind']!='busy':break
        if n==12:sys.exit('仍有任务在处理，未修改。请保留输出。')
        print('等待进行中的任务结束…')
        time.sleep(5)
    if info['kind']=='clear':return
    for when,key,ok in info['details']:
        print(when,'任务尾号',key,'对应 MC 未确认消息' if ok else '无法安全归类')
    need(info['kind']=='review' and mode=='apply','队列或控制状态不满足安装条件，未修改。请保留输出。')
    word='CANCEL-'+str(len(info['details']))
    print('上述任务可能已送达。确认放弃这些任务的后续核对并不再补发，才输入',word,'并回车。')
    print('直接回车保留原状并退出。任务作废独立生效，回滚补丁不会还原任务。')
    try:
        with open('/dev/tty','r') as tty:answer=tty.readline().strip()
    except OSError:answer=''
    need(answer==word,'保留所有任务，未安装。')
    print(inside(queue_probe,'cancel',stdin=json.dumps(info).encode()).decode().strip())

reader="""
from pathlib import Path
import sys
p=Path(sys.argv[1])
if p.is_symlink():sys.exit('文件路径异常')
sys.stdout.buffer.write(p.read_bytes() if p.exists() else b'')
"""
writer="""
import os,sys,tempfile,hashlib
from pathlib import Path
p=Path(sys.argv[1])
if p.is_symlink():sys.exit('文件路径异常')
old=p.read_bytes() if p.exists() else b''
if hashlib.sha256(old).hexdigest()!=sys.argv[2]: sys.exit('文件已改变，已停止')
out=sys.stdin.buffer.read()
if not out or hashlib.sha256(out).hexdigest()!=sys.argv[3]: sys.exit('传输校验失败')
with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
    f.write(out)
    f.flush()
    os.fsync(f.fileno())
os.chmod(f.name,0o644)
os.replace(f.name,p)
"""
def readfile(p):
    if p.startswith('bridge_linux/'):return inside(reader,p)
    need(not Path(p).is_symlink(),'文件路径异常')
    return Path(p).read_bytes() if Path(p).exists() else b''
def replace(p,old,new):
    if p.startswith('bridge_linux/'):
        inside(writer,p,digest(old),digest(new),root=True,stdin=new)
    else:
        need(readfile(p)==old,'队列文件已改变')
        with tempfile.NamedTemporaryFile(dir='.',delete=False) as f:
            f.write(new)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(f.name,0o644)
        os.replace(f.name,p)
    need(readfile(p)==new,'写入校验失败')
recover="""
import time
from bridge_linux.cli import _runtime_client
c=_runtime_client(timeout=60)
if __import__('sys').argv[1]=='restart':
    print('重启独立桥接',flush=True)
    c.request('restart-bridge')
for i in range(12):
    status=c.request('control-status')
    if status['autoAllowed'] and not status['recoveryRequired']:
        print('自动转发已开启',flush=True)
        break
    if status['owner'] or status['recoveryReason']!='bridge_restart':raise SystemExit('已有其他控制状态，停止')
    try: c.request('control-recover',{'owner':'cli'})
    except Exception as e:
        print('恢复检查',str(e)[:120],flush=True)
        if 'queue' in str(e):break
    time.sleep(2)
r=c.request('control-status')
print('autoAllowed',r['autoAllowed'],'recoveryRequired',r['recoveryRequired'])
if not r['autoAllowed'] or r['recoveryRequired']:raise SystemExit('请保留完整输出，勿重复重启')
"""
def control(action):
    subprocess.run(['docker','exec','-u','1000:1000','-w','/opt/whale-girl',container,'python3','-Bu','-c',recover,action],check=True)
def relay():
    subprocess.run(compose+['stop','relay'],check=True)
    time.sleep(6)
    subprocess.run(compose+['up','-d','--no-deps','--no-build','--force-recreate','relay'],check=True)
def verify():
    for _ in range(25):
        try:
            d=json.loads(Path('exchange/status').read_bytes())
            sess=json.loads(Path('exchange/session').read_bytes())
            if d['ready'] and d['run']==sess['run'] and 0<=time.time()-d['time']/1000<6:
                print('中转已就绪，请从微信群发一条新的长文字验证')
                return
        except (ValueError,KeyError,OSError):pass
        time.sleep(1)
    sys.exit('中转就绪尚未确认，请检查中转服务')
def main():
    need(mode in ('apply','rollback','verify'),'未知操作')
    if mode=='verify':
        print(inside("from bridge_linux.cli import _runtime_client; r=_runtime_client().request('control-status'); print('autoAllowed',r['autoAllowed'],'recoveryRequired',r['recoveryRequired'])").decode().strip())
        verify()
        return
    plans=[]
    for p,(expected,patch) in spec.items():
        backup=p+'.before-mc-long-v1'
        current=readfile(p)
        saved=readfile(backup)
        base=saved or current
        ok=digest(base)==expected or (p=='queue.cjs' and digest(base)=='ca9ef3d7eebc4634f88ad4e529715f2de427d1449fdd8b046defc1c3575f4f5b')
        need(ok,'版本不匹配，未修改 '+p+' '+digest(base)[:12])
        fixed=patch(base.decode()).encode()
        if p.endswith('.py'):
            inside("import sys; compile(sys.stdin.buffer.read(),sys.argv[1],'exec')",p,stdin=fixed)
        else:
            subprocess.run(['docker','exec','-i',container,'node','--check','-'],input=fixed,check=True)
            subprocess.run(['docker','exec',container,'node','-e','new Intl.Segmenter("zh")'],check=True)
        need(current in (base,fixed),'另有修改，停止 '+p)
        dest=base if mode=='rollback' else fixed
        if current!=dest:plans.append((p,current,dest,backup,saved))
    if not plans:
        print('已经是目标版本')
        control('check')
        verify()
        return
    subprocess.run(compose+['config','--quiet'],check=True)
    wait_queue()
    inside(preflight)
    print('版本与队列检查通过')
    for p,old,new,bak,saved in plans:
        if not saved:replace(bak,b'',old)
        need(readfile(bak)==(saved or old),'备份校验失败')
    print('备份已核验，后缀 .before-mc-long-v1')
    done=[]
    try:
        for p,old,new,_,_ in plans:
            replace(p,old,new)
            done.append((p,old,new))
        inside(preflight)
        if any(p=='queue.cjs' for p,_,_ in done):
            relay()
            inside(preflight)
    except BaseException:
        for p,old,new in reversed(done):replace(p,new,old)
        if any(p=='queue.cjs' for p,_,_ in done):relay()
        raise
    if any(p.endswith('.py') for p,_,_ in done):
        control('restart')
    else:control('check')
    print('文件已核验',mode)
    verify()
if __name__=='__main__':
    try:main()
    except subprocess.CalledProcessError as e:sys.exit('操作停止，退出码 '+str(e.returncode)+'。请保留上方输出。')
