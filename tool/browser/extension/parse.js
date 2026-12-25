globalThis.mincaiParse={
 chat(s){
  const line=s.replace(/\x1b\[[0-9;]*m/g,'').replace(/§[0-9a-fklmnor]/gi,'').trim()
  if(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}§]/u.test(line))return ''
  const m=line.match(/^(?:\[\d\d:\d\d:\d\d(?:\.\d+)?(?: INFO)?\]\s*)?(?:\[(?:信息|INFO|(?:Server thread|Async Chat Thread[^/\]]*)\/INFO)\])?\s*:?\s*(?:\[Not Secure\]\s*)?(?:\[CHAT\]\s*)?(<[\w一-龥]{1,32}> .{1,256})$/u)
  return m?m[1]:''
 },
 delta(old,now){
  if(!old.length)return []
  for(let k=Math.min(old.length,now.length);k>0;k--){
   if(old[old.length-k]===now[0]&&old.slice(-k).every((v,i)=>v===now[i]))return now.slice(k)
  }
  return []
 },
 command(text){
  if(typeof text!=='string'||!text.startsWith('[微信] ')||text.length>260||/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}§]/u.test(text))return ''
  return 'tellraw @a '+JSON.stringify({text})
 }
}

