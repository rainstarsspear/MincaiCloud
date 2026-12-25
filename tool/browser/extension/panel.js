(()=>{
 if(globalThis.mincaiPanel){globalThis.mincaiPanel();return}
 const parse=globalThis.mincaiParse,box=document.createElement('div')
 box.style='all:initial;position:fixed;right:16px;top:68px;z-index:2147483647'
 const ui=box.attachShadow({mode:'closed'})
 ui.innerHTML='<style>*{box-sizing:border-box}section{font:14px/1.55 "Microsoft YaHei",sans-serif;background:#f8fbfc;color:#163546;width:302px;padding:18px;border:1px solid #ccdfe4;border-radius:16px;box-shadow:0 8px 40px #132f5140}strong{font-size:17px}small{display:block;color:#526776;margin:5px 0 12px}input,button{font:inherit;color:inherit;padding:8px;border-radius:8px;border:1px solid #aec6cc;background:white;margin:4px 0;width:100%}button{cursor:pointer}button:disabled{opacity:.5}#go{background:#08695c;color:white}#close{width:auto;float:right;padding:0 7px}#status{background:#e4f2ef;padding:9px;margin-top:8px;overflow-wrap:anywhere}#reverse{width:auto}</style><section><button id="close">×</button><strong>民财互通</strong><small>仅选择本服的日志区域。首次开启跳过历史。</small><input id="group" placeholder="与鲸鲸插件一致的微信群名" maxlength="60"><button id="pick">① 选择聊天日志区域</button><label><input type="checkbox" id="reverse" checked> 转发本群全部普通文字到游戏</label><button id="cmd">② 选择控制台命令输入框</button><button id="go">开启互通</button><div id="status">未连接</div><small id="counts"></small></section>'
 document.documentElement.append(box)
 const el=id=>ui.getElementById(id),say=s=>el('status').textContent=s
 let log,input,port,interval,prev=[],base='',busy=false,ready=false,sent=0,back=0,abort,last=0,skip=0
 function stop(msg){
  clearInterval(interval);abort?.abort()
  const p=port;port=null;p?.disconnect();busy=false;ready=false
  for(const id of ['group','pick','reverse','cmd'])el(id).disabled=false
  el('go').textContent='开启互通';say(msg)
 }
 function close(){stop('已停止');box.remove();delete globalThis.mincaiPanel}
 globalThis.mincaiPanel=()=>{box.hidden=!box.hidden}
 el('close').onclick=close
 el('reverse').onchange=()=>el('cmd').hidden=!el('reverse').checked
 function rows(node){
  const terminal=node.querySelector('.xterm-rows')||node.closest('.xterm-rows')
  const lines=terminal?Array.from(terminal.children,r=>r.textContent):node.innerText.split(/\r?\n/)
  return lines.map(x=>x.replace(/\u00a0/g,' ').trim()).filter(Boolean).slice(-160)
 }
 function choose(kind){
  abort?.abort();abort=new AbortController()
  say(kind?'请点击空白的命令输入框':'请点击一行日志文字，勿选其他区域')
  const handler=e=>{
   if(e.composedPath().includes(box))return
   e.preventDefault();e.stopImmediatePropagation();abort.abort()
   let n=e.target
   if(kind){
    if(!n.matches('input[type=text],input:not([type]),textarea')||n.closest('.xterm')||n.disabled||n.readOnly)return say('请选择普通文本输入框。终端模拟键盘暂不支持。')
    input=n;el('cmd').textContent='② 已选择输入框 · 重新选择';say('将仅提交 tellraw @a 纯文本广播')
   }else{
    n=n.closest('.xterm-rows')||n
    while(n&&n!==document.body&&rows(n).length<2)n=n.parentElement
    if(!n||n===document.body||n===document.documentElement||n.contains(box)||n.querySelector('input[type=password]'))return say('找不到多行文字，请选至少有两行的日志区域')
    log=n;const r=rows(log)
    el('pick').textContent='① 已选日志 · 重新选择'
    const old=log.style.outline;log.style.outline='3px solid #19b38d';setTimeout(()=>n.style.outline=old,1800)
    say('识别 '+r.length+' 行，匹配玩家聊天 '+r.filter(x=>parse.chat(x)).length+' 行。请核对高亮范围。')
   }
  }
  document.addEventListener('click',handler,{capture:true,signal:abort.signal})
 }
 el('pick').onclick=()=>choose(false);el('cmd').onclick=()=>choose(true)
 function usable(){return input?.isConnected&&!input.disabled&&!input.readOnly&&input.getClientRects().length>0&&input.value===''&&document.activeElement!==input}
 function write(text){
  const cmd=parse.command(text)
  if(!cmd||!usable()||location.href!==base||!el('reverse').checked)return false
  const proto=input instanceof HTMLTextAreaElement?HTMLTextAreaElement.prototype:HTMLInputElement.prototype
  Object.getOwnPropertyDescriptor(proto,'value').set.call(input,cmd)
  input.dispatchEvent(new Event('input',{bubbles:true}))
  if(!usableText())return false
  function usableText(){return input.isConnected&&input.value===cmd&&location.href===base}
  input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}))
  if(usableText())input.dispatchEvent(new KeyboardEvent('keyup',{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}))
  setTimeout(()=>{if(port&&usableText())stop('网页没有提交命令，已暂停。请自行清空输入框。')},650)
  return true
 }
 function tick(){
  if(!port)return
  if(!log.isConnected||location.href!==base||!log.getClientRects().length)return stop('页面已改变，请重新选择')
  if(Date.now()-last>6500)return stop('连接超时或标签页休眠，已暂停')
  if(busy)return
  const next=rows(log),added=parse.delta(prev,next).map(x=>parse.chat(x)).filter(Boolean);prev=next
  const lines=ready?added.slice(0,5):[]
  skip+=added.length-lines.length;sent+=lines.length
  busy=true;port.postMessage({type:'poll',lines,canWrite:!!(el('reverse').checked&&usable())})
 }
 el('go').onclick=()=>{
  if(port)return stop('已停止')
  const name=el('group').value.trim(),reverse=el('reverse').checked
  if(!name||!log?.isConnected||reverse&&!input?.isConnected)return say('请填群名并选好区域。只识别群 ID 可先取消回传')
  abort?.abort();prev=rows(log);base=location.href;last=Date.now()
  const p=port=chrome.runtime.connect({name:'console'})
  p.onDisconnect.addListener(()=>{void chrome.runtime.lastError;if(port===p)stop('本机程序未连接。请运行 Install.cmd 并检查 Node.js')})
  p.onMessage.addListener(r=>{
   if(p!==port)return
   if(r.error)return stop(r.error)
   last=Date.now();busy=false;ready=r.ready;say(r.state);skip+=r.dropped||0
   if(r.message){if(write(r.message))back++;else skip++}
   el('counts').textContent='提交聊天 '+sent+' · 尝试广播 '+back+' · 跳过 '+skip
  })
  for(const id of ['group','pick','reverse','cmd'])el(id).disabled=true
  el('go').textContent='停止互通';say('连接中…');busy=true
  p.postMessage({type:'start',name,reverse});interval=setInterval(tick,900)
 }
 window.addEventListener('pagehide',close,{once:true})
})()

