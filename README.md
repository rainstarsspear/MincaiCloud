# MincaiCloud · MC 与微信群双向聊天

[![我和 AI 彻夜长谈，终于做出了 MC 微信聊天互通神器](media/cover.png)](media/tutorial.mp4)

**[45 秒竖屏宣传片 · 没登 MC，队友却在微信喊我救火！](media/promo.mp4)**　·　[封面](media/promo-cover.png)　·　[字幕](media/promo.zh-CN.srt)

像素动画剧情演示，聊天内容为虚构示例。

**[观看或下载教程视频](media/tutorial.mp4)　·　[中文字幕](media/tutorial.zh-CN.srt)　·　[部署手册](tool/README.md)　·　[服务端源码](tool/src)**

在群里问“今晚谁上线？”，游戏里可以回一句“我在！”。这套工具把指定微信群和 Fabric 服务端的普通文字聊天连起来。玩家无需安装客户端模组。仓库保留了本次联调使用的基础版本和后续独立补丁。

## 与鲸鲸（Whale Girl）的关系

MincaiCloud 是基于开源项目 [鲸鲸（Whale Girl）](https://github.com/whalegirl12/whale_girl) 开发的第三方 MC 互通工具，由本仓库独立维护。感谢鲸鲸作者和贡献者为微信接入提供基础支持。

- **鲸鲸**提供 Linux 无桌面运行环境、微信消息收发桥接和插件接口。
- **MincaiCloud** 通过[微信侧插件](tool/plugin/plugin.js)对接鲸鲸，再通过[中转服务](tool/relay.cjs)连接 [Fabric 服务端模组](tool/src/Host.java)，负责群绑定、双向转发、去重和回声过滤。

[部署脚本](tool/lite.sh)使用鲸鲸的[固定版本 d710f886](https://github.com/whalegirl12/whale_girl/tree/d710f886a4a9f8ca30a77742fb1adb15685ef284)。鲸鲸采用 [AGPL-3.0 许可](https://github.com/whalegirl12/whale_girl/blob/d710f886a4a9f8ca30a77742fb1adb15685ef284/LICENSE)。本仓库的导航优化和长文本适配是针对该版本的独立补丁，升级鲸鲸前请先核对兼容性。

## 视频章节

| 时间 | 内容 | 对应文件 |
| --- | --- | --- |
| 00:00 | 一条消息如何穿过游戏服、云端和微信 | [服务端入口](tool/src/Host.java) |
| 00:27 | 从玩家聊天事件到微信群发送队列 | [中转](tool/relay.cjs) · [队列](tool/queue.cjs) |
| 01:03 | 如何过滤错群、重复和回声 | [微信插件](tool/plugin/plugin.js) |
| 01:27 | 服务端准备、配对、云端登录与群绑定 | [部署手册](tool/README.md) |
| 02:39 | 已排队却没收到，如何排查 | [运行脚本](tool/lite.sh) |
| 03:05 | 长文本占位符与分段 | [长文本补丁](tool/long-text.py) |

## 工作原理

游戏服通过 Fabric 聊天事件取出发言人和正文。经配对的中转把消息写入共享目录，微信插件再把它交给桥接的发送队列。微信侧要回读匹配的新消息才能确认送达。群消息反向传递时，插件检查绑定群、消息编号和来源，游戏服用普通文本显示，避免把聊天解释为命令。

部署前请先让玩家与群成员知情。群消息可能写入游戏日志，临时队列包含明文。微信插件有较高的容器内权限。只在可信环境和有权管理的群中使用，不要公开管理端口、配对文件或登录数据。昵称不能用于验证身份。

## 使用顺序

1. 从 [tool](tool) 目录开始，先按[部署手册](tool/README.md)配置基础版。服务端模组为 [MincaiCloud-26.4.jar](tool/MincaiCloud-26.4.jar)。云端将 tool 目录的内容放在 /opt/mincai 下。
2. 用两条不同的新消息分别验证方向。先确认普通聊天可用，再按需要装增强功能。联调中用户确认收到了游戏转发到微信的消息。
3. [昵称更新](tool/nickname-update.sh)会更新队列和中转频率，重建 relay 并重启桥接。[长文本补丁](tool/long-text.py)以该昵称版本为前提。二者只适用于指定文件版本。先审查源码、备份并确认队列空闲，在维护窗口执行。不要反复运行旧版初装脚本。
4. [导航测速](tool/navigation-speed.sh)默认只测量选群检查。两轮检查从 6.84 秒降至 3.90 秒是一次本地环境测量，不能推算整条消息的送达时间。

### 长消息

在服务器 /opt/mincai 下用 Python 3 运行以下命令。先读脚本并检查现有部署，按需要选择一行。

~~~sh
sudo python3 -Bu long-text.py verify
sudo python3 -Bu long-text.py apply
sudo python3 -Bu long-text.py rollback
~~~

verify 查询控制状态与中转状态，不能证明长消息已送达。apply 与 rollback 会短暂中断互通。若出现历史未确认任务提示，默认回车保留原状。仅在核对送达情况、明确放弃后续核对时才确认作废。回滚补丁不会还原已作废的任务。若启动后恢复检查失败，先检查账号、数据库、心跳、当前窗口和队列，不要绕过检查或批量重发。

样本中 17 条占位符均能用 Zstd 解压，其中 12 条超过基础插件的 220 个 UTF-16 单元上限。增强版通过昵称元数据传递绑定群的压缩正文，超过上限时按字素边界拆成每段最多 210 个 UTF-16 单元，保留昵称与序号。支持的解压正文上限为 8192 个 UTF-16 单元。换行会转为空格，部分控制字符和媒体标记会被过滤。离线、重启或队列拥堵时仍可能丢消息。

本地用 992 个汉字验证了分成 5 段后再拼回与原文一致。现场确认了桥接恢复和中转就绪，尚需在实际游戏里核对一条新的长消息。不回放历史聊天。

### 源码与依赖

[Java 源码](tool/src) 和 [编译辅助程序](tool/Build.java) 使用 Java 25 和对应的 Fabric、游戏、Mixin 依赖。辅助程序接收类路径与 Java 源文件列表，输出 Base64 编码的类文件归档。打包模组时还要加入两个根目录的模组 JSON。仓库附有预编译 JAR，不包含游戏本体、依赖缓存、微信数据或第三方镜像。

[插件源码](tool/plugin) 与 [插件包](tool/mincai-cloud-plugin.zip) 已逐文件核对。[上游桥接](https://github.com/whalegirl12/whale_girl/tree/d710f886a4a9f8ca30a77742fb1adb15685ef284) 通过构建脚本按版本获取。请遵守各依赖的授权条款。本项目为独立实验，与游戏或微信官方无隶属关系。

视频采用原创像素场景、中文合成旁白、原创配乐及联调中的按钮局部截图。对话和终端画面为示意重绘。字幕文件可单独加载。
