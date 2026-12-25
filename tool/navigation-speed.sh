#!/usr/bin/env bash
set -eu
mode=${1:-bench}
case "$mode" in
  bench) user=1000:1000 ;;
  stage|rollback) user=0 ;;
  *) echo "bash navigation-speed.sh [bench|stage|rollback]"; exit 2 ;;
esac
docker exec -i -u "$user" -w /opt/whale-girl mincai-lite-whale-girl-1 python3 -Bu - "$mode" <<'PY'
import hashlib, json, os, sys, tempfile, time, types
from pathlib import Path
mode=sys.argv[1]
p=Path('bridge_linux/navigator.py')
bak=p.with_name('navigator.py.before-speed')
if p.is_symlink() or bak.is_symlink(): sys.exit('Unexpected symlink')
base=bak.read_bytes() if bak.exists() else p.read_bytes()
if hashlib.sha256(base).hexdigest()!='94577f669b1ce2df67fff72f5aec37ed1fa3b755b16f48d4f1075b1355e9d4fa':
    sys.exit('鲸鲸版本不匹配，未修改')
src=base.decode()
src=src.replace('    def _rows(self):','''    def current_and_selected(self):
        from .atspi import _walk, _editable, _normalize_title, _editor_title, EDITABLE_ROLES, SEARCH_NAMES
        items = list(_walk(self.client.find_application()))
        titles = {_editor_title(it, items) for it in items
                  if it.role in EDITABLE_ROLES and _editable(it.node) is not None
                  and it.name.strip() and _normalize_title(it.name) not in SEARCH_NAMES}
        return (next(iter(titles)) if len(titles)==1 else "", self.selected_row(items))

    def _rows(self, items=None):''')
src=src.replace('        items = list(_walk(self.client.find_application()))\n        lists =',
                '        if items is None:\n            items = list(_walk(self.client.find_application()))\n        lists =')
src=src.replace('def selected_row(self)', 'def selected_row(self, items=None)').replace('for item in self._rows():','for item in self._rows(items):')
pair='        current = self.adapter.current_title()\n        selected = self.adapter.selected_row()'
if src.count(pair)!=2: sys.exit('Navigator signature mismatch')
src=src.replace(pair,'''        if type(self.adapter) is AtspiNavigationAdapter:
            current, selected = self.adapter.current_and_selected()
        else:
            current = self.adapter.current_title()
            selected = self.adapter.selected_row()''')
fixed=src.encode()
code=compile(src,str(p),'exec')
current=p.read_bytes()
if current not in (base,fixed): sys.exit('已有其他修改，停止')
if mode!='bench':
    new=base if mode=='rollback' else fixed
    if new!=current:
        if not bak.exists():
            with bak.open('xb') as out: out.write(base)
        with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as out:
            out.write(new)
        os.chmod(out.name,0o644)
        os.replace(out.name,p)
    print(mode,'OK。仅更新文件，运行中的桥接尚未重载。')
    sys.exit()

from bridge_linux.cli import _runtime_client
from bridge_linux.ui_jobs import _job_id
from collections import Counter
def data(name,field,default):
    file=Path('/data')/name
    if not file.exists(): return default
    return json.loads(file.read_bytes())[field]
jobs=data('wechat-linux-ui-jobs.json','jobs',{})
outbox=data('wechat-linux-bridge-outbox.json','items',{})
print('界面任务', dict(Counter(j.get('status') for j in jobs.values())))
print('发件箱', dict(Counter(j.get('status') for j in outbox.values())))
items=[i for i in data('reminders.json','items',[]) if i.get('pluginId')=='mincai-cloud']
for i in items[-10:]:
    for j in jobs.values():
        if j.get('id')!=_job_id(j['targetId'],'reminder:'+str(i['id'])): continue
        t=[(i.get(k) or 0)/1000 for k in ('createdAt','claimedAt')]+[j.get('createdAt'),j.get('submittedAt'),(i.get('finishedAt') or 0)/1000]
        parts=['%.2f'%(b-a) if a and b and b>=a else '-' for a,b in zip(t,t[1:])]
        print(i.get('status'),'排队 / 准备 / 选群 / 输入发送及回执（秒）',' / '.join(parts))
state=_runtime_client(timeout=30).request('status')
os.environ['DISPLAY']=state['session']['display']
name=json.loads(Path('/exchange/session').read_bytes())['name']
if not name: sys.exit('没有目标群')
def adapter(source,tag):
    key='bridge_linux._bench_'+tag
    m=types.ModuleType(key)
    m.__package__='bridge_linux'
    sys.modules[key]=m
    exec(compile(source,key,'exec'),m.__dict__)
    return m.AtspiNavigationAdapter()
try:
    old=adapter(base,'old')
    fast=adapter(fixed,'fast')
    results={'原版':0.,'优化版':0.}
    for tag in ('原版','优化版','优化版','原版'):
        start=time.monotonic()
        pair=(old.current_title(),old.selected_row()) if tag=='原版' else fast.current_and_selected()
        results[tag]+=time.monotonic()-start
        if pair!=(name,name): sys.exit('当前群和选中行未同时匹配，停止测速')
    for tag,seconds in results.items(): print(tag,'两轮检查合计 %.2f 秒'%seconds)
    print('预估单次选群节省 %.2f 秒'%(results['原版']-results['优化版']))
except Exception as e:
    sys.exit(getattr(e,'code',type(e).__name__))
PY
