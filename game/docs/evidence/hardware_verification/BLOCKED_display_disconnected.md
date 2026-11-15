# 实机验证阻塞：Win11 端物理显示器已断开

2026-11-15 22:43 确认。

---

## 结论

**这台 Win11 机器在接上物理显示器之前，无法进行任何需要看画面的实机验证。**

原因不是游戏、不是代码、不是验证脚本，而是**显示器被物理拔掉了**。

---

## 决定性证据

### 显示器断开时刻

`Kernel-PnP` 事件 1010（设备 surprise removed）：

```
2026/11/15 09:15:23  DISPLAY\DELD0E6\...  removed   (戴尔 S2719DGF)
2026/11/15 09:32:44  DISPLAY\DELD0E6\...  removed
2026/11/15 09:35:19  DISPLAY\DELD0E6\...  removed
2026/11/15 09:35:43  DISPLAY\DELD0E6\...  removed

2026/11/15 21:08:08  DISPLAY\HEC1143\5&38f57ed&0&UID4353  removed   ★
2026/11/15 21:58:56  DISPLAY\HEC1143\5&38f57ed&0&UID4353  removed   ★
```

`HEC1143` = **HKC 27G7S-PRO**，`surprise removed as it is reported as missing on the bus`
—— 即**线被拔了**。

### 时间线对齐

| 时间 | 事件 |
|---|---|
| 00:10:24 | 系统启动，已运行 22.5 小时 |
| 09:15–09:35 | 戴尔 S2719DGF 连接抖动（期间仍正常出图）|
| **10:14–11:20** | **实机验证成功**：标题→读档→战斗→结算，20 张正常截图 |
| 13:26 / 14:02 | 最后两张正常截图 |
| **21:08:08** | **HKC 显示器被拔除** |
| 21:58:56 | 同一显示器再次报告 missing |
| 22:01 起 | 后续所有操作全部白屏 |

**白屏早于本轮所有操作**，不是操作造成的。

### 当前显示状态

```
EnumDisplayDevices →
  [0] \\.\DISPLAY1 | NVIDIA RTX 3060 Ti | active=True primary=True
      monitor[N] → (no monitor attached to this output)

pnputil /enum-devices /class Monitor →
  16 个显示器设备，状态全部 Disconnected
```

`QueryDisplayConfig` 返回 **active paths = 1**，且那条 path 的 target
`DisplayConfigGetDeviceInfo rc=87`（ERROR_INVALID_PARAMETER），
连 target 名字都取不到。

### 为什么白屏

游戏是 Delphi VCL + GDI 直绘。窗口在这种「显卡输出口没有真实显示器」的
环境下不绘制。但**游戏逻辑完全正常**：

```
逻辑时钟 0x4E7CD0 : 持续递增（约 62ms 一跳）
CPU              : 4 秒只涨 0.016s（近乎空转）
Threads          : 28，全部 Wait（无忙等）
点击响应          : scene 0→1，标题「新的旅程」确实被点进去了
```

这与「前后台切换白屏」是同一类问题的不同表现。

---

## 尝试过且失败的方案

| 方案 | 结果 |
|---|---|
| A. 挪到 GameViewer 虚拟显示器 | `EnumDisplayMonitors` 只有 1 个 monitor，那个 3840x2160 只是 WMI 层影子设备 |
| B. `DisplaySwitch /extend` | active paths = 1，没有第二个输出可扩展 |
| C. 远程控制软件提供画面 | 只有网易服务器心跳，**无客户端连入** |
| D. 真实硬件鼠标点击激活 | 窗口已前台，仍白屏 |

---

## 环境事实（备查）

- 会话：**Console**（物理控制台），`SM_REMOTESESSION=0`，非 RDP
- 显卡：NVIDIA RTX 3060 Ti，驱动 `32.0.16.1692`，DriverDate 2026/9/4（未变过）
- 网卡 IP：192.168.101.9
- 游戏：`C:\Users\92428\Desktop\sanguo\真三国群侠传`
- 客户区原点（显示器在时）：**(1626, 410)**，框架偏移 **(+8, +51)**
- 该偏移是**相对窗口的固定值**，与窗口在屏幕上的位置无关

---

## 游戏目录完整性（已核对）

| 文件 | MD5(前8) | 状态 |
|---|---|---|
| `TKS.TMP0` | `5AF37558` | 运行时会自改，已还原 |
| `TKS_TMP0.bak` | `5AF37558` | **一致** ✅ |
| `SanxiaHelper.ini` | `EAD37B81` | 已还原 |
| `ddraw.dll` | `FA48C3C4` | 补丁本体，未动 |
| `ddraw.dll.bak_orig` | `FA48C3C4` | **一致** ✅ |
| `TKS.exe` | `C88AC938` | 2002-11-28 原始，未动 |

其余 86 个资源文件全部是 2001–2018 年原始时间戳，未被修改。

---

## 解除阻塞需要的操作

**接上一台物理显示器**（HDMI/DP 线插回 HKC 27G7S-PRO 或任意一台）。

接上后需要重新确认：
1. `EnumDisplayDevices` 能查到 attached monitor
2. `MoveWindow(hwnd, 1618, 359, 656, 539)` + `ClientToScreen` 重算客户区原点
3. 截图能出画面（不再是纯白）

**在此之前，24 条待核实机项无法推进。**

---

## 已准备好的任务单

四批任务单已写入本目录，接上显示器后可直接执行：

| 文件 | 覆盖项 |
|---|---|
| `batch1_a12_a05_a11c_a11d.md` | A12 伤害倍率、A05 术法反弹、A11c 状态持续、A11d 十八啦 |
| `batch2_a06_a07_a08_a09.md` | A06 连击、A07 龙奔、A08 神并天地、A09a-c 障碍与移动值 |
| `batch3_a11_a13_a17_a18.md` | A11a-e 情报面板与反应组、A13 存档往返、A17 时序、A18 泼风刀 |
| `batch4_a19_a20_a23_a24_a25_a27_b04.md` | A19/A20 目标列表、A23/A24 增援、A25 逆势、A27 召唤、B04 飞虹 |

每批都写了：已知的反编译结论、具体操作步骤、判据、报告格式。
