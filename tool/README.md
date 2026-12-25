# 民财云端轻量试用版

适配目标为 Alibaba Cloud Linux 3、x86_64、2 核、896 MiB 内存及 1 GiB swap。仅供测试。转发端和鲸鲸分别限制 80 MiB 和 448 MiB 物理内存，另允许部分交换空间。这是试验上限，不代表实际够用。Docker 构建过程不受这两个上限保护。宝塔仍在占用内存，建议先做系统快照，优先在另一台电脑构建镜像。

## 选运行方式

默认走 Fabric 26.4 服务端事件，简幻欢无需一直打开网页，玩家不装客户端模组。普通游戏聊天和指定微信群的普通单行文字全量转发，无需绑定或 #MC。先确认双方知情。云端和旧版不要同时转发。需要群内所有人接受消息会出现在游戏内，且可能写入游戏日志。昵称不能用于鉴权。

保留网页扩展的方式见最后一节，两种方式只开一个。微信均由鲸鲸 Linux Headless 承担。要用手机确认云端登录，可能影响已有电脑微信的登录状态。与原 Windows 版的数据不互通。

## 1 简幻欢游戏端

停服备份，移出旧 MincaiLink JAR。把 MincaiCloud-26.4.jar 放到服务端 mods。需要 Fabric Loader 0.20.1 或更高、Fabric API 和含 keytool 的 Java 25。其他游戏版本不要装。在简幻欢控制台依次输入，替换实际群名。

    mincailink group 民财の世界
    mincailink desktop shared
    mincailink

等控制台确认已开启共用端口。文件管理里找到 config/mincai-cloud/desktop.pair，稍后私下复制该行到 config 步骤。不要发送给别人。旧版配对文件不是本版密钥。每次游戏服重启都要重新输入前两条命令。临时停用用 mincailink desktop off。若共用端口被面板代理阻止，需另有获准使用的 TCP 端口并改为 mincailink desktop 端口号，云端也修改端口。

## 2 宝塔部署

使用宝塔文件管理，把外层完整压缩包上传并解压到 /opt/mincai，确保 /opt/mincai/lite.sh 存在。不要放网站目录。仅运行自己信任的脚本，安装 Docker 会写入软件仓库并启动系统服务。已用宝塔装好 Docker 引擎和 Compose v2 时跳过 docker 这行。终端逐行执行，任一步报错先停。

    cd /opt/mincai
    sudo bash lite.sh check
    sudo bash lite.sh docker
    sudo bash lite.sh config

config 默认游戏域名 play.simpfun.cn，端口 18736，请核对后按回车。填相同群名及完整配对行。输入配对行时终端不显示。配置在 settings.json，归 UID 1000 所有，勿将目录共享给不可信用户。

### 构建或导入

优先在有 Docker Desktop Linux 容器的 Windows 电脑解压本包，在 PowerShell 运行 ./BuildImage.ps1，将生成的 mincai-image.tar 上传至 /opt/mincai/。不会要求电脑常开。未提供镜像时下面的 build 会在云端下载源码并自行构建，需要访问 GitHub、Docker 镜像源、Ubuntu 软件源和微信官方下载站，可能因内存或网络失败。微信包校验失败时停止，不要跳过校验。

    sudo bash lite.sh build
    sudo bash lite.sh login
    sudo bash lite.sh status

若出现 OOMKilled=true、频繁重启或宝塔卡顿，执行 sudo bash lite.sh stop。不要开启自动重启。即使镜像构建成功，微信也可能因运行内存不足无法登录。使用 sudo bash lite.sh pair 重新生成临时配对信息。请勿截图分享。

## 3 登录和启用

管理端只绑定服务器回环地址。在自己电脑的 PowerShell 运行以下命令，把域名替换成自己的服务器地址，使用已有 SSH 登录方式，保持窗口打开。

    ssh -N -L 18788:127.0.0.1:8788 admin@你的服务器地址

浏览器打开 http://127.0.0.1:18788/ ，用上一步 pairingKey 配对。在「微信与登录」扫码确认。不要把 8788 直接开放公网。仅测试互通时关闭不需要的主动聊天、语音、图片、模型处理等，避免静音目标群导致插件收不到消息。脚本不会替你改鲸鲸的模型和隐私选项。

在鲸鲸「插件市场」打开「启用统一协议插件」。本版网页没有本地 ZIP 入口。以下脚本内置 1.0.1 插件，只适用于 d710f886 Docker 镜像。它在临时目录用源代码包版本 4.6.4 和 epoch 1 运行同版管理器。原版 Docker 管理器使用平台版本 0.1.0 和 epoch 0，可能仍显示插件无效，请用 sudo bash mincai-plugin.sh status 检查。请以当前部署的实际状态为准。

    cd /opt/mincai
    sudo bash mincai-plugin.sh install
    sudo bash mincai-plugin.sh enable

按提示填写与 lite.sh config 相同的群名。4 级插件有容器内完整用户权限，能访问文件、网络和全部聊天事件，可以定时运行、查询桥接状态及发送文字。只在确认信任并告知群成员后输入 YES。可通过 sudo bash mincai-plugin.sh disable 关闭插件。

    cd /opt/mincai
    sudo bash lite.sh start
    sudo bash lite.sh status

若没填群 ID，让另一位群成员发 #互通识别，过几秒再执行 status，在 relay 日志查看群 ID，核对后执行 sudo bash mincai-plugin.sh bind 并按提示输入完整群 ID。请勿分享原始日志。正常应提示双向接通。游戏里发 111，群里核对 [MC] <玩家名> 111。另一名群成员发 大家好，游戏里核对 [微信] 昵称：大家好。确认收发并观察资源情况后可以关闭 SSH 和本地电脑。掉线后需要手机重新确认时仍要手动处理。

## 4 维护和回滚

    sudo bash lite.sh status
    sudo bash lite.sh stop
    sudo bash lite.sh start

默认容器失败最多重启两次。稳定后可运行 sudo bash lite.sh auto 令当前运行的容器随 Docker 启动，重建后需重新启用。游戏端配置不会自动恢复。回滚时停转发、停服、恢复原 JAR。stop 保留微信数据卷。切勿把登录数据、配置目录、配对信息或临时消息发给别人。

游戏端通过 Web 代理时可能不支持 TLS 分流。出现「等待游戏端」检查控制台状态和配对。出现「等待鲸鲸插件」检查插件安装、群名、权限和 /exchange 目录。消息在 exchange 目录短暂明文排队，离线、拥堵和进程重启会丢消息。队列上限 10 条，每秒约一条。群文字上限 220 个 UTF-16 单元。过滤多行、控制字符、[MC] 回声和常见媒体标记。鲸鲸可能过滤自己发送的消息。已排队不代表已送达。

## 可选的 Linux 桌面网页模式

仅适用于另有 Linux 图形桌面、Node.js 和 Chromium 的同一机器，不建议 1GB 服务器常驻浏览器。无需 JAR 和 config。只启动 login，勿启动 relay。宿主的桌面用户 UID 需为 1000，可读写 exchange。用该用户执行 bash browser/install.sh，在 Chromium 开发者模式加载 browser/extension。打开简幻欢控制台，点击扩展图标，设置群名，依次选择日志区域和命令框。启用时需保持网页在线。此途径依赖普通 DOM 文字和接受模拟回车的输入框。卸载时删除用户 .config/chromium/NativeMessagingHosts 和 .config/google-chrome/NativeMessagingHosts 下本工具的 cn.mincai.consolelink.json 文件。

## 验证范围和依赖

JAR 已在本机以 JDK 25 和本地 Fabric 26.4 依赖编译。Test.ps1 在 PowerShell 7 和 Node 26 下使用本地模拟 TLS 服务器及模拟鲸鲸宿主测试。通过配对、主转发选择、普通聊天双向、错群和重复过滤。本次联调有用户确认的双向聊天结果，其他机器及重新部署仍需单独验收。未包含鲸鲸源码或镜像。构建使用上游 whalegirl12/whale_girl 提交 d710f886a4a9f8ca30a77742fb1adb15685ef284 的 Headless Dockerfile。请遵守上游许可和平台规则。
