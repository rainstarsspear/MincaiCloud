$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
 $rev='d710f886a4a9f8ca30a77742fb1adb15685ef284'
 if((docker info --format '{{.OSType}}') -ne 'linux'){throw 'Use Docker Desktop Linux containers'}
 $tmp=Join-Path $env:TEMP ('mincai-'+[guid]::NewGuid())
 New-Item -ItemType Directory $tmp|Out-Null
 Invoke-WebRequest "https://codeload.github.com/whalegirl12/whale_girl/tar.gz/$rev" -OutFile "$tmp/source.tar.gz"
 tar.exe -xzf "$tmp/source.tar.gz" -C $tmp
 if($LASTEXITCODE){throw 'Extract failed'}
 $src="$tmp/whale_girl-$rev"
 docker build --platform linux/amd64 -f "$src/installer/linux/docker/Dockerfile.headless" --build-arg WECHAT_DEB_URL=https://dldir1v6.qq.com/weixin/Universal/Linux/WeChatLinux_x86_64.deb --build-arg WECHAT_DEB_SHA256=d5b21c6e21186a58b2c2fd41712a4ef90f9452735931a6b8500e85c5b0913b0b -t mincai-whale:d710f886 $src
 if($LASTEXITCODE){throw 'Docker build failed'}
 docker save -o mincai-image.tar mincai-whale:d710f886
 if($LASTEXITCODE){throw 'Export failed'}
}finally{Pop-Location}
