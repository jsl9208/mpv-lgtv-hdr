# mpv-lgtv-hdr

面向 **Windows 11 + LG OLED 电视 + mpv（含 Harbor 独立 mpv 窗口 / 便携版 mpv）+ LGTV Companion** 的一键式 HDR 联动配置包。

## 解决什么痛点？

1. **平时游戏用 HGiG，看 HDR 电影自动切动态色调映射（DTM）**：播放真 HDR 片源时自动通知 LG 电视切换为 `DTM On`，退出 mpv / 停止播放 / 切回 SDR 时自动恢复 `HGiG`。
2. **基于真实解码流判断 HDR，不再依赖服务端元数据**：直接读取 mpv 解码后的 `video-params/gamma`（`pq` / `hlg`）和 `video-params/colormatrix`（`dolbyvision`），解决 Emby / `.strm` 缺元数据或连播下一集时漏开 HDR 的问题。
3. **原生适配 Windows 11 24H2+ 的 ACM / WCG（自动颜色管理）**：内置轻量 C# 工具 `win_hdr_ctl.cs`（调用 `DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO_2` / `SET_HDR_STATE`），只开关目标显示器的独立 HDR 状态，不破坏 WCG/ACM，也不会把开启 ACM 的 SDR 桌面误判为 HDR。
4. **修复 Harbor 独立 mpv 窗口不自动全屏**：通过 `%APPDATA%\mpv\mpv.conf` 接管独立窗口配置，启动即自动全屏，并完整保留 `gpu-next` + `d3d11` + HDR 色彩空间透传。
5. **全局快捷键一键开关 LG 隐藏 VRR / 帧率 / 色深信息浮窗**：内置无黑框开关程序 `lgtv_vrr_info.cs`，自动在开始菜单注册全局快捷键（默认 **`Ctrl + Alt + V`**），按一次打开、再按一次关闭，桌面/游戏/看片任何界面随时切换，不依赖 VBScript。
6. **重装系统秒恢复**：仓库仅保存纯文本源码与配置，安装脚本现场用 Windows 自带 `.NET csc.exe` 编译工具，零第三方依赖。

---

## 目录结构

```text
mpv-lgtv-hdr/
├── mpv/
│   ├── mpv.conf                     # mpv 主配置（gpu-next、d3d11、HDR 透传、自动全屏、缓存、字幕）
│   ├── scripts/
│   │   └── lgtv_hdr_auto.lua        # 核心联动脚本（真实 HDR 流检测 + Windows HDR + LGTVcli）
│   └── script-opts/
│       └── lgtv_hdr_auto.conf       # 用户可调参数（电视设备名、显示器关键词、握手延迟等）
├── tools/
│   ├── win_hdr_ctl.cs               # Windows 11 HDR 独立切换工具源码（安装时自动编译为 .exe）
│   └── lgtv_vrr_info.cs             # 无黑框呼出 LG VRR 信息浮窗启动器源码（安装时编译为 winexe）
├── install.ps1                      # 一键编译、部署与自检脚本
├── uninstall.ps1                    # 一键清理脚本
└── README.md
```

---

## 环境要求

* **操作系统**：Windows 11（推荐 24H2 及以上，兼容 Windows 10/11 旧版自动回退）
* **LG 电视控制**：已安装 [LGTV Companion](https://github.com/JPersson77/LGTVCompanion)（v6+，默认安装路径含 `LGTVcli.exe`）并完成电视配对
* **播放器**：**Harbor**（内置 `libmpv` 独立窗口模式）和/或任意 Windows 版 `mpv`

---

## 快速安装 / 重装系统恢复步骤

### 第 1 步：装好基础软件
1. 安装 **LGTV Companion**，添加并配对你的 LG 电视（记下设备 ID，默认为 `Device1`）。
2. 安装 **Harbor**（或你的独立版 / 便携版 `mpv`）。

### 第 2 步：克隆仓库并一键安装
打开 PowerShell 运行：

```powershell
git clone https://github.com/jsl9208/mpv-lgtv-hdr.git
cd mpv-lgtv-hdr
.\install.ps1
```

`install.ps1` 会自动完成：
* 用系统自带的 `csc.exe` 将 `tools\win_hdr_ctl.cs` 编译到 `%APPDATA%\mpv\tools\win_hdr_ctl.exe`（执行耗时仅 ~30ms，不弹黑框）；
* 将 `tools\lgtv_vrr_info.cs` 编译为无黑框开关程序 `%APPDATA%\mpv\tools\lgtv_vrr_info.exe`，并在开始菜单创建快捷方式（绑定全局快捷键 **`Ctrl + Alt + V`**，按一次打开、再按一次关闭 LG VRR/帧率/色深浮窗；自动读取 `lgtv_hdr_auto.conf` 中的 `lgtv_cli` 和 `tv_device`）；
* 部署 `mpv.conf`、`scripts\lgtv_hdr_auto.lua`、`script-opts\lgtv_hdr_auto.conf` 到 `%APPDATA%\mpv\`（已有旧文件会自动备份为 `.bak-时间戳`；已有 `lgtv_hdr_auto.conf` 默认保留不覆盖）；
* 自动输出一次只读自检（检测到的显示器 HDR 状态 + `LGTVcli.exe` 路径检查）。

#### 常用安装参数
```powershell
# 同时把联动脚本同步到便携版 mpv（如 embyToLocalPlayer 的 portable_config）
.\install.ps1 -ExtraMpvDirs "D:\etlp-mpv-py-embed-win64\mpv_embed\portable_config"

# 自定义呼出 LG VRR 信息浮窗的全局快捷键（例如改为 Ctrl+Alt+F7）
.\install.ps1 -VrrHotkey "Ctrl+Alt+F7"

# 不创建全局 VRR 快捷键
.\install.ps1 -SkipVrrHotkey

# 只更新脚本与工具，不覆盖你现有的 %APPDATA%\mpv\mpv.conf
.\install.ps1 -SkipMpvConf

# 强制用仓库默认配置覆盖已有的 script-opts\lgtv_hdr_auto.conf
.\install.ps1 -OverwriteScriptOpts
```

### 第 3 步：Harbor 必改的 2 个开关
打开 Harbor 的 **设置 → 播放**：
1. **关闭「自动开启系统 HDR」**：把 Windows HDR 的开关完全交给本脚本统一调度，避免 Harbor 与脚本同时抢开关，尤其防止退出时 Harbor 提前关掉 HDR 导致 `HGIG` 恢复命令被电视忽略。
2. **（推荐）将「视频输出」改为「mpv 原生窗口」**：这样即使 Emby 服务端元数据漏标 HDR，视频也会进入独立 mpv 窗口，由脚本按真实解码流精准判断（SDR 片源不会触发任何切换）。

---

## 联动工作流程

| 场景 | 自动执行动作 |
| :--- | :--- |
| **播放真 HDR 片源**（HDR10 / HDR10+ / HLG / 杜比视界） | 1. 启动自动全屏<br>2. 若 LG 电视未开 Windows HDR，则自动打开（若原本就开着则不改动初始标记）<br>3. 等待 HDMI HDR 握手（刚开 HDR 等 2.5s；原本已开等 0.6s）<br>4. 调用 `LGTVcli.exe -hdrDynamicTonemapping on Device1` 切换为动态色调映射 |
| **退出 mpv / 停止播放 / 切到 SDR** | 1. **先同步**调用 `LGTVcli.exe -hdrDynamicTonemapping HGIG Device1`（趁电视还在 HDR 信号时可靠写回 HGiG）<br>2. 仅当本次 Windows HDR 是由脚本打开的，才自动关回 SDR/WCG（原本桌面常开 HDR 则保持开启） |
| **连播多集 HDR 剧集** | 集与集之间的过渡空隙不会触发关闭/重开 HDR，全程无闪屏 |
| **播放 SDR 片源** | 完全不触发任何系统 HDR 开关或电视命令 |

---

## 自定义参数说明

安装后可以直接编辑 `%APPDATA%\mpv\script-opts\lgtv_hdr_auto.conf`（不会影响脚本更新）：

| 参数 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `lgtv_cli` | `C:\Program Files\LGTV Companion\LGTVcli.exe` | LGTV Companion 命令行程序路径 |
| `tv_device` | `Device1` | LGTV Companion 里的设备 ID 或自定义名称 |
| `monitor_match` | `LG TV` | 匹配 Windows 显示器名称的关键词（找不到时自动回退到第一个支持 HDR 的显示器） |
| `hdr_dtm_mode` | `on` | 播放 HDR 视频时切换的模式（`on` / `off` / `HGIG`） |
| `restore_dtm_mode` | `HGIG` | 退出/切回 SDR 时恢复的模式（`HGIG` / `off` / `on`） |
| `delay_after_win_hdr_on` | `2.5` | 脚本刚打开 Windows HDR 后等待电视握手的秒数 |
| `delay_when_already_hdr` | `0.6` | Windows HDR 原本就开启时的延迟秒数 |
| `manage_windows_hdr` | `yes` | 是否允许脚本自动开关 Windows HDR（若只想切电视不改系统 HDR，改为 `no`） |
| `show_osd` | `yes` | 切换成功后是否在左上角短暂显示 OSD 提示 |
| `win_hdr_ctl` | *(留空自动查找)* | 手动指定 `win_hdr_ctl.exe` 路径；留空会自动查 `~~/tools/` 和 `%APPDATA%\mpv\tools\` |

---

## 手动调试与排查命令

### 1. 查看显示器名称与当前 Windows HDR 状态
```powershell
& "$env:APPDATA\mpv\tools\win_hdr_ctl.exe" list
```
示例输出：
```text
[0] name="LG TV SSCR2" supported=True enabled=False (v2 flags=0xD7 mode=1)
```
> 其中 `mode=0` 表示 SDR、`mode=1` 表示 WCG（开启了 Windows 11 ACM）、`mode=2` 表示 HDR。

### 2. 手动测试 LG 电视动态映射切换（需电视当前处于 HDR 信号下）
```powershell
# 查询当前画质模式与动态映射状态
& "C:\Program Files\LGTV Companion\LGTVcli.exe" -get_system_settings picture '[\"hdrDynamicToneMapping\",\"pictureMode\"]' Device1

# 切换为动态映射
& "C:\Program Files\LGTV Companion\LGTVcli.exe" -hdrDynamicTonemapping on Device1

# 恢复为 HGiG
& "C:\Program Files\LGTV Companion\LGTVcli.exe" -hdrDynamicTonemapping HGIG Device1
```

### 3. 常见问题
* **电视没切动态映射？**
  * LG webOS 只有在电视已经进入 **HDR 信号** 时才接受 `hdrDynamicToneMapping` 修改。如果你的电视从 SDR 切到 HDR 耗时较长，可以把 `delay_after_win_hdr_on` 从 `2.5` 调大到 `3.5`。
  * 确认 LGTV Companion 的系统服务 `LGTVsvc` 正在运行，且上面的手动查询命令能正常返回 JSON。
* **为什么仓库里不包含 LGTV Companion 的配置文件？**
  * `C:\ProgramData\LGTV Companion\config.json` 中包含电视配对密钥 `SessionKey` 与局域网 IP/MAC，**切勿提交到公开 Git 仓库**。重装系统后在 LGTV Companion 里重新点击一次配对即可。

---

## 卸载

```powershell
.\uninstall.ps1

# 如需连同 %APPDATA%\mpv\mpv.conf 及便携版 mpv 里的脚本一起删除：
.\uninstall.ps1 -RemoveMpvConf -ExtraMpvDirs "D:\etlp-mpv-py-embed-win64\mpv_embed\portable_config"
```

## License

MIT
