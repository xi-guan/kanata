# kanata 升级记录 (2026-11)

## 状态 (2026-11-28)

已部署，改键验证正常。

- kanata:1.11.0 → 1.13.0-prerelease-2 ✓
- driverkit:0.3.1 → 0.4.0 ✓,编译进 kanata,不单独安装
- Karabiner 驱动安装包:6.8.0 → 8.0.0 ✓。`systemextensionsctl` 里驱动扩展仍显示 1.8.0,这是正常的：v8.0.0 安装包带的扩展本身就是 1.8.0
- kanata plist:`spawn type = interactive (4)` ✓
- 补了辅助功能权限 ✓

⚠ 新旧版本不能混用：新 kanata 连不上旧驱动，旧 kanata 也连不上新驱动。回滚时要一起退。

## 收益

对现在的配置(Gaming Keyboard 上互换 rctl/ralt、lmet/lalt),收益是更稳定。按键表现和平时速度都不变。

- CPU 忙时打出的重复字母应该会减少。原因是 kanata 可能卡住 100 到 275 毫秒，没及时把"松开按键"发出去，macOS 就当这个键还按着，开始自动重复。你的设置 `InitialKeyRepeat=12`(按住 180 毫秒开始重复)、`KeyRepeat=1`(之后每 15 毫秒一次),所以特别容易触发。这次修复有两处:
  - plist 加了 `ProcessType` = `Interactive`。不写这一项时 launchd 会限制 CPU(见 `man launchd.plist`)。
  - `97ec29c` 把两个关键线程的 QoS 设成 `USER_INTERACTIVE`。
- 启动或重启时打字，不会再崩溃或卡键(`0a5bc3e`)。
- 睡眠唤醒时虚拟键盘会短暂断开，不会再因此崩溃(`0533c0e`)。
- caps lock 灯会跟着亮灭(`c4e07fb`、`541e07e`)。
- 缺权限、没用 root 运行、没装驱动时，会提示去系统设置的哪一项(`8806be8`、`1c496c0`、`b45bfe8`)。
- 驱动升到 v8 后能继续升级之后的 kanata,和 Karabiner-Elements 16.1 也兼容。

上面的毫秒数来自上游的提交说明，没在本机实测。可以在 CPU 很忙时(比如编译大项目)打一段字，看还会不会重复。

## 部署步骤 (需要 sudo,在自己的终端里、kanata 仓库根目录下运行;driverkit 仓库放在旁边的 `../driverkit`)

```
# 1. 停掉 kanata,Gaming Keyboard 恢复原来的按键
sudo launchctl bootout system /Library/LaunchDaemons/com.kanata.daemon.plist

# 2. 安装新驱动
open ../driverkit/c_src/Karabiner-DriverKit-VirtualHIDDevice/dist/Karabiner-DriverKit-VirtualHIDDevice-8.0.0.pkg

# 3. 启用驱动。弹窗时去系统设置 → 通用 → 登录项与扩展 → 驱动程序扩展，批准它
/Applications/.Karabiner-VirtualHIDDevice-Manager.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager activate

# 4. 重启驱动的后台服务
sudo launchctl kickstart -k system/org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon

# 5. 应显示 version: 8.0.0,而且只剩新驱动且状态是 [activated enabled];旧的还在就重启电脑
pkgutil --pkg-info org.pqrs.Karabiner-DriverKit-VirtualHIDDevice
systemextensionsctl list

# 6. 部署 kanata。plist 改动应该只多 ProcessType 两行，确认后输入 y
./bin/release.sh

# 7. 如果日志提示缺辅助功能权限：把 /Library/Application Support/kanata/kanata
#    加到 隐私与安全性 → 辅助功能，再运行下面的 kickstart 重启服务
cat /Library/Logs/kanata/kanata.err.log
sudo launchctl kickstart -k system/com.kanata.daemon

# 8. spawn type 应该不再是 daemon (3),版本应该是 1.13.0-prerelease-2;再试打几个字
launchctl print system/com.kanata.daemon | grep -i "spawn type"
"/Library/Application Support/kanata/kanata" --version
```

不用重新设置开机启动：plist 还装在原来的位置,`RunAtLoad` 没变。签名用的还是同一个证书 `kanata-signing`,输入监控权限不会掉。

## 注意事项

- ⚠ 新版 kanata 没有辅助功能权限就不启动(`1c496c0`,`ops.md` 原来只授权了输入监控)。已确认 root 运行的服务也会被拦，而且它不会自己出现在辅助功能列表里，要点 + 手动添加 `/Library/Application Support/kanata/kanata`。旧版没有这个权限也能抓键盘，这只是新版的启动检查。kanata 用到这个权限的只有这项检查和鼠标事件监听(配置里没用鼠标功能就不装),不读取其他 App 的界面。
- TCP 默认不再推送按键事件(要开启得写 `danger-tcp-allow-keylogging yes`)。现在没用 TCP,不受影响。
- 锁屏时自动释放键盘(`2a8d2d5`)在 root LaunchDaemon 下不生效。
- 上游有 6 个提交会改变行为(action 排队、switch、oneshot、虚拟键、chordsv2),都碰不到现在的配置。

## 改动

### driverkit (`../driverkit`)

- 加了 `upstream` remote(`psych3r/driverkit`),用 `gh repo sync` 把 GitHub 上的 `xi-guan/driverkit` 同步到 0.4.0。
- 本地提交 rebase 到 0.4.0:
  - `f9df6c8`(原 `c231a53`):grab/regrab 等抓取结果出来再返回，最多等 5 秒，失败时清理资源。上游没修。
  - `32e8121`(原 `1f47517`):`virtual_hid_keyboard_ready` 只在状态变化时打日志。对应上游 issue #14,还没关。
- 去掉 `83caaf3`(`set_led_state`):kanata 没用它。上游 kanata 用 `IOHIDSetModifierLockState` 解决了 caps lock 灯。
- 冲突处理:`grab()`/`regrab_input()` 判断"没有注册设备"时，同时检查 hash 和上游新加的 VID:PID;`driverkit.hpp` 里双方新加的原子变量都保留。
- 子模块 `Karabiner-DriverKit-VirtualHIDDevice`:v6.2.0+3 → v8.0.0,已核对和官方 tag 一致。
- 带时间戳的日志改动(`[INFO]`/`[ERROR]`)放回后单独提交了(`122804f`)。上游新加代码里的 `std::cout` 没改。
- 新增 `justfile`:`just pull` 依次 fetch upstream、rebase 到 `upstream/main`、更新子模块(不用 `gh repo sync`:fork 的 main 有自己的提交后，它会失败或在 GitHub 上生成合并提交);`just setup` 依次初始化子模块、`cargo build`。
- 打开了 `rerere.enabled`(git 记住解冲突的方式，下次自动用)。`cargo build` 通过。

### kanata (本仓库)

- 加了 `upstream` remote(`jtroo/kanata`),fast-forward 到 `f0e6680`,共 145 个提交，没有产生合并提交。
- 本地 driverkit 的 path 从 `Cargo.toml` 挪到 `.cargo/config.toml` 的 `[patch.crates-io]`,并在 `.git/info/exclude` 里忽略 `.cargo/`。现在 `Cargo.toml` 和上游一致。`Cargo.lock` 里 karabiner-driverkit 少了 `source`、`checksum` 两行(用本地代码编译时 cargo 自动删的),已提交成 fork 自己的提交，工作区保持干净。
- `src/kanata/macos.rs` 保留原来的本地改动，并提交成 fork 自己的提交：启动时一直等到虚拟键盘就绪(`wait_until_ready(None)`)。
- `cargo build --release` 通过:0 个 error;6 个 warning 都是上游没用到的依赖。

### 配置

- `~/.config/kanata/com.kanata.daemon.plist` 加了 `ProcessType` = `Interactive`,`plutil -lint` 通过。
- 日志从 `/tmp/kanata.*.log` 挪到只有 root 能写的 `/Library/Logs/kanata/`,避免别的程序在 `/tmp` 放同名符号链接，诱导 root 写系统文件。

### 安全检查

- kanata 的 145 个提交：没发现可疑内容。`myfile`(8 字节二进制，来自 `45be1c2`)像是误提交，没有地方执行它。
- driverkit 的 5 个提交:`Cargo.toml` 只改版本号和打包排除目录;`build.rs` 只改 C++ 标准(20 → 23);子模块指向官方 v8.0.0;新增代码行里没有 sudo、curl、eval、base64 或新网址。子模块内部 v6.2 到 v8.0 的代码没逐行看。
- 驱动安装包由 Developer ID `G43BCU2T37` 签名，已通过 Apple 公证，和现在装的驱动是同一个开发者。

## 回滚

三样要一起退：装回 6.8.0 驱动，把 kanata 退到 `2dc1ee0`,把 driverkit 退到 `backup/pre-v0.4.0`,然后跑 `release.sh`。

- 旧驱动包：和新包在同一个目录，文件名 `Karabiner-DriverKit-VirtualHIDDevice-6.8.0.pkg`
- driverkit:升级前的 3 个提交在分支 `backup/pre-v0.4.0`,日志改动原件在 stash `driverkit: timestamped logging`
- kanata:升级前的本地改动在 stash `pre-upstream-sync: driverkit path + wait_until_ready(None)`

## 以后同步上游

- driverkit:`just pull`,或者用 `/justpull`(先做安全检查，再解冲突、编译)。
- kanata:`/check-upstream` 拿到审查点 S → `git rebase S` → `cargo build --release`。只有上游改了 `Cargo.lock` 里 karabiner-driverkit 那一段才会冲突：先取上游版本 `git checkout --ours Cargo.lock`(rebase 时 ours 指上游),跑 `cargo build` 让它重新删掉这 2 行，再 `git add Cargo.lock` → `git rebase --continue`。上游升级了 driverkit 版本的话，先把 `../driverkit` 同步到同一版本，不然本地 path 不生效。
- rebase 会改写本地提交，所以 main 推到 GitHub 后，每次同步完都要用 `git push --force-with-lease` 推送。

## 待办

- [x] 部署(2026-11-28 完成，补了辅助功能权限)
- [ ] 在 CPU 很忙时打字，确认重复字母是否减少
- [ ] 确认新版没问题后，决定要不要删掉两个 stash 和 `backup/pre-v0.4.0`
- [x] driverkit 和 kanata 的本地提交已推到 `xi-guan/driverkit`、`xi-guan/kanata` 的 main
- [ ] 考虑把 `f9df6c8`、`32e8121` 提 PR 给上游，合并后就不用自己维护
- [x] `bin/`、`ops.md` 和本文档已提交到 kanata fork
- [ ] `ops.md`:plist 样例补上 `ProcessType`,驱动下载说明改成 v8,权限步骤补上辅助功能
