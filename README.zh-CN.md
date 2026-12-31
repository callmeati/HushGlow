<p align="center">
  <img src="./Assets/readme/hero-zh.png" width="100%" alt="HushGlow — 原生 macOS 菜单栏工具，自动或一键开关 HomePod（第二代）顶部声音光晕">
</p>

<p align="center">
  <a href="./README.md">English</a> · <strong>简体中文</strong>
</p>

**HushGlow** 是一款仅 **~256 KB** 的纯 Swift / AppKit 原生 macOS 菜单栏工具，为 **HomePod（第二代）** 顶部 **「声音光晕（Sound Glow）」** 补齐缺失的自动化与一键接管能力——无缝联动 macOS 浅色/深色外观、睡眠专注模式、跨夜定时与家庭 Wi-Fi 围栏。

## 产品亮点画廊

<p align="center">
  <img src="./Assets/readme/gallery/mac-01-zh.webp" width="100%" alt="HushGlow macOS 实景展示 — 白昼流光溢彩，入夜静谧无光：跟随 Mac 浅色与深色外观自动切换 HomePod 声音光晕">
</p>

<table>
  <tr>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-02-zh.webp" width="100%" alt="零打扰礼貌自动化 — 全屏观影与打字时自动延后不抢焦点">
    </td>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-03-zh.webp" width="100%" alt="全天候与跨夜定时 — 设定一次作息时段，早晚自动准点切换">
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-04-zh.webp" width="100%" alt="一键接管与智能保持 — 随时手动开关，自动保持至下次规则变化">
    </td>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-05-zh.webp" width="100%" alt="睡眠专注与家庭围栏 — 入睡即刻熄灯，离开家庭 Wi-Fi 自动停用">
    </td>
  </tr>
</table>

---

## 原生 AppKit 交互与界面实拍

<p align="center">
  <img src="./Assets/readme/showcase-zh.png" width="100%" alt="HushGlow 100% 真实 AppKit 原生界面实拍：双层非激活 19pt 毛玻璃级联菜单、蓝/绿三态智能胶囊开关、自定义跨夜定时编辑器、多房间设备选择、睡眠专注覆盖与家庭 Wi-Fi 围栏">
</p>

---

## 为什么需要 HushGlow？

HomePod（第二代）顶部的全尺寸 **声音光晕** 触控屏在白天流光溢彩；但到了深夜卧室播放助眠白噪音、雨声或轻音乐时，顶部的背光会像手电筒一样把整片天花板照亮。

然而苹果官方为这项开关提供了 **0 个 HomeKit 接口、0 个快捷指令动作、0 项定时计划、0 项专注模式过滤条件**——每天早晚都必须在 macOS「家庭」App 中手动深层点击 **6 步**（`打开家庭` → `找到房间` → `右键卡片` → `更多控制` → `滚到设置底部` → `切换声音光晕`）。

<p align="center">
  <img src="./Assets/readme/workflow-zh.svg" width="100%" alt="体验对比：每天早晚在家庭 App 深处手动点击 6 次，对比 HushGlow 零点击全自动无感切换与菜单栏一键接管">
</p>

---

## 快速开始

**运行环境：** macOS 14.0 (Sonoma) 及以上，且已在系统「家庭」App 中配对 HomePod（第二代）。

### 1. 一键编译（零依赖，无需 Xcode 工程）

全仓库无任何第三方依赖，直接使用系统自带 `swiftc` 一键编译并签名打包：

```bash
./build.sh
open ./HushGlow.app
```

*(可选)* 自定义输出路径或代码签名身份：

```bash
APP_PATH=/Applications/HushGlow.app SIGN_ID="-" ./build.sh
```

### 2. 首次启动

1. 点击菜单栏右上角的 HomePod 剪影图标，按提示授予 **辅助功能（Accessibility）** 权限（仅用于读写「家庭」App 内的声音光晕开关）。
2. 默认启用 **跟随 Mac 外观**（浅色自动开启光晕，深色自动静默熄灯），也可切换为 **自定义定时**（支持 `22:00 – 次日 07:00` 等跨夜时段）。
3. 随时点击菜单顶部的 **Sound Glow** 胶囊开关即可一键手动接管——胶囊会变为 **绿色** 并智能保持你的选择直到下一次规则切换，也可一键点击 **「恢复自动控制」**。

---

## 核心特性与原生细节

- **3 种灵活模式 + 睡眠专注最高优先级**
  - **跟随 Mac 外观**：白天浅色模式流光常伴，入夜切换深色模式即自动熄灭。
  - **自定义定时**：精确到分钟的每日/跨夜时间窗（固定时区偏移计算，不受夏令时跳变干扰）。
  - **睡眠专注优先覆盖**：在「高级设置」开启 *睡眠专注期间自动关闭* 后，入睡开启睡眠专注即刻强制熄灯，晨起解除专注后自动按原规则恢复。
  - **三态/四态智能胶囊开关**：原生自绘 **蓝色**（自动开启）、**绿色**（手动保持开启）、**灰色**（已确认关闭）与 **`?` 只读探测态**（未知状态下首次点击仅安全读取真实状态，绝不盲目翻转音箱灯光）。
- **礼貌克制的人本防打扰机制**
  - **等待电脑空闲（`4.0 秒`）**：实时聚合 14 类键盘敲击、鼠标移动、滚轮与拖拽 `CGEvent` 空闲时长，绝不在你打字或拖拽时打断操作。
  - **全屏时不打扰**：自动检测前台窗口 `AXFullScreen` 状态，观影、游戏或全屏演示期间自动延后，退出全屏后再按最新规则同步。
  - **双层非激活 `19pt` 毛玻璃级联面板**：基于 `.nonactivatingPanel` 与 `.menu` 原生材质打造，支持悬停展开子菜单与键盘方向键 / `Esc` 导航，呼出菜单全程不抢占当前活跃应用焦点。
- **多房间 HomePod 识别与本地家庭 Wi-Fi 围栏**
  - **房间级精准消歧**：自动识别并区分 `卧室 · HomePod` 与 `书房 · HomePod`，点击前双重校验卡片键值与详情页归属，绝不误触播放/暂停。
  - **本地家庭 Wi-Fi 围栏**：离开已保存的家庭 SSID（如在办公室或咖啡馆）自动暂停后台同步，避免在外误唤醒「家庭」App。
  - **无感常驻体验**：支持原生 `SMAppService` **开机自动启动** 与 **隐藏菜单栏图标**（隐藏后随时通过 Spotlight 或访达重新打开应用即可唤醒图标，且自动防多开）。

---

## 零轮询事件驱动架构

HushGlow 常驻菜单栏时 **空闲 CPU 占用为 0%，全链路 0 轮询定时器**，完全由 macOS 内核与系统级通知事件驱动：

<p align="center">
  <img src="./Assets/readme/architecture-zh.svg" width="100%" alt="HushGlow 零轮询事件驱动架构图：4 类系统事件源驱动 TriggerEngine 规则与防打扰门控、串行 HomePodController Catalyst 辅助功能引擎与双层非激活 NSPanel 菜单">
</p>

- **四大零轮询系统事件源**：通过 `kqueue`（`DispatchSourceFileSystemObject` 监听 `~/Library/DoNotDisturb/DB`）毫秒级感知睡眠专注变化；使用单次精确指向下一时间边界的 `DispatchSourceTimer` 驱动定时；监听 `DistributedNotificationCenter` 外观与锁屏通知；结合 `CWWiFiClient` + `NWPathMonitor` 感知 Wi-Fi 切换。
- **亚秒级后台 Catalyst 辅助功能编排**：`HomePodController` 采用串行队列与 `revision` 抢占取消机制——先以隐藏态（`activates = false`）后台启动「家庭」并完成房间卡片与控件寻址（状态一致或只读探测时 **0 毫秒前台开销**）；仅在 UIKit Catalyst 要求前台焦点才能提交 `AXPress` 的瞬间切至前台约 **`~0.8 秒`**，确认生效后立即归还你原本的前台窗口焦点，并自动退掉由 HushGlow 拉起的后台「家庭」进程。

---

## 隐私边界与最小化权限

HushGlow **100% 纯本地离线运行**——无任何网络请求、无统计埋点、无遥测上传、不采集任何地理位置坐标。每一项系统权限都透明可控且按需启用：

| 系统权限 | 是否必需 | 本地唯一用途说明 |
| :--- | :--- | :--- |
| **辅助功能 (Accessibility)** | **必需** | 用于在 macOS「家庭」App 中读取与切换「声音光晕」开关，并检测前台全屏状态。 |
| **完全磁盘访问 (Full Disk Access)** | 可选 | **仅**在开启「睡眠专注期间自动关闭」时需要，用于只读解析本机 `~/Library/DoNotDisturb/DB/Assertions.json`。 |
| **定位服务 (Location Services)** | 可选 | **仅**在开启「仅在家庭 Wi-Fi 下自动调整」时需要（macOS 读取当前 Wi-Fi SSID 名称的系统前置要求；SSID 仅保存在本机 `UserDefaults`，不获取任何经纬度坐标）。 |

---

## 离线自动化测试套件

无需连接真实 HomePod，也不会修改本机真实偏好设置——测试套件使用隔离的 `UserDefaults`、模拟专注状态目录与虚拟设备在本地完成全量回归验证：

```bash
bash Tests/check.sh
```

- **`5,788` 项规则与跨夜时间边界断言**（`Tests/Rules.swift`）：全量覆盖浅色/深色外观切换、跨夜定时边界、睡眠专注优先级覆盖及幂等状态缓存。
- **`38` 项菜单策略、启动事件与配置迁移断言**（`Tests/MenuTests.swift`）+ `TriggerEngine` 完整状态机集成测试（`Tests/EngineTests.swift`）。
- **`141` 项中/英双语原生 AppKit 视图排版与点击命中断言**（`Tests/InteractionTests.swift`）、**`93/93` 中英文文案键值 100% 对齐校验**、`Info.plist` 格式校验及 `-warnings-as-errors` 零警告编译检查。

---

## 开源许可

基于 [MIT License](./LICENSE) 开源发布。
