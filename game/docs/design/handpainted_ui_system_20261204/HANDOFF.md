# 手绘 UI 落地交接

## 已确认

用户已确认手绘国风方向。战斗 HUD、菜单物品页、商店页三张稿均按同一材料体系完成。

## 设计文件

- 战斗 HUD：`../battle_hud_handpainted_20261204/`
- 菜单：`handpainted_menu.pcraft` / `handpainted_menu.png`
- 商店：`handpainted_shop.pcraft` / `handpainted_shop.png`
- 样式与尺寸说明：`NOTES.md`
- 可复现素材：`prepare_assets.py`、`build_menu.py`、`build_shop.py`
- 原始参考截图：`sources/`

## 实现顺序

1. 先建立可复用的手绘 UI 资源层：宣纸九宫格、木牌九宫格、纸签、墨线分隔、朱砂章、行楷/楷体/宋体字体映射。
2. 先落地菜单“物品”页和商店页，保持现有 `_draw()` 输入、数据、翻页、买卖与数量逻辑不变，只替换视觉绘制。
3. 截图与概念稿逐项比对：版面比例、文字可读性、列表行高、按钮命中区。
4. 物品页确认后，再把同一骨架扩展到状态、技能、装备、队伍、系统页。
5. 最后再改战斗 HUD，避免菜单和战斗同时大改导致回归难定位。

## 主要代码入口

- 菜单总壳：`game/features/ui/GameMenu.tscn`、`GameMenu.gd`
- 页签与队伍栏：`game/features/ui/menu/GameMenuChromePage.gd`
- 页面基类：`game/features/ui/menu/GameMenuPage.gd`
- 物品页：`game/features/ui/menu/GameMenuItemsPage.gd`
- 商店：`game/features/ui/ShopUI.gd`
- 菜单精灵：`game/features/ui/menu/GameMenuSprites.gd`
- 战斗中 HUD：`game/features/battle/BattleHud.tscn`、`BattleHud.gd`

## 2026-12-04 落地进度

- 已新增 `game/features/ui/HandpaintedUI.gd`，提供纸张/木牌九宫格、笔触、印章、文字和数字绘制入口。
- 游戏运行素材位于 `game/art/ui/handpainted/`；PhotoCraft 原稿及设计分层仍保留在本目录。
- 菜单物品页、商店、状态、技能、装备、队伍、系统页均已启用手绘分支，旧绘制函数保留作回退。
- 确认框、传送页、存档/读档页也已接入同一材料体系。
- 原有库存、买卖、数量、分页、技能学习、装备、队伍记事、系统音量和右键说明状态逻辑继续复用。
- 实机截图与概念稿对照见 `runtime_captures/`；菜单六页拼图见 `menu_pages_handpainted.png`，弹层拼图见 `menu_overlays_handpainted.png`。
- 战斗 HUD 已接入手绘皮肤：`game/features/battle/BattleHudSkin.gd` 绘制当前角色纸、气血/内力条、顶部行动次序横卷、目标纸条和行动名牌；原 `PartyStrip` 槽位继续提供次序、头像和选中态。旧行动头像节点保留给既有契约，但可见图层隐藏，避免压住横卷。
- `BattleCommandMenu` 使用手绘指令木牌、朱砂干笔选中条和干笔图标。原有 `(434,129,136,28n)` 命中几何、指令文本、战斗状态机和数据逻辑保持不变。
- 战斗二级物品/技能列表也已接入手绘木牌、纸签标题、朱砂悬停条和说明纸卡；旧底板纹理保留为回归契约，但不再显示。
- 字体角色已切换到仓库内字库：页标题用 `MaShanZheng-Regular.ttf`（马善政毛笔行楷），正文与物品名用 `LXGWWenKai-Regular.ttf`（霞鹜文楷 1.530），数字用 `NotoSerif-Variable.ttf` 的衬线字形；数字角色中的中文由楷体回退，缺字再回退 Noto Sans SC。三份字库均为 OFL，许可文件在 `game/art/font/`。
- 正文小字采用“字号 + 2px”行距校准，物品说明、技能说明、队伍记事与商店说明均按 640×480 可读性复核。
- 存档/读档页完成单页专项排版：槽位页码签、头像/等级、场景/时间/银两、空槽提示与按钮状态已收紧到统一内边距；旧绘制和原命中区保留，截图/探针结果见 `SAVE_PAGE_VERIFICATION_20261204.md`。

## 验证结果（2026-12-04）

- `MENU_UI_FIX PASS checks=79 errors=0`
- `MENU_SCROLL_INPUT PASS checks=30 errors=0`
- `MENU_JOURNAL PASS checks=7 errors=0`
- `MENU_DETAIL_DRAG PASS checks=37 errors=0`
- `MENU_CONFIRMATION PASS checks=23 errors=0`
- `MENU_EQUIP_HIT PASS checks=46`
- `SHOP_VIDEO_FLOW PASS checks=87 errors=0`
- `GAMEPAD_INPUT PASS checks=53 errors=0`
- `menu_scene_probe` 仍因旧物品/技能/装备语义基准以退出码 4 结束；截图已完成，本轮未改写基准。

## 战斗 HUD 最终验证

- `VIDEO_BATTLE_UI` 开窗 `PASS checks=21 errors=0`；无头 `PASS checks=16 errors=0`
- `BATTLE_VIDEO_FLOW PASS checks=43 errors=0`
- `BATTLE_HUD_FACTION_COLOR PASS checks=31 errors=0`
- `BATTLE_UI_HIDE PASS checks=28 errors=0`
- `BATTLE_HUD_EFFECTS PASS checks=42 errors=0`
- `BATTLE_CHOICE_POPUP_INPUT PASS checks=14 errors=0`
- `BATTLE_VIEWPORT_INTERACTION PASS checks=61 errors=0`
- 战斗 HUD 截图见 `../battle_hud_handpainted_20261204/runtime_captures/`。

## 遗留说明

- “畏火”已核查为概念稿专属：原版 `WarPC`、`WarData`、`TKDefUnit`、`TKKon` 没有元素弱点字段。目标纸条使用真实物抗/法防和现有异常状态，没有写死演示值。
- `menu_scene_probe` 的旧物品/技能/装备语义快照仍与当前数据不一致，截图不受影响；不要把这个基准问题当作视觉回归。

## 注意

- 逻辑分辨率是 640×480。设计稿按 3 倍制作，坐标可按 1:3 映射，但字号要保留可读下限。
- 菜单和商店现在都依赖 `_draw()` 的即时绘制；优先保留输入、数据与状态机，不要为了换皮重写业务逻辑。
- `menu_scene_probe.gd` 可用于开窗截图；当前环境跑装备快照时出现过与本次设计无关的基准差异，不要把它误判成换皮回归。
- 未得到用户明确要求时，不要提交生成文件之外的业务改动，也不要删除旧菜单实现。
