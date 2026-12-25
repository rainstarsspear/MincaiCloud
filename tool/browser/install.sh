#!/bin/bash
set -eu
cd "$(dirname "$0")"
chmod 700 host.sh
command -v node >/dev/null
node -e 'const fs=require("fs"),p=require("path"),os=require("os");const h=require("./host.json");h.path=p.resolve("host.sh");for(const name of ["google-chrome","chromium"]){const dir=p.join(os.homedir(),".config",name,"NativeMessagingHosts");fs.mkdirSync(dir,{recursive:true});fs.writeFileSync(p.join(dir,h.name+".json"),JSON.stringify(h))}'
