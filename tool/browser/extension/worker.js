chrome.action.onClicked.addListener(async tab=>{
 if(!tab.id||!tab.url?.startsWith('https://'))return
 await chrome.scripting.executeScript({target:{tabId:tab.id},files:['parse.js','panel.js']})
})
chrome.runtime.onConnect.addListener(port=>{
 if(port.name!=='console'||port.sender?.frameId!==0||!port.sender.url?.startsWith('https://'))return port.disconnect()
 const local=chrome.runtime.connectNative('cn.mincai.consolelink')
 local.onMessage.addListener(data=>port.postMessage(data))
 port.onMessage.addListener(data=>local.postMessage(data))
 port.onDisconnect.addListener(()=>local.disconnect())
 local.onDisconnect.addListener(()=>{void chrome.runtime.lastError;try{port.disconnect()}catch{}})
})
