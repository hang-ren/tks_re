# BUG-036 场景切换未重置玩家脚底 box（大地图 5×5 vs 普通 18×16）

2026-11-18。本文件为 DSH 的只读核对记录，未修改任何代码。

**修订说明**：v1 有 4 处事实错误已按实际来源更正（0x60 跨度含义、00410b74 偏移引述、
0040c044 的 warning 状态、0051b008 用途），另补 1 处时序确认（DAT_00755b58）。

## 现象

- 正式 p172（scene 0，(1400,2450)）用 planner 规划到南蛮 #2166（769,2480）返回
  `no_route_within_reference_budget`；直接 `walk:1250,2480` 连续 `no path ms=0`。
- Codex 隔离诊断（story_portal_navigation_diagnostic，真实 18×16 脚底 AStar）同样
  无法到 2166：起点组件 3166384 格、南蛮岛组件 39832 格
  （bbox 567,2441..862,2684），最近合法点外界 716,2422 / 内部 706,2441，曼哈顿 29。
- 运行时 L2 与 asset 逐像素差 0，排除动态门锁。

## 原版依据

来源：`game/docs/evidence/original_tks_rea/corpus/game_restored/functions/0040c044.c`

```c
void __stdcall FUN_0040c044(short param_1)   // param_1 = 目标场景
{
  ...
  DAT_00755b58 = (int)param_1;               // 第 20 行：先赋值
  ...
  if ((DAT_00755b58 == 0) || (iVar2 = DAT_00755b58, DAT_00755b58 == 0xc9)) {  // 第 23 行
    _DAT_0051af90 = 5;      // box 宽
    _DAT_0051af94 = 5;      // box 高
    _DAT_0051b008 = 10;     // raw50（移动剩余预算）
  }
  else {
    _DAT_0051af90 = 0x12;   // 18
    _DAT_0051af94 = 0x10;   // 16
    _DAT_0051b008 = 8;
  }
  FUN_00405cbc(uVar1, DAT_00755b58, iVar2);
}
```

| 场景 | box 宽 | box 高 | raw50 |
|---|---|---|---|
| 0（大地图） | 5 | 5 | 10 |
| 0xc9 = 201 | 5 | 5 | 10 |
| 其它 | 18 | 16 | 8 |

**时序**：`DAT_00755b58 = param_1` 在第 20 行，早于第 23 行的条件判断，
所以该分支使用的是**新场景号**。

**反编译质量**：`0040c044.json` 的 `status=complete`，但
`corpus/game_restored/warnings.json` 登记 `quality=warning`、
`pseudocode_warning=true`、`warning_lines` 为
`/* WARNING: Globals starting with '_' overlap smaller symbols at the same address */`；
伪 C 顶端同样有该 WARNING。`failures.json` 无此项。

## 字段偏移（按字节计，相对实体表基址）

```
0051af90 - 0051af40 = 0x50 = 80  字节  → box 宽
0051af94 - 0051af40 = 0x54 = 84  字节  → box 高
0051b008 - 0051af40 = 0xc8 = 200 字节 → raw50（移动剩余预算）
```

**raw50 的用途已确证**：`00407aa8.c` 第 10 行
`DAT_00755230 = *(int *)(param_1 + 200);` 把它读入 `DAT_00755230`，
作为移动剩余预算逐段递减（`DAT_0075522c` 计数），不是绘制偏移。

## 00410b74 的实际偏移（更正 v1 的错误引述）

v1 误称 00410b74 使用 `[i*0x60 + 0x50/+0x54]`，**该表达式不存在**。
实际使用的偏移常量（`0x60` 为 DWORD 索引跨度）：

```
iVar1 * 0x60 + DAT_004e6ef4
iVar1 * 0x60 + DAT_004e6f08
iVar1 * 0x60 + DAT_004e6f2c     ← 矩形 x
iVar1 * 0x60 + DAT_004e6f30     ← 矩形 y
iVar1 * 0x60 + DAT_004e6f34     ← 矩形宽
iVar1 * 0x60 + DAT_004e6f38     ← 矩形高
iVar1 * 0x60 + DAT_004e700c
```

**`0x60` 是 DWORD 索引跨度**：`0x60 * 4 = 384 字节 = 0x180` 每记录，
不是 96 字节。

## 原版寻路算法（DSH 核对 00407430 / 00407aa8）

- `00407430`：Bresenham 直线插值，非网格 A*。
- `00407aa8`：用直线点 + `0040723c` 碰撞检测逐步取第一个无碰撞点。
- `00410b74`：门/区域矩形命中测试（偏移见上表）。
- `0040723c`：碰撞检测，box 以 (x,y) 为中心，扫描 walkable 图返回 4 位阻挡掩码。
- `00407070`：写 `+0x48/+0x4c` = box 左上角 = `x - w/2`, `y - h/2`。

## 修复（Codex 已完成，本文件仅记录）

Codex 已在 `MapScene` 恢复 hero0 后，按场景设置：
scene 0 / 201 → 5/5/10，其余 → 18/16/8；不改 NPC。

隔离验证：实际正常走 998 格到 (769,2480) 并正常切 140；
无头与开窗 38/38 通过；相关回归在收尾。

## DSH 记录

1. 根因成立：大地图（scene 0）应为 5×5，普通场景 18×16；此前未按场景切换重置，
   大地图上 18×16 的脚底无法通过南蛮岛与外界的窄缝。
2. v1 的四处错误已在上文更正，不再重复。
3. 未修改任何代码、未重启正式、未发送正式输入。
