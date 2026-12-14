# R3G 轻量 DNS 去广告

目标为小米 R3G 初代、OpenWrt 25.12、单实例 dnsmasq。先让这套过滤单独工作，再接入 Mihomo。无需上传路由器数据。模板不包含任何凭据、订阅或个人网络配置。

## 1. 工作方式

客户端 → 路由器 dnsmasq（53）→ 现有上游或 Mihomo DNS（建议仅监听 127.0.0.1:1053）→ 外部解析服务。

命中完整域名时，dnsmasq 从额外 hosts 文件回答 A 为 0.0.0.0、AAAA 为 ::。只影响使用这个解析器的客户端。子域、第三方 DoH、写死的 IP、同域视频广告、其他类型的 DNS 查询不能保证被过滤。Zen 上仍可搭配 uBlock Origin。

GitHub 每周三北京时间 03:23 构建，也支持手动触发。初始方案只用 AdAway，覆盖移动广告和部分分析服务，避免混用多种过滤语法。GitHub Actions 拉取并校验源格式，清理、排序、去重，合并 deny.txt，再应用优先级更高的 allow.txt。内建保护 GitHub 更新域名、探测域名及部分本地域。输入只接受 ASCII 域名，国际化域名先转 Punycode。空行和 # 注释可用。

- deny.txt 写 ads.example.net 仅精确拦截这个名字。
- allow.txt 写 example.net 会放行该域及其所有子域。实际宜只放行必要的具体主机名。
- 上游或自定义格式不合法、结果少于 1000 或超过 20000 个域名、文件超过 2 MB 时不发布。调整门槛要同时改 build.py 和 update.sh。
- 每次生成独立 Release，包含 ads.hosts、ads.sha256、NOTICE.txt。名单按 AdAway 原许可署名发布。校验和用于发现传输错误，无法抵御发布账号失陷。路由器只读取双列数据，绝不执行远端脚本。保护好仓库写权限。

## 2. 获取规则

[最新发布](https://github.com/qafsdwa/r3g-dns/releases/latest) · [构建记录](https://github.com/qafsdwa/r3g-dns/actions)

直接使用本仓库无需建仓。自建请 fork，启用 Actions，并替换下方下载地址的用户名。公开仓库内不要提交隐私域名或密钥。定时任务可能延迟，长期不活跃时检查是否仍在运行。

## 3. 到货后准备

仅适用于已成功刷入 OpenWrt 的路由器。先备份系统，并确认当前 dnsmasq 正常监听本地 53，单实例、没有其他插件重定向到别的 DNS。若已有去广告插件，先停用重复过滤。把 update.sh 用 LuCI 以外的文件传输方式放到路由器 /tmp/update.sh。例如电脑上执行以下命令，替换登录地址。

```sh
scp -O update.sh root@192.168.1.1:/tmp/update.sh
```

下面在路由器 SSH 中运行。先确认系统时间、可用空间和上游解析。建议 /overlay 剩余 10 MB 以上，能容纳当前、备份、临时文件和系统余量。

```sh
date
df -h /overlay /tmp
free
uci show dhcp | grep '=dnsmasq'
uci -q get dhcp.@dnsmasq[0].addnhosts
nslookup example.org 127.0.0.1
apk update && apk add curl ca-bundle
for x in curl sha256sum awk nslookup cmp; do command -v "$x" || echo "缺少 $x"; done
```

确认命令齐全再继续。只在首次安装执行下面一组，使用 fork 时改为自己的 GitHub 用户名。若已有同名目录或备份，先检查，不要覆盖已有配置。不要使用禁用证书验证的选项。

```sh
mkdir -p /etc/r3g-dns
cp /etc/config/dhcp /etc/r3g-dns/dhcp.before
cp /tmp/update.sh /etc/r3g-dns/update.sh
chmod 700 /etc/r3g-dns/update.sh
echo 'https://github.com/qafsdwa/r3g-dns/releases/latest/download' >/etc/r3g-dns/url
touch /etc/r3g-dns/active
uci add_list dhcp.@dnsmasq[0].addnhosts='/etc/r3g-dns/active'
uci commit dhcp
/etc/init.d/dnsmasq restart
/etc/r3g-dns/update.sh
```

脚本先在 /tmp 下载，检查 SHA-256、格式、体积、数量。相对上一版增减超过 40% 时暂停，先检查源变更。内容相同不会写闪存或重启。变化时在同一目录原子替换，保留一版，再重启 dnsmasq，可能有数秒解析中断。若本地正向查询或首条拦截探测失败，会恢复旧文件并再次重启。探测是基础检查，无法识别所有误伤。更新中断留下锁目录时，确认无更新进程后再清理 /tmp/r3g-dns.lock 或重启。升级固件前额外备份 /etc/r3g-dns 和 crontab。

## 4. 验收与维护

```sh
head -n 2 /etc/r3g-dns/active
wc -l /etc/r3g-dns/active
nslookup example.org 127.0.0.1
nslookup "$(head -n 1 /etc/r3g-dns/active | cut -d' ' -f2)" 127.0.0.1
grep MemAvailable /proc/meminfo
logread | grep dnsmasq | tail
```

行数除以二即域名数。再从 Arch 客户端用 dig @192.168.1.1 域名 A 和 AAAA 检查两种地址。另测 B 站播放和登录、校园认证页、GitHub、手机常用应用。在路由器重启后再次检查。记录安装前后及 Mihomo 启动后的可用内存，观察高负载时是否出现 OOM。确认路由器端和客户端都生效再安排自动更新。

若启用 Mihomo，保留 dnsmasq 为所有客户端的第一跳。避免插件将 53 直接截到 Mihomo，也不要让 Mihomo 的上游或引导解析指回 dnsmasq。若使用 fake-ip，需确认兼容当前 DNS 缓存、重绑定保护和透明接管方式。未核实前保持原 DNS 上游。个人网络和校园网如需独立解析策略，应先分开设计上游，不要贸然共用一个固定出口。

路由器时区设为北京时间时，在 LuCI → 系统 → 计划任务追加下行。周三 05:17 拉取，周四同一时间补试。若时区为 UTC，改为 17 21 * * 2,3。确认 cron 已运行。GitHub 不可达时保留旧版，可用电脑下载同一 Release 的两个文件核对后再排查网络。

```cron
17 5 * * 3,4 /etc/r3g-dns/update.sh 2>&1 | logger -t r3g-dns
```

误拦截时先暂停上述计划任务。检查 logread -e r3g-dns，必要时回退。修复 allow.txt 并提交到 main，等构建成功再手动更新，清客户端缓存后验证。rollback 交换当前和上一版，再执行会换回来。disable 清空过滤文件，下次更新会重新启用。

```sh
/etc/r3g-dns/update.sh rollback
# 或
/etc/r3g-dns/update.sh disable
```

若 DNS 完全故障，直接移除这一项，绕开探测和下载。先删除 cron 行，然后执行以下命令，不会覆盖其他 DHCP 配置。

```sh
uci del_list dhcp.@dnsmasq[0].addnhosts='/etc/r3g-dns/active'
uci commit dhcp
/etc/init.d/dnsmasq restart
nslookup example.org 127.0.0.1
```

## 5. 测试边界与来源

本地单测覆盖格式、归一化、名单冲突、关键域保护与双栈输出。smoke.sh 使用临时目录与模拟 curl、nslookup、服务重启，覆盖成功、重复、损坏、突变、探测失败、回退与停用。实机性能待验证，构建结果见 Actions。仓库内不附带过期规则快照。

- [AdAway 源文件和署名](https://adaway.org/hosts.txt) · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)
- [GitHub Releases 下载](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)
- [OpenWrt DNS 与 DHCP](https://openwrt.org/docs/guide-user/base-system/dhcp)
- [dnsmasq 手册](https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html)
