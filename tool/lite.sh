#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
rev=d710f886a4a9f8ca30a77742fb1adb15685ef284
dc(){ docker compose -p mincai-lite -f compose.yaml "$@"; }
fail(){ echo "$*" >&2; exit 1; }
[[ $(uname -m) == x86_64 ]] || fail '需要 x86_64'
if [[ "${1:-}" == check ]]; then bash check.sh; exit; fi
[[ $EUID == 0 ]] || fail '请使用 sudo bash lite.sh 子命令'
case "${1:-}" in
 docker)
  source /etc/os-release
  [[ "$ID" == alinux && "$VERSION_ID" == 3 ]] || fail '此安装命令仅适用 Alibaba Cloud Linux 3'
  if ! command -v docker >/dev/null; then
    dnf -y install curl tar gzip
    dnf -y install dnf-plugin-releasever-adapter --repo alinux3-plus
    if [[ ! -e /etc/yum.repos.d/docker-ce.repo ]]; then
      curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo -o /etc/yum.repos.d/docker-ce.repo
    fi
    dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  fi
  systemctl enable --now docker
  docker compose version
  ;;
 config)
  read -rp '游戏域名 [play.simpfun.cn] ' host
  read -rp '游戏端口 [18736] ' port
  read -rp '微信群名 ' name
  read -rsp 'config/mincai-cloud/desktop.pair 完整一行（输入隐藏） ' pair
  echo
  host=${host:-play.simpfun.cn}
  port=${port:-18736}
  [[ $host =~ ^[a-zA-Z0-9.-]+$ && $port =~ ^[1-9][0-9]{0,4}$ && $port -le 65535 && $pair =~ ^[0-9a-f]{64}\.[0-9a-f]{64}$ && -n "$name" ]] || fail '配置格式错误'
  [[ $name != *\"* && $name != *\\* && ! $name =~ [[:cntrl:]] ]] || fail '群名不支持引号、反斜线或控制字符'
  tmp=$(mktemp ./settings.XXXXXX)
  printf '{"host":"%s","port":%s,"name":"%s","pair":"%s"}\n' "$host" "$port" "$name" "$pair" > "$tmp"
  unset pair
  chown 1000:1000 "$tmp"
  mv -f "$tmp" settings.json
  echo '配置已保存，运行 sudo bash lite.sh start 生效'
  ;;
 build)
  docker info >/dev/null
  docker compose version
  install -d -o 1000 -g 1000 -m 700 exchange
  chmod 644 relay.cjs queue.cjs
  if [[ -f ./mincai-image.tar ]]; then
    docker load -i ./mincai-image.tar
    docker image inspect mincai-whale:d710f886 >/dev/null
    exit 0
  fi
  if ! docker image inspect mincai-whale:d710f886 >/dev/null 2>&1; then
    if [[ ! -f upstream/.mincai-rev ]]; then
      [[ ! -e upstream ]] || fail '已有未知 upstream 目录，拒绝覆盖'
      temp=$(mktemp -d ./download.XXXXXX)
      curl -fL --retry 3 --connect-timeout 20 "https://codeload.github.com/whalegirl12/whale_girl/tar.gz/$rev" -o "$temp/source.tar.gz"
      mkdir "$temp/source"
      tar -xzf "$temp/source.tar.gz" -C "$temp/source" --strip-components=1 --no-same-owner
      test -f "$temp/source/installer/linux/docker/Dockerfile.headless"
      echo "$rev" > "$temp/source/.mincai-rev"
      mv "$temp/source" upstream
    fi
    [[ $(cat upstream/.mincai-rev) == "$rev" ]] || fail '源码版本不匹配'
    dc config --quiet
    export COMPOSE_PARALLEL_LIMIT=1
    dc build whale-girl
  fi
  ;;
 login)
  dc up --no-build -d whale-girl
  for i in {1..60}; do
   if dc exec -T whale-girl whale-linux pairing 2>/dev/null; then exit 0; fi
   sleep 3
  done
  fail '未能生成配对信息，请运行 status 查看容器是否因内存不足退出'
  ;;
 start)
  test -f settings.json || fail '请先执行 config'
  dc up --no-build -d whale-girl
  dc stop relay
  sleep 6
  dc up --no-build -d --force-recreate relay
  ;;
 status)
  free -h
  dc ps -a
  ids=$(dc ps -q); if [[ -n "$ids" ]]; then docker stats --no-stream $ids; fi
  for id in $(dc ps -aq); do docker inspect --format '{{.Name}} OOMKilled={{.State.OOMKilled}} restarts={{.RestartCount}}' "$id"; done
  dc logs --tail 6 relay
  ;;
 stop) dc stop ;;
 pair) dc exec -T whale-girl whale-linux pairing ;;
 auto) for id in $(dc ps -q); do docker update --restart unless-stopped "$id"; done ;;
 *) fail '可用命令 check docker config build login pair start status auto stop' ;;
esac

