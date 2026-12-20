# 丰缘地图浏览器 · pokeemerald（美版 BPEE）数据导出

把宝可梦绿宝石（美版 **BPEE**）的地图、数据与事件脚本导出成 **Godot 4.3** 可直接读取的格式，并附带一个可交互的丰缘全地图浏览器（启动时先播放**原版开场完整影片（Scene 0 版权画面 → Scene 1 Game Freak 标志 / 水滴 / 向上摇镜 / 沙漠蜻蜓剪影 → Scene 2 骑行 → Scene 3 精灵球转场 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座攻击）**，接着进入 **GBA 原生 240×160 原版标题画面**（直接使用 pokeemerald 导出的 Pokémon 标志 / EMERALD VERSION 横幅 / PRESS START / 雷空坐剪影 / 云层素材，复刻原版扫光、横幅下降、云层波浪与剪影变色），按 PRESS START 后播放**原版新游戏开场：小田卷博士介绍 + 主角设置**（`main_menu.c` 的 `NewGameBirchSpeech`：博士演讲 / 精灵球释放莲叶童子 / BOY-GIRL 性别选择 / 字母键盘命名 / YES-NO 确认 / 主角缩小淡出），最后进入**1:1 还原的原版地图漫游（未白镇开局）**，再由 `Esc` 返回主界面；**裂空座过场动画（`rayquaza_scene.c` Scene 1–5）已完整实现但按需求暂时从启动链路断开、场景文件保留**；**主界面同样全程保持 GBA 240×160 像素界面（720×480 窗口 3× 最近邻显示）**，含事件脚本查看器、**内置事件脚本解释器与调试器**、**训练家图鉴**、**宝可梦图鉴**、**领航员（POKéNAV）**、**文本表浏览器**、**培育 / 个体值计算器**、**战斗计算器（伤害 / 命中 / 捕捉 / 经验）**、**对战模拟器（回合制 1v1 / 2v2 双打，支持全部 310 种道具）**、**道具图鉴（310 项）**与**全局搜索**，可直接运行 NPC 对话、选择分支、道具发放、训练家对战等事件脚本，支持断点 / 单步 / 回退调试）。

> **数据来源与说明**
> 本次工作区没有收到 ROM 文件，因此导出器读取的是社区反编译工程 **[pret/pokeemerald](https://github.com/pret/pokeemerald)**（对美版 BPEE 的完整反编译，地图/事件/遭遇/训练家数据与 BPEE 一致）。未下载、未分发任何任天堂 ROM。
> 地图图形（tileset 图块、调色板）、文本名称等版权归任天堂 / Game Freak 所有，本项目仅供本机学习研究个人使用，请勿公开分发导出的美术与文本资源；如需公开项目，请替换为原创素材。

## 内容一览

| 项目 | 数量 | 说明 |
|---|---|---|
| 地图 | **518 张** | 含全部城镇、道路、水路、室内、洞窟、秘密基地变体 |
| 布局 | 440 个 | 尺寸、主/副 tileset、边框、块数据 |
| 图块图集 | 75 组 | 按 (主 tileset, 副 tileset) 组合渲染的 16×16 元瓦片 PNG 图集 |
| 地图事件 | 2776 物件 / 1313 传送 / 375 触发 / 720 告示 | 坐标、脚本名、旗标、变量等原样导出 |
| 原版地图运行时素材 | 75 组 × 2 层 / 152 精灵 / 252 GFX 编号 | 分层图集 `_b`/`_t`（150 张 PNG）+ object_event 精灵帧表 + `MB_*` 行为表 241 项 + 图集 / 精灵索引 |
| 野生精灵放置素材 | 386 图标 / 1449 只放置（116 图） | `assets/gba/overworld/pokemon/*.png`（32×64 两帧 32×32）+ `data/overworld/wild_spawns.json`（陆地 1032 / 水面 264 / 钓鱼 153，按原版 `wild_encounters` 分布）；运行时 `V` 键切换明雷（可见实体）/ 暗雷（原版踩格随机遇敌） |
| 宝可梦战斗素材 | 386 正面 / 386 背面大图 | `assets/gba/battle/mons/*.png`（64×64 索引色转 RGBA，多帧取首帧）+ `data/battle/sprites.json`（含原版 `front_y_offset` / `back_y_offset` / `elevation`）；`tools/export_battle_sprites.py` 从原版 `graphics/pokemon/{front,back}.png` 与 `front/back_pic_coordinates.h`、`enemy_mon_elevation.h` 导出（CASTFORM=normal / UNOWN=a） |
| 原版战斗界面 / 背景素材 | 界面 26 张 + 背景 10 张（+ 10 张前景层）+ 精灵球 13 张 + 天气 4 张 + 训练家立绘 101 张 + 背包/队伍界面素材 | `assets/gba/battle/ui/*.png`（单打 / 双打血条框、hpbar / expbar、三页文本框背景、窗口九宫格、小号字体）+ `assets/gba/battle/bg/<env>.png` / `<env>_fg.png`（10 种环境主背景与入场前景层 240×112）+ `assets/gba/battle/weather/{rain,sandstorm,snow0,snow1}.png` + `assets/gba/battle/trainers/{front,back}/*.png`（93 正面 + 8 背面条带）+ `data/battle/trainer_pics.json` + `assets/gba/battle/menu/`（背包整屏 `bag_bg.png` / 队伍底图 `party_bg.png` 240×160、`bag_items.png`、`slot_{main,wide}*` 6 状态槽位框、`slot_wide_empty.png`、`pokeball.png`、宝可梦小图标 386 张 32×64、道具图标 310 张 24×24、窄体字 `font_narrow.png`、5 帧口袋背包图案 `bag_pockets.png` 64×320、口袋指示方块 `pocket_dot_on.png` 8×8、滚动/切换箭头 `bag_arrows.png` 16×64、树果介绍底图 `berry_tag_bg.png` 240×160（原版 BG3 tile 0x42 蓝纹铺底）、蓝纹底 tile `berry_tag_floor.png` 8×8、切换滚动层 `berry_tag_scroll.png` 240×256、口味椭圆环 `flavor_circle.png` 64×64、树果大图 `berries/*.png` 43 张 64×64）+ `assets/gba/battle/summary/`（详情四页底图 `bg_{info,skills,moves,contest}.png` 240×160、18 个属性标签 `types/*.png` 32×16、5 个华丽大赛分类图标 `contest/*.png` 32×16、APPEAL / JAM 填心贴图 `heart_{appeal,jam}_filled.png` 8×8、32 个缎带大图标 `ribbons/*.png` 32×32、缎带详情子界面背景 `ribbon_bg.png` 240×160（`export_battle_summary.py` 烘焙：深绿 2×2 斜纹织底 + 圆角纸卡与投影 + 绿色渐变标题条 + 点阵网格区 + cream 说明框）、`a_button.png` / `b_button.png` 16×16）；`tools/export_battle_ui.py` / `tools/export_trainer_pics.py` / `tools/export_battle_menu.py` / `tools/export_battle_summary.py` 从原版 `graphics/battle_interface`、`graphics/battle_environment`、`graphics/balls`、`graphics/fonts/latin_{small,narrow}.png`、`graphics/weather`、`graphics/trainers`、`graphics/bag`、`graphics/party_menu`、`graphics/items`、`graphics/pokemon/*/icon.png`、`graphics/summary_screen`、`graphics/types`、`graphics/pokenav/ribbons`（`icons_big.png` 12 帧 + `icons1..5.pal`）、`graphics/types/contest_*.png`、`graphics/interface/scroll_indicator.png` + `red.pal`、`graphics/berry_tag`（`berry_tag.bin` / `berry_tag_title.bin` / `check_berry.png` / `check_berry.pal` / `berry_tag_screen.pal`）、`graphics/berries/*.png` 导出；`tools/export_berries.py` 从原版 `src/berry.c` 的 `gBerries[]` 与 `data/items.json` 配对导出 `data/berries.json`（43 条树果：id / 名称 / 硬度 / 尺寸 / 产量 / 两段说明 / 五口味 / 光滑度）；`tools/export_contest_data.py` 从原版 `src/data/contest_moves.h`、`contest_text_tables.h`、`data/text/contest_strings.inc`、`ribbon_descriptions.h`、`gift_ribbon_descriptions.h` 导出 `data/contest.json`（354 招 / 48 效果 / 5 分类）与 `data/ribbons.json`（32 条名称 / 说明 / 图标）；训练家卡（TRAINER CARD）素材 `assets/gba/overworld/trainer_card/`（`bg.png` / `bg_female.png` 240×160 蓝/粉横纹底、`front_0..4.png` / `back_0..4.png` 240×160 五档星级卡面（绿/铜/铜金/银/金，索引 0 透明露出条纹底）、`badges.png` 128×16 八枚 16×16 徽章帧、`star.png` 8×8 金星），由 `tools/export_trainer_card.py` 从 `graphics/trainer_card` 的 `bg/front/back.bin` + `tiles.png` + `green/bronze/copper/silver/gold.pal`（3 bank 48 色）+ `female_bg.pal` + `star.pal` + `badges.png` 渲染；宝可梦图鉴（POKéDEX）素材 `assets/gba/overworld/pokedex/`（130 张：各页 240×160 底图与全国 / 搜索结果变体、标签条 `tabs_*`、开始菜单 `start_menu_*`、滚动条 / 箭头 / 旋转球 / 捕获球 / 标签数字、`area_glow.png` 32×96 / `area_marker.png` 16×16 / `area_unknown_0..2.png`、`cry_needle.png` 64×64 / VU 表、`footprints.png` 512×208 32 列图集、搜索 48 张 `search_bg_{hoenn,national}_tb{0..2}_f{0..7}.png` 高亮底图与 `search_option_bg.png` 112×112），由 `tools/export_pokedex.py` 从 `graphics/pokedex`（`bg_*.bin` / `tiles` / `pal`、`search_menu.png/.pal/.bin`、`area_glow` / `area_marker` / `cry_meter` / `cry_meter_needle`、`footprints.png`）与 `src/data/pokemon/pokedex_entries.h`、`pokedex_orders.h`、`src/data/region_map/*` 导出 `data/pokedex.json`；领航员（POKéNAV）素材 `assets/gba/overworld/pokenav/`（81 张 PNG：主菜单 / Condition / 搜索 / 缎带列表 / 缎带摘要 / Match Call 各页 240×160 底图与搜索底图透明洞、区域地图 `map_full.png` / `map_window.png`、22 张 80×80 城市缩放地图 `city_*_0/1.png` 与 `city_zoom_text.png` / `city_zoom_tiles.png`、13 张 128×32 主菜单标题横幅 `lh_{main_menu,condition,ribbons,match_call}.png` 与 64×16 子标题 `lh_{party,search,cool,beauty,cute,smart,tough}.png`、120×32 地图标题 `lh_map_{out,in}.png`、列表 / 选项光标 `mc_cursor.png` / `cursor_small.png` / `cursor_large.png`、精灵球 `mc_pokeball*.png` / `cond_pokeball.png` / `cond_ball_empty.png`、旋转领航员图标 `mc_nav_icon.png` 32×256 八帧、窗口九宫格 `mc_window_list.png` / `mc_window_call.png` / 通用用户窗口边框 `mc_window_user.png` 24×24、滚动箭头 `list_arrows.png`、缎带图标 `rib_small.png` 512×16 / `rib_big.png` 1024×32、`cond_cancel.png` / `cond_sparkle.png`、主角头像 `brendan_icon.png` / `may_icon.png`、闪光 / 点阵 / 菜单框等），由 `tools/export_pokenav.py` 从 `graphics/pokenav/`（各 `.bin` / `.pal` / 图块 / `ribbons/icons*.png` / `city_maps/*`）与 `src/pokenav*.c`、`src/mon_markings.c`、`src/region_map.c`、`src/data/region_map/*`、`src/pokenav_match_call_data.c` 导出；数据 `data/pokenav.json`（`descriptions` 15、`help` 11、`match_call` 21 条含 `call_text` / `check` / `front_pic` / 检查页字段、`options` 13 与 `option_banks`、`ribbon_gfx` 32 / `ribbon_order` 32、`city_maps` 16 / `city_map_order` 22） |
| 门开合动画素材 | 51 种门样式 / 53 条 metatile 映射 | `assets/gba/overworld/doors/*.png`（16×96 六帧纵向，索引色转 RGBA）+ `data/overworld/doors.json`（styles / by_metatile / 3 开合相位）；`tools/export_door_anims.py` 解析 `src/field_door.c` 的 `sDoorAnimGraphicsTable` + `metatile_labels.h` 导出，撞动画门时播放开门动画、落入动画门格播放关门动画 |
| 主角形态贴图 | 10 套 | `assets/gba/overworld/sprites/*_{mach_bike,acro_bike,surfing,fishing,field_move}.png`（`tools/export_player_forms.py` 从 pokeemerald `people/{brendan,may}/` 导出，男女各 5 套），供骑车 / 冲浪 / 钓鱼绘制；其中 `field_move` 是密传机/野外技能“取出精灵球”专用动作，原版跳跃不使用它（跳跃沿用普通行走贴图） |
| 野生遭遇表 | 116 张地图 | 草地 12 槽 / 水面 5 槽 / 碎岩 5 槽 / 钓鱼三档，含几率与等级区间 |
| 训练家 | 855 名（854 名带队伍，共 1825 只） | 职业、名字、双打标记、携带道具、队伍（等级 / IV / 道具 / 招式） |
| 名称表 | 物种 412 / 招式 355 / 道具 310 / 训练家职业 66 | 英文官名与数值 ID |
| 道具数据库 | **310 项**（14 分类 / 70 项携带效果） | 对齐 pokeemerald `gItems[]`、`gItemEffect_*` 与 `item_descriptions.h`：中文名 / 中文说明 / 原版英文说明 / 价格 / 分类 / 口袋 / 携带效果 / 战斗与场地使用类型 / 效果解码；TM01–TM50 · HM01–HM08 对应招式表 |
| 宝可梦详细数据 | **386 种 / 355 条招式 / 17×17 属性相性** | 种族值、属性、特性（含说明）、捕获率、经验值、努力值、性别比例、蛋组、孵化周期、亲密度、体色、携带道具、进化链、升级 / TM·HM / 蛋招式及招式威力 / 命中 / PP / 优先度 / 效果描述；图鉴分类、身高体重、图鉴介绍文本、野生分布；属性相性表 |
| 事件脚本 | **7,654 段 / 39,367 条指令** | 脚本标签、来源文件与行号、`[指令, 参数…]` 列表（源码级宏调用） |
| 移动脚本 | 1,050 段 / 7,416 步 | `applymovement` 引用的移动动作序列 |
| 文本 | 7,955 条（约 80 万字符） | NPC 对话、告示、道具说明等，保留 `\n` `\p` `\l` `{PLAYER}` 等控制码，并附带 GBA 字符字节 `gba` |
| GBA 字符映射 | 309 字符 / 741 常量 / 25 控制码 | 解析自 `charmap.txt`：单字符、多字节字符（`PKMN`/`POKEBLOCK`）、`\n` 等转义、`{PLAYER}` 占位符与 `FC`/`FD` 控制码，支持双向编解码 |
| 地图脚本表 | 630 个（含 `map_script` / `map_script_2`） | 每张地图的 `ON_LOAD / ON_TRANSITION / ON_FRAME_TABLE …` 钩子 |
| 脚本指令表 | 463 条宏（185 条对应单一 VM opcode） / 159 个移动动作 | 宏签名、默认值、文档、展开指令、`SCR_OP_*` 编号与 C 处理函数名 |
| 多选菜单 | 114 组 / 标准字符串 30 条 | `MULTI_*` 选项文本（`src/data/script_menu.h` + `src/strings.c`），供 `multichoice` 解释执行 |
| 三世代战斗规则 | 伤害 / 命中 / 捕捉 / 经验 | 伤害 16 档随机与暴击、属性相性 + 特性、命中率与能力等级、12 种精灵球捕捉判定、6 条成长曲线与经验分配 |
| 导出总格数 | 315,712 格 | 每格含元瓦片编号、碰撞、高度 |

## 界面与操作

- **分辨率**：工程与运行时逻辑分辨率严格保持 GBA 原生 **240×160**（`project.godot` 的 `viewport_width/height = 240/160`，主界面 `main.gd` 的 `_apply_gba_display()` 再次强制 `content_scale_size = 240×160`），窗口默认 **720×480**（3× 整数放大，`window_width/height_override` + `canvas_items` 拉伸 + `keep` 比例 + 最近邻过滤）。启动标题画面与进入主界面后的所有页面（地图、宝可梦、训练家、道具、文本、培育、战斗计算、1v1 / 2v2 模拟、搜索）都按该尺寸逐像素渲染，不再切换回桌面工具布局。原桌面控件保留在视口外、全透明的 `DesktopLayer` 中仅作为数据 / 逻辑后端与旧测试回归兼容层。
- **启动开场（`scenes/intro.tscn`，`scripts/intro_screen.gd`）**：启动工程（`run/main_scene = res://scenes/intro.tscn`）播放原版开场完整 **Scene 0 → Scene 1 → Scene 2 → Scene 3**——对齐 pokeemerald `src/intro.c` 的全部 `TIMER_*` 与任务状态机（Scene 0+1：0..1026 帧；Scene 2：1027..2068 帧；Scene 3：2069 帧起 938 帧至白幕结束），240×160 / 窗口 720×480：
  - **Scene 0 版权画面**：黑底显示原版版权文字（`copyright_screen.png` 由 `graphics/intro/copyright.png` + `copyright.bin` 拼合：©2005 Pokémon / ©1995-2005 Nintendo / Creatures Inc. / GAME FREAK inc.）。全程 156 帧：16 帧白幕淡入 → 停留至第 140 帧（`COPYRIGHT_START_FADE`）→ 16 帧黑幕淡出。
  - **Scene 1 前段 Game Freak 标志**：植物背景（`scene1_bg.png`，BG0 40 / BG1 24 / BG2 80 / BG3 0 四层叠合）上，16 帧黑幕淡入；`GAME FREAK` 9 个字母按原版延迟（0/23/23/49/62/36/36/10/10 帧）逐个弹出并做 2×→0.67×→1× 回弹；第 128 帧蓝色 G 徽标（32×64）出现；第 144 帧起按 `text.pal` 48 色三段渐变（索引 15/4/10 每 2 帧一步）把字母染成蓝色 RGB(24,57,255) 再恢复白 / 灰；第 272 帧（`TIMER_LOGO_DISAPPEAR`）字母按 `sGameFreakLettersMoveSpeed` 向外扩散并缩小、徽标同步缩小，48 帧后消失（第 336 帧标志动画结束，Scene 1 继续）。
  - **Scene 1 后半 · 水滴**：大水滴（`CreateWaterDrop(236,-14,0x200,1,0x78)`）第 76 帧（`TIMER_BIG_DROP_START`）开始沿叶片下滑——`SpriteCB_WaterDrop_Slide` 每帧 x-1、按 `gSineTable` 旋转 -45°→0° 并上下浮动，矩阵从 2× 变形；x≤116 进入 `ReachLeafEnd`（缩放 2.25×，8 帧）→ `DangleFromLeaf` 叶尖挂滴摆动 → 第 251 帧（`TIMER_BIG_DROP_FALLS`）坠落，y≥120 落水转为 3 个涟漪精灵（`DROP_ANIM_RIPPLE` 64×32，延迟 8/16/24 帧显形，scale 1024/256 起每帧 ×0.95 收缩至 <0.75 销毁）。第 368 / 384 帧（`TIMER_SMALL_DROP_1/2`）两枚小水滴（0x400，4.125×）分别在 (48,0) 与 (200,60) 直接下落（`SpriteCB_WaterDropShort`），y≥112 / 128 落水激起涟漪。总览：`CreateWaterDrop` 3 个精灵（反射体 + 上下半）共享矩阵组，OAM 优先级 0（最前）。水滴图形在 240×160 上按 `DROP_DRAW_SCALE = 0.5` 缩小绘制（状态机与逻辑缩放不变，大水滴约 1.06×、小水滴约 2.06×、涟漪 2×），避免占满叶片。
  - **Scene 1 后半 · 水面闪光**：第 560 帧（`TIMER_SPARKLES`）启动 `Task_CreateSparkles`，按 `sSparkleCoords` 11 处坐标（首处 (124,40)，随 `timerSteps` 每 2 帧 +1 下移）每 13 帧生成一枚 16×16 闪光，`SpriteCB_Sparkle` 12 帧后销毁，动画以 2 帧/帧循环 5 帧（`sparkle.png` 80×16）。
  - **Scene 1 后半 · 向上摇镜**：第 562..903 帧（`Task_Scene1_PanUp`）四层 BG 以 16.16 定点逐帧滚动：BG0 −0.75 px/帧（初值 40）、BG1 −0.5（初值 24）、BG2 −0.375（初值 80），BG3 静止（初值 0）；取整偏移写入 VOFS 并按 GBA 256×512 地图回绕，前景叶片逐层下移、露出 BG3 的天空 / 远山，终点（第 904 帧）BG0=−217 / BG1=−147 / BG2=−49。摇镜起改由 `Scene1Stage` 自绘四层 256×256 独立图层（`scene1_bg0..3.png`），按原版 OAM/BG 优先级叠放。
  - **Scene 1 后半 · 沙漠蜻蜓剪影**：第 832 帧（`TIMER_FLYGON_SILHOUETTE_APPEAR`）在 (120,160) 以 0.5× 创建 64×32 剪影（priority 0，飞在植物最前）；`SpriteCB_FlygonSilhouette` 第 1 态按 `-Sin(pos,140)/-Sin(pos,120)` 向左上飞、每帧 scale+7，飞出左边界（x≤−16）后切换到第 2 态：重置到 (20,40)、scale 512（2×）、OAM priority 3（藏到 BG0/BG1/BG2 前景叶片之后、只在 BG3 天空之上），按 `Sin(pos,34)/-Cos(pos,60)` 摆动、每帧 scale+2、每 5 帧 pos+1，至场景结束时约 3.2× 悬于天空左上。
  - **Scene 1 收尾**：第 1008 帧（`TIMER_END_SCENE_1` 之后）开始 16 帧白幕淡出（1008→1024），全白停留至第 1027 帧后进入 Scene 2 骑行段。
  - **Scene 2 骑行（1027..2068 帧）**：`BicycleBgAnimationTask` + `Task_Scene2_BikeRide`。背景三层 16.16 定点滚动（BG1 0x4000、BG2 0x400、BG3 0x10，BG3 初值 8），12 棵树分 3 种动画（x = 16/80/144/208、40/104/168/232、56/120/184/248，xOff 0x2000/0x1000/0x800，y=88，subpriority 100+anim）循环掠过并在 `TIMER_TORCHIC_EXIT` 后冻结；主角（fast 动画，状态 0..4：左移 / 每 8 帧在 x>120 时右移 1px / 前进 / 停位 / 加速离场，每 8 帧随机 ±1px 颠簸）与自行车精灵（y = 玩家 +8 跟随）在右侧骑行；落雷兽第 1088 帧（`TIMER_MANECTRIC_ENTER`）进入沿地面每帧左移 2px，第 1168 帧上移 12px 进入圆周跑（Sin 16→64 摆幅、Cos 12 起伏，原版 case 1 同帧 fallthrough 到 case 2）；火稚鸡第 1224 帧切 run 跟随、第 1576 帧改 walk、第 1735 帧加速（delay 80 帧后 trip 绊倒再起身跑）、第 1856 帧左移离场；电萤虫待机 180 帧后在 x=60..124 之间移动 / 悬停，并做 8 字形 3 圈飞行（Sin 0x3C / Sin 0x14）后飞离；沙漠蜻蜓第 1394 帧从左侧 x=-96 以 x2 += 8 进入画面，减速悬停并上下浮动（Sin 0x30）；第 1946 帧（`TIMER_END_SCENE_2`）后 8 帧白幕淡出，全白停留至第 2068 帧。
  - **Scene 3 精灵球转场（2069 帧起）**：白幕（y=16）渐隐；精灵球 256×256 以 BgAffineSet 仿射做旋转放大——`tAlpha += 0x400` 每帧自转（同时作为旋转角），`tZoomDiv` 每帧累加速度（速度 +2/帧）缩放（zoom = SAFE_DIV(0x10000, tZoomDiv)）；第 28 帧（`S3_POKEBALL_FADE`）启动白幕 0→16 淡出，tZoomDiv 超过 0x6BF 后进入固拉多。
  - **Scene 3 固拉多**：上下黑边收窄至 32px（窗口 y=32..128）；背景为 legend 反色底（bank3/4 纹理），固拉多 512×512 仿射精灵按 bank1 索引 17 剪影 + 索引 31 动态发光色上色，镜头状态 0..9（右移 → 下移 → 震动 / `Sin(trigIdx,64)+256` 缩放），第 1 态起生成 6 颗古代岩石（`S3_ROCK_DATA`，0 态上浮，进入第 8 态退场放大后转 1 态向四周飞散），发光色按 bg.pal 字节偏移 0x1E2..0x1EC 往返渐变，BG1HOFS 扫描线波浪；白幕（`PALETTES_ALL & ~1`，delay 3）后进入盖欧卡。
  - **Scene 3 盖欧卡**：海洋 legend 背景（bank4），盖欧卡 512×512 仿射精灵按 bank2 索引 33 剪影 / 索引 47 动态发光色，BG1VOFS 波浪，状态 0..13 摆动 / 循环平移；第 2 态创建身体 6 + 鳍 6 共 12 个气泡（延迟 [1,8,1,8,1,8]，非 BUGFIX 版本鳍沿用第一组延迟；显形后每 4 帧切 1 帧共 5 帧）；发光色从 0x1EA 降至 0x1E0 再升至 0x1EE；第 11/12 态缩放并白幕转入云层。
  - **Scene 3 云层**：太阳（`clouds_sun`，bank0）与左右云层（`clouds_left/right`，bank8）text BG；`tCloudPos` 由 16 帧等待后置 80<<8 并每帧 -128 向中心收拢，白幕淡入后按 `PALETTES_BG & ~1` 以 delay 3 淡到 RGB(9,10,10)（画面暗下），归零且淡完后进入闪电。
  - **Scene 3 闪电**：`LoadLightning` 载入裂空座 BG2（`rayquaza`）与云层 BG0（`rayquaza_clouds`），**不重载调色板**（全部 BG 仍为云层淡出的暗色 (9,10,10)）；闪电回调每帧把 bg_pal bank5 索引 13 写为灰→白闪光色（0x1C2→0x1CC），再 delay 4 每步从 0x1CC 降回 0x1C0（暗灰）；两轮闪电 x=200（delay 72）与 x=40（delay 48），各由 3 节精灵（y=48/80/112，anim 0/1/2）每帧 2 tick 共 2 帧后隐藏。
  - **Scene 3 裂空座攻击**：`BeginNormalPaletteFade(PALETTES_BG & ~0x21, 0, 16, 0, (9,10,10))` 只淡入云层 bank4/7（天空 / 裂空座 bank5 保持暗色，索引 13 停在闪电结束的 RGB(74,82,82)）；裂空座按 7 个调色板索引（1/2/3/8/12/13/14）分层蒙版用 `_s3_bank5` 上色；`Task_RayquazaAttack` 状态 0/1/2 每奇数帧依次把 bank13 黄绿渐变（0x1A2 起 6 色→(255,246,123)）写入 bank5 索引 14、索引 8，把 bank12 红棕渐变（0x182 起 6 色→(164,57,49)）写入索引 12，状态 2 创建能量球 (120,88)（`SpriteCB_RayquazaOrb`：奇数帧隐藏、偶数帧显形且 data1++，缩放 256 − sin/2 从 1.0× 缩到 0.5×）；状态 3 每奇数帧以 `BlendPalette(bank5, 16, data3, (9,10,10))` 从 bg.pal bank5 重算整 bank5 并回写 3 个高亮色；归零后状态 4 等待 53 帧 → 状态 5 全屏白幕（PALETTES_ALL 0→16）→ `_s3_finish_intro` 调度切换裂空座过场场景（Scene 3 共 938 帧，task=done）。
  - **调色板淡入淡出**：`_s3_start_fade` / `_s3_tick_fade` 精确复刻 `src/palette.c`：`BeginNormalPaletteFade` 在已 active 时忽略新请求、当帧立即调用一次 `UpdatePaletteFade`；`UpdateNormalPaletteFade` 维护 BG/OBJ toggle、delayCounter、deltaY=2 与 finishing 计数 4，故每步约 delay+2 帧、结束多 4~5 次调用。
  - 素材由 `tools/export_gba_intro_assets.py` 从 pokeemerald `graphics/intro/` 导出到 `assets/gba/intro/`：`copyright_screen.png`、`scene1_bg.png`（静态初始画面，按 GBA 语义 y→map[(y+VOFS) mod 512] 合成）、`scene1_bg0..3.png`（4 层 256×256 原图）、`gf_letters.png` 112×16 七帧、`gf_emblem.png`、`drop_reflection/upper/lower.png`（32×32，使用 drops.pal 绿白高光）、`drop_ripple.png`（64×32）、`sparkle.png`（80×16 五帧）、`flygon_silhouette.png`（64×32）、`fade_palette.json`，以及 Scene 2/3 素材 `s2_trees/trees_alt/grass/brendan/bicycle/flygon/volbeat/torchic/manectric/trees_small.png`、`s3_pokeball/groudon/groudon_glow/kyogre/kyogre_glow/legend_groudon/legend_kyogre/clouds_sun/clouds_left/clouds_right/rayquaza/ray_mask/ray_sky/ray_i1,2,3,8,12,13,14/rayquaza_clouds/ray_clouds_mask/lightning/bubbles/orb/rocks.png` 与 `s3_meta.json`（bg.pal 256 色）；原始 PNG/bin/pal 保留在 `source/`。
  - 操作：任意键 / 点击 / 手柄键在开场任意时刻跳过（16 帧白幕淡出直接进标题）；`M` 开关原创循环音轨，`Esc` 退出。Scene 0–3 完整播放（约 53 秒）后**直接进入标题画面** `scenes/title.tscn`（裂空座过场 `scenes/rayquaza_cutscene.tscn` 已搁置、不接入链路，文件保留）；按 PRESS START 进入主菜单 `scenes/birch_speech.tscn`（有有效存档时 `CONTINUE / NEW GAME`，无存档仅 `NEW GAME`；背景为原版 backdrop `#8C94FF`（主菜单画面）、`window/1.png` 九宫格窗框（选中窗不压暗、未选中窗按 BLDY=7 压暗）、标题字 `(99,99,99)`/阴影 `(214,214,206)`，存档信息行按存档主角性别着色——原版 `main_menu.c` 男 RGB(4,16,31) 蓝 `#2184FF` / 女 RGB(31,3,21) 粉 `#FF18AD`，无存档默认男蓝；`CONTINUE` 经 `overworld_load_save` 直接读档进入 `scenes/overworld.tscn` 存档落点，`NEW GAME` 进入 New Game 开场），开场完成后进入原版地图漫游 `scenes/overworld.tscn`（未白镇），漫游中 `Esc` 返回主界面地图页。
- **裂空座过场动画（`scenes/rayquaza_cutscene.tscn`，`scripts/rayquaza_cutscene.gd`）**：开场 Scene 3 白幕结束后播放（pokeemerald `src/rayquaza_scene.c` 的 `RAY_ANIM_DUO_FIGHT` → `CHASES_AWAY` 五段，共 2019 帧约 34 秒），240×160 / 窗口 720×480，素材由 `tools/export_gba_intro_assets.py` 从 `graphics/rayquaza_scene/scene_1..5/` 导出（29 张 PNG + `rq_meta.json`，4bpp text16 tilemap 按 palette bank 上色、8bpp affine tilemap、sprite sheet）：
  - **Scene 1 双神对峙（DUO_FIGHT）**：三层云 BG（clouds1/2/3）+ 扫描线波浪 BG1HOFS，雨幕 BG2 每帧 (x+=0x400, y-=0x800)，固拉多（红黑，头/身/肩/爪多部件）与盖欧卡（蓝白，8 个 32×16 部件 + 胸鳍/背鳍）相向逼近（x=98→72 / x=126→152），第 32/112 帧短闪、第 216 帧长闪（bg 闪白 / obj 闪黑 gradual），第 380 帧起摇镜淡出（双神下移 + BG1 上移 + blend alpha 16 帧过渡），第 412 帧 `BeginNormalPaletteFade(PALETTES_ALL, 2, 0→16, BLACK)`。
  - **Scene 2 起飞（TAKES_FLIGHT）**：裂空座为 8bpp affine BG2（`SetBgAffine(2, 0x7800, 0x1800, 120, y+32, scale, scale, 0)`），延时 8 帧淡入后 scale 0→256 飞入（速度 30 每帧 −3）、y 轴减速，到位后上下浮动（yOffset ±12 往返），第 295 帧后放大飞离淡出；10 颗烟雾精灵按 `sTakesFlight_SmokeCoords` 每 4 帧创建、affine 缩放 −64→256 循环。
  - **Scene 3 降临（DESCENDS）**：光柱 BG0 由 HBlank 逐行揭示（`revealedLightLine` ≤39 +4/≤79 +2/else +1，上限 0x1FFF），裂空座 64×64 + 尾巴 16×32 精灵从 (160,0) 下降，按帧 0/256/268/280/292/304/320 逐级缩短 x/y 移动周期（加速下降），368 帧后淡出。
  - **Scene 4 蓄力（CHARGES）**：四层 BG（orbs/streaks/rayquaza/bg），黄球 BG2 每帧 (x-=0x400, y+=0x800)、蓝纹 BG0 每帧 (x-=0x800, y+=0x800)，裂空座 BG1 每 4 帧随机 ±4 像素震动，127 帧后先后退再俯冲（offset 10→−10 往返），淡出转下一段。
  - **Scene 5 驱赶（CHASES_AWAY）**：光柱 BG0 + bg BG1 alpha blend 9/14 且 blend 值每 16 帧 ±1 往返抖动，裂空座 64×64 + 尾巴从 (120,-65) 俯冲入场、咆哮 anim 0..3（flyingDown/arriving/floating/shouting）并按帧 64/111/112/328/352/376 切换，第 328 帧起金色光环 BG2（8bpp affine，两轮 scale 256→0、中心 (120,64)）推开固拉多（左移下沉）/ 盖欧卡（右移 + 溅水），每 144 帧闪白闪黑，448 帧后淡出结束调度标题。
  - 淡入淡出精确复刻 `src/palette.c`（BG/OBJ toggle、delayCounter、deltaY=2、finishing 计数 4），任意键 / 点击在过场任意时刻跳过（立即调度标题）；`change_scene_on_start=false` 供测试（只完成态不切换）。

- **新游戏开场：小田卷介绍 + 主角设置（`scenes/birch_speech.tscn`，`scripts/birch_speech.gd`）**：标题画面按 PRESS START 后播放（pokeemerald `src/main_menu.c` 的 `Task_NewGameBirchSpeech_*` 全流程，240×160 / 窗口 720×480），素材由 `tools/export_gba_intro_assets.py` 从 `graphics/birch_speech/`（map.bin + shadow.png + 三张 pal）分层导出（`assets/gba/intro/birch_speech/`，24 张 PNG + `bs_meta.json` + 3 份字体/字符数据 JSON）：
  - **背景**：`bs_sky.png`（顶部绿渐变天空条，pal 9–14）+ `bs_platform.png`（中央黄色椭圆平台，pal 1–8）；平台随 `FadePlatform` 明暗淡入淡出、随 `BG1HOFS` 水平滑动 0→−60。命名画面使用独立背景 `ns_background.png`（**直接取自 mGBA 真机空白帧 n205，逐像素还原**：米黄横条纹纸 + 顶部亮蓝条 `#1073E7` 带 ✛MOVE/ⒶOK/ⒷBACK 操作提示 + 银灰圆角大框内含小人头像与 "YOUR NAME?" 标题与名字输入区（黑色 ▶ 箭头 + 7 格下划线长度条）+ 蓝灰底 `#7BAAC6` 键盘框 + 右侧三组按钮：棕色 lower/SELECT、黄色 BACK/B BUTTON、黄色 OK/START，**无深蓝 `#3152CD` 边框**），不再盖半透明黑幕；键盘初始为大写（Upper）页；三页键盘+按钮（含蓝灰/棕橙/绿底、lower/others/upper 标签与 SELECT/B BUTTON/START 提示框）为 `ns_kb_page0/1/2.png`，直接烘焙自 mGBA 真机帧 208×76 逐像素原版，代码仅动态绘制：单一原版光标（字母区 `cursor.png` 16×16 圆角粗框红 `(255,8,8)`↔白 `(255,255,255)` 脉动 / 按钮列隐藏光标、对应按钮调色板 index14 描边混白闪烁；原版二维光标，方向键右移/左环绕进入按钮列，A 激活翻页 / 退格 / 确认，满 7 字自动跳 OK）、名字区 7 条下划线当前格 {2,3,2,1} 下沉摆动、▶ 箭头 {0,-4,-2,-1} 左右摆动、已输入名字按 8px 槽位用原版双色字形（主笔画 (99,99,99) + 阴影 (214,214,206)）绘制（三页键盘素材已去除烘焙选框，不再出现“两个光标”）；键盘左侧边框另有 `ns_kb_edge0/1/2.png`（3×76，逐像素取自真机帧 x17-19），绘制时先覆盖 `ns_background` 残留的蓝页蓝边、再画键盘贴图，使小写页（棕）/符号页（绿）左边框随页配色一致、无蓝色残留。命名框内的小人头像按主角性别切换：男孩（布兰登，绿发）用 `ns_background.png`，女孩（小遥，棕发+绿头巾）用 `ns_background_female.png`（仅 x48-63,y32-55 的 16×24 头像区与男版不同，逐像素取自真机 GIRL 命名帧；原版 `NamingScreen_CreatePlayerIcon()` 按 `playerGender` 建头像）。
  - **精灵**：`bs_birch.png`（博士）/ `bs_lotad.png` + `bs_lotad_2.png`（莲叶童子双帧待机动画，`lotad/anim_front.png` 裁切）/ `bs_brendan.png` + `bs_may.png`（主角）/ `bs_pokeball.png`（原版 `balls/poke.png` 三帧：闭合/张开/空白）/ `bs_ball_particles.png`（开球粒子 8×8 三帧 + 水平翻转，`particles.png` + `circle_impact.png` 调色板）。
  - **精灵球释放莲叶童子（原版 `pokeball.c::CreatePokeballSpriteToReleaseMon` 逐帧复刻，60fps 与 mGBA 同步抓帧逐像素对齐）**：球闭合悬停 32 帧 → `t=1..5` 张开帧、`t=6..11` 空白帧；16 个开球粒子自 `t=2` 每帧生成 1 个（角度 `i*32`、半径 `r=(age-1)*2`、`Sin/Cos` 8.8 整数、`sAnim_RegularBall` 帧序 0/1/2/0(hflip)/2/1），按原版 `SortSprites` 规则排序叠放（OAM priority/subpriority 同为 0 → 以 OAM Y 升序后→前绘制、同 Y 低槽位在前）；BG 调色板 5bit `BlendPalette` 白闪（`t=0..16` y=0→16、保持至 23、`t=24..38` 回落，只洗 BG 黑底/天空/平台/对话框/文字/箭头，OBJ 不洗白）；莲叶童子以 `BATTLER_AFFINE_EMERGE`（0x28→1.0 共 12 帧）弹出并沿 `gSineTable` 弧线 32 帧飞至 (100,75)，OBJ 调色板先全混向粉白 `RGB(31,22,30)`、`t=25..39` 逐帧 `coeff=clamp(39-t,0,15)` 恢复原色；落地后接原版 `DoMonFrontSpriteAnimation` 的 `ANIM_V_SQUISH_AND_BOUNCE` 挤压弹跳待机（`a=256-Sin(8k,32)` / `d=256+Sin(8k,32)`、`data3` 上升弧线、`k=0..48`）并按 GBA 仿射矩阵“屏幕→纹理”逐像素预渲染，两帧本体动画 57..111 帧切换。`{PAUSE 96}` 结束后句末 7×7 灰边红芯弹跳箭头首现（每 9 帧一档 `{0,1,2,1}`，位置 `(TEXT_X+行宽+1, TEXT_Y+5-档位)`），交互与自动翻页逻辑不变。
  - **原版 UI**：从 pokeemerald 导出的 `gba_font.png`（原版 latin_normal 像素字体图集，配 512 项字宽表 `gba_font_widths.json` 与字符映射 `gba_charmap.json`）、`ui_border.png`（`text_window/message_box.png` 的 40×24 9-slice：薄荷绿圆角边 + **白底**，配原版 `message_box.pal` 字色 `(99,99,99)`/阴影 `(214,214,206)`/红 `(231,8,8)`，全宽 240×48 贴底）、`ui_cursor.png` / `ui_ok.png` / `ui_back.png` / `ui_underscore.png`（命名画面按钮 / 下划线）。对话 / 性别 / 命名 / YES-NO 文字全部用原版字体逐字绘制并严格落在 9-slice 边框内；命名键盘为原版分组 4 行布局，三页按真机顺序 Upper（蓝灰底，按钮 lower）→ Lower（棕橙底，按钮 others）→ Symbols（绿底，按钮 upper，蓝底），三页键盘+按钮直接烘焙自真机帧 `ns_kb_page0/1/2.png`，右侧竖排翻页 / BACK 退格 / OK 确认三按钮各带 SELECT/B BUTTON/START 提示框，不与键盘重叠；性别切换时主角精灵布兰登↔小遥实时变化且保持显示。
  - **流程**：黑幕淡入 + 博士站平台 → 逐句对话（`Welcome` → `This is a POKéMON` 精灵球放出莲叶童子 → 长篇演讲 → `And you are`）→ 平台滑走 / 博士淡出 / 主角淡入 → `Are you a boy? Or are you a girl?` BOY/GIRL 菜单（切换主角精灵，保持 x=180 右侧原版位置）→ `What's your name?` 字母键盘命名（原版预设名建议 + 自定义输入）→ `So it's {PLAYER}?` YES/NO（NO 返回性别选择）→ `You're {PLAYER}` 平台滑回 / 博士回归（YES 后主角先淡出，不与博士同屏）→ `Are you ready?` 主角 affine 缩小下移（每帧 −2/256 共 48 帧 + y 下移 0.75px/帧）→ 淡出白进入主界面。
  - **分页对话**：按原版控制符 `\p`（换页清框）/ `\n`（同页换行）/ `\l`（换页保留上一行）拆页逐字显示，每页 ≤2 行、打完自动翻页；未打完按任意键立即补完，打完再按翻下一页；`get_page_count()` / `get_page_index()` 可查询。任意键 / 点击交互（性别、命名、确认）；`change_scene_on_start=false` 供测试；`player_configured` 信号传出性别与姓名。
- **原版地图漫游（`scenes/overworld.tscn`，`scripts/overworld.gd`）**：从 pokeemerald 反编译数据 1:1 还原的地图运行时（新游戏开场设置完成后自动从**未白镇 LittlerootTown** 开始；也可在主界面地图页按 **`W`** 或点击底部 **“W 漫游”** 按钮从当前选中地图进入；`Esc` 返回主界面并停回该地图页）。素材由 `tools/export_gba_overworld_assets.py` 导出：`assets/gba/overworld/atlases/<主>__<副>_b.png` / `_t.png`（75 组 × 底层/顶层 = 150 张，按 metatile layerType 分离）、`assets/gba/overworld/sprites/*.png`（162 张 object_event 精灵帧表，含 10 套主角形态，索引色转 RGBA）、`data/overworld/attributes.json`（241 种 metatile behavior + 3 主 tileset / 70 副 tileset 的 behavior / layer 数组 + 图集元数据）、`data/overworld/sprites.json`（width / height / frames / info，含 `OBJ_EVENT_GFX_VAR_x` 变量选图与回退）、`data/overworld/gfx_ids.json`（252 个 `OBJ_EVENT_GFX_*` 编号）；另有 `tools/export_overworld_wild.py` 导出 `assets/gba/overworld/pokemon/*.png`（386 张宝可梦菜单图标，32×64 两帧 32×32）与 `data/overworld/wild_spawns.json`（按原版相遇分布预计算的 1449 只野生精灵放置）；`tools/export_battle_sprites.py` 导出 `assets/gba/battle/mons/*.png`（386 正面 + 386 背面战斗大图）与 `data/battle/sprites.json`；`tools/export_door_anims.py` 导出 `assets/gba/overworld/doors/*.png`（51 种门动画，16×96 六帧纵向）与 `data/overworld/doors.json`（metatile→样式映射 53 条）。
  - **地图拼接**：当前地图 + 所有 `connections` 邻居按原版 `fieldmap.c` 偏移拼成同一世界（东 `(w, offset)`、西 `(-nw, offset)`、南 `(offset, h)`、北 `(offset, -nh)`）；世界外区域用当前地图 2×2 border 循环填充并取主 tileset 属性。
  - **地图切换**：走出当前地图边界且落入邻居范围 → 无缝重锚定到邻居局部坐标并重建世界（跑 `MAP_SCRIPT_ON_LOAD / ON_TRANSITION`、重生 NPC、更新高度）；`warp_events` 传送走 12 帧黑幕淡出 → 落到目标图 `warp_events[dest_warp_id]` → 12 帧淡入；朝北撞 `MB_ANIMATED_DOOR` 触发门传送，落回动画门自动向下走一格、非动画门（楼梯）/ 水门 / 深南 warp 按原版 `GetAdjustedInitialDirection` 固定朝南并自动向南走一格；站在 `MB_*_ARROW_WARP` 格上按箭头方向键即触发（TryArrowWarp）；踩到 `LADDER` / `ESCALATOR` / `NON_ANIMATED_DOOR` 等 warp 行为格自动触发。
  - **分层绘制**：按 `field_camera.c DrawMetatile` 的 layerType 规则：`NORMAL` 底层→物件之下（BG2）、顶层→物件之上（BG1）；`COVERED` 底层→物件之下、顶层也在物件之下（BG2，如桥面 / 高台）；`SPLIT` 底层→物件之下（BG3）、顶层→物件之上（BG1）。精灵按 Y 排序绘制，`elevation` ∈ {4,5,7,9,11,13,14} 的高优先级精灵（桥面等）画在顶层图集之上。
  - **空气墙**：完全复刻 `GetCollisionAtCoords`：border 不可通行 → blockdata `collision` 位 → 方向性阻挡 metatile 行为（`MB_IMPASSABLE_EAST/WEST/NORTH/SOUTH` 及 NE/NW/SE/SW / SOUTH_AND_NORTH / WEST_AND_EAST / SECRET_BASE_BREAKABLE_DOOR，同时检查离开当前格与进入目标格，查表顺序同 `gOppositeDirectionBlockedMetatileFuncs` / `gDirectionBlockedMetatileFuncs`）→ `elevation` 不匹配（0=过渡高度兼容一切）→ 其他 NPC 占位（高度兼容时阻挡）。普通移动严格 16 帧 / 格，按住 Shift 在 `allow_running` 地图 8 帧 / 格。
  - **事件触发**：`coord_events` 的 `trigger` 在落到该格时判定 `elevation==0 || ==玩家高度` 且 `变量值 == var_value` 即执行脚本；`bg_events` 的 `sign` 在面向该格按 A 且 `player_facing_dir` 匹配（NORTH/SOUTH/EAST/WEST/ANY）时执行；面向 NPC 按 A 执行其 `object_events.script`（NPC 转向玩家）；脚本全部接入现有 `ScriptVM`（`msgbox` 文本按宽度自动折成 ≤2 行 / 页，9-slice 原版白底绿边边框 + GBA 像素字体，A 翻页；`multichoice` / YES-NO 选择框光标选择、A 确认、NO 分支 / YES 后续分支正常，变量与旗标回写同步）。
  - **NPC 放置**：按 `object_events` 生成（`graphics_id` 解析 `OBJ_EVENT_GFX_VAR_x` → `VAR_OBJ_GFX_ID_x` 变量；`flag` 在 `_flags` 中则隐藏，地图脚本改旗标实时刷新）；初始朝向与移动类型支持 `LOOK_AROUND`、`FACE_UP/DOWN/LEFT/RIGHT`（含 AND_* 双朝向随机）、`WANDER_AROUND / WANDER_UP_AND_DOWN / WANDER_LEFT_AND_RIGHT`、`WALK_*_AND_*` 往返、`ROTATE_CLOCKWISE / COUNTERCLOCKWISE`、`COPY_PLAYER(_OPPOSITE)`、`WALK/JOG_IN_PLACE_*` 原地动画、`INVISIBLE`；游走受 `movement_range_x / y` 约束且按碰撞 / 地形 / 玩家占位判定。
  - **野生精灵分布与放置**：研究原版 `data/wild_encounters.json` 与 `src/wild_encounter.c`：116 张地图有遇敌表（草地 87 / 水面 55 / 钓鱼 53 / 碎岩 6），槽位概率草地 12 槽 `20/20/10/10/10/10/5/5/4/4/1/1`、水面 5 槽 `60/30/5/4/1`、钓鱼 10 槽 `70/30 | 60/20/20 | 40/40/15/4/1`；原版在踩到 `HAS_ENCOUNTERS` 格时按 `Random() % 2880 < encounterRate × 16` 判定遇敌（rate=20 约 11.1%/步，上限 2880；前 4 步免疫，metatile 行为变化时 60% 允许再判定），陆地要求 `!SURFABLE`、水面要求 `SURFABLE`。`tools/export_overworld_wild.py` 按遇敌格（陆地 `MB_TALL_GRASS` / `MB_LONG_GRASS` / `MB_DEEP_SAND` / `MB_CAVE` 等；水面 `MB_POND_WATER` / `MB_DEEP_WATER` / `MB_OCEAN_WATER` 等）预计算 **1449 只可见精灵**（陆地 1032 / 水面 264 / 钓鱼 153）：陆地 12 槽各 1 只、水面 5 槽各 1 只、钓鱼三档竿各取概率最高槽位 1 只（破旧/好/厉害钓竿）；选位优先与已有精灵切比雪夫距离 ≥ 3（32×32 图标不重叠），不足放宽到 ≥ 2 或相邻，避开物件 / warp / 事件格，坐标与等级由地图名种子确定可复现；Route130 无陆地遇敌格、ShoalCave LowTide 两室无水面遇敌格（3 条 skipped），AbandonedShip 走廊等小图截断 1 只。运行时进入地图 / 传送 / 跨界后按当前地图生成野生实体，使用 386 张原版菜单图标（32×64 垂直两帧 32×32，每 32 帧切帧，画在草丛顶层之上，不做碰撞占位）；面向野生精灵按 A 弹出原版文本 `Wild {SPECIES} appeared!`，记录最近遭遇并同步 `ScriptVM.wild_battle`；`get_wild_spawns / get_wild_count / get_wild_table / get_wild_stats / get_wild_encounter / trigger_wild_encounter / get_wild_icon_path` 供调试与测试。
  - **明雷 / 暗雷开关（`V` 键）**：默认**明雷**（地图上显示 1449 只预放置的可见精灵，面向按 A 交互）；按 `V` 切换为**暗雷**（原版：隐藏全部可见实体，改为走遇敌格按原版概率随机遇敌，顶部提示 `WILD HIDDEN`）。暗雷判定完整对齐 `src/field_control_avatar.c` 与 `src/wild_encounter.c`：落到遇敌格（陆地 `!SURFABLE` + HAS_ENCOUNTERS / 水面 `SURFABLE` + HAS_ENCOUNTERS）→ 前 4 步免疫（`sWildEncounterImmunitySteps` 递增）→ metatile 行为与上一格不同时 60% 放行（`AllowWildCheckOnNewMetatile`：`Random() % 100 < 60`）→ `WildEncounterCheck`：`rate × 16`（上限 2880），`Random() % 2880 < rate × 16`（rate 20 ≈ 11.1%/步）→ 槽位按 0–99 累计概率选（陆地 12 槽 / 水面 5 槽）→ 等级在槽位 `min..max` 闭区间随机 → 弹出同一原版文本 `Wild {SPECIES} appeared!` 并记录 `_last_wild_encounter`、同步 `ScriptVM.wild_battle`；遭遇后免疫计数归零。地图加载 / 传送 / 跨界时重置免疫与上一格行为。切换开关 API：`set_wild_mode("visible" | "hidden")`（别名 `light / dark / 明雷 / 暗雷`）、`toggle_wild_mode()`、`get_wild_mode()`；测试用固定随机序列 `set_wild_rolls([...])` / `clear_wild_rolls()`、纯判定 `evaluate_wild_encounter(cur_behavior, prev_behavior)`、`get_wild_immunity_steps()`。调试 HUD 末尾追加模式 `VIS` / `HID`，暗雷模式不画青色方框与精灵。
  - **遇敌率修正（自行车 / 香水 / 首宠）**：对暗雷判定中的原版 `WildEncounterCheck`（`rate×16` → 自行车 `×80/100` → 笛旗标 `FLAG_SYS_ENC_UP_ITEM` 加算 `+er/2`（白笛 ×1.5）/ `FLAG_SYS_ENC_DOWN_ITEM` 折半（黑笛 ×0.5，UP 优先）→ 首宠携带 `ITEM_CLEANSE_TAG` `×2/3` → 首宠特性（Stench `÷2` / Illuminate `×2` / White Smoke `÷2` / Arena Trap `×2` / Sand Veil 且 `WEATHER_SANDSTORM` `÷2`）→ 封顶 2880 → `Random() % 2880 < er`）与 `TryGenerateWildMon`（磁力 Magnet Pull 钢 / 静电 Static 电：50% 概率改从对应属性槽位随机选；等级取槽位区间后按首宠 Hustle / Vital Spirit / Pressure 50% 取 max、否则区间值减 1；喷雾 `VAR_REPEL_STEP_COUNT>0` 时野怪等级 `<` 队首存活非蛋宝可梦等级则不遇敌；锐利目光 Keen Eye / 威吓 Intimidate 且首宠 >5 级、野怪 ≤ 首宠−5 时再掷 50% 跳过）全部按原版整数运算复刻。自行车状态 `player_bike`（`none` / `mach` / `acro`，`set_player_bike()` / `toggle_bike()`，快捷键 **`B`** 开关并提示 `BIKE ON` / `BIKE OFF`）；香水道具 `use_encounter_item("WHITE_FLUTE" | "BLACK_FLUTE" | "REPEL" | "SUPER_REPEL" | "MAX_REPEL")`（白笛 / 黑笛写旗标、喷雾写 `VAR_REPEL_STEP_COUNT` 100 / 200 / 250；每走一步 −1，归零当步弹出原版提示 `REPEL's effect wore off…` 并跳过该步遇敌检查）；首宠通过 `set_player_party([...])`（`{species, level, item, ability?, hp?, egg?}`，与 `ScriptVM.party` 同步，脚本 `givemon` 获得的宝可梦也会成为首宠；特性缺省取物种第一特性，可用 `ability` 覆盖）；天气 `set_weather("WEATHER_SANDSTORM")`（与 `ScriptVM.weather` 同步，脚本 `setweather` 生效）；`get_encounter_rate(rate)` 返回修正后的遇敌率数值（含封顶）便于核对。
  - **场地玩法（自行车骑行 / 跳台 / 冲浪 / 钓鱼）**：在野生遇敌之外，按原版 `field_player_avatar.c` / `event_object_movement.c` / `metatile_behavior.c` / `wild_encounter.c` 补齐四类行为，主角形态贴图由 `tools/export_player_forms.py` 从原版 `people/{brendan,may}/` 导出（男女各 5 套）。
    - **自行车骑行**：`B` 开关 Mach / Acro Bike，除遇敌率 ×80% 外，骑行时切换对应贴图并把移动速度提升到 4 / 3 像素每帧（普通 1、跑步 2）。
    - **跳台翻越**：站在 `MB_JUMP_{N/E/S/W}`（id 56–59）格朝对应方向走出触发 2 格跳跃（`PlayerJumpLedge` / `JUMP_DISTANCE_FAR`），沿用普通行走贴图与 `Go<dir>` 行走帧（迈步/并脚，每 pose 8 帧）+ 抛物线弧顶动画（16 帧）跨过前方 1 格（原版 `InitJumpRegular` 只切行走动画，不切 `field_move` 取精灵球动作）；落点不可通行 / 被 NPC 占据则不跳。`MB_WALK_{N/E/S/W}`（64–67）/ `MB_SLIDE_{N/E/S/W}`（68–71）格站立后自动强制前进（冰面 SLIDE 禁用角色动画），对齐原版 `TryDoMetatileBehaviorForcedMovement`。
    - **冲浪**：在陆地面向 `SURFABLE` 水面按 `A` 上浪（切换 `SURFING` 贴图并在脚下绘制坐骑宝可梦），在水面朝可站立陆地按 `A` 下浪；冲浪状态忽略水面高度差可自由进出水域，踩水遇敌沿用暗雷 `water_mons` 判定。坐骑默认取队伍首只水属性宝可梦，无队伍时 WAILMER；`set_surf_mon(species)` 指定、`set_surfing(bool)` / `get_surfing()` 控制。
    - **钓鱼**：面向 `IsSurfableFishableWater`（池塘 / 深水 / 海面 / 水流）按 `F` 抛竿（或 `start_fishing()`），三档钓竿 `old_rod` / `good_rod` / `super_rod`（`set_fishing_rod()` 或按 `F` 前设置）。判定对齐原版 `Task_Fishing`：抛竿 → 等待 `minRounds`（旧 1 / 好 2 / 超 3，加随机）→ 咬钩判定（首宠 Illuminate 85% / 其余 50%）→ 顶部提示 `OH! A BITE! PRESS A`，窗口内按 `A` 收竿（`reel_in()`）→ 从该竿档 `fishing_mons` 按累计概率选槽位与等级 → 触发 `Wild {SPECIES} appeared!` 并同步 `ScriptVM.wild_battle`；错过窗口为 `It got away…`、未咬钩为 `Not even a nibble…`。测试用 `set_fishing_rolls([...])` / `clear_fishing_rolls()` 固定随机。`get_field_state()` 汇总四套玩法状态，`force_player_tile(tile)` 供测试定位。
  - **碎岩（Rock Smash）**：地图上的碎岩是 `OBJ_EVENT_GFX_BREAKABLE_ROCK` 对象事件（如 Route111 (18,101)/(19,100)），面对岩石按 `A`（`interact()` → `use_rock_smash()`）播放原版 `sAnim_RockBreak` 4 帧破碎动画（8 tick/帧、共 32 tick，动画期间 `LockPlayerFieldControls` 冻结玩家），结束后写岩石 flag 隐藏对象并按该地图 `rock_smash_mons` 表判定遇敌：对齐原版 `RockSmashWildEncounter` 的 `WildEncounterCheck(rate, ignoreAbility=TRUE)`（rate×16/2880，自行车 ×80% / 白黑笛 / 洁净符修正但跳过首宠特性）→ `WILD_AREA_ROCKS` 5 槽 `[60,30,5,4,1]` → 等级区间 → 喷雾 / 锐利目光过滤；命中则触发 `Wild {SPECIES} appeared!` 并复用战斗场景衔接（`method=rock_smash`），未命中弹 `Nothing happened.`。未学会碎岩（`set_has_rock_smash(false)`）时拒绝。接口：`set_has_rock_smash / get_has_rock_smash / use_rock_smash / is_rock_smashing / get_rock_smash_state / set_rock_smash_rolls / clear_rock_smash_rolls`。
  - **门开合进场动画（`tools/export_door_anims.py` / `data/overworld/doors.json`）**：从原版 `graphics/door_anims/*.png` 导出 **51 种门动画**（16×96 六帧纵向，索引色转 RGBA），解析 `sDoorAnimGraphicsTable` + `metatile_labels.h` 生成 53 条 metatile→门样式映射。撞动画门（`MB_ANIMATED_DOOR`）时按原版 `Task_AnimateDoor` 播放 12 tick 三相位开门动画（`sDoorOpenAnimFrames` 的 block (0,1)/(2,3)/(4,5) 覆盖门上下两格 metatile，门属 BG 层、角色绘制其上），开门完成再淡出传送；落到动画门格则淡入后播关门反向动画再自动步出。门样式按落点 metatile 匹配（mt=33→general、97→poke_center、584→littleroot 等），缺失时按上方格兜底再回退 general。`set_door_animation_enabled(false)` 可关闭以走旧版直接淡出；接口 `get_door_anim_state / get_door_style_for_tile / get_door_style_count`。
  - **战斗进场与战斗流程（`scenes/battle.tscn` / `scripts/battle.gd`）**：野外遇敌（明雷交互 / 暗雷踩草 / 钓鱼咬钩）在真实游戏流程下（`change_scene_on_close=true`）于 `Wild {SPECIES} appeared!` 对话结束后切入独立战斗场景，战斗结束按结果带队伍 / 经验返回原地图原坐标。战斗逻辑复用已有的 `BattleCalc` / `BattleSim` / `BattleItems` / `BreedingCalc`（伤害公式、命中、状态、能力等级、属性相性 17×17、特性、携带物、捕获与经验全部第三世代规则）——这些是主界面「战斗计算器 / 模拟器」共用的同一套实现。
    - **进场转场**：按原版 `battle_transition.c` 的 `B_TRANSITION_ANGLED_WIPES / CLOCKWISE_WIPE / GRID_SQUARES` 三种随机斜条纹 / 顺时针 / 网格擦除（72 帧，中央闪现敌方剪影），`set_foe()` / `transition_kind` / `transition_seed` 控制。
    - **战斗 UI（原版素材）**：`tools/export_battle_ui.py` 导出 pokeemerald 原版界面素材——10 种战斗环境背景（`battle_environment/<env>` 的 tiles + map.bin 两个 32×32 screenblock + 三 bank 调色板预渲染为 240×112，并额外渲染 `anim_tiles.png` + `anim_map.bin` 前景层 `<env>_fg.png`）、三页 BG0 文本框背景（`textbox.png` + `textbox_map.bin` + `textbox_0/1.pal` 渲染出消息框 / 行动菜单 / 招式菜单 240×48 底图）、`healthbox_singles_opponent/player.png`、双打 `healthbox_doubles_opponent/player.png` 与 `frameend` 等、`hpbar.png` / `hpbar_anim.png` / `expbar.png`（按原版 48px/64px 8px 分段拼条，HP >50% 绿 / >20% 黄 / 否则红）、`window_frame.png` 九宫格窗口边框、`latin_small` 小号字体、原版精灵球投掷/开启帧、`weather/` 天气粒子。绘制按原版站位：血条框单打敌方中心 (44,30)、我方 (158,88)（64px OAM 中心转左上角 → 12,14 / 126,56）；精灵大图中心 = `sBattlerCoords`（单打我方 (72,80) / 敌方 (176,40)）+ `back/front y_offset`，我方再 +8 并封顶 104、敌方扣 `elevation`（浮空物种上移），64×64 OAM 取 -32 得左上角——TREECKO 背面 (40,62)、POOCHYENA 正面 (144,20)，修复此前我方精灵位置偏高被平台边缘截断的问题；消息框白字灰紫阴影，窗口菜单深灰字浅灰阴影，招式菜单 2×2 招式名 + 右侧 PP/属性面板，背包 / 队伍弹窗复用原版窗口九宫格。宝可梦正面 / 背面大图各 386 张，由 `tools/export_battle_sprites.py` 导出。
    - **双打（2v2）**：`doubles=true`（或 `battle_encounter` 传 `doubles/foe_team`）时改用 `BattleSim2`：4 只精灵按原版双打 `sBattlerCoords`（我方左 (32,80) / 敌左 (200,40) / 我方右 (90,88) / 敌右 (152,32)）站位，4 个原版双打血条框（玩家左/右中心 (159,76)/(171,101)、敌方左/右 (44,19)/(32,44)，可视内区 100×26，名字 / 等级 / 48px HP 条，无经验条）；我方两只依次选指令，单体招式在 2 只敌存活时进入 `target_select` 目标选择（红色倒三角指示，←→ 切换、A 确认、X 返回），范围 / 全场 / 自身招式自动结算；AI 为两只敌方各自选招，日志逐条播放；双打中禁止换宠与投球，训练家双打不可逃跑；全部倒下后结算胜利 / 失败与经验。
    - **天气**：`battle_weather`（`sun/rain/sandstorm/hail` 或 `WEATHER_*`）归一化后带入 `BattleSim` / `BattleSim2` 的 `weather/weather_turns`（影响伤害、天气特性与回合末结算），并在场景绘制叠加原版天气粒子：雨丝 `rain.png`（6 帧 16×32 斜落）、沙暴 `sandstorm.png`（5 帧 64×16 横向流沙）、冰雹 `snow0/1.png`（飘雪）、晴天暖色滤镜；野外进入战斗时 `overworld._battle_weather_for_encounter()` 仅把暴雨 / 沙暴 / 冰雹等具战斗效果的天气写入 `battle_encounter.weather`。
    - **训练家立绘**：`tools/export_trainer_pics.py` 解析原版 `trainers.h` / `front_pic_tables.h` 导出 93 张正面立绘与 8 张背面多帧条带（brendan / may 等 64×256 四帧循环）及 `data/battle/trainer_pics.json`（855 名训练家 → 正面立绘）；`trainer_id` 设置后出场按原版流程显示敌方训练家正面（左上 (144,8)，中心 176,40）与玩家背面（左上 (48,48)，中心 80,80，4 帧动画），文本为 `{TRAINER} wants to battle!` → `{TRAINER} sent out ...!` → `Go! ...!`。
    - **背包 / 精灵（队伍）界面（原版素材）**：`tools/export_battle_menu.py` 导出原版 `graphics/bag`（`menu.png` + `menu.bin` + `menu_male.pal` 预渲染为 240×160 整屏、背包 6 口袋帧）、`graphics/party_menu`（`bg.png` + `bg.bin` 预渲染底图、`slot_main` / `slot_wide` / `slot_wide_empty` 按原版调色板 ID 渲出普通 / 选中 / 濒死 / 选中濒死 4 套槽位框、32×64 精灵球两帧）、`graphics/items`（经 `item_icon_table.h` 解析共享图与独立调色板，导出 310 个 24×24 道具图标）、`graphics/pokemon/*/icon.png` + `icon_palette_{0,1,2}.pal`（386 只 32×64 两帧小图标）、`latin_narrow.png` 窄体字图集与 512 项字宽。战斗中按 A 进入 BAG / POKéMON 即整屏切换为原版布局：背包为原版 5 口袋整屏（←→ 循环 ITEMS / POKé BALLS / TMs & HMs / BERRIES / KEY ITEMS，各口袋独立记忆光标）：条纹底图 + 顶部米黄页签写当前口袋名（黑字金影）+ 页签两侧红色弯曲切换箭头 `bag_arrows.png` @ (20,8)/(92,8) + 5 个口袋指示点（`pocket_dot_on.png` 当前口袋红色方块覆盖在底图 5 个浅黄点位置 (40+8p,24)）+ 左侧 64×64 当前口袋背包图案（`bag_pockets.png` 帧 0..4；女角色改用绿色款 `bag_pockets_female.png` / `bag_items_female.png`，随战斗玩家背面精灵性别选择，原版 `gBagFemaleSpriteSheet`）+ 选中道具图标 (8,72)（原版 32×32 OAM 中心 (24,88) 左上取图）+ 右侧 8 行列表（首行 y=17、行高 15、文字 x=120；窄体字行名：树果口袋 `No.xx 名称`、TMs & HMs 口袋 `TM01 招式名`、其余原名；右侧 ×数量右对齐 231（KEY ITEMS 不显示）、▶ 黑色光标 @112、超过 8 项时列表窗上下居中显示原版红色弯曲滚动箭头 @ (164,4)/(164,140)）+ 下方说明框（`desc_en` 自动换行，起点 (3,105)）；树果口袋按 A 打开原版 **BERRY TAG（树果介绍）** 界面：背景按原版三层合成——BG3 整屏 tile 0x42 蓝纹底（男性 bank 4：浅蓝 106,180,213 / 深蓝 41,123,164 横纹，`berry_tag_floor.png` 平铺）+ BG2 标签卡（`berry_tag.bin` 索引 0 透明露出蓝纹底）+ BG0 米黄 `BERRY TAG` 标题块与棕色标题条，再叠白色名称/尺寸硬度/说明窗（`berry_tag_bg.png` 240×160），不再有黑块+ 64×64 树果大图 (24,32) + `No.%02d 名称` (88,33) + `SIZE / 值` (88/128,57) 与 `FIRM / 值` (88/128,73)（尺寸按原版 PrintBerrySize：`size*1000/254` 取整，末位 >4 进位，格式 `%d.%d`，0 显示 `???`；硬度 0 显示 `???`）+ 5 个口味椭圆环（`flavor_circle.png` 中心 x=64/104/144/184/224、y=116，有该口味才显示）+ 底部两行原版说明 (32,113)/(32,129)，↑↓ 在同一树果口袋内切换树果（边界停住，同步列表光标；切换复刻原版 16 帧整屏滚动过渡：BG1 白窗 + BG2 标签卡用 240×256 透明滚动层 `berry_tag_scroll.png` 按 256px 高地图每帧滚 16px 循环、透明处透出固定蓝纹底、BG0 标题条固定置顶、树果与口味环精灵同步移动、文字按原版阈值 48/64/80/96/112/128/144/160/176/192 逐项清空/刷新，过渡期间不响应输入），A / B 返回背包；队伍界面为 6 槽位（左大框 80×56 在 (8,24)、右侧 5 条 144×24 在 (96,8+24i)），槽内按原版 `sPartyMenuSpriteCoords` 绘制精灵球（32×32，先画在图标下方）与 32×32 宝可梦小图标，文字白字灰阴影：名字、Lv、HP 数字（hp/max）与 48×3 HP 条（>50% 绿 / >20% 黄 / 否则红），空位画空槽框，战斗在场槽位取实时 HP 与名字，其余槽位缺省数据经 `BattleSim._make_mon` 补算；底部紫色按钮写 CANCEL；TMs & HMs 口袋的 HM 行按原版在行首绘制 `hm.png` 16×16 图标（屏幕 (120, 16+15j)），文字为 1 位 HM 编号 + 招式名（TM/树果行 `No.xx 名称`），HM 与 KEY ITEMS 等重要道具不显示数量；已注册道具（`bag_register(key)`，原版 `registeredItem`）在不显示数量的口袋行末绘制 `select_button.png` 24×16 SEL 图标（窗口内 (96, y-1) → 屏幕 (208, 16+15j)）。
    - **精灵操作菜单 / 精灵详情（SUMMARY）界面（原版素材与窗口模板）**：`tools/export_battle_summary.py` 由原版 `graphics/summary_screen/{tiles.png,page_*.bin,move_select.png}` 渲染三页 240×160 底图 `bg_{info,skills,moves}.png`（tiles 8 个 16 色 bank 按 tilemap bits 12-15 取色、索引 0 填 backdrop 米绿 (180,180,115)）、`graphics/types/*.png` 导出 18 个 32×16 属性标签、`a_button.png` / `b_button.png` 16×16、`move_sel_left/mid/right.png`（原版 move_select 帧 4 / 帧 5 / 水平翻转帧 4，红橙 (255,82,49) 16×16）。队伍界面按 A 弹出原版战斗操作菜单（`sPartyMenuAction_ShiftSummaryCancel` → SHIFT / SUMMARY / CANCEL，单只或双打 SUMMARY / CANCEL；内容区 (152,(19-2n)·8) 80×16n、8px 标准窗口边框外扩、内部近白 (248,248,248)、`▶` 光标在内容左缘、条文字深灰 (96,96,96) + 浅灰影 (208,208,200)（`sFontColorTable[3]`）、B 取消）。选 SUMMARY 进入详情四页（INFO / SKILLS / BATTLE MOVES / CONTEST MOVES）：全部按原版窗口模板坐标以透明文本窗直接叠在底图上（页眉标题白字灰影、右上 `A CANCEL` / `A INFO` 按钮与黑字提示、4 个分页圆点中当前页白芯亮边其余深芯）、文字配色按窗口调色板 bank6/7/8（`sTextColors`：黑字浅灰影 / 白字灰影 / 蓝系♂、粉系♀ / 青·粉系 OT 名 / 红系性格 / PP 四档黄橙红灰）；三页共用左侧肖像（64×64 大图 (8,32)、`No.xxx` 图鉴号、72px 昵称、`/物种` + `Lv` + ♂/♀、16×16 收服球 (8,128)）；INFO 页 OT/ 名字（按 OT 性别青/粉）与右对齐 232 的 `IDNo.xxxxx`、`TYPE/` 黑字 + 双属性 32×16 图标 (120/160,48)、ABILITY 特性名白字 (88,73) 与英文说明 (88,89)、TRAINER MEMO 性格红字橙影（`{COLOR LIGHT_RED}{SHADOW GREEN}`）+ `met at Lv.x.`（等级数字红字橙影）；SKILLS 页 ITEM / RIBBON 居中黑字、STATS 两列白字标签与黑字数值（HP `cur/ max` 3 位槽右对齐 174，攻击 / 防御右对齐 174，右列 SP. ATK / SP. DEF / SPEED 右对齐 236）、EXP. POINTS / NEXT LV. 标签与右对齐 236 的数值、底部 8 个 8×8 图块 64 tick 经验条（紫框 / 白高光 / 明暗交替条纹填充与空槽）；MOVES 页 4 行招式（属性图标 32×16 (85,32+16i)、白字招式名 (120,y)、`{PP}` 连字（额外符号区 glyph 0x106 宽 10）+ 两位槽 `cur/max` 右对齐 236 并按 PP 剩余档位着色、空槽 `-` / 灰色 `--`）、10 段 16px 红橙选中框（x 81..241）、EFFECT 窗 POWER / ACCURACY 白字标签 (8,121)/(8,137) 与右对齐 79 的黑字数值（威力 <2 或命中 0 显示 `---`）、DESCRIPTION 黑字两行说明（`description` 的 `\n` 转真换行、`'`→`’`）；MOVES 页与 CONTEST MOVES 页均按原版 `ClearWindowTilemap(PSS_LABEL_WINDOW_PORTRAIT_SPECIES)` 隐藏 `/物种`、Lv、性别与精灵球，避免与 POWER / ACCURACY / APPEAL 面板重叠；**CONTEST MOVES 页**（原版第四页 `PSS_PAGE_CONTEST_MOVES`，标题 `CONTEST MOVES`、右上 `A INFO`、4 个分页圆点）：共用 `sPageMovesTemplate`（4 行招式名、`{PP}` 连字与 PP 四档色、10 段红橙选中框、空槽 `-` / 灰 `--`），每行左侧显示 `gContestMoves[move].contestCategory` 对应的 32×16 分类图标 (85,32+16i)（COOL / BEAUTY / CUTE / SMART / TOUGH），左下 APPEAL / JAM 白字灰影标签 (8,121)/(8,137) 与 4×2 心形槽（x=48..80，y=120 / 136，空心底图已烘焙，选招按 `gContestEffects[effect].appeal|jam` 除以 10 叠画填心贴图，`0xFF` 全空），DESCRIPTION 窗两行黑字浅灰影显示原版 `gContestEffectDescriptionPointers` 竞赛效果说明；**缎带详情（RIBBONS）**：SKILLS 页 RIBBON 槽显示 `RIBBONS: {n}`（无则 `NONE`），按 A 打开独立子界面——米绿底 + 近白内容框 + 绿色标题条（`RIBBONS`、`昵称 LvN`、`B` `BACK`）、6 列 × 2 行 32×32 缎带大图标网格（每页 12 枚，选中格浅黄底 + 红橙 (255,82,49) 2px 框，超过 12 枚显示分页圆点）、底部 cream 面板显示选中缎带大图标 / 红字橙影名称 / `n/total` / 最多两行原版说明，无缎带显示 `No ribbons.`；方向键左右顺序切格、上下换行（+6）跨页、B / A 或 X 返回；队伍条目的 `ribbons` 字段接受原版 KEY（`CHAMPION_RIBBON` 等 32 个）、简写（`COOL SUPER` 等）、数字 ID（0..31）或字典开关，按原版 ID 排序；**叫声**：进入详情（及切换查看对象）时按原版 `PlayMonCry` 加载 `pokemon.json` 的 `cry.file`（`data/cries/*.wav`，8 位无符号 PCM 转有符号 `AudioStreamWAV` 单次播放，缓存复用），退出详情停止；数据 `_summary_mon_data(slot)` 在场取 `_battle["a"]` 实时数据，其余经 `BattleSim._make_mon` 补算并用 `_party_slot_info` 的 HP（含 0 血）、道具 / 性格 / 招式 PP / 经验 / 特性说明来自 `pokemon.json` 与 `items.json`（显式 `moves` 字段优先）；`get_battle_state()` 增加 `party_action / party_action_cursor / summary_page / summary_slot / summary_move_cursor / summary_ribbon_detail / summary_ribbon_cursor / summary_cry / summary_cry_species / summary_cry_playing / summary_cry_play_count`。
    - **NPC / 地图事件 / 定点精灵（四十九补齐）**：`overworld` 支持地图脚本条件表 `MAP_SCRIPT_ON_FRAME_TABLE`（每帧检查首个匹配项，如 Route101 的 `VAR_ROUTE101_STATE` 0→1 与 `FLAG_HIDE_MAP_NAME_POPUP`）、`MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE`（落图执行，如未白镇 2F 的秘密基地装饰初始化）与 `ON_RESUME`；交互 / 走格脚本启动时写入 `VAR_FACING`（DIR_SOUTH=1/NORTH=2/WEST=3/EAST=4）与 `VAR_LAST_TALKED`（object index+1），VM `CONST_VALUES` 补齐 `DIR_*` / `B_OUTCOME_*`；VM 的 `applymovement / setobjectxy / addobject / removeobject / showobjectat / hideobjectat` 改动回写主世界 `_npcs`（支持 `LOCALID_*` 与数值 localId），地图脚本 `setobjectxyperm` 在生成 NPC 时生效；`TRAINER_TYPE_NORMAL` 训练家按 `trainer_sight_or_berry_tree_id` 视线主动触发 `trainerbattle_*`；`bg_events` 的 `hidden_item` 已导出 `item/flag`（112 条 / 40 张地图）并可按 A 拾取设 flag。脚本内 `trainerbattle_*` 与 `setwildbattle + dowildbattle / BattleSetup_StartLegendaryBattle / StartRegiBattle` 通过 `ScriptVM.battle_requests` + `GetBattleOutcome` 接入真实战斗遭遇（`overworld._build_battle_encounter`），战斗结束恢复野外；`battle.gd` 按 `trainer_id` 从 `data/trainers.json` 读取完整队伍（最多连续多只，倒下自动换上下一只，全部击败才结算胜利；双打取 `double_battle` 队伍前两只），个体值按原版 `iv×31/255` 换算并保留自定义招式；战斗返回后 `_battle_entered` 重置，避免第二次遇敌不再切场景。
    - **系统层规则与运行时（五十）**：`scripts/game_systems.gd` 实现原版规则并在 `overworld.gd` 接入（`_vm_state_for` 现携带 `bag` / `money`，避免脚本启动时背包被清空）。**时钟**：`clock_set / tick / advance_minutes`，主世界实时走时（每 60 秒 1 分钟），VM `initclock / gettime / dotimebasedevents` 读写 `VAR_0x8000..8002`。**电脑与箱子**：14 个 30 格盒子，`pc_deposit / withdraw / move / release / rename_box`，VM `ShowPokemonStorageSystemPC / PlayerPC / BedroomPC` 钩子。**树果**：`berry_plant / water / tick / pick` 按原版 4 阶段×`stage_duration` 小时、每阶段可浇水一次、产量按浇水数在 `[min_yield,max_yield]` 取，VM `setberrytree`（`BERRY_STAGE_*` 显式映射阶段）与树果 special 钩子（读取 / 种植扣背包 / 浇水 / 采摘 / 清除）接入 NPC 果树，主世界按分钟推进。**孵蛋与培育屋**：`egg_cycles×255` 步、火焰之躯 / 熔岩铠甲每步 -2、等级 5 孵化，VM `GetDaycareState / GetDaycareMonNicknames / StoreSelectedPokemonInDaycare / ChooseSendDaycareMon / GiveEggFromDaycare / RejectEggFromDayCare` 等钩子。**方块制作与选美**：`blender_brew` 按原版 `CalculatePokeblock`（10 位四舍五入、同种树果 → BLACK、feel 公式）与 `pokeblock_feed`（美丽 / 饱腹 / sheen）；`contest_run` 五类华丽大赛评级与缎带。**闪光**：`shiny_value = hi^lo^hi^lo < 8`、`make_personality / ensure_mon_identity`。**交换 / 联机对战 / 混合存档**：`ingame_trade` 四条原版 NPC 交换、`link_trade` 双向交换、通信进化（`trade` / `trade_item`）、`mix_records` 合并记录，VM `DoInGameTradeScene` 钩子。**野生特区（Safari）**：500 步 / 30 球 / 入场 500 元 / 需 `POKEBLOCK_CASE`，投饵降逃跑率、投石提高（`safari_flee_chance`），战斗场景 `safari_battle` 模式扣球并回写结果；VM `EnterSafariMode / ExitSafariMode`。**船票 / 小岛 / 轮船**：`ferry_destinations` 按船票（含 `SS_TICKET` / `EON_TICKET` / `AURORA_TICKET` / `OLD_SEA_MAP` / `MYSTIC_TICKET`）与通关状态列出目的地；S.S. Tidal 205 步航行与到港（`sstidal_begin / step / arrival`，VM `SetSSTidalFlag / ResetSSTidalFlag / ScriptMenu_CreateLilycoveSSTidalMultichoice / GetLilycoveSSTidalSelection`）。**开拓区 / 对战帐篷 / 解密小屋**：`frontier_record / add_bp / take_bp`、`tent_battle` 设施对战、`trick_house_complete / claim_reward`。**密语机制**：`mystery_redeem` 兑换码发奖，VM `SetMysteryEventStatus` 与 `mystery_event_status`。**地图机关与障碍**：VM `setfieldeffectargument / dofieldeffect` 驱动主世界场地效果钩子——居合斩砍树（隐藏对象 + 置 flag）、碎岩（`BREAKABLE_ROCK` 隐藏）、怪力推石（更新对象格）、秘密之力、`PCTURN_ON/OFF`、`DESTROY_DEOXYS_ROCK`、`POKECENTER_HEAL`；**缆车**：`CableCarWarp` 按 `VAR_0x8004` 往返 Route112 / MtChimney 站（`CableCar` 动画状态）。**存档读写**：`write_save / read_save / delete_save / list_saves`（`user://saves/slot_N.json`，主世界 `system_save_game / load_game` 恢复队伍、背包、金钱、系统状态并可选落图）。**训练家 AI**：`battle.gd` 按 `trainers.json` 的 `items` 构建敌方背包，按血量 / 异常选择恢复药水（`_trainer_item_action`，BOSS 100% / 普通 75% 触发），`BattleSim.ai_choose_move` 新增 `smart / aggression / chaos` 参数并按训练家职业注入个性化策略（`_trainer_ai_opts`）。**e 卡训练师**：按要求排除 eReader 训练师数据接口，未实现。
    - **e 卡训练家 / 联机对战 / 初始宝可梦 / 完整流程（五十一）**：`data/ecard_trainers.json` 64 张 e 卡接入（`system_ecard_list / card / scan / clear / scanned / visiting / battle`，最多保存 8 张并淘汰最旧；`party_first` 后 3 只 / `party_second` 前 3 只，等级取队伍最高等级、IV 31、保留携带物）；原版神秘事件屋脚本钩子全套绑定（`ValidateEReaderTrainer / BufferEReaderTrainerName / CopyEReaderTrainerGreeting / SetEReaderTrainerGfxId / frontier_checkvisittrainer / trainerhill_getusingereader / ShowFieldMessageStringVar4 / SavePlayerParty / LoadPlayerParty / ChooseHalfPartyForBattle / ReducePlayerPartyToSelectedMons / DoSpecialTrainerBattle / SaveGame`，1F 老人 3 次 YESNO → B1F 问候 + 3v3 战斗 → 战后按 `B_OUTCOME_*` 分支续跑脚本回 1F）；`battle.gd` 支持 `trainer_record / ecard / first_battle`（按职业匹配立绘、训练家战 / 第一战不可逃跑）；联机对战 `system_link_battle(_default)` 以本地模拟第二位玩家（MAY / Lv.50 队伍）完成单打 1v1 与双打 2v2，胜负写入双方 `records.link_battles / link_wins / link_losses` 与训练家卡 `tc_link_wins / tc_link_losses`，Cable Club `TryBattleLinkup / TryTradeLinkup / HasEnoughMonsForDoubleBattle / CloseLink / LoadPlayerBag` 钩子；Route101 初始宝可梦三选一选择层（`starter_select_move / set / confirm / cancel / is_starter_select_open`）→ Lv.5 御三家 + `VAR_STARTER_MON` → 第一战野生 ZIGZAGOON Lv.2 → 战后回研究所；`system_new_game()` 卡车开场、`MAP_DYNAMIC` 动态传送与 `_clear_temp_event_data()`；`tests/full_playthrough.gd` 在 xvfb 实机渲染下跑通新游戏 → 初始宝可梦 → 第一战 → 研究所 → 训练家战 → 神秘事件屋 e 卡战 → 联机单双打 → 存读档，并输出 `screenshots/245..272` 共 28 张运行截图。
    - **完整二周目流程 / 全收集 / 缎带 / 隐藏道具（五十二）**：新增 `tests/full_playthrough2.gd`（xvfb 实机渲染）：新游戏卡车开场 → 妈妈接进屋（`VAR_LITTLEROOT_INTRO_STATE=4`）→ Route101 选 TORCHIC → 第一战 4 回合胜 → 8 道馆（真实馆主脚本 / 徽章）→ 四天王 → 冠军室 Wallace → Hall of Fame（`FLAG_IS_CHAMPION` / `FLAG_SYS_GAME_CLEAR` / 全队 `CHAMPION_RIBBON`）→ LittlerootTown Birch 全国图鉴升级（`FLAG_SYS_NATIONAL_DEX` / `VAR_NATIONAL_DEX=0x302` / Scott 开拓区邀请）→ 854 名训练家（单打 777 / 双打 77，BattleSim / BattleSim2，全胜并写旗标）→ 船票修改获取 4 航线（SouthernIsland / BirthIsland / FarawayIsland / NavelRock，6 只传说）→ 239 种单机可收集物种（野生 131 / 赠送 7 / 化石 2 / 定点 4 / 交换 1 / FEEBAS / 宝宝 3 / 进化闭包 78；Hoenn 194/202 缺 8 不可得、National 239）→ 对战开拓区 7 设施（tower 57 连胜 Lv.50→`WINNING_RIBBON`、Open→`VICTORY_RIBBON`，其余 5 设施各 3 胜）→ 5 类华丽大赛 5 类方块最佳配方（条件 255 / sheen 116）20 场全胜（Master 95/105/85/105/105 ≥ 80 均获 `ARTIST_RIBBON`，20 条大赛缎带）→ Slateport 努力缎带女士脚本（队首 EV 510 → `EFFORT_RIBBON`）→ 112/112 隐藏道具（40 图 / 46 种；`_try_pickup_hidden_item` 置于冲浪 / 下潜前）→ 25/32 可正常获得缎带全部收集（其余 7 条活动 / 纪念缎带无单机来源）→ 通关存档 / 读档；输出 38 张截图 `screenshots/273..310`，**38 张 / 0 FAIL**。同步新增 `_apply_obtained_mon / system_gain_mon / system_wild_catch` 统一落库（入队或 PC、图鉴 seen+owned、`caught_total`）、`battle.gd` 捕获回传 `caught_mon / caught_in_party`、二周目 special（`GameClear / SetChampionSaveWarp / EnableNationalPokedex / AccessHallOfFamePC / LeadMonHasEffortRibbon / GiveLeadMonEffortRibbon / AreLeadMonEVsMaxedOut（含 Special_ 别名）/ GiveMonArtistRibbon`）、`_pdx_seed_party_if_needed`、`_daycare_egg_base` 熏香 / 未发现蛋组宝宝反查、`setobjectmovementtype` 同时持久化 `movement_type` 并由主世界 NPC 采用、`GameClear` 授予 `CHAMPION_RIBBON` 时同步主世界 `FLAG_SYS_RIBBON_GET`；e 卡神秘事件屋 1F OnTransition 布局变体 `STAIRS_UNBLOCKED` 与老人站位 / 让路 / 朝向 / 清除访客后恢复。
    - **训练家卡动态行 / 训练家 ID / 奖金 / 游戏时间 / 图鉴持久化（五十三）**：`scripts/game_systems.gd` 新增原版 `SeedRngAndSetTrainerId + InitPlayerTrainerId + ISO_RANDOMIZE1`（LCG `1103515245·x+24691`）32 位玩家训练家 ID 生成（`generate_trainer_id` / `lcg_random16`）、`play_time_tick / play_time_values / play_time_text`（60 帧=1 秒 / 60 秒=1 分 / 60 分=1 时、999:59:59 封顶）、`trainer_prize_money`（原版 `GetTrainerMoneyToGive`：`4×敌方末位等级×职业倍率`，双打 ×2、双对手分别相加、护符金币 ×2，`add_money_capped` 上限 999999）与完整职业倍率表；`overworld.gd` 训练家卡 `POKéDEX` 行由 `FLAG_SYS_POKEDEX_GET` 门控并动态读取 `_gs.pokedex.owned`（全国图鉴开启取全国计数，否则丰缘计数），`IDNo.` 取完整 ID 低 16 位 5 位零填（`IDNo.%05d`），`MONEY` / `TIME` 随对战奖金与帧计数实时变化；`_gs.pokedex.seen/owned` 持久化到存档并跨战斗 / 地图 / 存读档保留（`system_mark_pokedex_seen / owned`，野生遇敌、训练家队伍、捕获与获得入图鉴）；`system_new_game` 按原版 `PlayTimeCounter_Reset / NewGameInitData` 清零并生成 ID，`_enter_battle` 跨场景保留完整 ID（`overworld_trainer_id`），正常 标题→Birch 开场→overworld 链路通过 `overworld_new_game` 触发新游戏初始化；`script_vm.gd` 训练家战胜利按原版公式发奖金并登记敌方队伍目击，所有获得宝可梦 OT ID 使用完整 32 位玩家 ID；`tests/full_playthrough2.gd` 补 Route103 劲敌战与研究所领取图鉴真实流程（`VAR_BIRCH_LAB_STATE=4/5`、`FLAG_RECEIVED_POKEDEX_FROM_BIRCH`、`FLAG_ADVENTURE_STARTED`）。
    - **图鉴列表对齐 / 研究所入馆 / 八道馆真实流程（五十四）**：`scripts/overworld.gd` `_draw_pdx_list()` 按原版 `src/pokedex.c` 修复主列表绘制——行坐标 `y = k*16 + yoff - 8`（`initialVOffset=8`，选中行对齐白色高亮条 y=72..87）；三只精灵按 GBA OAM 逆仿射矩阵换算为真实显示缩放 `gSineTable[data5+64]/256`（选中 1.0、前后邻居 0.707，替换旧 `65536/sine` 导致的 1.414 倍放大）；倒序绘制保证低 OAM 索引（上方 `selectedMon-1`）在顶层；新增 `_pdx_draw_tex_clipped()` 把精灵裁切到白色展示窗 `Rect2(64,24,64,112)`，修复木守宫/邻居相互覆盖与溢出文字；`tests/full_playthrough2.gd` 领图鉴改用真实门 warp 入口 `(6,12)`（`GivePokedexEvent` `walk_up×7` 落在 Birch 前 `(6,5)`）；八道馆改为各馆 warp 入口 + `run_scripts:true` 执行 `OnLoad/OnTransition/OnWarp`（Petalburg 以教程完成态 `VAR_PETALBURG_GYM_STATE=2` 起由前四馆 `addvar` 自然累计到 6 进入 NormanBattle；Sootopolis `OnTransition` 自动设 `VAR_ICE_STEP_COUNT=1`，消除 `VAR_ICE_STEP_COUNT=0` 触发 `FallThroughIce` warphole 的黑屏）并在馆主面前朝北 `interact()` 触发原版馆主脚本（非直接 `run_script`）；新增断言 8 徽章金额 `¥31400 = 3000 + Route103 300 + 八馆主 28100`（ROXANNE 1500 / BRAWLY 1900 / WATTSON 2400 / FLANNERY 2900 / NORMAN 3100 / WINONA 3300 / TATE_AND_LIZA 双打 8400 / JUAN 4600）、卡面 `TIME` 0:00→（推进 3600 帧=60 秒）0:01；`full_playthrough2.gd` 38 SNAPS / 0 FAIL，`tests/test_export.gd` 2002 PASS、`tests/test_vm.gd` 448 PASS，截图 273..310。
    - **研究所对手外观 / 八道馆机关与道馆训练家（五十五）**：`scripts/script_vm.gd` 解析 `OBJ_EVENT_GFX_*` 常量（懒加载 `data/overworld/gfx_ids.json`），修复研究所 `OBJ_EVENT_GFX_VAR_0` 因常量哈希写入 `VAR_OBJ_GFX_ID_0` 而查不到回退为 `OBJ_EVENT_GFX_BOY_1` 的问题（玩家 MALE 时对手为 `OBJ_EVENT_GFX_RIVAL_MAY_NORMAL`=105 May 绿头巾 / FEMALE 时为 `OBJ_EVENT_GFX_RIVAL_BRENDAN_NORMAL`=100），重跑全流程确认 284 截图对手为 May；`scripts/overworld.gd` 接入八馆机关——Mauville 开关 / 光束 / 立柱翻转与 OnLoad 状态重放，Petalburg 8 房间 12 处滑门 `Frame0..4` / 入口图块 / OnLoad 按 7 名训练家击败状态开房 / OnWarp 朝北 / `warpdoor` 变量坐标，Fortree 8 扇旋转门按原版 `GATE_ROT_INFO_N/S/W/E` 编码、朝向打包 `VAR_TEMP_0..3` 与碰撞旋转，Mossdeep 五色旋转地块移动 / 转向 / 色开关 / `WarpToEntrance` 传送，Sootopolis 冰面薄冰 / 裂纹 / 破冰状态机、`VAR_TEMP_1..A` 踩踏记录、计数 8/28/67 楼梯解锁与 0 掉落 B1F，Lavaridge 1F+B1F `TRAINER_TYPE_BURIED` 埋地与四方向视野 / 连续训练家回调；修复 `_layout_for_current()` 缓存引用被机关就地改写导致图块跨地图残留、`set_var/set_flag` 未同步 VM 导致 OnFrame 旧值覆写、无事件脚本训练家战后经 `EventScript_TryGetTrainerScript` + `HasPendingTrainerScript` + `gotobeatenscript` 连续续跑与回到 PostBattle；新增 `tests/test_gyms.gd`（64 PASS / 0 FAIL：65 个道馆训练家/馆主脚本、50/50 视野触发、六馆机关、对手 GFX）；`tests/test_vm.gd` 450 PASS、`tests/test_export.gd` 2002 PASS、`tests/full_playthrough2.gd` 38 SNAPS / 0 FAIL。
    - **场地环境判定**：`overworld._terrain_for_encounter()` 按原版 `BattleSetup_GetEnvironmentId` 规则由当前格 behavior + 地图 `map_type` + 天气判定 10 种环境：高草→tall_grass、长草→long_grass、沙 / 深沙→sand、地下室内遇敌→building、地下→cave、室内 / 秘密基地→building、水下→underwater、海洋路线水面→water 否则 plain、深水 / 海→water、可冲浪→pond_water、山顶→rock、桥面→pond/water、Route113 或沙暴→sand，其余 plain。
    - **流程**：进场 → `Wild ... appeared!` / `Go! ...` → 主菜单（FIGHT / BAG / POKéMON / RUN）→ 招式（依等级学习表，逐条显示命中 / 伤害 / 相性日志）→ 胜负 / 捕获 / 逃跑结算 → 返回野外。招式执行按速度 / 优先度排序、敌方 AI 选招、属性相克跳字与 HP 条平滑动画；捕获走 `BattleCalc.capture()` 的 4 次摇晃判定（大师球必中）；逃跑按速度判定（速度高必逃）。背包内置精灵球 / 治疗道具，`BAG` 选球可抛竿捕获；`POKéMON` 换宠后敌方保留 HP / 状态。快捷键：方向键选择、`Z`/`Enter`/`Space` 确认、`X`/`Backspace` 取消、`Esc` 中止。
    - **接口 / 门控**：`get_phase() / get_battle_state() / get_result() / get_log_history() / set_foe() / force_phase() / press_action() / press_cancel() / nav() / step_frames()` 供测试与调试；测试里实例化时 `return_to_overworld=false`、野外 `change_scene_on_close=false`，避免自动切场景。战斗结束写 `Engine.meta.battle_result`（队伍 / 经验 / 返回坐标），`overworld._ready()` 读取恢复。
  - **训练家卡（TRAINER CARD / 玩家信息界面，原版 `src/trainer_card.c`）**：野外按 `T` 打开（`_open_trainer_card()`；对话框 / 脚本 / 淡出 / 碎岩 / 跳跃期间不可打开，打开时冻结野外移动，`close_trainer_card()` 关闭），`get_trainer_card_state()` 查询。素材由 `tools/export_trainer_card.py` 导出（`assets/gba/overworld/trainer_card/`），按原版四层合成：BG2 条纹底（男 `bg.png` 浅蓝 106,180,213 / 深蓝 41,123,164，女 `bg_female.png` 230,123,139 / 164,49,115）+ BG0 卡面 `front_<星>.png` / `back_<星>.png`（索引 0 透明露出条纹）+ BG3 徽章 `badges.png`（第 i 枚 16×16 @ (32+24i,120)，按 `FLAG_BADGE01_GET..08` 显示）+ 金星 `star.png`（@ (120+8s,56)，数量=星数）+ 立绘（男 `brendan.png` / 女 `may.png` @ (153,40)，翻到背面隐藏）+ BG1 文字（`gba_font.png`，阴影偏移 (+1,+1)；`{POKEBLOCK}` 展开为原版 5 字形连字 0x55..0x59 宽 35）。星级按 `CountPlayerTrainerStars`：殿堂登入时间非零 / 全丰缘图鉴 / 4 项华丽大赛画像 / 全开拓区象征各 +1，0..4 星依次取绿 / 铜 / 铜金 / 银 / 金五档卡面调色板。正面：`NAME: {名}` (24,41)、`IDNo.{5 位零填}` 于 x=128+(96-w)/2,y=17、`MONEY` (24,65) 与 `¥{金额}` 右对齐 136、`POKéDEX` (24,81) + 抓取数右对齐 136（仅 `FLAG_SYS_POKEDEX_GET`）、`TIME` (24,97) + `hh:mm`（x0=136-(冒号宽 3+30)=103，小时右对齐 3 位格至 x0+18，冒号 @x0+18 每 >60 帧闪烁显隐，分钟两位 @x0+21）。背面：`{名}'s TRAINER CARD` 右对齐 224 y=17，六行统计 `top*16+41` 标签 x=24 / 值右对齐 224（红字 230,8,8 浅红影 255,189,115；标签深灰 98,98,98 浅灰影 213,213,205）：HALL OF FAME DEBUT `h:mm:ss`、LINK BATTLES `W:{胜}  L:{负}`（仅数字红字，任一非零即显示）、POKéMON TRADES（交换数）、{POKEBLOCK}S W/FRIENDS（方块数）、WON CONTESTS W/FRIENDS（华丽大赛数）、BATTLE POINTS WON `{bp}BP`（仅 BP 数字红字），均仅非零显示。翻面：正面 A / 背面 B 触发原版 `Task_DoCardFlipTask` 式过渡（隐藏文字与 BG3，仅条纹底 + 卡面在 `[cardTop,160-cardTop)` 带内按扫描线压缩并随 `BLDY=(cardTop+40)/10` 压暗，`cardTop` 每帧 +7 至 77 后中点换面、再每帧 -5 至 ≤5 归零，共 27 帧，动画期间忽略输入）；正面 B / 背面 A 关闭卡片。玩家档案默认取 `player_name / player_gender / _vm.money` 与 `FLAG_*`，其余统计字段（`tc_trainer_id / tc_play_hours / tc_play_minutes / tc_caught_mons / tc_hof_* / tc_link_* / tc_trades / tc_pokeblocks / tc_contests / tc_frontier_bp / tc_all_*`）可用 `set_trainer_card_stats({...})` 注入；`get_trainer_card_state()` 导出 `open / on_back / flip_phase / card_top / animating / stars / badges / has_pokedex / caught_mons / play_time / back_rows / bg_path / card_path / pic_path / colon_invisible`。
  - **宝可梦图鉴（POKéDEX，原版 `src/pokedex.c` / `pokedex_area_screen.c` / `pokedex_cry_screen.c`）**：野外按 `P` 打开（`open_pokedex()` / `close_pokedex()` / `is_pokedex_open()`；与训练家卡 / 对话框 / 脚本 / 淡出 / 碎岩 / 跳跃互斥，打开期间冻结野外移动）。素材由 `tools/export_pokedex.py` 导出到 `assets/gba/overworld/pokedex/`，数据 `data/pokedex.json`（`hoenn_order` 202、`alphabetical/weight/height` 排序各 386、`species` 386 条含 category / height_dm / weight_hg / description / pokemon_scale / pokemon_offset / trainer_scale / trainer_offset / footprint、`region_sections`、`region_layout` 15×28、`areas` 118 种、`footprint_cols` 32、`glow_mapping` 256 项）。**主列表**：11 行窗口（窄体 `No.%03d` + 捕获球 + 物种名 / `----------`）、左右跳 7 格、上下按原版 `inc=[4,8,16,32,32]` / `timer=[8,4,2,1,1]` 变速滚动（滚动条、上下浮动箭头、三精灵正弦纵缩放与入退场、旋转球）；顶部 SEEN / OWN 计数，全国标签模式显示 HOENN / NATIONAL 四组数字；`Tab` 开始菜单（BACK TO LIST / LIST TOP / LIST BOTTOM / CLOSE POKéDEX；搜索结果列表为 5 项含 BACK TO POKéDEX / CLOSE POKéDEX）。**信息页**：AREA / CRY / SIZE / CANCEL 标签（新发现条目显示 `POKéDEX registration completed.` 且无标签条）、`No.` / 名称 / 分类（未拥有 `????? POKéMON`）/ HT `^013’04”` 与 WT `  11.0 lbs.` 格式（未拥有 `??'??”` / `????.? lbs.`）、描述两行居中、16×16 脚印与 64×64 立绘。**区域页**：`region_layout` 映射 tilemap、`area_glow.png` 8×8 tile 按边缘位 / 去角规则生成高亮并以 BLDALPHA 正弦 64 帧渐亮渐暗；有特殊区且无普通分布时按 13 帧节拍闪烁 `area_marker.png`（最多 32 处）；无分布显示 `AREA UNKNOWN` 三帧。**叫声页**：立绘 / `CRY OF` / 名称、A 播放 `data/cries/<species>.wav`（8 位 PCM 转 `AudioStreamWAV` 单次播放）、VU 表盘指针按 `rotation(32-peak*208/256)` 每帧 5 步偏转并沿 `x2/y2` 轨迹移动、底部 240×56 波形窗按 `DrawWaveformSegment` 逐列重建（蓝→白 8 色渐变带、基线 y=28、最新在右）；B 返回信息页、Left 区域页、Right（已拥有）尺寸页。**尺寸页**：`SIZE COMPARED TO {玩家名}` + 黑色剪影，原版公式 `像素 = 64 * 256 / scale`（WAILORD 宝可梦 64px / 训练家 12px，TREECKO 30px / 64px，RAYQUAZA 64px / 37px），中心 (88, 56+offset) / (152, 56+offset)，性别立绘 `brendan.png` / `may.png`。**搜索页**：主列表 `S` 打开（备份 mode / order / selected，参数与滚动清零）；顶部 SEARCH / SHIFT / CANCEL 与 NAME / COLOR / TYPE×2（全国）/ ORDER / MODE / OK 菜单，移动表 `sSearchMovementMap_*`；参数弹窗 14×14 tile 窗口（`search_option_bg.png`，6 行可见滚动 + ▶ 光标 + 上下箭头，A 写回、B 恢复滚动与旧值）；`_pdx_apply_search_filters()` 先压缩 seen，再按 NAME（9 组 ABC..YZ 大小写）、COLOR（body_color 10 色）、TYPE（仅 owned，单 / 双属性含顺序与 `TYPE_NONE` 空位）过滤并支持 6 种排序；SEARCH + OK 显示 `Searching… Please wait.` 24 帧倒计时后应用 mode / order 与过滤，成功 `Search completed.` 按 A 进入结果列表（`is_search_results` 用 `*_search` 底图与 5 项菜单），失败 `No matching POKéMON were found.` 按 A 回 OK 项；SHIFT + OK 应用 mode / order 回主列表并更新备份；B 在菜单恢复备份 mode / order；CANCEL / 顶部栏 B 退出并恢复备份。`set_pokedex_state({...})` 可注入 seen / owned / national_dex / mode / order / selected / selected_screen / new_entry / page / search_* 等状态，`pokedex_seen_owned(seen, owned)` 写入 seen / owned，`get_pokedex_state()` 导出 page / counts / entry / selected / menu / search / cry / area 全部界面状态。
  - **领航员（POKéNAV，原版 `src/pokenav.c` / `pokenav_menu_handler.c` / `pokenav_conditions.c` / `pokenav_condition_search.c` / `pokenav_region_map.c` / `pokenav_ribbons_list.c` / `pokenav_ribbons_summary.c` / `pokenav_match_call*.c` / `pokenav_list.c` / `region_map.c` / `mon_markings.c`）**：野外按 `N` 打开（`open_pokenav() / close_pokenav() / is_pokenav_open() / pokenav_handle_key(keycode) / set_pokenav_state({...}) / get_pokenav_state()`；与图鉴 / 训练家卡 / 对话框 / 脚本 / 淡出 / 碎岩 / 跳跃互斥，打开期间冻结野外移动，重复打开返回 false）。界面逻辑在 `scripts/pokenav_ui.gd`，由 `overworld.gd` 以 240×160 逐像素自绘；素材 `assets/gba/overworld/pokenav/`（81 张 PNG）、数据 `data/pokenav.json`，由 `tools/export_pokenav.py` 从原版导出。**标题横幅**按 OAM 像素公式修正：左侧主标题 `lh_*.png` 128×32 左上 `(0,0)`、子标题 64×16 左上 `(0,26)`（`sOamData_SubmenuLeftHeader` 32×16 中心 -16,-8 + y2=18）、右侧地图标题 `lh_map_out/in.png` 120×32 左上 `(128,0)`，带原版滑入 / 滑出动画（左侧 x -128→0、右侧 256→128）。**主菜单**（`menu_type 0`，5 项 HOENN MAP / CONDITION / MATCH CALL / RIBBONS / SWITCH OFF，光标在 x=130/140 间切换，底部奶油描述窗显示 `data/pokenav.json.descriptions` 15 条 + 底部操作提示）：CONDITION 进入二级菜单 PARTY / SEARCH / CANCEL，SEARCH 进入 COOL / BEAUTY / CUTE / SMART / TOUGH / CANCEL，缎带胜利者为 0 时按 A 不进入而是描述栏提示 `There are no RIBBON winners.`（原版 `POKENAV_MENU_FUNC_NO_RIBBON_WINNERS` + SE_FAILURE）；MATCH CALL / RIBBONS 按解锁标志显示。**区域地图页**：全图（`map_full.png` 480×320 以玩家坐标为中心滚动、玩家图标 `(x*8-4, y*8-4)`、光标 16×16 同原点、A 放大 / B 回菜单、底部 `A ZOOM B CANCEL`）↔ 放大（`map_window.png` 240×160 窗口、地图 2× 缩放按 `map_sx = cx*8-0x34, map_sy = cy*8-0x44` 滚动、玩家 `(x*16-0x30-2*map_sx-8, y*16-0x42-2*map_sy-8)`、32×32 缩放光标左上 `(32,48)`、A 全图 / B 取消、横向移动跨地图段滚动、右侧信息窗 `(136,32,96,104)`：`CITY_CANFLY` 显示 80×80 城市图 `(144,48)` + 城市名窄体 + `city_zoom_text.png` 5 个标签每 120 帧轮换、`CITY_CANTFLY` 仅城市名、`ROUTE` 显示地标列表 `y=49+16i`、顶部右侧 `HOENN MAP FULL VIEW / ZOOM VIEW` 标题动画）；地图段类型由 `region_layout` 与 `src/data/region_map/*` 判定。**Condition 页**：队伍模式（5 只 + Cancel = 6 项，UP/DOWN 循环、名字窗 `(104,8,104,32)` 昵称 + 性别 + `/Lv.N`、序号窗 `(8,48,56,16)`、右侧 6 个队伍球槽 `(226,i*20+8)` 与 Cancel 图标 `(222,128)`、左侧 64×64 立绘按 OAM 左上 `(spriteX-32, 72)` 从 -80 滑入 38、五轴雷达图半径 35 中心 `(155,91)` 按 0–255 归一化并 10 帧插值、4 个标记符号显示）；搜索模式（从搜索结果进入保留 `cond_from_results`：名字窗第二行 `IN PARTY` / 盒名、序号窗蓝字 `No.` + 3 位名次、队伍球槽隐藏、A 打开标记菜单 `SELECT MARK` 4 个标记与游标、RIGHT/LEFT 选标记、A 翻转、B 关闭；B 返回结果列表且不显示标题）；搜索菜单 A 进入搜索结果列表（`cond_search_stat` 五维之一，`_all_mons()` 队伍 + 盒子按数值降序稳定排序并计算并列名次 `cond_ranking`、8 行窗口滚动、右侧列表底色 `(98,172,230)` 与窄体名字 / 性别 / 等级 / 值 / 名次、A 进入搜索雷达图、B 返回搜索菜单）。**缎带页**：列表（`ribbon_count` = 有缎带的队伍 + 盒子宝可梦，8 行窗口滚动、底色 `(255,156,106)`、昵称 / 性别 / `/Lv.N` / 缎带数 `%02d`、序号窗居中 `%03d/%03d`、左右跳 8、A 打开摘要、B 回主菜单）；摘要（`rib_summary_bg.png` 底图烘焙名字窗 / 序号窗 / 说明窗、昵称 `(112,9)` / 性别 + `/Lv.N` 从 x=172 起、说明两行 `(96,105)/(96,121)`、立绘按 OAM 左上 `(x-32, 72)` 从 -32 滑入 40、小缎带图标 2×2 tile 网格 `(88+col*16, 32+row*16)` 每行 9 个（`rib_small.png` 每帧 16×16：原版 `icons.png` 图标 k 取源 tile 2k/2k+1 各 8×8 水平镜像拼 16 宽；小 / 大图标帧索引按 `RIBBON_ORDER` 32 种缎带 ID 在 `ribbon_gfx` 数组中的位置取，而非图形索引 `icon` 0..11）、A 展开选中缎带 → 32×32 大图标网格 `(80+bc*16, 24+br*16)` 9 列 2 行与红字大图标 / 名称 / 计数 / 说明；展开态 LEFT/RIGHT 限 `sel%9`、UP 限 `sel>=9`、DOWN 限 `sel+9<size` 不循环，B 收合；未展开态 UP/DOWN 在首尾不循环切宝可梦，B 回列表；无缎带显示红字 `No RIBBONS`）。**Match Call 页**：列表（`_mc_build_list()` 按原版顺序取 `match_call` 21 条，过滤对手性别条件（玩家男 → 出 MAY 不出 BRENDAN，玩家女 → 出 BRENDAN 不出 MAY）、检查页排除 MR. STONE / MOM / SCOTT、按 `flags` / `match_call_unlocked`、`battles_total` / `battles` 计算再战与注册信息，共 20 人；右侧 `(96,0,144,144)` 整窗九宫格外框 `mc_window_list.png` + 内容区 `(104,8,128,128)` 填 `(246,197,123)`、8 行滚动、每行窄体职业截 69px + 训练家名截 51px（x 112 / 181，y=8+16r+1）、再战精灵球 8×16 于 x=232 每 4 帧闪 5 帧、右侧选中箭头、上下滚动箭头 `list_arrows.png`；左侧位置窗 `(0,40,88,16)` 居中地图名、信息窗 / 选项窗底色同 `(246,197,123)`、底部帮助栏）；选项（A 打开，CALL + CHECK（有检查页时）+ CANCEL，UP/DOWN 循环，游标 8×16 左上 `(bob, 72+16*opt)` 每 4 帧右移 1px 抖动）；检查页（左侧 64×64 立绘按 OAM 左上 `(x, 72)` 从 -68 每帧 +8 滑入 12、右侧内容区底色 + 外框、第 0 行 `(104,8,128,16)` 红橙底 `(255,74,16)` 写职业 + 姓名、三组白字红影字段标签 STRATEGY / `TRAINER'S POKéMON` / SELF-INTRODUCTION 于 y=25/57/89、正文于 y=41/73/105/121、UP/DOWN 在带检查页训练家间切换、B 回列表）；呼叫（`mc_call` 保留列表 + 选项界面并在底部叠加白窗 `(8,96,224,32)` + 外框 `mc_window_call.png`（原版 `FadeToBlackExceptPrimary` 只用于进入 Match Call 时的淡入，进入后 `POKENAV_FADE_FROM_BLACK` 恢复 UI，呼叫时不再涂黑）；先 `dots` 显示 `· · ·` 与 32×32 旋转领航员图标 `(8,96)`（`mc_nav_icon.png` 8 帧每 6 帧切换），36 帧后自动切 `text`；文本按原版 `\p` 分页、每页 2 行 16px、x=40/y=97，A 翻页 / 末页回列表，`▶` 多页标记；若目标在 `nearby` 列表则直接显示 `That TRAINER is close by. Talk to the TRAINER in person!` 近邻提示（通用用户窗口边框 `mc_window_user.png` 24×24 九宫格 + 白底），A 不再翻页、B 回列表）。`set_pokenav_state({...})` 可按页注入 `party / pc / flags / visited / mapsec / position / x / y / map_cursor / region_map_zoom / nearby / battles / battles_total / rematch_ready / registered / match_call_unlocked / ribbons_unlocked / player_name / player_gender / cond_search_stat / selected / menu_cursor / ribbon_selected` 等（先应用选中索引再进入页面，保证 `mc_call` / `rib_summary` 等直接落入指定条目），`get_pokenav_state()` 导出 `open / page / menu_type / menu_cursor / map_* / cond_* / cond_results_count / cond_ranking / ribbon_* / mc_* / mc_call_kind` 等状态。
  - **华丽大赛 / Easy Chat / Union Room（含性别逻辑）**：新增整屏 240×160 自绘界面（`scripts/gba_screen.gd` 公共基类 + `contest_ui.gd` / `easy_chat_ui.gd` / `union_room_ui.gd`），野外按 `K` / `E` / `U` 打开（`Z/Enter/Space`=A、`X/Backspace/Esc`=B、方向键 / `WASD`；与训练家卡 / 图鉴 / 领航员 / 对话框 / 脚本 / 碎岩 / 跳跃互斥；接口 `open_contest_ui / close_contest_ui / is_contest_ui_open / set_contest_ui_state / get_contest_ui_state / contest_ui_handle_key`，Easy Chat 与 Union Room 同构）。**华丽大赛**：5 分类 × 4 等级 → 选宝可梦（蛋 / 缺前级缎带拒绝并提示）→ 确认（条件加成）→ 5 回合选招表演（计分板）→ 4 人（玩家 + 3 对手）总分排名结果页；结算复用 `GameSystemsScript.contest_run`（预生成 `npc_rounds`，显示=结算，结果与 `last_contest` 持久化性别 / 参赛者 / 回合）；玩家形象按原版 `CreateContestMonFromParty` 男 `LINK_BRENDAN` / 女 `LINK_MAY`，对手带性别化名字 / 类型 / 立绘。**Easy Chat**：PROFILE（4 词）/ BATTLE START / BATTLE WON / BATTLE LOST（6 词）四类短语，编辑词槽 → 22 词组 × 1815 词选词，读写 `SaveBlock1` 的 `easy_chat_*`（6×u16，空词 `0xFFFF`）；人物卡按 `TryAddInterviewObjectEvents` 男 `RIVAL_BRENDAN_NORMAL` / 女 `RIVAL_MAY_NORMAL`。**Union Room**：3 名本地模拟玩家（男女混合）的大厅 / 资料卡 / GREETINGS 训练家卡 / BATTLE（写 `link_battles` 等记录）/ CHAT（发送 Easy Chat profile 短语，对方按性别回应）/ EXIT，13 组按性别索引台词按 `MALE=0 / FEMALE=1` 选取，详情写入 `records.union_room`。数据 `data/easy_chat.json`（22 组 / 1815 词 / 默认短语）与 `data/union_room.json`（性别数组 + 文本）分别由 `tools/export_easy_chat.py` / `tools/export_union_room.py` 从原版导出；测试 `tests/test_extras.gd`（47 PASS）。
  - **存档与读档 / 启动主菜单 / 通关存档（五十六）**：`scripts/game_systems.gd` 将存档升级为 **v2**（`magic="HOENN_SAVE"`、`version=2`）——`save_checksum` 递归按键排序后按 4 字节小端 u32 累加折半 u16（对齐原版 `CalculateChecksum` 口径）、`write_save` 扫描主档 / `.bak` 取最大 `counter+1` 并先写 `.tmp` 再原子替换（主档有效时把旧主档复制为 `.bak`）、`read_save` 主档校验失败（`bad_checksum` / `bad_magic` / `bad_version`）时回退有效 `.bak` 并标记 `from_backup`、`delete_save` 清理 `.json / .bak / .tmp`、`list_saves` 仅列有效主档并附 `counter / version / has_backup`、兼容读取 v1 旧档（无校验和）。`scripts/overworld.gd` `_save_build_payload` 按原版分区写入 `SaveBlock2`（姓名 / 性别 / 完整训练家 ID / 游戏时间 / 图鉴 / 开拓区 / `special_save_warp_flags{continue_game_warp, champion_savewarp}` / 字符串化 `rng_state`）、`SaveBlock1`（地图 / 坐标 / 朝向 / 变量 / 旗标 / 队伍 / 背包 / 金钱 / `starter_choice` / `systems`）、`PokemonStorage`（`current_box / boxes` 14 箱）、`HallOfFame`（`records / flag_game_clear`），顶层保留兼容字段；`_apply_save_document` v2 分区优先并恢复 `_gs`（图鉴 / 开拓区 / PC）、RNG state、完整 ID 与卡面低位、姓名 / 性别、变量 / 旗标、队伍、冠军存档点及 VM 全部字段；`system_load_game` 按存档 `x/y/dir` 以 `run_scripts:true` 落图；主世界 `_ready` 新增 `overworld_load_save {slot, path}` 分支。主世界按 **`F5`** 打开原版 `Would you like to save the game?` 确认框（`↑↓`/`W S` 选 YES/NO、`Z/Enter/Space` 确认、`X/Esc/Backspace` 取消；YES 调 `system_save_game` 并在对话框显示 `<名> saved the game.` 或 `Save failed: <err>` 约 120 帧；脚本 / 对话 / 选择 / 淡出 / 碎岩 / 跳跃 / 起始选择 / 训练家卡 / 图鉴 / 领航员期间禁止打开）；`GameClear`（Hall of Fame）在真实运行链路 `change_scene_on_close` 且 `auto_save_on_hof` 时自动写通关存档并记录 `counter`。标题画面 `PHASE_OUT` 改为设置 `show_main_menu` meta 后进入 `birch_speech.gd` 主菜单（`CONTINUE / NEW GAME`；CONTINUE 写 `overworld_load_save` 并切 `overworld.tscn`，NEW GAME 走原开场；未设 meta 直接实例化仍走旧开场）。注意：存档仍是 **JSON 语义快照**，按原版分区命名并含校验和 / counter / `.bak` 回退，但不是 GBA 128 KiB Flash 扇区二进制镜像（无扇区页脚逐字节布局、`encryptionKey` 轮转、Trainer Hill / Recorded Battle 区）。接口：`open_save_menu / save_menu_move / save_menu_confirm / save_menu_cancel / is_save_menu_open / get_save_menu_state`、`main_menu_items / move_main_menu / confirm_main_menu / refresh_main_menu_save / get_main_menu_state`；测试 `tests/test_save.gd`（43 PASS）、`tests/test_save_restart.gd -- write / -- read`（跨进程 2 + 7 PASS）。
  - **原版加密与卡带 `.sav` 互通（五十七）**：新增 `scripts/save_binary.gd` + `tools/export_save_constants.py` / `data/save_constants.json`（1462 flags / 263 vars / 52 game_stats / 856 trainers / 518 maps）。**卡带格式**：128 KiB = 32 扇区×0x1000（3968B 数据+128B 页脚 `id/checksum/signature=0x08012025/counter`），双槽 14 扇区（`counter%2` 轮转，`SaveBlock2` 0xF2C / `SaveBlock1` 0x3D88 4 扇区 / `PokemonStorage` 0x83D0 9 扇区），扇区 28–29 `HallOfFame`（`id=CalculateChecksum(data,3968)`、`checksum=0`、`signature`、`counter=0`）；`export_sav` 导出 128 KiB，`import_sav` 校验双槽签名/编号/逻辑尺寸校验和并按 `counter` 选槽、损坏槽自动回退另一槽（`empty` / `corrupt` / `bad_size`）。**加密**：`SaveBlock2.encryptionKey @0xAC` 由 `generate_encryption_key` 生成非零 32 位，`start_map` / `_enter_battle` 按原版地图加载 / 战斗初始化轮换，`_save_build_payload` 写入 JSON，`_apply_save_document` 恢复；导出时 XOR 加密 `money`、`coins`、背包五口袋 `quantity`、`gameStats[64]`、`berryPowderAmount @0x1F4`、`BoxPokemon.secure` 48B 子结构（按 `personality%24` 的 `SUBSTRUCT_ORDER` 排列后每 u32 `^= personality^otId`，校验和=24 个 u16 之和）；密钥轮换等价于密文 `XOR oldKey^newKey`、未加密字段不变。**宝可梦/数据映射**：80B BoxPokemon / 100B 队伍宝可梦（GBA 字符集昵称/OT、EV/IV、选美五维/sheen、性格、闪光、携带物、招式、缎带位、蛋/球种/相遇信息）、图鉴 52B owned/seen 位图三处一致（SaveBlock2 owned/seen + SaveBlock1 seen1/seen2）、旗标 2400 位（含训练家旗标 0x500+编号↔`TRAINER_FLAG:<名>`）、变量 0x4000..0x40FF、PC 14×30、殿堂队伍 50 队×6 只×20B。**接入**：`system_save_game` 同步写同名 `.sav`（旧主档 `.bak` 进备份物理槽）；`system_export_sav / system_import_sav / system_load_sav`；`system_load_game` 支持直接读 `.sav` 及 JSON 缺失时回退同名 `.sav`；主菜单 `has_valid_save` 识别仅 `.sav` 存档；`list_saves` 标记 `has_sav/from_sav`；`GameClear` 追加殿堂队伍（最多 50 队）。**边界**：按 pokeemerald 结构生成/解析（五十八起已用 mGBA + 真实 BPEE ROM 实机验证并补齐扩展字段，见下）；扇区 30/31 已于五十九逐字段建模，TV/邮件/mapView 等 SaveBlock1 剩余区段已于六十逐字段补齐（见下）；空昵称（含非规范原始字节）与背包空槽残留密文已单独修复（见下）；卡带无朝向/PP/RNG，读档默认朝南、招式仅名称、RNG 重随机；背包超出原版口袋容量按 id 截断。测试 `tests/test_save_sav.gd`（119 PASS）。
  - **实机验证与存档字段补齐（五十八）**：新增 `tools/mgba_harness.c`（libmgba 0.10.2 无头实机：加载 pokeemerald `MODERN=1` 的真实 16 MiB BPEE ROM、脚本化 `wait/press/shot/dump`、`savedataClone` 失败时回退读 `GBASavedata.vf` 导出 128 KiB 卡带镜像）。**实机链路**：① 项目导出 `.sav` → 真实 ROM 主菜单 `CONTINUE / BRENDAN / 0:02 / POKéDEX 239 / BADGES 8` → 进入 `LITTLEROOT TOWN` 有玩家与 NPC（截图 311/312）；② 真实 ROM 游戏内 `SAVE` → `import_sav` 解析（BRENDAN / tid 571300412 / ¥999999 / 队伍 6 / PC 233 / 图鉴 278·239 / HOF1 / clock 10:02:16 / play_time 0:04:26 / records / tower 连胜 57）→ 重导出；③ 修复后重导出档实机读档显示玩家 BRENDAN 与 NPC（截图 313/314）。**关键修复**：原版正常存档 `specialSaveWarpFlags=0` 走 `CB2_ReturnToField` 路径，玩家/NPC 由 `SaveBlock1.objectEvents@0xA30`（16×36B）与 `objectEventTemplates@0xC70`（64×24B）生成，项目现已按 base64 原字节保留/还原这两区（`save_binary.gd` `_slice_b64/_all_zero/_write_raw_bytes`），`overworld.gd` 新增 `_sav_object_events/_sav_object_event_templates/_sav_object_map/_continue_game_warp`：同图保存写回原字节并保持 `continue_game_warp`（真实档 false），换图/新游戏强置 `true` 由 ROM 从地图头重载模板（`_apply_save_document` 记录、`_save_build_payload` 判定）。**字段补齐**：`SaveBlock2` options 位域（`@0x13/@0x14`）、图鉴 order/mode/national_magic/unown/spinda、两处 `localTimeOffset@0x98/0xA0`、`gcnLinkFlags@0xA8`、`berryPowder@0x1F4`（XOR）、`BattleFrontier` BP/卡片 BP/对战数 + 7 设施连胜；`SaveBlock1` `savedMusic/weather/weatherCycleStage/flashLevel/mapLayoutId`、`registeredItem@0x496`、`pcItems[50]@0x498`、`pokeblocks[40]@0x848`、`berryTrees[128]@0x169C`、`secretBases[20]@0x1A9C`、装饰库存 8 类、`DayCare@0x3030`（2×0x8C + steps + 蛋标记 `0xA5000001|species<<8`）、`linkBattleRecords@0x3150`、`giftRibbons@0x31A8`、`roamer@0x31DC`、`trainerHillTimes@0x3718`、`trainerNameRecords@0x3B98`、`trainerHill@0x3D64`、`gameStats` 扩展（种树果/孵化/进化/参赛/缎带/link_draws）及对象事件两区；`data/save_constants.json` 新增 `berry_trees`(89) / `decorations`(121) / `decoration_categories`(121)；`overworld.gd` 存档载荷/应用接入 VM `pc_items/decorations`。**边界**：TV/邮件/玩家房间装饰/PokeNews/GabbyAndTy/EasyChat/TrendySayings/OldMan/DewfordTrends/ContestWinners/重赛表/BerryBlender 记录/externalEvent/EnigmaBerry/MysteryGift/RamScript/recordMixingGift/LilycoveLady/registeredTexts/WaldaPhrase、扇区 30/31 仍未建模；`objectEvents` 以原字节保留未逐字段解析；项目新档不写对象事件字节（靠 `continue_game_warp=true`）。测试 `tests/test_save_sav.gd`（86 PASS）。
  - **实机修复：标题画面回车黑屏（六十·补2）**：`scripts/birch_speech.gd` 为纯自定义 `_draw` 界面，`_process()` 未调用 `queue_redraw()`，主菜单切入首帧 `_fade_alpha=1` 全黑后永不重绘；已补每帧 `queue_redraw()` 并修复 `scripts/title_screen.gd` 淡出完成后重复调用 `change_scene_to_file`。xvfb 实机验证 标题回车 → 主菜单 CONTINUE/NEW GAME 淡入 → NEW GAME → 小田卷开场画面正常；`test_save_sav.gd` 119 PASS、`test_export.gd` 2002 PASS。
- **画面修复：开场水滴/剪影与裂空座标题画面（六十·补3）**：`scripts/intro_screen.gd::_draw_matrix_tex()` 按 GBA OAM 仿射矩阵“屏幕→纹理”逆变换绘制并移除 `DROP_DRAW_SCALE` 补丁（水滴恢复约 13×10px 小圆环，沙漠蜻蜓剪影第 1 态约 128×64px 大剪影飞入、第 2 态约 32×16px 藏于前景层后）；`scripts/title_screen.gd` 云层着色器按原版 `BLDCNT TGT1_BG1 / BLDALPHA_BLEND(6,15)` 与 BG0/backdrop 半透明混合并修正扫描线波浪为 `trunc(sin(2π*4*(y+frame)/256)*4)`，裂空座画面颜色与 mGBA 抓帧直方图对齐、斜向白带消失；`tests/test_export.gd` 2002 PASS。
  - **新游戏卡车开场完整复刻（补9 / 补10）**：`overworld.gd` 新增 `_truck_seq`（原版 `ExecuteTruckSequence`：黑幕 90 帧 → `Task_Truck1` 行驶 451 帧颠簸 / 箱子 1 帧跳动 / 第 150 帧淡入 → `Task_Truck2/3` 19 项横移表 → 卸载 90 帧 → 开门 120 帧并切换 `(4,1..3)` 门图块 525/533/541→520/528/536；相机 pan 按原版 `SetCameraPanning`：BG 与人物精灵共用 `base + pan`（屏幕位移同为 −pan），仅三个箱子另写 `基准 − pan` 叠加滑动/跳动）、`_intro_cut`（`StepOffTruck` → `GoInsideWithMom`：候场玩家朝南，`jump_right` 16 帧 `sJumpY_Normal`（首帧即右移 1px、相机不随跳跃高度晃动；跳跃沿用普通行走贴图朝东翻转的 `GoEast` 帧 7 迈步→帧 2 并脚，原版 `InitJumpRegular` 不切 `FIELD_MOVE` 取精灵球动画；`OBJ_EVENT_GFX_TRUCK` 等 `frames<=1` 的 inanimate 单帧物件不随朝向镜像，保持车头朝左/尾门朝右，玩家从右侧车尾跳出）、门开合动画、门动画之上重绘门格 NPC（妈妈出门不再被门板遮挡）、妈妈出门/关门/走近、原版 8 页对话等待确认、并行到门口、开门进屋隐形、关门后 `warpsilent` 至 1F (8,8)/(2,8) 并置 `INTRO_STATE=3` 等旗标）与 `_movein_cut`（1F `EnterHouseMovingIn` 逐帧过场：两人先停在 (8,8)/(9,8)（女 (2,8)/(1,8)）朝北对话 → 妈妈面向玩家、玩家面向妈妈 → 第二段对话后 `INTRO_STATE=4` → 玩家 `walk_up` 16 帧到 (8,7)/(2,7) 朝北、妈妈朝北）；`script_vm.gd` 新增 `ScriptVM.initial_map_flags()`，`system_new_game` 执行 `EventScript_ResetAllMapFlags` 的 159 个 `setflag`，修复屋内/二楼门口出现“另一个自己”与堵路（`FLAG_HIDE_..._RIVAL_BEDROOM` / `..._BRENDANS_HOUSE_BRENDAN` / `..._PLAYERS_HOUSE_DAD` 等）；新增 `get_truck_sequence_state() / get_intro_cutscene_state() / get_movein_cutscene_state()`；`_cell_at` 的 2×2 边界图块循环按原版 `MAP_OFFSET=7` 换算为局部坐标奇偶 `(wx&1)+((wy&1)<<1)`（旧实现多 +1 使地图四周树图块错位一格只显示半棵）；`test_export.gd` 2105 PASS（跳跃贴图回归：不切 `FIELD_MOVE`，前 8 帧 frame7/后 8 帧 frame2 朝东翻转）。
  - **新游戏开场修复（六十·补4）**：`scripts/birch_speech.gd` 主菜单按原版重画为蓝紫底+左上菜单框；莲叶童子仅在精灵球释放后出现；精灵球按原版 16×16 绘制；命名界面按原版窗口坐标重排且输入框初始为空（移除预填字串）；移除主角缩小的额外下移；开场结束改从 InsideOfTruck 卡车开场并触发全部开场事件（原为直接跳未白镇）。
  - **标题精灵中心坐标修正（六十·补3补）**：`scripts/title_screen.gd` 按原版 OAM 中心坐标定位，新增 `VERSION_DRAW_OFFSET=(-32,-16)` 与 `BANNER_DRAW_OFFSET=(-24,-4)`，修正 `EMERALD VERSION`、`PRESS START` 与版权行相对画面右移/下移的“歪了”问题；与 mGBA 真实 ROM 抓帧文字外框完全一致。
  - **空昵称与背包空槽残留密文单独修复（六十·补）**：`_encode_mon_nickname` / `_put_empty_nickname_raw` 保留空昵称空串及非规范原始字节（`nickname_raw`，覆盖队伍/箱子/培育屋/殿堂）；`reconcile_bag_slots` 将完整槽位与当前背包按原版增删语义对账——未改动原样保留，运行期改背包时保留未触碰空槽 `quantity` 残留密文、移除槽位归零、新增物品写入首个空槽，`overworld.gd` 不再丢弃 `bag_slots`；`tests/test_save_sav.gd` **119 PASS / 0 FAIL**。
  - **SaveBlock1 剩余区段补齐（六十）**：按真实 BPEE 存档剩余 718 个差异字节逐段补齐 `SaveBlock1`：`mapView[256]@0x34`；背包完整槽位 `bag_slots`（五口袋全槽位，未使用槽位 `quantity` 残留密文 `0xA117` 解密为 `0x24A4` 并按 key 重加密逐字节还原）；`gameStats[64]` 全量 `game_stats_all`（XOR key，保留未映射项如 `GAME_STAT_SAVED_GAME=2`）；`tvShows[25]`（`kind/active` + 34B union data 原样保留）；`pokeNews[16]`、`outbreak`、`gabbyAndTyData`（含 bitfield 字节）、四组 `easyChat*[6]`、`mail[16]`（每项 0x22 全字段 + 固定文本）、`unlockedTrendySayings`、`OldMan`、`dewfordTrends[5]`、`contestWinners[13]`、`externalEventData` / `externalEventFlags`（修正 byte0 padding 掩码 0xF8）、`EnigmaBerry`、`mysteryGift`（WonderNews/WonderCard/CardMetadata/NewsMetadata/trainerIds 全字段含 8 段文本）、`unused_3598`、`ramScript`（含 995B 脚本）、`recordMixingGift`、`lilycoveLady`、`registeredTexts[10][21]`、`unused_3D5A`、`TrainerHillTimes[4]`、`TrainerHillSave.unused/flags`、`WaldaPhrase`、`berryBlenderRecords/unused_9C2/trainerRematches` 等。新增固定文本 `_put_decoded_text/_write_decoded_text(/ _lines)` 保留非规范字节；`decode_gba_name` 修正 `0x00` 空格与尾部空格（箱子名 `BOX 1..13` 字节一致）；`decode_box_mon` 空昵称不再回退物种名；`overworld.gd` 新增 `_sav_sb1_extras / _sav_bag_snapshot`，`_apply_save_document → _save_build_payload` 透传全部区段（运行期改背包时按六十·补槽位对账）。真实 `/tmp/real_rom.sav` 导入→重导出 14 个逻辑扇区 payload **0 差异**（SaveBlock1 718B→0、Storage 47B→0）；`tests/test_save_sav.gd` **119 PASS / 0 FAIL**；mGBA + 真实 BPEE ROM 加载重导出档主菜单 CONTINUE 与 LittlerootTown 玩家/NPC 正常显示。
  - **对象事件逐字段与扇区 30/31 建模（五十九）**：`SaveBlock1.objectEvents@0xA30`（16×0x24）与 `objectEventTemplates@0xC70`（64×0x18）由 base64 原字节改为逐字段字典编解码（ObjectEvent 4 字节标志位 / sprite/graphics/movement/trainer/local_id/map / 经纬度坐标 / 朝向与范围位域 / 元瓦片行为与动作索引；模板 local_id / graphics_id / kind / 坐标 / elevation / movement / 范围 / trainer / script / flag_id 及各 padding），旧 base64 字符串/字节数组仍兼容；特殊扇区采用整扇区首 4B 哨兵 `0xB39D` + 4092B payload（无普通页脚）：扇区 30 `TrainerHillChallenge` 逐字段（header / 4 层 `TrainerHillFloor`：2 训练家 `TrainerHillTrainer` 6 只 `BattleTowerPokemon` + 0x124 `TrainerHillFloorMap` metatile/collision/coords/directions/ranges；层校验和 `CalcByteArraySum`）与扇区 31 `RecordedBattleSave` 逐字段（双方 6 只 100B 宝可梦、4 玩家名/性别/ID/语言、rngSeed、battleFlags、battlers、opponent/partner/multiplayer、lvlMode/frontierFacility/brainSymbol/battleScene/textSpeed、AI_scripts、混合朋友/学徒、6 项 easyChatSpeech、4×664B `battleRecord`、前 3964B 字节和校验和）；`export_sav` 写物理扇区 30/31 并返回写入标志，`import_sav` 校验哨兵并还原；`overworld.gd` 同图保存保留并透传扇区 30/31、换图丢弃对象事件并强制 `continue_game_warp=true`。测试 `tests/test_save_sav.gd`（97 PASS）覆盖逐字段落盘偏移（ObjectEvent 标志 `0x50418081`、模板脚本/负坐标/padding、扇区 30/31 哨兵/padding/字节和/字段解码、导入→重导出逐字节一致）；真实 `/tmp/real_rom.sav` 对象事件与模板两区导入→重导出逐字节一致（SB1 其余未建模字段仍余 718B 差异），mGBA + 真实 BPEE ROM 加载重导出存档正常显示玩家与 NPC。

  - **操作**：野外方向键 / `WASD` 移动，`Shift` 跑，`Z` / `Enter` / `Space` 交互与翻页（`A`，面对碎岩按此键碎岩、面对动画门朝北走自动开门进场），`↑↓` 选择 YES/NO，`C` 开关调试叠加（红框=不可通行、橙框=coord trigger、黄框=warp、紫点=bg 事件、青框=野生精灵，顶部 HUD 显示地图 / 坐标 / 高度 / 行为 / 野生数量 / 模式 `VIS` / `HID` 及 `SURF` / `BIKE:X` / `FISH:phase` / `JUMP`），`V` 切换明雷 / 暗雷，`B` 开关自行车，`F` 抛竿 / 收竿（面向水面钓鱼），`T` 打开 / 关闭训练家卡（TRAINER CARD / 玩家信息；卡内 `Z`/`Enter`/`Space`=A 翻面 / 背面按 A 关闭、`X`/`Backspace`=B 翻回 / 正面按 B 关闭、`Esc`/`T` 关闭），`P` 打开 / 关闭宝可梦图鉴（POKéDEX；图鉴内方向键移动、`Z`/`Enter`/`Space`=A、`X`/`Backspace`=B、`Tab` 开始菜单、`S` 搜索、`Esc` 返回上一级 / 关闭），`N` 打开 / 关闭领航员（POKéNAV；方向键移动、`Z`/`Enter`/`Space`=A、`X`/`Backspace`=B、`Esc` 返回上一级 / 关闭），`K` 打开 / 关闭华丽大赛，`E` 打开 / 关闭 Easy Chat，`U` 打开 / 关闭 Union Room（三界面均为方向键 / `WASD` 移动、`Z`/`Enter`/`Space`=A、`X`/`Backspace`/`Esc`=B），`Esc` 回主界面；`F5` 打开存档确认框（YES/NO，`↑↓`/`W S` 移动、`Z`/`Enter`/`Space` 确认、`X`/`Esc`/`Backspace` 取消）；主菜单 `↑↓`/`W S` 选择、`Z`/`Enter`/`Space` 确认；战斗场景方向键选择、`Z` / `Enter` 确认、`X` 取消、`Esc` 中止。
  - 说明：当前运行时聚焦「地图本身 1:1」+ 野生精灵分布、明雷 / 暗雷与遇敌修正、自行车 / 跳台 / 冲浪 / 钓鱼四类场地行为、碎岩与门开合进场动画，以及战斗进场与完整战斗流程；NPC 阴影、骑行专用音效、碎岩 / 开门音效、战斗技能动画 / 音效等仍未实现（遇敌修正未含对战金字塔楼层 Stench 3/4，战斗已支持按 trainers.json 读取原版训练家多只队伍（IV×31/255 换算、自定义招式、连续换宠）、训练家按职业使用恢复药水与个性化出招策略、地图 ON_FRAME / ON_WARP / ON_RESUME 条件表、VAR_FACING / VAR_LAST_TALKED、VM 对象指令回写 NPC 与训练家视线挑战，以及五十新增的时钟 / PC / 树果 / 孵蛋 / 方块 / 选美 / 闪光 / 交换 / Safari / 渡轮 / 开拓区 / 密语 / 场地效果 / 缆车 / 存档等系统层规则；仍未包含 e 卡训练师数据接口与对应的 eReader 内容）。

- **启动标题画面（GBA 原版素材复刻，`scenes/title.tscn`）**：完整开场结束后进入 **240×160（窗口 720×480）** 的原版绿宝石标题画面。全部画面由 pokeemerald 原版素材直接绘制（`assets/gba/title/`，导出脚本 `tools/export_gba_title_assets.py`）：`pokemon_logo.png`（256×64，BG2 仿射层）、`emerald_version.png`（左右 64×32 两半）、`press_start.png`（5 段 32×8 拼成 PRESS START 与 ©2005 GAME FREAK 字条）、`logo_shine.png`（64×64 扫光遮罩）、`bg_rayquaza.png` / `bg_rayquaza_mark.png`（BG0 远景剪影与调色板索引 15 标记色遮罩）、`bg_clouds.png`（BG1 云层）。流程对齐 `src/title_screen.c`：白色淡入（20 帧）→ **阶段 1** 黑底上亮化的 Pokémon 标志（`y` 下移 32px，BLDY=12），扫光精灵以 4px/帧掠过，第 176 帧触发 DOUBLE 双扫光（8px/帧 ×2 + 不可见背景亮度驱动，亮度升至白并在 x=132/136/140/144 闪翡翠绿）第 64 帧触发 SINGLE 单扫光 → **阶段 2** EMERALD VERSION 横幅从 y=2 逐帧下降至 66 并按原版 `gTitleScreenAlphaBlend` 淡入，标志每 2 帧上滑 1px 回到 y=0，背景恢复纯黑 → **阶段 3** 显示 BG0/BG1：云层每 4 帧垂直滚动 1px 并带 64 扫描线周期、4px 幅度的扫描线波浪；Rayquaza 剪影按 `UpdateLegendaryMarkingColor` 每 4 帧在 RGB(0,9,12)↔RGB(31,31,12) 间呼吸变色；PRESS START 以 16 帧亮 / 16 帧灭闪烁，版权行常显。音乐为循环播放的原创芯片风格音轨（`assets/audio/title_theme.wav`，14.55 秒、单声道 22050 Hz，非原版曲目），按 `M`（或 `toggle_music`）开关，按 `Esc` 退出。操作：任意键 / 点击 / 手柄键在阶段 1/2 直接跳到完整标题画面，在标题阶段触发白幕 24 帧淡出并切换到主界面；`change_scene_on_start = false` 时只进入淡出完成态（供测试），`start_game()` 重复调用只触发一次 `started` 信号。
- **GBA 主界面（`scripts/gba_ui.gd`）**：沿用原版绿宝石的窗口 / 菜单光标 / 列表翻页风格，全部内容在 240×160 内完成：
  - 布局：顶栏（标题 + `当前/总数`）、中间 121px 内容区（8 行 × 15px 列表，右侧 3px 金色滚动条）、底栏（操作提示 + 「搜索」按钮）；地图页为 240×121 画布（`MapCanvas` 直接复用，支持拖动 / 滚轮缩放，顶栏叠加地图名与序号）。
  - 主菜单 9 项：地图浏览、宝可梦图鉴、训练家图鉴、道具图鉴、文本表、培育计算、战斗计算、1v1 对战模拟、2v2 对战模拟；主菜单与各列表支持 ↑↓ 移动光标、PageUp / PageDown 翻页。
  - 键盘：`Enter` / `Space` / `Z` 确认；`Esc` / `Backspace` / `X` 返回上一层；←→ 切换（地图换图、道具切分类、详情换一只 / 一件 / 一条、设置行加减）；地图页 `W` 从当前地图进入原版地图漫游；`/` 打开搜索；`Tab` 翻子页（培育计算：能力值 → 个体/努力 → 孵蛋；战斗计算：设置 → 伤害 → 捕捉 → 经验；模拟器：状态 → 日志 → 设置）；模拟器状态页 `A` 下一回合、`S` 自动对战、`R` 重开（换种子）；培育孵蛋页 `A` 孵 1 枚、`S` 孵 100 枚。
  - 鼠标：点击行选中 / 进入，点击底栏「搜索」，点击「◀ ▶」箭头切换设置项。
  - 搜索覆盖层：各列表页底栏「搜索」按钮或 `/` 键打开独立输入框，实时过滤并显示「匹配 N 条」，`Enter` 确认、`Esc` 取消；详情文本（BBCode 自动缩到 9–14 号字）用 `ScrollContainer` 滚动，保留物种 / 地图 / 脚本 / 文本 / 训练家 / 道具 / 计算器 / 战斗 / 叫声等可点击链接。
- **资源导出**：`python3 tools/export_gba_title_assets.py --src /path/to/pokeemerald --out assets/gba/title` 会重新生成全部标题素材与剪影遮罩，并把 pokeemerald 的原始 PNG / tilemap bin 保留在 `assets/gba/title/source/` 以便溯源。
- **左侧**：518 张地图列表，可按地图名 / ID / 图块组合 / 地图类型 / 天气搜索过滤。
- **中间画布**：像素级还原的地图（元瓦片图集 + 外圈边框）；支持鼠标左键拖拽平移、滚轮缩放、「－ / ＋ / 适应窗口」按钮。
  - 工具栏开关：**碰撞**（红色半透明叠加不可通行格）、**事件**（● 物件 ◆ 传送 ▢ 触发 ■ 告示）、**边框**、**网格**。
  - 底部状态栏：悬停显示 `格子 (x, y) · 元瓦片 #id · 可行走/碰撞 · 高度`。
- **右侧**：地图基本信息（尺寸、图块组合、类型、天气、音乐、连接）、事件数量、连接方向、**地图脚本表**（脚本标签可点击），以及该地图的野生遭遇表（草地 / 水面 / 碎岩 / 三种钓竿，按槽位列出物种、等级、几率）。
- **事件脚本查看器**：点击画布上的物件 / 告示 / 触发标记，或右侧地图脚本表里的脚本标签，右侧切换为脚本详情：
  - 列出脚本标签、来源 `文件:行号`、全局/局部标记与全部指令（跳转目标、移动脚本、文本标签高亮显示，可继续点击跳转）；
  - `msgbox` 等引用的文本标签会在「引用文本」区解码预览（`\n`、`\p` 换行，去掉 `$` 结束符）；
  - 脚本表显示 `map_script` / `map_script_2` 项，移动脚本显示动作序列，文本标签显示完整文本；
  - 点右上角「← 返回详情」回到地图详情。
- **训练家图鉴**：顶部「地图浏览 / 训练家图鉴 / 宝可梦图鉴」切换视图。左侧列出 854 名带队伍训练家（跳过 `NONE` 占位），可按训练家名 / ID / 职业 / 宝可梦搜索；右侧显示名称、职业与原版 ID、单打 / 双打、携带道具与队伍配置（物种、等级、IV 字段、携带道具、自定义招式或「按等级默认学习」），队伍物种可点击跳转到宝可梦图鉴。
- **宝可梦图鉴**：左侧列出 386 种宝可梦，可按名称 / 编号 / 属性（中英文）/ 特性搜索；右侧显示图鉴编号、属性标签、图鉴介绍（分类 / 身高 / 体重 / 介绍文本）、**形态差异**（飘浮泡泡的天气 4 形态与属性变化、代欧奇希斯绿宝石固定速度形态与对战种族值、未知图腾 28 形态字母表、晃晃斑 4 斑点 × 256 位置组合）、六项基础能力值与条形图、特性及效果说明、性别比例、捕获率、基础经验、成长速度、蛋组、孵化周期、亲密度、体色、携带道具、**可播放的 GBA 原始叫声**（`▶ 播放叫声` 载入 `data/cries/*.wav`，播放中变为 `■ 停止叫声`，显示 Cry 编号与文件大小）、攻防两端属性相性（攻击 / 防御的 2× · ½× · 0× 类型）、可点击的进化链、野生分布（地图可点击跳转地图浏览，显示方式 / 等级区间 / 几率，超过 12 处折叠）、升级招式（含 Lv、属性、威力、命中、PP、优先度与效果描述，以及 **物理 / 特殊 / 变化类别、目标、追加效果概率与说明、招式标志**（接触 / 可保护 / 吃魔法反射 / 可被抢夺 / 可被模仿 / 王者之证））、TM/HM 招式与蛋招式。地图遭遇表里的物种名同样可点击跳转。
- **培育 / 个体值计算器**：顶部「培育计算」视图。左侧 386 种宝可梦列表（名称 / 编号 / 属性 / 特性搜索）；右侧「能力值计算」按第三世代公式实时计算 1–100 级六项实数值（等级、25 种性格增减修正、个体值 0–31 / 努力值 0–255 输入，努力值合计超过 510 标红，显示六项合计与性格说明，支持「个体全 31」「努力清零」）；「培育 / 孵蛋模拟」选择亲代 A / B 的物种、性格、携带道具（不变之石 / Lax Incense / Sea Incense / Light Ball）与六项个体值，显示兼容性评分（同种同训练家 50、同训练家异种 20、不同训练家同种 70 / 异种 50、百变怪 20 / 50 与不相容原因）、后代物种（基础形态、尼多兰 / 甜甜萤性别分支、熏香与电气球效果）、孵化轮数与步数，并可模拟孵化 1 枚或 100 枚统计（平均个体、最高、单项 31 次数、5V 数量、后代分布）。宝可梦图鉴底部提供「在培育计算器中打开」的 `calc:` 链接。
- **战斗计算器**：顶部「战斗计算」视图，包含「伤害 / 命中计算」「捕捉计算」「经验 / 升级计算」三段（能力值按 31 个体 / 0 努力 / 所选性格计算）。攻方 / 守方各可选 386 种宝可梦、等级 1–100、25 种性格、物种特性、状态（无 / 灼伤 / 麻痹 / 中毒 / 睡眠 / 冰冻）、HP% 与六项能力等级（-6 … +6），并可各携带 1 件道具（全部 310 项可选，其中 70 项携带效果生效：专爱头巾 / 物种限定倍率 / 17 种属性增强 + 海之熏香 / 光粉 / 焦点镜 / 大葱 / 吉利拳 / 剩饭 / 贝壳之铃 / 力量护腕 / 幸运蛋 / 43 种树果等；面板显示道具名、修正备注与命中 / 暴击率变化）；招式区支持 354 招搜索（名称 / 属性 / 类别 / 效果描述），显示类别、威力、命中、PP、优先度、目标与效果说明。伤害按 `CalculateBaseDamage` / `Cmd_critcalc` / `Cmd_typecalc` / `ApplyRandomDmgMultiplier` 计算，显示 STAB、属性相性逐项倍率、16 档随机（85–100%）的普通 / 暴击范围与平均值、对守方当前 HP 的可击倒比例、暴击率（1/16，易击中要害招式 1/8）、命中率与命中 / 闪避等级修正，以及天气（晴 / 雨 / 冰雹 / 沙暴）、反射壁、光墙、双打（2v2）等修正；内置特性效果：大力士 / 瑜珈之力、活力、毅力、厚脂肪、神奇鳞片、茂盛 / 猛火 / 激流 / 虫之预感、飘浮、蓄水 / 蓄电 / 引火、神奇守护、战斗盔甲 / 贝壳盔甲、复眼、沙隐、无关天气 / 气闸。捕捉区沿用守方的物种 / 等级 / 性格 / HP% / 状态，可选 12 种精灵球（含捕网球 / 潜水球 / 巢穴球 / 重复球 / 计时球的条件倍率、水下与已捕获选项与计时球回合数），显示判定值 `a`、摇晃阈值 `b`、单次摇晃成功率与连续 4 次摇晃的捕获概率、`a > 254` 或大师球必定捕获。经验区以守方为击败方、攻方为获得方，按 `Cmd_getexp` 计算基础经验、参战数量平分、训练家战 / 幸运蛋 / 交换的 ×1.5 加成立即显示步骤、成长曲线 Lv50 / Lv100 总经验与升级进度。宝可梦图鉴底部提供「在战斗计算器中作为攻方」的 `battle:` 链接。
- **对战模拟器**：顶部「对战模拟」视图，1v1 回合制对战。双方各可选 386 种宝可梦、等级 1–100 与携带道具（全部 310 项，默认无；70 项携带效果按第三世代触发并写入日志：剩饭 / 贝壳之铃 / 专爱头巾锁招 / 先制之爪 / 王者之证 / 气势头带 / 白色药草 / 力量护腕（速度减半）/ 幸运蛋（经验 ×1.5）/ 苹野果（PP 归零回复 10）/ 祝福之果（HP ≤ 1/4 聚气）/ 树果汁 / 异常治愈与 HP 回复树果 / 能力激发树果等）（默认招式取升级表当前等级最后 4 个，也可通过接口自定义），可设置随机种子复现对局；左侧控制面板支持开始新对战、选择我方招式执行一回合或自动打完（上限 60 回合），右侧状态栏显示双方 HP 条 / 特性 / 状态 / 能力等级 / 天气 / 反射壁与光墙回合，日志区逐回合记录出招与结算。出招顺序按先制度 → 速度（力量护腕减半、麻痹 1/4）→ 同速随机，命中、暴击、16 档随机伤害、属性相性与特性沿用战斗计算器；支持 PP 消耗（耗尽自动挣扎）、灼伤 / 中毒 / 剧毒 / 麻痹 / 睡眠 / 冰冻、混乱（50% 自伤）、畏缩、保护、反射壁 / 光墙、寄生种子、束缚、天气与回合末伤害、能力等级增减（含剑舞 / 龙舞 / 冥想 / 健美 / 腹鼓 / 黑雾 / 自我暗示等组合招式）、吸收 / 反作用力 / 连续攻击 / 固定伤害 / 一击必杀 / 大爆炸等招式效果，以及击败后的经验值与升级重算能力值。
- **2v2 双打模拟器**：对战模拟视图右上角「2v2 双打」进入（或 `set_view("sim2")`）。双方各 2 只宝可梦同时在场，四只按先制 → 速度（力量护腕减半、麻痹 1/4）排序行动；左侧可分别为四个槽位选择物种 / 等级 / 携带道具（310 项） / 自定义招式（默认招式取升级表当前等级最后 4 个），我方两只各自选择招式与目标（敌方① / 敌方②）；每只携带的道具在命中、伤害、回合末与濒死时独立结算（剩饭回复 / 文柚果回复 / 专爱头巾锁招 / 贝壳之铃吸血 / 先制之爪抢速 / 王者之证畏缩 / 气势头带留 1 HP / 力量护腕减速 / 幸运蛋经验 ×1.5 / 苹野果 PP 回复 / 白色药草与各类树果）；同一套逻辑也支持双方各带背包道具并以 `ITEM:<道具键>` 行动（先制度 6，消耗库存，`bag_a` / `bag_b` 字典，适用于回复药 / 状态药 / 复活药 / PP 回复 / X 强化 / 防御护符 / 要害强化）。支持范围招式（`target` 为对手全体的 SURF / ROCK_SLIDE / GROWL 等，以及全场的 EARTHQUAKE / EXPLOSION 等）逐目标命中并享受双打减半，双打反射壁 / 光墙减伤 2/3，帮手（HELPING_HAND 使同伴下一招威力 ×1.5）与掩护（FOLLOW_ME 吸引对方单体招式），保护只保护使用者，同伴会被全场招式波及，先手击倒的目标跳过本回合行动；一只倒下后另一只继续战斗，双方全员倒下判平局。右侧状态面板显示四只 HP 条 / 特性 / 状态 / 能力等级 / 天气 / 屏障回合与胜负，日志按回合记录四只的行动、范围命中与经验；击败对手后存活的两只平分经验并逐只升级重算能力值。
- **脚本运行面板（解释器）**：在事件脚本详情点右上角「▶ 运行」，右侧切换为「运行脚本」面板：
  - 逐步执行脚本并在日志中输出对话（含 `\n` `\p` 换行与 `{PLAYER}` `{STR_VAR_n}` 占位符替换）、选择记录、道具 / 金钱 / 队伍变动、训练家 / 野生战斗、移动脚本、传送与天气变化；每条对话下方附带可点击的 GBA 字节摘要（如 `GBA C2 D9 E0 …（42 字节）`）；
  - 运行面板底部停靠「GBA 字节预览」：可用 `◀` / `▶` 在多条对话间切换（日志中的 GBA 摘要也可点击直达），显示当前对话文本、按 8 字节/行排版的十六进制转储（`FC`/`FD`/`F9`/`FE` 等控制字节高亮为蓝色、`FF` 结束符为金色）、逐 token 的字节明细（偏移 / 原始字节 / 含义，如 `字符 'I'`、`占位符 {PLAYER}`、`控制码 {PAUSE 15}`、`结束符 EOS`）及字节数 / 重编码一致性校验；
  - 遇到 `msgbox YESNO`、`yesnobox`、`multichoice` 时暂停并显示选项按钮（如 YES / NO 或真实多选菜单项），点击后继续执行并写入 `VAR_RESULT`；
  - 底部「状态」摘要显示本次运行修改变量、置位/清除的标志、背包、金钱与队伍；出错时显示原因（如 `missing_label` / `step_limit` / `call_depth`）；
  - 右上角可「↻ 重跑」或「← 返回脚本」；非事件脚本（地图脚本表、文本、移动脚本）不显示运行按钮。
- **脚本调试器（断点 / 单步 / 回退）**：运行面板顶部增加调试工具条：
  - 脚本详情每条指令前有 `○` / `●` 断点标记，点击 `○` 设为断点（`●` 红色），再次点击取消；运行到断点所在指令前暂停并显示「暂停（断点）」、当前标签、指令序号、调用栈深度与下一条指令；
  - 「单步」执行一条指令后暂停（`step`）、「步过」跨过 `call` / `callstd` 子脚本、「▶ 继续」运行到结束 / 等待选择 / 下一个断点、「↶ 回退」恢复到上一次单步 / 继续 / 选择前的完整状态（变量、标志、背包、日志、GBA 预览同步回退）；
  - 「跳转到脚本标签」输入任意事件脚本标签即可从该标签重新开始运行（无效标签输入框标红且不改变当前运行）；运行日志记录 `● 命中断点：标签:指令`；
  - 「状态监视」列出本次运行修改的全部变量（最多 24 项）与置位 / 清除的标志（最多 12 项），以及背包、金钱与队伍。
- **道具图鉴**：顶部「道具图鉴」切换到全部 310 种道具的浏览视图。左侧列表显示「中文名 · 道具键」，可按名称 / 英文名 / 说明搜索，并按 16 种分类（回复药 / 状态药 / 复活药 / PP 回复 / 战斗道具 / 强化剂 / 树果 / 携带道具 / 精灵球 / 招式学习器 / 邮件 / 进化石 / 素材 / 贵重品 / 重要物品 / 其他）筛选；右侧显示编号、分类、口袋、价格、中文说明与原版英文说明、携带效果（70 项，含中文解释与树果自动发动提示）、战斗 / 场地使用方式和效果数据，TM / HM 显示对应招式（键 / 名称 / 属性 / 威力）。`select_item_by_key` 可定位任意道具，`item:` 元链接可直接跳转。
- **文本表浏览器**：顶部「文本表」切换到 7,955 条文本的浏览视图。左侧列表可按标签 / 文本内容 / 来源文件搜索（显示 N / 7955），右侧显示完整详情：文本标签、来源 `文件:行号`、字符数与 GBA 字节数、盲文标记、源码原文、解码换行后的预览、按 8 字节/行着色的十六进制转储（`FC`/`FD`/`F9`–`FE` 控制字节蓝色、`FF` 结束符金色）、逐 token 字节明细（偏移 / 字节 / 含义，如 `占位符 {PLAYER}`、`换行 \n`、`结束符 EOS`，过长时截取前 240 个 token）与字节数 / 重编码一致性校验及 token 分类统计。脚本视图里的文本标签（含「引用文本」）可点击跳转到文本表并选中对应条目。
- **全局搜索**：顶栏右侧搜索框输入即搜（0.18 秒防抖，回车立即搜索，Esc 关闭），结果面板按 **地图 / 训练家 / 宝可梦 / 脚本 / 文本** 分类列出命中项与总数（每类最多 8 条，超出提示「另 N 项」），点击结果跳转到对应视图并选中（地图浏览 / 训练家图鉴 / 宝可梦图鉴 / 脚本详情 / 文本表）；训练家按其队伍物种匹配，脚本按标签与指令参数匹配，文本按标签与正文匹配。

截图见 `screenshots/`：

| 文件 | 内容 |
|---|---|
| `01_petalburg_city.png` | 默认界面，橙华市（30×30）与右侧信息/遭遇表 |
| `02_route101_collision.png` | 101 号道路 + 碰撞叠加 + 事件标记 + 悬停格信息 |
| `03_route104_route.png` | 104 号道路全图（40×80，3200 格） |
| `04_interior_house.png` | 室内地图（未白镇主角家 1 层） |
| `05_search_route119.png` | 搜索过滤 `Route11` 与 119 号道路（含钓鱼遭遇） |
| `06_script_viewer.png` | 未白镇 NPC 事件脚本查看器（指令列表 + msgbox 引用文本预览） |
| `07_script_runner.png` | 解释器运行绿岭市幽灵石 NPC 脚本，停在 YES / NO 选择处 |
| `08_script_runner_done.png` | 选择 YES 后的运行结果（获得 KING'S ROCK、设置标志、变量摘要；底部 GBA 字节预览面板显示十六进制转储与字节明细） |
| `09_trainer_browser.png` | 训练家图鉴视图：搜索列表与 DUSTY_1 的详情（职业、队伍、招式） |
| `10_pokemon_browser.png` | 宝可梦图鉴视图：WURMPLE 的图鉴介绍、属性、能力值条、概览、特性说明与属性相性 |
| `11_pokemon_wild_moves.png` | 宝可梦图鉴滚动区域：野生分布（可点击地图）与升级招式效果描述 |
| `18_pokemon_forms.png` | 宝可梦图鉴：CASTFORM 的形态差异（天气 4 形态与属性）、基础能力值与叫声播放行 |
| `19_move_mechanics.png` | 宝可梦图鉴招式区：每招的物理 / 变化类别、目标、追加效果概率与说明、招式标志以及叫声行 |
| `20_pokemon_deoxys.png` | 宝可梦图鉴：DEOXYS 的固定速度形态与对战种族值（sDeoxysBaseStats） |
| `21_calc_stats.png` | 培育计算器：TREECKO Lv100 内敛 252 特攻 / 252 HP / 4 速度的六项能力值与性格修正 |
| `22_calc_breeding.png` | 培育计算器滚动区域：亲代设置、兼容性与后代物种 / 孵化步数说明 |
| `23_calc_egg.png` | 培育计算器：模拟孵蛋结果（后代、性格、个体值、Lv5 能力值与孵化步数） |
| `24_battle_damage.png` | 战斗计算器：CHARMANDER EMBER 对 BULBASAUR 的克制伤害、暴击范围与捕捉判定 |
| `25_battle_capture_exp.png` | 战斗计算器滚动区域：高级球 + 睡眠捕捉概率与训练家战 / 幸运蛋经验升级进度 |
| `26_battle_sim.png` | 对战模拟器：CHARMANDER 对 BULBASAUR 的逐回合日志、HP 条与胜负结算 |
| `27_battle_sim_status.png` | 对战模拟器：灼伤每回合 1/8 伤害与剑舞攻击 +2 的状态栏标签 |
| `28_battle_sim2.png` | 2v2 双打模拟器：SURF 同时命中两只对手、掩护 / 帮手选项与四只 HP 条状态栏 |
| `29_battle_items.png` | 战斗计算器：CHARMANDER 携带木炭、BULBASAUR 携带光粉，面板显示道具、伤害修正备注与 90% 命中 |
| `30_sim_items.png` | 1v1 模拟器：剩饭 + 文柚果下拉，状态栏道具标注与回合末剩饭回复 7 点日志 |
| `31_sim2_items.png` | 2v2 双打模拟器：四槽位道具下拉（剩饭 / 文柚果）与回合末回复日志 |
| `32_items_dex.png` | 道具图鉴：310 项列表与剩饭详情（分类 / 价格 / 中文与英文说明 / 携带效果 / 使用方式） |
| `33_items_dex_tm.png` | 道具图鉴：TM01 详情（教授招式 FOCUS_PUNCH · 格斗 · 威力 150） |
| `34_items_dex_berry.png` | 道具图鉴：兰萨果详情（树果分类、HP ≤ 1/4 聚气与携带树果说明） |
| `35_title_gba_logo.png` | GBA 标题画面阶段 1：黑底亮化 Pokémon 标志（下移 32px）与扫光掠过 |
| `36_title_gba_version.png` | GBA 标题画面阶段 2：EMERALD VERSION 横幅下降渐显、标志上滑 |
| `37_title_gba_title.png` | GBA 标题画面完成态（240×160 原版素材，3× 显示）：标志 / 版本横幅 / 雷空坐剪影 / 云层 / 闪烁 PRESS START 与版权行 |
| `38_menu.png` | GBA 主菜单（240×160，720×480 3× 显示）：9 个模块、选中行金边橙光标与右侧金色滚动条 |
| `39_maps.png` | GBA 地图浏览：240×121 橙华市地图画布、事件标记与底栏键鼠提示 |
| `42_map_info.png` | GBA 地图信息页：尺寸 / 图块 / 类型 / 天气 / 连接与遭遇摘要 |
| `43b_poke_search.png` | GBA 宝可梦列表搜索覆盖层：输入 `CHAR` 实时显示匹配条数 |
| `44_poke_detail.png` | GBA 宝可梦图鉴详情：图鉴介绍、属性与能力值 |
| `46_trainer_detail.png` | GBA 训练家图鉴详情：职业、队伍与招式 |
| `47_items_list.png` | GBA 道具图鉴列表（310 项，分类与搜索） |
| `50_calc.png` | GBA 培育计算能力值页：物种 / 等级 / 性格设置与六项能力值 |
| `51_calc_ivs.png` | GBA 培育计算个体 / 努力值调整页（16 步进、Shift 大步） |
| `53_battle_set.png` | GBA 战斗计算设置页：攻守物种 / 等级 / 招式 / 天气滚动窗口 |
| `54_battle_dmg.png` | GBA 战斗伤害结果页：16 档随机、暴击、克制与命中 |
| `55_sim_status.png` | GBA 1v1 模拟器状态页：双方 HP 条、特性、状态与回合数 |
| `56_sim_log.png` | GBA 1v1 模拟器日志页（逐回合出招与结算，自动滚底） |
| `57_sim_set.png` | GBA 1v1 模拟器设置页：物种 / 等级 / 道具 / 种子等 |
| `58b_sim2_set.png` | GBA 2v2 双打模拟器设置页：四槽位物种 / 等级 / 道具 / 种子（8 行滚动） |
| `59_text_list.png` | GBA 文本表列表页（7,955 条，搜索与计数） |
| `60_text_detail.png` | GBA 文本详情页：BBCode 缩字号、滚动与字节信息 |
| `61_title_anim.gif` | 启动标题画面完整动画（480×320，255 帧 / 30fps，约 8.5 秒循环）：淡入 → 标志扫光 → 横幅下降 → 标题循环 |
| `62_intro_copyright.png` | 开场 Scene 0 版权画面：黑底四行原版版权文字（240×160，720×480 3× 显示） |
| `63_intro_gf_logo.png` | 开场 Scene 1 前段：植物背景上 `GAME FREAK` 字母逐个弹出完成 |
| `64_intro_gf_emblem.png` | 开场 Scene 1 第 128 帧：蓝色 G 徽标出现在字母后方 |
| `65_intro_gf_disappear.png` | 开场 Scene 1 第 272 帧起：字母向外扩散缩小、徽标缩小消失 |
| `66_intro_anim.gif` | 开场 + 裂空座过场完整动画（480×320，30fps，77.8 秒，历史录制；裂空座过场现已从启动链路断开、文件保留）：版权画面 → 黑幕 → 字母弹出 → 徽标 → 变蓝 → 扩散消失 → 水滴 / 涟漪 → 闪光 → 向上摇镜 → 沙漠蜻蜓剪影 → 白幕 → Scene 2 骑行 → Scene 3 精灵球旋转转场 → 固拉多 → 盖欧卡 → 云层 → 闪电 → 裂空座攻击 / 能量球 → 白幕 → 过场 Scene 1–5 → 标题前淡出 |
| `67_birch_new_game.gif` | 新游戏开场完整动画（240×160 逐帧采样 112 帧 / 约 29 秒循环）：博士站平台 → 逐句欢迎词（多页 `\p` 分页）→ 精灵球原版开合 + 开球粒子 + BG 白闪 + 莲叶童子复色浮出飞入并落地挤压弹跳待机 → 长演讲 → And you are → 主角淡入（x=180）→ 性别菜单 → 独立米黄横纹命名画面（分组键盘 + 右侧 Lower/BACK/OK）→ YES/NO → You're PLAYER（主角先淡出、博士回归）→ Are you ready（缩小下移）→ 淡出。对话为薄荷绿圆角边框 + 白底深字，文字 / 键盘 / 按钮均为 pokeemerald 导出的原版像素字体与 9-slice 素材 |
| `67_intro_big_drop.png` | Scene 1 后半：大水滴沿叶片滑到叶尖（逻辑缩放 2.25×，按 0.5× 绘制缩放，字母后方） |
| `68_intro_ripple.png` | 大水滴落水后 3 个涟漪显形（同心环，每帧 ×0.95 收缩，绘制缩放 2×） |
| `69_intro_small_drops.png` | 第 368 / 384 帧两枚小水滴（逻辑 4.125×，绘制缩放 2.0625×）从 (48,0) / (200,60) 下落 |
| `70_intro_sparkles_pan.png` | 水面闪光阶段与摇镜开始（四层 BG 视差偏移） |
| `71_intro_pan_up.png` | 向上摇镜中途：前景叶片下移，顶部露出天空 / 远山 |
| `72_intro_pan_late.png` | 摇镜后段：BG0 已完全移出，BG1/BG2 依次下移 |
| `73_intro_flygon_front.png` | 第 832 帧沙漠蜻蜓剪影从植物前方飞入（priority 0） |
| `74_intro_flygon_behind.png` | 剪影飞出左边界后切换第 2 态（priority 3，在叶片之后） |
| `75_intro_flygon_sky.png` | 剪影在天空左上放大至约 3.2×（藏于前景叶片之后） |
| `76_intro_white_fade.png` | 第 1008 帧起 16 帧白幕淡出转场 |
| `77_intro_s2_ride.png` | Scene 2 开场：主角骑自行车在右侧、12 棵树视差掠过，背景为三层滚动草地 / 远山 / 天空 |
| `78_intro_s2_manectric.png` | 第 1088 帧落雷兽沿地面向左奔跑进入画面（每帧 −2px） |
| `79_intro_s2_manectric_circle.png` | 第 1168 帧落雷兽上移 12px 进入圆周跑（Sin/Cos 环绕） |
| `80_intro_s2_torchic.png` | 第 1224 帧起火稚鸡切 run 跟随主角（此时沙漠蜻蜓尚未入场） |
| `81_intro_s2_flygon.png` | 第 1394 帧沙漠蜻蜓从左侧飞入并悬停浮动 |
| `82_intro_s2_white_fade.png` | 第 1946 帧后 8 帧白幕淡出，Scene 2 向 Scene 3 过渡 |
| `83_intro_s3_pokeball.png` | Scene 3 精灵球转场：256×256 精灵球以仿射矩阵自转放大（每帧 alpha +0x400、zoom 递减） |
| `84_intro_s3_groudon.png` | 固拉多场景：上下黑边收窄至 32px，熔岩反色底 + 蓝 / 黑剪影与古代岩石上浮（蓝色发光轮廓） |
| `85_intro_s3_groudon_rocks.png` | 固拉多后段：发光色按 bg.pal 偏移渐变（轮廓变浅），镜头震动 / 缩放，岩石继续飞散 |
| `86_intro_s3_kyogre.png` | 盖欧卡场景：海洋背景 + 暗红轮廓盖欧卡 + 身体 / 鳍气泡（共 12 个），BG1VOFS 波浪 |
| `87_intro_s3_clouds.png` | 云层场景：太阳与左右云层向中心收拢（tCloudPos 每帧 −128） |
| `88_intro_s3_lightning.png` | 闪电场景：暗灰天空下裂空座剪影，3 节闪电精灵在 x=200 / x=40 闪烁，bank5 索引 13 闪白 |
| `89_intro_s3_rayquaza_charge.png` | 裂空座攻击开场：云层从 (9,10,10) 淡入，攻击任务逐帧把黄绿 / 红棕渐变写入 bank5 索引 14/8/12 |
| `90_intro_s3_rayquaza_orb.png` | 裂空座天空转亮、7 色轮廓显现，能量球在 (120,88) 显形并缩放（0.5×~1.0×） |
| `91_intro_s3_white_fade.png` | 裂空座攻击结束后全屏白幕淡出（0→16），随后调度标题画面 |
| `92_intro_rq_duo_fight.png` | 裂空座过场 Scene 1：固拉多 / 盖欧卡在雷雨云中对峙，雨幕扫描线滚动 |
| `93_intro_rq_lightning.png` | Scene 1 后段：闪电闪白 / 双神闪黑，双神相向逼近 |
| `94_intro_rq_takes_flight.png` | Scene 2：裂空座以 8bpp affine BG 从背后放大飞入，烟雾粒子扩散 |
| `95_intro_rq_flight_float.png` | Scene 2 后段：裂空座到位后上下浮动 |
| `96_intro_rq_light_beam.png` | Scene 3：聚光灯束逐行揭示，裂空座从云层上方开始下降 |
| `97_intro_rq_descends.png` | Scene 3 后段：裂空座沿光柱加速下降 |
| `98_intro_rq_charges.png` | Scene 4：黄色能量球与蓝色闪电纹滚动，裂空座俯冲蓄力 |
| `99_intro_rq_charges_dive.png` | Scene 4 后段：镜头震动后裂空座先后退再俯冲 |
| `100_intro_rq_chases_ring.png` | Scene 5：裂空座咆哮释放金色光环，推开固拉多 / 盖欧卡 |
| `101_intro_rq_chases_away.png` | Scene 5 后段：双神退场溅水消失，裂空座悬停，随后淡出至标题 |
| `102_birch_welcome.png` | 新游戏开场：小田卷博士站在黄色平台（莲叶童子）上，底部对话框为薄荷绿圆角边框 + 白底深字，逐字显示欢迎词 |
| `103_birch_pokemon.png` | 精灵球原版开合后放出莲叶童子（复色飞入落地待机），"This is a POKéMON" 对话阶段 |
| `104_birch_and_you.png` | "And you are" 阶段：平台滑走、博士淡出、主角（布兰登）在右侧 x=180 淡入 |
| `105_birch_gender.png` | 性别选择：BOY/GIRL 菜单与主角精灵，"Are you a boy? Or are you a girl?" 逐字显示 |
| `106_birch_naming.png` | 命名画面（独立米黄横条纹背景）：蓝框白底标题 "What's your name?" 与输入框、分组字母键盘（Lower / Upper / Symbols）、右侧竖排 Lower / BACK / OK 按钮 |
| `107_overworld_littleroot.png` | 原版地图漫游：未白镇 240×160 像素画面（NPC / 房屋 / 主角） |
| `108_overworld_petalburg.png` | 原版地图漫游：橙华市分层图块与 NPC |
| `109_overworld_debug_overlay.png` | 原版地图漫游调试叠加：不可通行红框 / trigger 橙框 / warp 黄框 / bg 紫点 / HUD |
| `110_overworld_house_warp.png` | 原版地图漫游：室内 warp 点与南箭头传送格 |
| `111_overworld_trigger_dialog.png` | 踩到 coord trigger 弹出原版分页对话 |
| `112_overworld_sign_dialog.png` | 道馆告示牌按 A 显示原版像素文本 |
| `113_overworld_choice.png` | 脚本 YES/NO 选择框（光标 + 白底绿边） |
| `114_overworld_route101.png` | 101 号道路草丛 / 高草顶层 / 原版 NPC |
| `115_wild_route101.png` | 野生精灵分布：101 号道路草丛中的刺尾虫 / 土狼犬 / 蛇纹熊（按原版分布放置） |
| `116_wild_encounter.png` | 面向野生土狼犬按 A 弹出原版文本 "Wild POOCHYENA appeared!" |
| `117_wild_debug_overlay.png` | 明雷调试叠加：青色方框位置与 HUD `w12 VIS` 数量 / 模式 |
| `118_wild_route102.png` | 102 号道路水塘：玛力露 / 角金鱼（水面）与鲤鱼王 / 龙虾小兵（岸边钓鱼点） |
| `119_wild_route102_debug.png` | 102 号道路明雷调试叠加（20 只位置青框与 HUD `w20 VIS`） |
| `120_wild_mode_hidden.png` | 暗雷开关：按 V 切换后草丛无可见精灵，顶部提示 `WILD HIDDEN` |
| `121_wild_mode_hidden_debug.png` | 暗雷调试叠加：HUD `w12 HID`，不画青框与精灵（放置数据仍保留） |
| `122_bike_mach.png` | Mach 自行车骑行：主角骑车形态贴图（车把 / 前轮），速度 ×4 |
| `123_surf.png` | 冲浪：主角站在 MARILL 坐骑上，顶部 `SURFING` 提示 |
| `124_fishing_cast.png` | 钓鱼抛竿：主角举竿面向 102 号道路水塘 |
| `125_fishing_bite.png` | 钓鱼咬钩：顶部 `OH! A BITE! PRESS A`，水塘边举竿 |
| `126_ledge_jump.png` | 跳台翻越：主角在悬崖边 2 格跳跃（普通行走贴图侧身 Go 帧 + 抛物线弧顶） |
| `127_battle_transition.png` | 战斗进场：斜条纹擦除转场，中央闪现敌方 POOCHYENA 剪影 |
| `128_battle_intro.png` | 战斗出场：`Wild POOCHYENA appeared!` 原版白字消息框，原版草地背景 / 血条框 / 精灵球字体与敌我大图 |
| `129_battle_menu.png` | 战斗主菜单：原版行动菜单底图（左侧青绿提示框 + 右窗 FIGHT/BAG/POKéMON/RUN），左侧 "What will TORCHIC do?"；我方 TORCHIC 按原版公式站在草地上，不再被平台截断 |
| `130_battle_moves.png` | 招式菜单：原版双白窗底图，2×2 招式名，右侧 PP 与属性面板 |
| `131_battle_damage.png` | 回合执行：原版 HP 条按比例分段变色（黄 / 绿）、伤害跳字与敌我血条框 |
| `132_battle_catch.png` | 捕获：原版大师球素材抛出动画（敌方暂时隐藏），`You threw a MASTER BALL!` |
| `133_battle_victory.png` | 胜利结算：`Wild WURMPLE fainted!`，原版血条框 / 经验条 / 消息框 |
| `140_battle_doubles_menu.png` | 双打（2v2）：4 只精灵按原版双打站位分布，4 个原版双打血条框，雨天天气粒子的行动提示画面 |
| `141_battle_doubles_target.png` | 双打目标选择：单体招式弹出 `Choose a target.`，敌方 POOCHYENA 头顶红色倒三角指示目标 |
| `142_battle_trainer_intro.png` | 训练家战出场：SAWYER（HIKER 正面立绘）与玩家 BRENDAN 背面立绘 + `SAWYER wants to battle!` |
| `143_battle_weather_sandstorm.png` | 沙暴天气（沙地场地）：原版沙暴流沙粒子 + 沙地背景 |
| `144_battle_weather_hail.png` | 冰雹天气（水面场地）：飘雪粒子 + WINGULL 浮空站位（扣除 elevation） |
| `145_battle_environments_sheet.png` | 10 种战斗环境对照拼图（tall_grass / long_grass / sand / water / pond_water / rock / cave / building / underwater / plain） |
| `146_battle_bag.png` | 背包界面（原版布局）：条纹底图 + ITEMS 页签 + 左侧绿色背包与药水图标 + 右侧 8 行道具列表（窄体字、×数量、▶ 光标）+ 下方道具说明文本 |
| `147_battle_party.png` | 精灵（队伍）界面（原版 6 槽位）：宝可梦小图标 + 精灵球、名字 / Lv / HP 数字与血条（满血绿、12/26 黄、3/20 红、濒死 0/22 且当前光标为橙色选中框），空位与 CANCEL 按钮 |
| `148_battle_party_action.png` | 精灵操作菜单：队伍界面按 A 在右下弹出原版 SHIFT / SUMMARY / CANCEL 窗口（8px 标准边框外扩贴屏、近白底、深灰文字 + ▶ 光标在 SHIFT） |
| `149_battle_summary_info.png` | 精灵详情 INFO 页（透明文本窗叠原版底图）：左侧肖像（No.255 / TORCHIC / Lv5 ♂ / 收服球）、PROFILE OT/BRENDAN（青）与右对齐 IDNo.12345、TYPE/ + FIRE 属性图标、ABILITY BLAZE 与说明、TRAINER MEMO HARDY nature（红字橙影）/ met at Lv.5.、4 个分页圆点与 A CANCEL |
| `150_battle_summary_skills.png` | 精灵详情 SKILLS 页：ITEM / RIBBON `RIBBONS: 14`（居中槽计数）、STATS 两列白字标签与黑字数值（21/ 21、12、10 / 13、11、11）、EXP. POINTS 135 / NEXT LV. 44、底部 8 格 64 tick 经验条（空槽暗纹 + 紫框） |
| `151_battle_summary_moves.png` | 精灵详情 MOVES 页：4 行招式（NORMAL 属性图标、白字招式名、PP 连字 35/35 与 40/40 灰字）、10 段红橙选中框在第一行、EFFECT POWER 40 / ACCURACY 100（白字标签 + 黑字数值）、DESCRIPTION 两行说明 |
| `152_battle_summary_skills2.png` | 第 2 只受伤精灵详情 SKILLS 页：MUDKIP 12/ 26、携带 POTION、性格 BRAVE、♀、六项能力 17/14/14/10 |
| `153_battle_summary_moves2.png` | MOVES 页选中第 2 招 GROWL：红橙选中框下移、POWER `---` / ACCURACY 100、DESCRIPTION 切换为 Growls cutely to reduce the foe’s ATTACK.（撇号渲染为 ’） |
| `154_battle_summary_info_mudkip.png` | 第 2 只 MUDKIP 的 INFO 页：WATER 属性图标、TORRENT 特性说明、BRAVE nature / met at Lv.7.（红字橙影）、♀ 粉红符号与右侧 4 页圆点（INFO 高亮） |
| `155_battle_summary_moves_mudkip.png` | 第 2 只 MUDKIP 的 MOVES 页：TACKLE / GROWL / MUD-SLAP（GROUND 属性图标）、PP 满档灰字、满 PP 三行选中 TACKLE 的 POWER 35 / ACCURACY 95 与两行描述 |
| `156_battle_summary_contest.png` | 精灵详情 CONTEST MOVES 页（原版第四页）：选中 EMBER——BEAUTY 分类图标 + 4 行招式（EMBER / GROWL / FOCUS ENERGY / MUD-SLAP）与 PP、APPEAL / JAM 标签、APPEAL 4 颗实心心 / JAM 全空、DESCRIPTION `A highly appealing move.` |
| `157_battle_summary_contest_move2.png` | CONTEST MOVES 页选中 GROWL（CUTE 分类）：APPEAL 2 颗实心心、说明 `The appeal works great if performed last.`（两行） |
| `158_battle_summary_ribbons.png` | 缎带详情子界面（SKILLS 页按 A）：绿色标题条 `RIBBONS TORCHIC Lv5` + `B BACK`、6×2 共 12 枚 32×32 原版缎带图标（CHAMPION / COOL / BEAUTY / ARTIST 等）、选中格浅黄底红橙框、分页圆点、底部 cream 面板 CHAMPION RIBBON 名称与两行原版说明、`1/14` |
| `159_battle_summary_ribbons_sel.png` | 缎带详情选中第 2 枚 COOL RIBBON：红橙框右移、说明切换 `COOL CONTEST / Normal Rank winner!`、`2/14` |
| `160_battle_summary_ribbons_page2.png` | 缎带详情第 2 页（光标 12，`13/14`）：仅 2 枚 TOUGH RIBBON / ARTIST RIBBON，分页圆点高亮第 2 页 |
| `161_battle_summary_ribbons_empty.png` | 无缎带宝可梦（MUDKIP）的缎带详情：空网格 + 底部居中 `No ribbons.` |
| `162_battle_summary_contest_move3.png` | CONTEST MOVES 页选中 FOCUS ENERGY（COOL 分类）：APPEAL 1 心 / JAM 3 心、说明 `Badly startles those that have made appeals.` |
| `163_battle_summary_contest_move4.png` | CONTEST MOVES 页选中 MUD-SLAP（CUTE 分类）：APPEAL 2 心 / JAM 1 心、说明 `Startles the POKéMON that has the JUDGE’s attention.` |
| `164_battle_bag_items.png` | 背包 ITEMS 口袋：页签 `ITEMS` + 左右红色切换箭头、口袋指示红块在第 1 位、背包帧 0、选中 POTION 图标、7 行道具（POTION ×3 … SUPER POTION ×1）、下方说明 `Restores the HP of a POKéMON by 20 points.` |
| `165_battle_bag_balls.png` | 背包 POKé BALLS 口袋：红块移到第 2 位、背包帧 1、列表 `POKé BALL ×5`、精灵球图标与说明 |
| `166_battle_bag_berries.png` | 背包 BERRIES 树果口袋：红块在第 4 位、背包帧 3、8 行 `No.01 CHERI BERRY ×2 … No.08 PERSIM BERRY ×1`、列表窗底部居中红色下滚箭头、选中 CHERI 树果图标与说明 |
| `167_battle_berry_tag_cheri.png` | BERRY TAG（CHERI #1）：`No.01 CHERI` + 64×64 树果大图、`SIZE / 0.8`、`FIRM / Soft`、仅 SPICY 口味环、两行说明 `Blooms with delicate pretty flowers.` / `The bright red BERRY is very spicy.` |
| `168_battle_berry_tag_chesto.png` | BERRY TAG（CHESTO #2）：`SIZE / 3.1`、`FIRM / Super hard`、仅 DRY 口味环、干涩说明 |
| `169_battle_berry_tag_oran.png` | BERRY TAG（ORAN #7）：`SIZE / 1.4`、`FIRM / Super hard`、五种口味全显示椭圆环、均衡口味说明 |
| `170_battle_berry_tag_lansat.png` | BERRY TAG（LANSAT #41）：`SIZE / 3.8`、`FIRM / Soft`、五种口味环、传说树果两行说明 |
| `171_battle_bag_tmhm.png` | 背包 TMs & HMs 口袋（默认空）：红块第 3 位、背包帧 2、空列表与空白说明 |
| `172_battle_bag_keyitems.png` | 背包 KEY ITEMS 口袋（默认空）：红块第 5 位、背包帧 4、空列表与空白说明 |
| `173_battle_berry_tag_scroll_up.png` | BERRY TAG 下键切换 CHERI→CHESTO 滚动过渡中途帧（t=4，上移 64px）：标题条固定，旧 CHERI 的口味环与说明文字随白窗上移、`FIRM / Soft` 从标题条下缘滑出 |
| `174_battle_berry_tag_scroll_down.png` | BERRY TAG 上键切换 CHESTO→CHERI 滚动过渡中途帧（t=5，下移 80px）：上方露出原版蓝纹底、卡片顶部从底部滚入，`No.02 CHESTO` / `SIZE / 3.1` 随白窗下移 |
| `175_berry_tag_scroll_up_seq.png` | BERRY TAG 下键 CHERI→CHESTO 滚动过渡完整 16 帧序列（4×4，t=0..15，每帧 16px）：旧卡上移同时名称→树果→尺寸硬度→口味环→说明按阈值清空/换新，卡片离开屏幕露出蓝纹底后新卡从底部滚入、t=15 复位 |
| `176_berry_tag_scroll_down_seq.png` | BERRY TAG 上键 CHESTO→CHERI 滚动过渡完整 16 帧序列（4×4，t=0..15）：整屏下移同样 256px 循环，文字逆序刷新（说明→口味→硬度尺寸→名称），空白蓝纹底为原版 256px 循环地图滚出卡片后的正常过渡 |
| `177_trainer_card_front.png` | 训练家卡正面（男性 0 星绿卡）：蓝纹底 + 绿卡面 + `NAME: BRENDAN` / `IDNo.12345` / `MONEY ¥3000` / `POKéDEX 152` / `TIME 12:34` + 2 枚徽章（第 1、3 枚，其余空框）+ BRENDAN 立绘 |
| `178_trainer_card_flip_mid.png` | 训练家卡翻面中途（正面按 A 后第 6 帧，cardTop=49）：文字/BG3 隐藏，正面卡面在中带内压缩并压暗，上下露出蓝纹底 |
| `179_trainer_card_back.png` | 训练家卡背面（1 星铜卡）：`BRENDAN's TRAINER CARD` 右对齐 + 6 行统计全显（HALL OF FAME DEBUT `12:34:56`、LINK BATTLES `W:12  L:3`、POKéMON TRADES `4`、`{POKEBLOCK}S W/FRIENDS 25`、WON CONTESTS W/FRIENDS `7`、BATTLE POINTS WON `40BP`），无立绘/徽章/星 |
| `180_trainer_card_front_female_gold.png` | 训练家卡正面（女性 MAY 4 星金卡）：粉纹底 + 金卡面 + 4 颗金星 + 8 枚徽章 + MAY 立绘 |
| `181_trainer_card_back_female_gold.png` | 训练家卡背面（女性 MAY 4 星金卡）：粉纹底 + 金色背面卡面 + 名称与 6 行统计 |
| `182_trainer_card_front_silver.png` | 训练家卡正面（男性 3 星银卡 + 6 枚徽章）：银灰卡面 + 3 颗金星，第 5、7 枚徽章为空框（`FLAG_BADGE05/07_GET` 未置位） |
| `183_pokedex_main_hoenn.png` | POKéDEX 主列表（丰缘）：SEEN 45 / OWN 30，No.001 TREECKO 起 11 行窗口、三精灵与旋转球、上/下箭头、滚动条 |
| `184_pokedex_main_hoenn_scrolled.png` | POKéDEX 主列表滚动后选中 No.013 LINOONE：滚动条下移、三精灵同步切换 |
| `185_pokedex_main_menu.png` | POKéDEX 主列表 Tab 开始菜单滑入：BACK TO LIST / LIST TOP / LIST BOTTOM / CLOSE POKéDEX + 光标 |
| `186_pokedex_main_national.png` | POKéDEX 全国模式主列表：SEEN HOENN 45 / NATIONAL 46、OWN 30 / 31，首项 No.001 BULBASAUR，未见到行为 `----------` |
| `187_pokedex_main_national_labels.png` | POKéDEX 全国标签模式 + Hoenn 列表：四组 HOENN / NATIONAL 数字（45/46/30/31）与标签位 |
| `188_pokedex_info_new_entry.png` | 新发现条目信息页：无标签条，顶部居中 `POKéDEX registration completed.`，No.001 TREECKO 全部资料 |
| `189_pokedex_info_treecko.png` | 信息页（AREA 标签高亮）：No.001 TREECKO / WOOD GECKO POKéMON / HT 1'08" / WT 11.0 lbs. / 描述 / 立绘 / 脚印 |
| `190_pokedex_info_tab1.png` | 信息页 CRY 标签高亮（标签条切换） |
| `191_pokedex_info_tab2.png` | 信息页 SIZE 标签高亮 |
| `192_pokedex_info_tab3.png` | 信息页 CANCEL 标签高亮（红底） |
| `193_pokedex_info_unowned.png` | 未拥有 MEW 信息页：`????? POKéMON` / `??'??”` / `????.? lbs.` / 空描述 / 立绘与灰色脚印 |
| `194_pokedex_area_glow.png` | 区域页普通分布高亮：ZIGZAGOON 5 处路线（Route 101–103 / 118 / 119）正弦渐亮 |
| `195_pokedex_area_glow_dim.png` | 区域页高亮渐暗（64 帧 BLDALPHA 循环后段） |
| `196_pokedex_area_markers.png` | 区域页特殊区标记：ZUBAT 6 处洞窟 / 洞窟型区域红白圆环标记 |
| `197_pokedex_area_unknown.png` | 区域页无分布：MEW 显示 AREA UNKNOWN 三帧 |
| `198_pokedex_cry_playing.png` | 叫声页：PIKACHU 立绘 / `CRY OF PIKACHU` / VU 指针右偏 / 底部 240×56 蓝白波形窗（最新在右） |
| `199_pokedex_size_wailord.png` | 尺寸页 WAILORD：宝可梦剪影 64px、训练家 12px（公式 64×256/scale），`SIZE COMPARED TO BRENDAN` |
| `200_pokedex_size_treecko.png` | 尺寸页 TREECKO：宝可梦剪影 30px、训练家 64px |
| `201_pokedex_size_rayquaza.png` | 尺寸页 RAYQUAZA：宝可梦剪影 64px、训练家 37px |
| `202_pokedex_search_initial.png` | 搜索菜单初始页：SEARCH 顶部按钮高亮，NAME / COLOR / TYPE / ORDER 值框与 OK，底部说明 |
| `203_pokedex_search_topbar_cancel.png` | 搜索顶部栏 Right 到 CANCEL（底部 `Return to the POKéDEX.`，参数框灰显） |
| `204_pokedex_search_shift.png` | 搜索顶部栏切 SHIFT：ORDER 选中、OK 项与底部 `Select the POKéDEX listing mode.` |
| `205_pokedex_search_menu_name.png` | 搜索菜单 NAME 行选中（右下说明 `List by the first letter in the name. Spotted POKéMON only.`） |
| `206_pokedex_search_option_name.png` | 搜索参数弹窗（NAME）：14×14 tile 窗口，`▶DON'T SPECIFY.` / ABC…MNO 六行与下滚箭头 |
| `207_pokedex_search_option_name_scrolled.png` | NAME 弹窗滚到底：JKL–YZ 六行，`▶YZ` 光标，值框显示当前编辑值 YZ |
| `208_pokedex_search_name_selected.png` | NAME 参数选定 YZ 回落菜单：值框更新 `YZ`，底部说明与高亮框复位 |
| `209_pokedex_search_national.png` | 全国模式搜索页：新增 MODE 行（HOENN DEX / NATIONAL DEX）与 SHIFT 6 行菜单 |
| `210_pokedex_search_searching.png` | 搜索执行中：底部 `Searching… / Please wait.`，OK 高亮，参数框灰显 |
| `211_pokedex_search_completed.png` | 搜索完成：NAME ABC，底部 `Search completed.`，列表 7 项匹配 |
| `212_pokedex_search_results.png` | 搜索结果列表：No.005 COMBUSKEN / 006 BLAZIKEN / 016 BEAUTIFLY / 017 CASCOON / 035 BRELOOM…（选中首项居中） |
| `213_pokedex_search_results_menu.png` | 搜索结果开始菜单（滑到 96，5 项）：BACK TO LIST / LIST TOP / LIST BOTTOM / BACK TO POKéDEX / CLOSE POKéDEX |
| `214_pokedex_search_no_results.png` | 搜索无结果：NAME YZ + COLOR PINK + TYPE DARK/DARK，底部 `No matching POKéMON were found.` |
| `215_pokenav_main_menu.png` | POKéNAV 主菜单：左侧 `MAIN MENU` 标题 + NAVIGATOR 标志、右侧 5 项（HOENN MAP 光标高亮 / CONDITION / MATCH CALL / RIBBONS / SWITCH OFF）、底部描述窗 `Check the map of the HOENN region.` |
| `216_pokenav_main_menu_ribbons.png` | POKéNAV 主菜单：光标移到 RIBBONS，描述窗 `Check obtained RIBBONS.` |
| `217_pokenav_condition_menu.png` | Condition 二级菜单：CONDITION 标题、PARTY（光标）/ SEARCH / CANCEL 三项滑入、底部说明 |
| `218_pokenav_condition_search_menu.png` | Condition 搜索菜单：CONDITION 主标题 + 小号子标题、COOL（光标）/ BEAUTY / CUTE / SMART / TOUGH / CANCEL 六项 |
| `219_pokenav_map_full.png` | 区域地图全图：HOENN MAP FULL VIEW、丰缘全图与玩家 / 光标重叠图标（LITTLEROOT 5,13）、底部 `A ZOOM B CANCEL` |
| `220_pokenav_map_zoom_city.png` | 区域地图放大（城市）：城市图 `LITTLEROOT TOWN`、大号 32×32 缩放光标、右侧信息窗城市缩放图 + `POKéMON CENTER` 循环标签、底部 `A FULL B CANCEL` |
| `221_pokenav_map_zoom_route.png` | 区域地图放大（路线）：右侧信息窗 `ROUTE 101` 与两行地标 `OLDALE TOWN` / `LITTLEROOT TOWN`（y=49+16i） |
| `222_pokenav_condition_party.png` | Condition 队伍页：TORCHIC 雷达图（中心 155,91 / R35）、名字 + ♂ + `/Lv.14` 窗、序号窗、右侧 6 个球槽（第 1 个高亮）与 Cancel、4 个标记 |
| `223_pokenav_condition_party_second.png` | Condition 队伍页下键切到第 2 只 POOCHYENA：立绘与雷达图 10 帧插值切换、球槽高亮第 2 位 |
| `224_pokenav_condition_cancel.png` | Condition 队伍页选中 Cancel：立绘 / 雷达图清空、序号窗隐藏、Cancel 行高亮 |
| `225_pokenav_condition_results_cool.png` | COOL 搜索结果列表：9 只按 COOL 降序（WINGULL 210 起）、右侧蓝色列表底与名次、上下箭头 |
| `226_pokenav_condition_results_beauty.png` | BEAUTY 搜索结果列表：CONDITION 主标题 + BEAUTY 子标题、按 BEAUTY 降序（SURSKIT 185 / RALTS 170 / TORCHIC 120…），选中第 3 项 |
| `227_pokenav_condition_search_graph.png` | 搜索结果 → 搜索雷达图 TORCHIC：名字窗两行（`TORCHIC ♂/Lv.14` + `IN PARTY`）、序号窗蓝字 `No. 003`、雷达图与球槽 / Cancel、底部 `A MARKINGS B CANCEL` |
| `228_pokenav_condition_markings.png` | 搜索雷达图 A 打开标记菜单：顶部 `SELECT MARK` 4 个标记与游标，底部 `A SELECT MARK B CANCEL` |
| `229_pokenav_ribbons_list.png` | 缎带列表：6 只有缎带的宝可梦（队伍 4 + 盒子 2：TORCHIC / POOCHYENA / ZIGZAGOON / TAILLOW / WINGULL / SLAKOTH）、性别 / 等级 / 缎带数、序号窗 `001/006` |
| `230_pokenav_ribbons_list_second.png` | 缎带列表下键切到第 2 只 POOCHYENA：光标与序号窗同步、立绘 / 列表行高亮 |
| `231_pokenav_ribbons_summary.png` | 缎带摘要（TORCHIC，未展开）：名字窗 / 序号窗 / 说明窗、左侧立绘、4 个缎带小图标网格（9 列）、说明 `TORCHIC's ribbon.` 等 |
| `232_pokenav_ribbons_summary_big.png` | 缎带摘要按 A 展开选中缎带：左侧 32×32 大图标网格（9 列 2 行）与红字大图标 / 名称 / 计数 / 说明、其余小图标保留 |
| `233_pokenav_ribbons_summary_big_next.png` | 展开态 RIGHT 移到第 2 枚缎带：大图标高亮格右移、下方名称与说明同步更新 |
| `234_pokenav_match_call_list.png` | Match Call 列表：右侧整窗九宫格外框 + `(246,197,123)` 列表底色、8 行职业 / 姓名（x 112 / 181）、选中箭头、左侧位置窗 + 注册人数 / 对战次数信息窗、底部帮助栏 |
| `235_pokenav_match_call_list_scrolled.png` | Match Call 列表 Down 滚动：选中第 10 人（top=2），上下滚动箭头与高亮行更新 |
| `236_pokenav_match_call_options.png` | Match Call 选项：CALL（抖动游标）/ CHECK / CANCEL 三行窄体（x=16，y=73+16i），左侧位置窗 + 信息窗 |
| `237_pokenav_match_call_check.png` | Match Call 检查页（BRAWLY）：左侧立绘（OAM 左上 12,72 滑入）、右侧红橙首行职业 + 姓名、STRATEGY / `TRAINER'S POKéMON` / SELF-INTRODUCTION 标签与正文 |
| `238_pokenav_match_call_options_steven.png` | Match Call 选中 STEVEN 的选项：CALL（游标）/ CHECK / CANCEL |
| `239_pokenav_match_call_calling.png` | 呼叫 STEVEN：保留 Match Call 列表 + 选项界面，底部叠加白窗 `(8,96,224,32)` + 红框、`· · ·` 与 32×32 旋转领航员图标、底部 `A OK B CANCEL` |
| `240_pokenav_match_call_text.png` | 呼叫文本：列表 / 选项背景上的白窗显示 `STEVEN: Hi, BRENDAN!`（`\p` 分页第 1 页、2 行 16px、x=40、`▶` 多页标记） |
| `241_pokenav_match_call_nearby.png` | 近邻可再战提示：`That TRAINER is close by. Talk to the TRAINER in person!` 两行白窗文本（通用用户窗口边框 + 白底，背景保留列表界面） |
| `242_pokenav_no_ribbons.png` | 无缎带胜者按 A：主菜单不进入列表，描述栏提示 `There are no RIBBON winners.` |
| `243_battle_bag_tmhm_icons.png` | 背包 TMs & HMs 口袋（含 TM01/TM22/TM50 与 HM01/HM02/HM05/HM08）：TM 行 `No.01 FOCUS PUNCH ×1`，HM 行行首 16×16 粉紫 HM 小图标 + `1 CUT` / `2 FLY` / `5 FLASH` / `8 DIVE` 且不显示数量，选中 HM01 显示说明 |
| `244_battle_bag_keyitems_sel.png` | 背包 KEY ITEMS 口袋（含 MACH BIKE / COIN CASE / ITEMFINDER / SS TICKET）：已注册 COIN CASE 行末显示红底黑字 SEL 图标（24×16 @ 208,31），无数量列 |
| `134_rock_smash_start.png` | 碎岩起手：Route111 面对 `OBJ_EVENT_GFX_BREAKABLE_ROCK` 按 A，播放破碎动画首帧 |
| `135_rock_smash_break.png` | 碎岩破碎：岩石精灵 4 帧破碎动画中段 |
| `136_rock_smash_encounter.png` | 碎岩遇敌：`Wild GEODUDE appeared!`（`rock_smash_mons` 表判定，衔接战斗场景） |
| `137_door_open_start.png` | 门开合进场起手：PetalburgCity 民宅门开门动画相位 0（general 门样式） |
| `138_door_open_mid.png` | 门开合进场中段：开门动画相位推进，门板逐帧打开覆盖上下两格 metatile |
| `139_door_open_done.png` | 门开合进场完成：动画结束后门恢复，随即淡出传送进屋 |
| `12_text_browser.png` | 文本表浏览器：搜索列表与 SlateportCity_Text_PleaseComeWithMe 详情（原文、预览、GBA 十六进制与 token 明细） |
| `13_text_gba_tokens.png` | 文本表详情滚动区域：字节明细末尾、token 分类统计与重编码校验 |
| `14_global_search.png` | 全局搜索 `Petalburg`：地图 / 训练家 / 宝可梦 / 脚本 / 文本分类结果面板 |
| `15_script_breakpoints.png` | 脚本详情视图：每条指令前的断点标记（`○` / `●`）与指令列表 |
| `16_debugger.png` | 调试器运行面板：断点暂停、位置与下一条指令、调试工具条与 GBA 字节预览 |
| `17_debug_watch.png` | 调试器状态监视：命中日志、`VAR_RESULT` / 标志 / 背包监视与 GBA 预览 |

## 目录结构

```
hoenn_godot/
├── project.godot                 # Godot 4.3 工程配置（GBA 240×160，窗口 720×480 3×，像素近邻过滤）
├── scenes/
│   ├── intro.tscn                # 启动开场场景（run/main_scene：版权画面 → Game Freak 标志 → 水滴 / 摇镜 / 剪影 → Scene 2 骑行 → Scene 3 精灵球 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座）
│   ├── rayquaza_cutscene.tscn    # 裂空座过场场景（5 段：双神对峙 / 起飞 / 降临 / 蓄力 / 驱赶；已从启动链路断开、文件保留）
│   ├── title.tscn                # GBA 原版素材标题画面场景
│   ├── birch_speech.tscn         # 新游戏开场：小田卷介绍 + 主角设置（性别 / 命名 / 确认）
│   └── main.tscn                 # 主场景（界面在脚本中构建）
├── scripts/
│   ├── intro_screen.gd           # 开场：完整 Scene 0–3（版权 / GF 标志 / 水滴与涟漪 / 水面闪光 / 四层视差摇镜 / 沙漠蜻蜓剪影 / Scene 2 骑行 / 精灵球 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座攻击）
│   ├── rayquaza_cutscene.gd      # 裂空座过场：5 段状态机 / text16+affine8 tilemap / 精灵部件 / 调色板淡入淡出 / 闪电渐变（已搁置、文件保留）
│   ├── birch_speech.gd           # 新游戏开场：小田卷介绍 + 主角设置状态机 / 分层背景 + 精灵 / 逐字对话 / 性别菜单 / 字母键盘命名 / YES-NO / 主角缩小淡出
│   ├── title_screen.gd           # GBA 240×160 原版素材标题画面：三阶段状态机 / 扫光 / 横幅 / 云层波浪 / 剪影变色 / 闪烁 / 淡出 / 音乐
│   ├── main.gd                   # 列表 / 搜索 / 工具栏 / 信息与遭遇表 / 事件脚本查看器 / 运行面板
│   ├── gba_ui.gd                 # 主界面 GBA 240×160 前端：菜单 / 列表翻页 / 详情滚动 / 搜索覆盖层 / 计算器与模拟器设置
│   ├── map_canvas.gd             # 地图画布：图集绘制、边框、碰撞/事件/网格、缩放平移、事件点击
│   ├── script_vm.gd              # 事件脚本解释器（控制流 / 变量 / 对话 / 道具 / 战斗 / 移动 / special 钩子）
│   ├── game_systems.gd           # 系统层规则：时钟 / PC 盒子 / 树果 / 孵蛋培育屋 / 方块与选美 / 闪光 / 交换与混合存档 / Safari / 渡轮与 S.S. Tidal / 开拓区与解密小屋 / 存档读写
│   ├── save_binary.gd            # 原版 GBA 128 KiB 卡带 .sav 二进制导出/导入 + encryptionKey XOR 加密 + BoxPokemon 子结构 + 树果地/培育屋/PC道具/方块/装饰/开拓区/对象事件模板等扩展字段
│   ├── breeding_calc.gd          # 培育计算：能力值公式 / 性格表 / 兼容性 / 蛋物种 / IV 继承 / 孵蛋模拟
│   ├── battle_items.gd           # 全 310 项道具数据库查询 / 携带效果（能力与属性倍率 / 命中 / 暴击 / 树果 / 经验与速度）/ 战斗内使用 / 场地使用接口
│   ├── battle_calc.gd            # 战斗计算：伤害 / 命中 / 暴击 / 特性 / 携带道具 / 捕捉 / 经验与成长曲线
│   ├── battle_sim.gd             # 对战模拟（1v1）：回合推进 / 出招顺序 / 状态 / 能力等级 / 天气 / AI / 经验升级
│   ├── battle_sim2.gd            # 2v2 双打模拟：四只行动排序 / 指定目标 / 范围招式 / 掩护 / 帮手 / 双打屏障
│   └── pokenav_ui.gd             # 领航员（POKéNAV）界面：主菜单 / 区域地图 / Condition / 缎带 / Match Call 全部页面、状态与输入
├── tools/
│   ├── export_pokeemerald.py     # 导出器：pokeemerald → data/
│   ├── export_pokenav.py         # 领航员素材 / 数据导出（底图 / 标题 / 图标 / 22 张城市地图 → assets/gba/overworld/pokenav + data/pokenav.json）
│   ├── export_save_constants.py  # 存档常量导出：flags/vars/game_stats/trainers/maps + berry_trees/decorations/decoration_categories
│   └── mgba_harness.c            # libmgba 无头实机验证工具（真实 BPEE ROM 启动/按键/截图/导出 128 KiB 卡带存档）
├── data/
│   ├── manifest.json             # 来源与统计清单
│   ├── maps_index.json           # 地图索引（518 项）
│   ├── layouts.json              # 布局表（440 项）
│   ├── atlases.json              # 图集元数据（75 组）
│   ├── atlases/<主>__<副>.png     # 元瓦片图集（256 × rows×16）
│   ├── maps/<地图名>.json         # 单张地图完整数据（518 个）
│   ├── wild_encounters.json      # 野生遭遇表
│   ├── trainers.json             # 训练家与队伍
│   ├── pokemon.json              # 宝可梦详细数据（386 种，含图鉴介绍 / 特性说明 / 野生分布 / 叫声 / 形态差异）
│   ├── moves.json                # 招式参数、类别 / 目标 / 效果说明 / 标志（355 条）
│   ├── cries/                    # 388 个 GBA 原始叫声 wav（386 物种 + 2 个未引用 unused_265 / unused_268；8 位单声道 10512 Hz，共约 3.8 MB）
│   ├── type_chart.json           # 17×17 属性相性表
│   ├── names.json                # 物种 / 招式 / 道具 / 职业名称表
│   ├── items.json                # 全部 310 项道具：中文名 / 说明 / 英文说明 / 分类 / 携带效果 / 使用类型 / 效果解码
│   ├── pokenav.json              # 领航员数据：描述 15 / 帮助 11 / Match Call 21 / 选项 13 / 缎带图素 32 / 城市地图 16 与顺序 22
│   ├── charmap.json              # GBA 字符集映射（字符 / 转义 / 常量 / 控制码 / 反向表）
│   └── scripts/                  # 事件脚本数据
│       ├── index.json            # 指令表（宏签名 / opcode / 展开）、移动动作表、文件索引与统计
│       ├── scripts.json          # 7,654 段事件脚本（标签 -> 指令列表）
│       ├── movements.json        # 1,050 段移动脚本
│       ├── texts.json            # 7,955 条文本（含 GBA 字符字节 gba）
│       ├── tables.json           # 630 个地图脚本表 + 数据表标签
│       └── multichoice.json      # 114 组多选菜单 + 30 条标准字符串
├── assets/fonts/NotoSansCJK-Regular.ttc
├── assets/audio/title_theme.wav   # 标题画面原创循环芯片音轨（14.55 秒 WAV，无版权素材）
├── assets/gba/title/              # 原版标题素材（pokeemerald 导出）：pokemon_logo / emerald_version / press_start / logo_shine / bg_rayquaza(+_mark) / bg_clouds + source/
├── assets/gba/intro/              # 开场素材：copyright_screen / scene1_bg(+bg0..3) / gf_letters / gf_emblem / drop_* / sparkle / flygon_silhouette / s2_*（10 张）/ s3_*（26 张 + s3_meta.json）/ rq_*（29 张 + rq_meta.json，裂空座过场）/ birch_speech/（14 张 + ns_background.png + bs_meta.json + gba_font_widths.json/gba_charmap.json，小田卷介绍与原版字体/UI）/ fade_palette.json + source/
├── assets/gba/overworld/          # 原版地图运行时素材：atlases/（75 组 × 2 层 = 150 张）、sprites/（152 张 object_event 帧表）、pokemon/（386 张宝可梦图标 32×64）、pokedex/（130 张图鉴素材）、trainer_card/（14 张训练家卡素材）、pokenav/（81 张领航员素材，含 22 张城市缩放图）
├── data/overworld/               # attributes.json（tileset 行为 / 分层）、sprites.json、gfx_ids.json、wild_spawns.json（1449 只野生精灵放置）
├── tools/export_gba_title_assets.py  # 从 pokeemerald 重新导出原版标题素材与剪影遮罩的脚本
├── tools/export_gba_intro_assets.py  # 从 pokeemerald 重新导出开场全部素材（版权 / 四层背景 / GF 字母徽标 / 水滴 / 闪光 / 剪影 / Scene 2 / Scene 3 含裂空座 7 色索引蒙版 / 裂空座过场 rq_* 29 张）的脚本
├── tools/export_gba_overworld_assets.py # 导出地图运行时分层图集 / object_event 精灵 / tileset 属性 / 图集与 GFX 编号
├── tools/export_overworld_wild.py    # 导出 386 张宝可梦图标并按原版 wild_encounters 生成 wild_spawns.json
├── tools/export_player_forms.py      # 导出主角 10 套形态贴图（骑车 / 冲浪 / 钓鱼 / 跳跃 × 男女）
├── tools/export_battle_sprites.py    # 导出 386 正面 + 386 背面战斗大图（64×64）与 sprites.json
├── tools/export_door_anims.py        # 导出 51 种门开合动画（16×96 六帧）与 metatile→样式映射 doors.json
├── scenes/battle.tscn            # 战斗场景（进场转场 / 战斗 UI / 流程状态机，240×160）
├── scripts/battle.gd             # 战斗场景逻辑（复用 BattleCalc/BattleSim，进场 / 菜单 / 招式 / 捕获 / 逃跑 / 胜负 / 返回）
├── tests/test_export.gd          # 数据完整性与界面交互测试（2141 项）
├── tests/test_vm.gd              # 脚本解释器测试（465 项：单元 / 真实脚本 / 指令钩子 / GBA 字符集 / 调试器 / 全量冒烟 / 界面）
├── tests/test_gyms.gd            # 道馆机关 / 道馆训练家 / 对手外观专项测试（64 项）
├── tests/test_save_sav.gd        # 原版卡带 .sav 二进制/加密/扩展字段/对象事件模板/剩余区段与真实 ROM 实机验证测试（119 项）
├── screenshots/                  # 309 张运行截图（306 张 PNG + 3 张动画 GIF；311–314 为 mGBA+真实 ROM 实机截图）
├── CHANGELOG.md                  # 变更说明
└── README.md
```

## 数据格式

### 图集（`data/atlases.json` + `data/atlases/<pair>.png`）

- 图集按 **(主 tileset, 副 tileset)** 组合渲染，例如 `general__petalburg`。
- 每格 16×16 像素；`columns = 16`；索引与 GBA 一致：
  - `0–511` 为主 tileset 的元瓦片；`512 + n` 为副 tileset 的第 `n` 个元瓦片。
- 元瓦片 16 字节 = 8 个 u16：前 4 个为底层、后 4 个为顶层（每层 2×2 个 8×8 瓦片）；u16 内 bit0–9 为瓦片号、bit10/11 为水平/垂直翻转、bit12–15 为调色板号。
- 瓦片号 `0–511` 取主 tileset 的 `tiles.png`，`512+` 取副 tileset 的 `tiles.png`；调色板 `0–5` 取主 tileset，`6+` 取副 tileset。
- 秘密基地的 7 个变体（`secret_base_<red_cave|brown_cave|blue_cave|yellow_cave|tree|shrub>`）共享 `secret_base/metatiles.bin`，各自使用独立 `tiles.png` 与 `palettes/`。

### 地图（`data/maps/<地图名>.json`）

```jsonc
{
  "id": "MAP_PETALBURG_CITY",
  "name": "PetalburgCity",
  "layout": "LAYOUT_PETALBURG_CITY",
  "width": 30, "height": 30,
  "primary": "general", "secondary": "petalburg",
  "atlas": "general__petalburg",
  "music": "MUS_PETALBURG",
  "region_map_section": "MAPSEC_PETALBURG_CITY",
  "weather": "WEATHER_SUNNY",
  "map_type": "MAP_TYPE_CITY",
  "allow_cycling": true, "allow_running": true, "...": "...",
  "connections": [{"map": "MAP_ROUTE104", "offset": -50, "direction": "left"}],
  "border": [/* 4 个 u16，2×2 边框块 */],
  "blockdata": "base64(小端 u16 × width×height)",
  "metatiles": [/* 元瓦片编号 0–1023 */],
  "collisions": [/* 0/1 */],
  "elevations": [/* 0–15 */],
  "object_events": [/* graphics_id, x, y, elevation, movement_type, trainer_type, script, flag, local_id */],
  "warp_events": [/* x, y, elevation, dest_map, dest_warp_id */],
  "coord_events": [/* type, x, y, elevation, var, var_value, script */],
  "bg_events": [/* type(sign/walk), x, y, elevation, player_facing_dir, script */]
}
```

块数据的 16 位编码：`bit0–9` 元瓦片编号、`bit10` 碰撞（1 = 不可通行）、`bit12–15` 高度（0–15，默认 3）。`metatiles` / `collisions` / `elevations` 是它的展开副本，方便直接使用。

### 野生遭遇（`data/wild_encounters.json`）

`encounter_rates` 为各方式槽位几率表；`maps.MAP_ROUTE101.land_mons = {"rate": 20, "mons": [{"species": "WURMPLE", "name": "WURMPLE", "min_level": 2, "max_level": 2, "chance": 20}, ...]}`；`fishing_mons.groups` 含 `old_rod`(2 槽) / `good_rod`(3 槽) / `super_rod`(5 槽)。

### 野生精灵放置（`data/overworld/wild_spawns.json`）

由 `tools/export_overworld_wild.py` 生成，把原版 `wild_encounters.json` 的分布投影到地图格子上：

- `encounter_rates` / `encounter_tiles`：各方式槽位概率表与遇敌格行为编号（`land` / `water` / `surfable`，行为名见 `land_names` / `water_names`）。
- `stats`：`{"land": 1032, "water": 264, "fishing": 153, "total": 1449, "maps": 116, "truncated": 1}`；`skipped[]` 记录无对应遇敌格而跳过的地图方式（Route130 陆地；ShoalCave_LowTideEntranceRoom / LowTideInnerRoom 水面）。
- `maps.<地图名>`：`map_id / land_cells / water_cells / stats / spawns[]`；`spawns[]` 每项含 `index / species / method(land|water|fishing) / slot / chance / rod(old_rod|good_rod|super_rod|"") / level / min_level / max_level / x / y / elevation`。`slot` 为原版槽位下标（陆地 0–11 / 水面 0–4 / 钓鱼 0–9），`chance` 为原版槽位概率，`level` 在 `min_level..max_level` 内随机（按地图名 + 槽位 + 坐标固定种子）。
- 图标：`assets/gba/overworld/pokemon/<species小写>.png`，386 张（UNOWN 使用 `unown/a/icon.png`），32×64 垂直两帧 32×32，RGBA（索引 0 透明）。

### 训练家（`data/trainers.json`）

`trainers[]` 每项含 `id / name / class / class_name / double_battle / items / party[]`；队伍成员含 `species / species_name / level / iv / item / item_name / moves[{id, name}]`（默认招式队伍 `moves` 为空数组）。

### GBA 字符集（`data/charmap.json`）

解析自 pokeemerald 的 `charmap.txt`，用于文本与 GBA 字节的双向转换：

- `chars`：单字符 → 十六进制字节（`A` → `BB`、`é` → `1B`、`…` → `B0`、`$` → `FF`）；`escapes`：`\n` → `FE`、`\p` → `FB`、`\l` → `FA`；`constants`：字符宏与占位符常量（`PKMN` → `5354`、`POKEBLOCK` → `5556575859`、`PLAYER` → `FD01`、`PAUSE` → `FC08`、`COLOR` → `FC01`、颜色 `RED` → `04` 等）。
- `decode_chars`：反向字符表（同字节多字符时 ASCII > 拉丁字符 > 日文假名，如 `B4` → `'`、`1B` → `é`）；`placeholders`（`FD01–0D` → `PLAYER / STR_VAR_1..3 / KUN / RIVAL / VERSION / AQUA / MAGMA / ARCHIE / MAXIE / KYOGRE / GROUDON`）、`named_symbols`（`79–7C` → 箭头、`F9xx` → `PLUS` 等符号）、`multi_symbols`（`POKEBLOCK` / `PKMN`）。
- `control_codes`：25 个 `FC` 控制码及参数字节数（来自 `string_util.c` 长度表），配合 `color_names` / `font_names` 将 `FC 01 04` 解码为 `{COLOR RED}`、`FC 08 0F` → `{PAUSE 15}`、`FC 13 0A` → `{CLEAR_TO 10}`。
- `counts` 与编码统计写入 `manifest.json`（`charmap`）与 `scripts/index.json`（`text_gba_encoded = 7955`、`text_gba_failed = 0`）。

### 名称表（`data/names.json`）

`species`、`moves`、`items`、`trainer_classes` 四张表；`species_ids` 为 `#define SPECIES_*` 数值。道具以 `.itemId` 归一（如 `[ITEM_TM_FOCUS_PUNCH]` → `TM01`）。

### 道具（`data/items.json`）

`count = 310`，`categories` / `pockets` 为分类与口袋中文名；`items.<道具键>` 每项含 `id / key / name / cn / price / pocket / category / category_cn / desc / desc_en / hold_effect / hold_param / battle_kind / field_kind / effect`，TM/HM 额外含 `tm_move`。来源为 pokeemerald `src/data/items.h`（`gItems[]`）、`src/data/text/item_descriptions.h`、`src/data/pokemon/item_effects.h`（`gItemEffectTable[]` 按 `include/constants/item_effects.h` 的 `ITEM0…ITEM6` 位掩码解码）、`include/constants/tms_hms.h`（`FOREACH_TM` / `FOREACH_HM` 招式顺序）与 `data/names.json`。统计：精灵球 12、回复药 11、状态药 11、复活药 4、PP 回复 4、战斗道具 11、强化剂 9、树果 43、携带道具 53（另有 17 项树果等共 70 项携带效果）、邮件 12、进化石 6、招式学习器 58、素材 14、重要物品 61、其他 1。`battle_kind`：`ball / medicine / stat / pp / escape / enigma / none`（可在战斗中对宝可梦使用的共 47 项）；`field_kind`：`medicine / pp_recovery / pp_up / rare_candy / evolution_stone / reduce_ev / tmhm / mail / repel / escape_rope / sacred_ash / bike / rod / enigma / flute / key / none`；`effect` 为位掩码解码后的结构化效果（如 `POTION` → `{"heal": 20}`、`REVIVE` → `{"heal": "half", "revive": true}`、`ETHER` → `{"pp": {"one": true, "amount": 10}}`、`HP_UP` → `{"ev": {"stat": "hp", "delta": 10}}`、`X_ATTACK` → `{"x_stat": "attack"}`、`SUN_STONE` → `{"evo_stone": true}`）。

### 宝可梦详细数据（`data/pokemon.json` / `data/moves.json`）

- `pokemon.json`：`count = 386`，`species.<物种>` 每项含 `id / name / national_dex / category / height_dm / weight_hg / pokedex_text / types / base_stats{hp, attack, defense, sp_attack, sp_defense, speed} / total / catch_rate / exp_yield / ev_yield{…} / abilities / ability_details[{id, name, description}] / gender{genderless, female_percent} / egg_cycles / friendship / growth_rate / egg_groups / body_color / item_common(_name) / item_rare(_name) / evolutions[{method, param, item, item_name, target}] / level_up[{level, move}] / tmhm[] / egg_moves[] / wild_locations[{map, map_id, method, min_level, max_level, chance}] / cry{id, file, bytes} / forms{…}`；来源为 `src/data/pokemon/species_info.h`、`pokedex_entries.h`、`pokedex_text.h`、`evolution.h`、`level_up_learnsets.h`、`level_up_learnset_pointers.h`、`tmhm_learnsets.h`、`egg_moves.h`、`src/data/text/abilities.h`、`include/constants/pokedex.h`、`src/data/pokemon/cry_ids.h`、`sound/cry_tables.inc` 以及野生遭遇表（按地图 / 方式 / 物种聚合）。`wild_locations.method` 取 `land / water / rock_smash / old_rod / good_rod / super_rod`。`cry.id` 为 1 基叫声编号（Bulbasaur #1 / Unown #201 / Treecko #273 / Chimecho #387），`cry.file` 指向 `data/cries/<物种小写>.wav`（GBA 原始 8 位单声道 10512 Hz 取样）；导出器同时把源目录中未被物种引用的 `unused_265.wav`、`unused_268.wav` 一并拷贝到 `data/cries/`，目录共 388 个 wav。
- `forms`：仅 4 种有形态差异的物种非空。`CASTFORM` 为 `{kind: "weather", ability: "FORECAST", items: [{key, name, types, weather, sprite}]}`（NORMAL / SUNNY→FIRE / RAINY→WATER / SNOWY→ICE，对应 `CastformDataTypeChange` 与 `graphics/pokemon/castform/*`）；`DEOXYS` 为 `{kind: "fixed", items: [{key: "SPEED", types, base_stats, total, sprite}]}`（种族值解析自 `src/pokemon.c` 的 `sDeoxysBaseStats`，合计 600；绿宝石对战通过 `GetDeoxysStat` 使用该速度形态数值）；`UNOWN` 为 `{kind: "letters", selector: "personality", count: 28, items: [{key, name, types, sprite}]}`（A–Z 加 `!` / `?`，由性格值经 `GET_UNOWN_LETTER` 决定）；`SPINDA` 为 `{kind: "spots", spot_count: 4, bits_per_spot: 8, positions_per_spot: 256, sprite}`。
- `moves.json`：`count = 355`，`moves.<招式>` 每项含 `id / name / type / power / accuracy / pp / effect / effect_desc / secondary_effect_chance / target / target_name / target_desc / damage_class / flags{contact, protect, magic_coat, snatch, mirror_move, kings_rock} / priority / description`，来源为 `src/data/battle_moves.h`、`include/battle.h`（`MOVE_TARGET_*`）、`include/constants/pokemon.h`（`FLAG_*`）与 `src/data/text/move_descriptions.h`。`damage_class`：威力 0 记 `status`，其余按第 3 世代属性划分 `physical`（一般 / 格斗 / 飞行 / 毒 / 地面 / 岩石 / 虫 / 幽灵 / 钢）或 `special`（火 / 水 / 草 / 电 / 超能力 / 冰 / 龙 / 恶），统计为物理 137 / 特殊 79 / 变化 139；`effect_desc` 为 198 种实招效果的中文机制说明。
- `type_chart.json`：`types` 为 17 种实属性（不含 `???`），`chart[攻击属性][防御属性]` 给出 `0 / 0.5 / 1 / 2` 倍率，来源为 `src/battle_main.c` 的 `gTypeEffectiveness`（含 `TYPE_FORESIGHT` 行过滤）。

### 事件脚本（`data/scripts/`）

导出器沿 `data/event_scripts.s` 的 `.include` 树解析全部汇编源码（地图 `scripts.inc`、`data/scripts/*.inc`、`data/text/*.inc`），按标签归类为四类数据。脚本指令保留为**宏调用级别**（未展开成 ROM 字节码），每条指令是 `[指令名, 参数…]`，参数保留源码中的常量 / 表达式文本（如 `ITEM_POTION`、`VAR_LITTLEROOT_TOWN_STATE`、`(BET_AMOUNT_5 * 2)`）：

```jsonc
// data/scripts/scripts.json
{
  "count": 7654,
  "scripts": {
    "LittlerootTown_EventScript_Twin": {
      "file": "data/maps/LittlerootTown/scripts.inc",
      "line": 248,
      "global": true,
      "cmds": [
        ["lock"],
        ["faceplayer"],
        ["goto_if_set", "FLAG_ADVENTURE_STARTED", "LittlerootTown_EventScript_GoodLuck"],
        ["msgbox", "LittlerootTown_Text_IfYouGoInGrassPokemonWillJumpOut", "MSGBOX_DEFAULT"],
        ["release"],
        ["end"]
      ]
    }
  }
}
```

- `scripts.json`：事件脚本。商店货单等内嵌数据保留为 `.align` / `.2byte` 伪指令项，例如 `OldaleTown_Mart_Pokemart_Basic.cmds = [[".2byte", "ITEM_POTION"], …, ["pokemartlistend"]]`（`pokemartlistend` 宏本身展开为 `.2byte ITEM_NONE` + `release` + `end`）。
- `movements.json`：`{"Common_Movement_FacePlayer": {"file": ..., "steps": [["face_player"], ["step_end"]]}}`，动作名与 `MOVEMENT_ACTION_*` 数值见 `index.json.movement_commands`。
- `texts.json`：`{"LittlerootTown_Text_TownSign": {"file": ..., "line": 939, "text": "LITTLEROOT TOWN\n“A town that can't be shaded any hue.”$", "gba": "C6C3…FF"}}`；原始字符串保留控制码，`gba` 为按 `charmap.txt` 编码的 GBA 字符字节（大写十六进制，含结尾 `FF`），`braille: true` 标记盲文文本。
- `tables.json`：`kind = "map_scripts"` 的地图脚本表（如 `LittlerootTown_MapScripts` 的 `map_script MAP_SCRIPT_ON_TRANSITION, LittlerootTown_OnTransition`、`LittlerootTown_OnFrame` 的 `map_script_2 VAR_…, 1, Label`），以及 `kind = "data"` 的数据标签（如 `gStdScripts`）。
- `index.json`：
  - `counts`：文件 / 标签 / 各类型数量与总指令数；
  - `commands`：463 条指令（`asm/macros/event.inc` 全部宏 + 脚本实际用到的对战设施 / 培育屋等宏）。单指令宏给出 `opcode`（`data/script_cmd_table.inc` 中的 `SCR_OP_*` 编号 0–226）、`scr_op`、`handler`（如 `ScrCmd_end`）；复合宏（`msgbox`、`goto_if_eq`、`frontier_set` 等）给出 `macro: true` 与 `ops`（宏体内的展开指令，`\param` 占位）。每条还含 `params`（必填 / 默认值）与源码 `@` 注释文档；
  - `movement_commands`：159 个移动动作 → `MOVEMENT_ACTION_*` 常量与字节值；
  - `files`：554 个源文件与标签数。
- `multichoice.json`：`lists` 按 `MULTI_*` 名称索引，每项含 `id`、`list`、`items`（`gText_*` 标签）与 `texts`（`src/strings.c` 中解析出的选项文本，如 `MULTI_BIKE` → `["MACH", "ACRO"]`）；`stdstrings` 为 30 条 `STDSTRING_*` → 文本，供 `bufferstdstring` 使用。

所有 `object_events / coord_events / bg_events` 的脚本引用（2,983 处）、地图脚本表目标、`goto/call` 跳转（2,162 处）、`applymovement` 目标（2,012 处）与 `msgbox/message` 文本引用（4,906 处，除 18 次指向缓冲区 `gStringVar4`）均已校验可解析。

## 事件脚本解释器（`scripts/script_vm.gd`）

`ScriptVM` 是直接解释 `data/scripts/` 导出数据的**宏调用级**事件脚本 VM（不模拟 GBA 字节码逐字节布局），整个进程只解析一次 JSON 数据，全量扫描 7,654 段脚本约 0.6 秒。

```gdscript
const ScriptVM = preload("res://scripts/script_vm.gd")
var vm = ScriptVM.new()
vm.start("MossdeepCity_EventScript_KingsRockBoy", {"map": "MossdeepCity"})
vm.run()                          # -> "waiting_input"（msgbox YESNO）
vm.choose(0)                      # 0 = YES（YESNO: 0=YES / 1=NO；多选为选项下标）
vm.run()                          # -> "finished"
print(vm.log)                     # 叙事日志：say / choose / item / battle / warp / ...
print(vm.bag, vm.vars, vm.flags)  # 背包、变量、标志
```

**状态字段**：`status`（`idle / running / paused / waiting_input / finished / error`）、`end_reason`（`end / return / end_of_script / missing_label / step_limit / call_depth / breakpoint / step / rewind`）、`steps`、`current_label`、`pc`、`call_stack`、`breakpoints`、`history`、`vars`、`flags`、`string_vars`、`bag`、`pc_items`、`money`、`coins`、`party`、`objects`、`player_pos`、`weather`、`warp_requests`、`tile_changes`、`decorations`、`facility_data`、`aux_state`、`runtime_text`、`last_gba_error`、`pending_warp`、`log`、`trace`、`special_calls`、`stub_calls`、`handled_ops`、`touched_vars`、`touched_flags`、`input_options`。

**GBA 字符集 API**：`ScriptVM.charmap_data()` 加载 `data/charmap.json`；`vm.encode_gba_text(text, append_eos = true) -> PackedByteArray` 把源码文本编码为 GBA 字节（支持 `\n \p \l`、`{PLAYER}` 等占位符、`{PAUSE 15}` / `{CLEAR_TO 10}` / `{COLOR RED}` 等带参数控制码与数字字面量，失败返回空并写 `last_gba_error`）；`vm.decode_gba_text(bytes) -> String` 反向解码（`FE/FB/FA` → `\n/\p/\l`、`FD xx` → 占位符、`FC` 控制码按长度表解析为 `{PAUSE 15}` 等、未知码/字节输出 `{CTRL_XX}` / `\xNN`）；`vm.tokenize_gba_text(bytes) -> Array` 把字节切分为 `{offset, hex, text, kind}` token 列表（`char` / `escape` / `placeholder` / `control` / `symbol` / `multi` / `eos` / `unknown`），供字节预览界面逐项展示；`ScriptVM.gba_hex(bytes)` 输出大写十六进制串。`log` 中每条 `say` 记录附带 `gba` 字段（对话原文的 GBA 字节）。

**指令钩子**：可调用 `vm.set_command_handler(op, handler)` 为任意指令注册外部处理器（`handler(vm, cmd)`，优先于内置实现；`vm.clear_command_handler(op)` 恢复），也可直接调用内置钩子。`callstd` 按 `STD_SCRIPTS` / 标准脚本索引跳转到 `Std_*` 脚本（`STD_FIND_ITEM`、`STD_OBTAIN_DECORATION` 等），`gStringVar4` 显示钩子写入的 `runtime_text`，`ITEMID/AMOUNT/NUM_OPPONENTS` 变量别名映射到 `VAR_0x8000/8001/8009`。

**调试 API**：`vm.set_breakpoint(label, pc = -1, enabled = true)` 设置断点（`pc < 0` 为标签入口断点，在该标签第一条指令前暂停；指定 `pc` 为指令下标断点），`vm.clear_breakpoints()` 清空，`vm.breakpoints` 为 `"label"` / `"label:pc"` 键字典；`vm.step_one()` 执行一条指令后停在 `paused`（`end_reason = step`），`vm.step_over()` 遇 `call` / `callstd` 时连续单步直到调用栈回到原深度；`vm.run()` 在 `paused` 状态调用即继续执行，命中断点时停下（`end_reason = breakpoint`，日志追加 `kind = breakpoint`）；`vm.snapshot() -> Dictionary` / `vm.restore(snap)` 保存 / 恢复完整运行状态（变量、标志、背包、队伍、物件、设施数据、日志、轨迹、GBA 缓冲、随机数状态等）；`vm.record_history = true` 时每步自动压入 `history`（上限 `history_limit = 100`），`vm.rewind(steps_back = 1)` 回退并停在 `paused`。

**初始状态**：`start(label, state)` / `reset(state)` 支持 `map`（载入地图物件初始坐标）、`vars`、`flags`、`bag`、`party`、`strings`、`money`、`coins`、`player_x/y`、`gender`、`player_name`、`rival_name`、`seed`。另外提供 `start_commands(cmds, state)` 直接执行内联指令序列，`define_script / define_text / define_movement` 注入测试脚本 / 文本 / 移动脚本。

**已实现语义**：

| 类别 | 指令 / 行为 |
|---|---|
| 控制流 | `end` `return` `goto` `call` `nop`；`goto_if_* / call_if_*` 的 `eq/ne/lt/le/gt/ge`、`*_set / *_unset`、`*_defeated / *_not_defeated`；`compare` `trycompare` `goto_if` `call_if` `switch` `case`。比较按 16 位无符号数，条件表与原版一致（`LESS_THAN=0`、`EQUAL=1`、`GREATER_THAN=2`、`LESS_THAN_OR_EQUAL=3`、`GREATER_THAN_OR_EQUAL=4`、`NOT_EQUAL=5`）。块末尾没有 `end/return/goto` 时按源码顺序**落入**同文件下一个标签（如道馆训练家临时变量链）；纯数据块（`.2byte…pokemartlistend`）不落入。调用栈上限 64 层。 |
| 变量与表达式 | `setvar` `addvar` `subvar` `copyvar` `setorcopyvar` `loadword` `loadbyte`；16 位回绕；`random`；`getplayerxy` `getpartysize` `checkplayergender`；`setflag` `clearflag` `checkflag` `settrainerflag` `cleartrainerflag` `checktrainerflag`。表达式求值器支持十进制 / `0x` 十六进制、括号、`+ - * / % << >> & | ^ ~` 与 `ITEM_TO_BERRY(...)`、`MAP_NUM(...)` 等；常量按符号名一致映射（`TRUE/FALSE/YES/NO`、`MAX_COINS` 等内置数值，其余符号名经确定性 16 位 ID 往返，`symbol_name()` 可反查）。 |
| 对话与文本 | `msgbox`（`MSGBOX_YESNO` 暂停等待选择，`SIGN/NPC/...` 记录样式）、`message` `messageautoscroll` `braillemsgbox` `pokenavcall` `closemessage` `waitmessage` `waitbuttonpress` `waitstate` `yesnobox` `multichoice` `multichoicedefault` `multichoicegrid`（选项来自 `multichoice.json`）。文本解码：去掉 `$`、`\n` 换行、`\p` 分段（输出为 `\n\n`）、`\l` 删除、`{PLAYER}` `{RIVAL}`（按主角性别派生：男→`MAY` / 女→`BRENDAN`，对应原版 `ExpandPlaceholder_RivalName`；脚本 VM 的 `rival_name` 同样按性别派生而非硬编码） `{STR_VAR_1..3}` 替换、`{UP_ARROW}` 等符号、其余 `{PAUSE ...}` 控制标签剥离。缓冲指令：`bufferitemname(plural)` `bufferspeciesname` `bufferleadmonspeciesname` `buffernumberstring` `bufferstdstring` `bufferstring` `buffermovename` `bufferpartymonnick` `bufferdecorationname` `bufferboxname`。 |
| 动作锁定 | `lock` `lockall` `release` `releaseall`（无画面，直接通过）；`faceplayer` 按原版 `ScrCmd_faceplayer` 让 `VAR_LAST_TALKED` 对象面向玩家所朝反方向（`DIR_S↔DIR_N`、`DIR_W↔DIR_E`） |
| 背包 / 经济 / 队伍 | `giveitem` `finditem`（记日志）、`additem` `removeitem` `checkitem` `checkitemspace` `checkitemtype`、`addpcitem` `checkpcitem`；`addmoney` `removemoney` `checkmoney` `setmoney`、`addcoins` `removecoins` `checkcoins`（`disable` 参数语义一致）；`givemon` `giveegg` `setwildbattle` `dowildbattle`。道具参数可来自 `VAR_*`，经符号表还原名称。 |
| 训练家对战 | `trainerbattle_single` `trainerbattle_rematch` `trainerbattle_no_intro` `trainerbattle_double` `trainerbattle_rematch_double` `trainerbattle`：模拟玩家胜利 —— 输出开场 / 战斗日志（训练家、职业、队伍等级）/ 战败台词，设置 `TRAINER_FLAG:<TRAINER>`，带 `event_script` 时战后跳转到该脚本，否则继续执行后续指令。`dotrainerbattle` 等占位。 |
| 移动与物件 | `applymovement` `applywaitmovement` `waitmovement` `delay`：按移动脚本动作名更新 `objects[localId]` 与玩家坐标（`walk_*` / `jump_*` / `slide_*`，含斜向与 `jump_2_*`；`in_place` / `face_*` 只改朝向；`face_player` / `face_away_player` 按原版 `GetDirectionToFace`（x 优先再比 y）面向 / 背向玩家；`delay_*` 略过）；`setobjectxy` `setobjectxyperm` `copyobjectxytoperm` `addobject` `removeobject` `showobjectat` `hideobjectat` `showplayer` `hideplayer` `turnobject` 等。 |
| 世界 | `warp` `warpteleport` `warpsilent` 记录到 `warp_requests` 并写日志；`setwarp` `warpdoor` `warpwhitefade` `warphole` `warpmossdeepgym` 同样生成传送请求；`setweather` `resetweather` `doweather`；`setmetatile` 记录到 `tile_changes`；`pokemart` 解析货单标签中的 `.2byte` 商品并写日志；`setwarpdestination` 等占位。 |
| 设施 / 机关 / 其他钩子 | 已为脚本中出现的 **208 种**复合宏提供内置钩子（全量冒烟 `stub_calls` 为空）：对战设施 `frontier_*` `tower_*` `dome_*` `arena_*` `factory_*` `palace_*` `pike_*` `pyramid_*` 以 `facility_data` 模拟挑战状态 / 连胜 / 积分 / 奖章 / 保存与初始化并返回占位结果；训练家山丘 `trainerhill_*` 模拟奖励与计时；学徒 `apprentice_*` 模拟问答计数、文本与多选菜单；三座战斗帐篷 `*tent_*` 模拟奖品；华丽大赛 / 装饰 / 旋转机关 / 盲文 / 名称与训练家缓冲（`buffercontestname` `buffertrainername` 等）按效果写状态或 `runtime_text`；`givedecoration` / `finditem` 等经 `callstd` 走真实 `Std_*` 脚本。未识别的指令仍按无操作占位记入 `stub_calls`。 |
| special | `special` / `specialvar`。`specialvar` 把返回值写入指定变量；`special` 仅在注册了钩子或属于 `RESULT_SPECIALS`（`ShowScrollableMultichoice`、`ShouldTryGetTrainerScript` 等会写 `VAR_RESULT` 的 36 个）时写 `VAR_RESULT`，无返回值 special 不覆盖 `VAR_RESULT`。可用 `vm.set_special_handler("名称", func(vm): return 42)` 注册自定义行为（支持 `Special_` 前缀匹配）；内置实现了 `HealPlayerParty`、`CalculatePlayerPartyCount`、`GetLeadMonFriendshipScore`、`PlayerHasBerries`、`GetPlayerBigGuyGirlString`。 |
| 数据 / 占位 | `.byte/.2byte/.4byte/.align…` 与 `pokemartlistend` 可安全执行；所有已导出脚本出现的指令已由内置或外部钩子处理，未知指令按无操作占位并把 `{op, label, pc}` 记入 `stub_calls`，不中断脚本。 |

**限制**：

- 解释的是**宏调用级**指令，不是从 ROM 字节码反汇编出的 `SCR_OP_*` 序列；`commands[*].ops` 仅作参考，未做逐字节等价校验。
- 没有画面 / 帧计时 / 输入轮询 / 音频：`delay`、`wait*`、`playse` 等直接通过；`msgbox YESNO` / `multichoice` 等待宿主选择，其它对话框直接记入日志。
- 训练家 / 野生战斗固定模拟为玩家胜利，不读取真实队伍能力、不计算胜负；对战设施、训练家山丘、战斗帐篷、学徒、华丽大赛等指令由内置钩子模拟关键数据流与文案（`facility_data` / `aux_state` 仅存于内存，不还原真实排队、对阵生成、地图机关与画面流程）；`special` 的场地效果、菜单、小游戏由占位或钩子处理；`setobjectxy` 使用符号 localId 作为键，地图初始物件按 1 基序号载入（未解析 `LOCALID_*` `.set` 常量）。
- 对话文本为英文源码文本加上占位符替换，未做中文翻译；文本的 GBA 字符集编解码已支持（`charmap.json` / `encode_gba_text` / `decode_gba_text`），但对话显示仍以源码文本为主；文本表内没有的运行时字符串（如钩子写入的 `runtime_text` / `gStringVar4`）以占位或英文示意文本显示。
- 需要等待外部菜单或对战循环的脚本（如部分 `ShowScrollableMultichoice` / 对战塔流程）默认会反复重试，直到 `run(max_steps)` 的步数上限（默认 20000）返回 `step_limit`。

## 运行与重新导出

**运行**（Godot 4.3）：

```bash
godot --path . --editor     # 编辑器打开
godot --path .              # 启动 GBA 240×160（720×480 窗口）：版权画面 → Game Freak 标志 → 水滴 / 摇镜 / 剪影 → 原版标题画面；任意键跳过，M 音乐，Esc 退出
```

**重新导出**（需要 Python 3 + Pillow）：

```bash
git clone --depth 1 https://github.com/pret/pokeemerald /tmp/pokeemerald
python3 tools/export_pokeemerald.py --src /tmp/pokeemerald --out data
```

导出全部内容（含 75 组图集渲染）约需 5 秒；只改脚本时可单独重导（约 1–2 秒，不重渲染图集）：

```bash
python3 tools/export_pokeemerald.py --src /tmp/pokeemerald --out data --only scripts
```

导出器读取 `data/maps`、`data/layouts`、`data/tilesets`、`data/scripts`、`data/text`、`data/event_scripts.s`、`asm/macros/*`、`src/data/*`，可指向任意 fork 的 pokeemerald（如 pokeemerald-expansion），导出的地图、数据与脚本会自动变化。

**测试**：

```bash
godot --headless --path . --script res://tests/test_export.gd
# 结果: 2141 PASS / 0 FAIL

godot --headless --path . --script res://tests/test_vm.gd
# 结果: 465 PASS / 0 FAIL

xvfb-run -a godot --path . --script res://tests/test_gyms.gd
# 结果: 64 PASS / 0 FAIL

godot --headless --path . --script res://tests/test_save.gd
# 结果: 49 PASS / 0 FAIL（存档 v2 / F5 菜单 / 主菜单启动 / 同进程存读档 / 殿堂存档与 continue warp）

godot --headless --path . --script res://tests/test_extras.gd
# 结果: 47 PASS / 0 FAIL

godot --headless --path . --script res://tests/test_save_restart.gd -- write
# 结果: PHASE WRITE: 2 PASS / 0 FAIL（独立进程写 /tmp/hoenn_restart_save.json）

godot --headless --path . --script res://tests/test_save_restart.gd -- read
# 结果: PHASE READ: 7 PASS / 0 FAIL（全新进程主菜单 CONTINUE → overworld 读档）

godot --headless --path . --script res://tests/test_save_sav.gd
# 结果: 119 PASS / 0 FAIL（encryptionKey 加密 / 128 KiB 卡带 .sav 导出导入 / 双槽回退 / 扩展字段建模 / 对象事件与模板逐字段 / 扇区 30 TrainerHillChallenge / 扇区 31 RecordedBattle / SaveBlock1 剩余区段逐字段逐字节往返 / 主菜单回退）

xvfb-run -a godot --path . --script res://tests/full_playthrough2.gd
# 结果: 38 SNAPS / 0 FAIL（完整二周目流程，输出 screenshots/273..310）
```

测试覆盖：
- 清单与数据文件存在性；
- 518 张地图逐一校验：文件存在 / JSON 可解析 / 尺寸一致 / 三个数组长度 = 宽×高 / base64 块数据首尾与展开数组一致 / 图集存在且元瓦片编号不越界 / 事件坐标范围；总格数 315712 与事件总数（2776/1313/375/720）核对；
- 典型地图（橙华市、101/104/119 号道路、未白镇、秘密基地、室内）；
- 75 组图集 PNG 尺寸、元瓦片数量、非空渲染检查；
- 遭遇表：地图 ID 合法、物种可解析、各方式槽位几率和 = 100、101 号道路与 104 号道路样本、三种钓竿分组；
- 训练家：855 名 / 1825 只成员 / 自定义招式 151 名 / SIDNEY 与 ROXANNE_1 样本；
- 名称表：ID、价格、TM 归一、无零 ID 残留；
- GBA 字符表与文本字节：`charmap.json` 统计（309 字符 / 3 转义 / 741 常量 / 25 控制码 / 13 占位符）、字符与常量样例（`A` `é` `…` `$`、`PLAYER` / `POKEBLOCK` / `PAUSE` / `RED` / `UP_ARROW` / `PLUS`）、反向表冲突消解与控制字节排除、文本 `gba` 字段合法性（7955 条全部以 `FF` 结尾，总字节 749,686）、告示 / POKEBLOCK / 箭头 / `{PAUSE 15}` 字节样本、`manifest` 与 `scripts/index` 编码统计；
- 事件脚本：各类型数量与清单一致；指令表（`end` / `goto` / `setvar` 的 opcode 与处理函数、`msgbox` 复合宏展开与默认参数、额外宏文档）；移动动作值（`step_end = 0xFE`、`walk_left = 10`）；样本脚本（`LittlerootTown_EventScript_Twin`、商店货单 `.2byte` 数据、`LittlerootTown_OnTransition`）、移动脚本、告示文本与地图脚本表；
- 脚本全量一致性：17,292 个标签无重复，39,367 条指令均在指令表中，2,162 个跳转 / 2,012 个 `applymovement` / 4,906 个文本引用（含 18 次 `gStringVar4` 缓冲区）全部可解析；518 张地图的 2,983 个事件脚本引用与地图脚本表目标全部可解析；
- 界面：地图列表 518 项、默认地图与自适应缩放、切换 5 张不同地图、信息与遭遇文本、放大/适应窗口、碰撞与网格开关、搜索过滤与恢复、悬停格信息；地图脚本表链接、脚本查看器切换与返回、点击 NPC 标记打开脚本并预览 msgbox 引用文本、脚本表视图；
- 训练家图鉴：列表 854 项、视图切换与返回、默认 SAWYER_1 与 DUSTY_1 / MARCEL / GABBY_AND_TY_1 详情（职业、双打、道具、招式、IV）、搜索过滤与恢复、不存在的 ID 返回 false；
- 宝可梦详细数据：386 种 / 355 招计数、BULBASAUR / MAGNEMITE / CASTFORM / WURMPLE / FEEBAS / PIKACHU 样本（能力值、属性、蛋组、道具、分支与道具 / 美丽度进化、学习表）、全部物种字段与招式 / 进化引用校验、招式参数（POUND / PSYCHIC / EARTHQUAKE / QUICK_ATTACK）；
- 宝可梦扩展数据：386 种图鉴编号 1–386 唯一、分类 / 身高 / 体重 / 介绍文本齐全（BULBASAUR SEED 0.7m 6.9kg、CHIMECHO #358、PIKACHU MOUSE 0.4m 6.0kg）、特性详情（OVERGROW / SHIELD DUST 说明）、354 条实招效果描述（POUND / PSYCHIC 样本、MOVE_NONE 空描述）、17×17 属性相性矩阵与倍率（火克草 / 水克火、一般→幽灵 / 电→地面 / 超能力→恶 / 地面→飞行无效、幽灵→钢 / 钢→火 / 格斗→钢）、野生分布 805 条 / 132 种与字段合法性（WURMPLE 4 处含 Route101 草丛 Lv.2–3 45%、BULBASAUR 无分布、MAGIKARP 109 处、六种方式齐全）；
- 宝可梦叫声 / 形态 / 招式扩展：386 条叫声编号与 wav 文件（RIFF/WAVE 头、编号 #1 / #201 / #273 / #387、BULBASAUR 8296 字节）、`data/cries` 共 388 个 wav（含未引用 `unused_265.wav` 4708 B 与 `unused_268.wav` 8860 B）、4 种形态差异（CASTFORM 天气四形态属性映射、DEOXYS 速度形态种族值 50/95/90/95/90/180 合计 600、UNOWN 28 形态 A–Z + `!` + `?`、SPINDA 4 斑点 × 8 位 × 256 位置）、355 条招式类别 / 目标说明 / 效果说明 / 6 项标志（统计物理 137 / 特殊 79 / 变化 139、POUND / PSYCHIC / EARTHQUAKE / SPLASH / 龙之怒 / 地球上投 / 撒菱样本）；
- 宝可梦图鉴界面：列表 386 项、视图切换、详情内容（图鉴介绍、属性标签、能力值条、概览、特性说明、攻防属性相性、野生分布与地图链接、图鉴编号 #358、MAGIKARP 分布折叠、进化、升级招式描述 / TM·HM 招式）、`species:` 链接跳转、`map:` 分布链接跳转地图浏览、搜索过滤与恢复、不存在的 ID 返回 false；
- POKéDEX 界面（gba 版）：数据 202 / 386 / 排序 / 缩放字段与 130 张素材（含 48 张搜索高亮变体 / 弹窗 / 标记 / 指针尺寸）、打开互斥、丰缘与全国计数（45/30 与 46/31）与全国数值列表 293、左右跳 7 与 Down 滚动 + 三精灵 data5(-32/0/32)、开始菜单滑入 80 / LIST TOP / LIST BOTTOM / CLOSE POKéDEX、信息页四标签与新条目、TREECKO 无分布 AREA UNKNOWN / ZIGZAGOON 5 处高亮 / ZUBAT 6 处标记 13 帧闪烁、叫声播放指针偏转与约 47 帧结束、尺寸页 WAILORD 缩放数据、未拥有 MEW 禁入 SIZE 与 AREA UNKNOWN、搜索菜单全部交互（S 打开 / CANCEL / NAME/COLOR 弹窗与 6 行滚动 / B 恢复滚动与值 / SHIFT 应用最重排序 31 项首项 SWAMPERT / 菜单 B 恢复备份 / 重开保留排序 / ABC 匹配 7 项成功流程 24 帧倒计时与结果 5 项菜单关闭 / YZ+PINK+DARK 无结果失败流程）、满屏冻结移动、P 键打开与 Esc 关闭；
满屏冻结移动、P 键打开与 Esc 关闭；
- 领航员 POKéNAV：数据（match_call 21 条含 name/call_text、城市映射 16 / 顺序 22 / 缎带图素 32 / 选项 13 / 描述 15 / 帮助 11 与键齐全、对手 BRENDAN gender=FEMALE / MAY gender=MALE、STEVEN 检查页与立绘）、素材（35 张底图 / 标题 / 图标尺寸、22 张 80×80 城市地图、`export_pokenav.py` 存在、`cond_bg` / `rib_summary_bg` 零透明像素、`search_bg` / `rib_list_bg` / `mc_ui` 透明洞 17408 采样与左侧不透明 / 右侧透明像素、`mc_window_user.png` 24×24、`rib_summary_bg` 窗口已烘焙、缎带图标帧索引按 `RIBBON_ORDER` 帧序）、界面流程（Overworld 创建 `PokenavUIScript`、`open_pokenav` 与重复打开失败、主菜单初始状态与下键、区域地图全图同步 LITTLEROOT (5,13) → A 放大 → 光标移到 ROUTE 101 与 mapsec 类型 → B 缩回 → B 回主菜单、Condition 队伍 6 项 / 下键 / 上键循环到 Cancel / Cancel A 回菜单、COOL 9 只降序 WINGULL 210、BEAUTY 降序 SURSKIT 185 与并列名次、结果页 A 进搜索雷达 `cond_from_results`、A 打开标记菜单 / RIGHT+A 翻转标记 / B 关闭 / B 回结果列表、缎带列表 6 只（队伍 4 + 盒子 2） / 下键 / 摘要未展开 / A 展开 / 右移 / 左界与上界不循环 / B 收合 / 未展开下键切下一只 / 上键首只不循环 / B 回列表、Match Call 男主 20 人含 MAY 不含 BRENDAN / 女主 20 人含 BRENDAN 不含 MAY、STEVEN 有检查页 MR. STONE 无、初始 MR. STONE、索引 6 为 STEVEN、选项 CALL/CHECK/CANCEL 与 CALL/CANCEL、索引 9 时 top=2 滚动、A 开选项 / DOWN+A 进检查页 / 立绘目标 x=12 / B 回列表、STEVEN 呼叫先 dots 且 `\p` 分 5 页首页 `STEVEN: Hi, BRENDAN!`、40 帧后切 text、A 翻页第 2 页、B 回列表、BRAWLY 近邻提示 nearby、无缎带胜者按 A 不进入并提示 NO RIBBON、标题 OAM 坐标 y=0 / 子标题 26、关闭领航员）；
- 宝可梦图鉴新增内容：叫声播放链接与字节大小、`cry:` / `stopcry:` 元链接、WAV 解析为 8 位单声道 10512 Hz 音频流并切换为停止按钮、停止后恢复、未知物种不播放、无异形物种不显示形态差异块、CASTFORM 四形态（天气 / 属性）、DEOXYS 固定速度形态种族值、UNOWN 28 字母表、SPINDA 斑点组合数、招式机制行（普通 / 变化 / 特殊类别、目标全体 / 单体 / 自身、追加效果概率与说明、标志）；
- 文本表浏览器：视图切换、7955 项列表与计数、默认文本详情（来源文件行号 / 字节数 / 原文与预览 / 十六进制 8 字节行 / 字节明细 / 重编码校验 / 结束符）、按标签与按内容搜索并恢复、占位符 `{PLAYER}` / `{KUN}` 明细、`select_text_by_label`、脚本视图 `text:` 链接跳转并选中；
- 全局搜索：结果面板显隐、`WURMPLE` 命中物种与训练家队伍、`Littleroot` 命中地图 / 脚本 / 文本、`KingsRock` 命中脚本参数与文本、分类链接 `species:` / `trainer:` / `text:` 跳转并关闭面板、空结果提示、清空隐藏。
- 启动开场（Scene 0 版权画面 + Scene 1 + Scene 2 骑行 + Scene 3 三神兽）：主场景为 `res://scenes/intro.tscn`；场景 / 脚本 / 导出脚本 / `get_asset_paths()` 52 项素材 / 调色板 / source 源文件存在；素材尺寸（版权 240×160、静态背景 240×160、4 层 BG 256×256、字母条 112×16、徽标 32×64、水滴 32×32×3 + 涟漪 64×32、闪光 80×16、剪影 64×32、Scene 2 十张贴图、Scene 3 的精灵球 256×256 / 固拉多与盖欧卡 512×512 / 裂空座 7 色索引蒙版 256×256 等）与 text.pal 48 色；水滴绘制缩放 `get_drop_draw_scale(0) == 1.125`（逻辑 2.25× × 0.5）。版权画面 16 帧白幕淡入（第 8 帧 alpha 0.5 → 第 16 帧 0）、停留至第 140 帧、16 帧黑幕淡出（15/16 → 第 156 帧进入 logo 且全黑淡入）；字母按延迟逐个出现（G 第 1 帧 state1、A/K 第 11 帧、A/M 第 24 帧、第 88 帧 9 个齐全并回弹至 1×）；第 128 帧蓝色 G 徽标出现（1× 缩放）；第 144 帧起按 text.pal 索引 15/4/10 三段同步变色，最深处 RGB(24,57,255)，随后恢复白 / 灰原色；第 272 帧全部字母 state5，GrowBig 缩小快于徽标 GrowMedium，G 向左 / K 向右扩散；48 帧后全部隐藏但仍在 Scene 1；大水滴第 76 帧进入 slide（x=236→233 下滑）、x≤116 转 reach（x=116，y≈43）、2.25× 叶尖挂滴、第 251 帧坠落、y≥120 落水生成延迟 8/16/24 的三个涟漪，按 10/18/26 帧依次显形并从 3.8× 收缩至全部销毁；第 368 / 384 帧两枚小水滴 (48,0)/(200,60) 立即下落并在 y=112 / 128 落水成涟漪；第 560 帧开始闪光（首枚 (124,41)，每 13 帧一枚、存活 12 帧、同屏至多 1 枚，至第 690 帧轮播多个坐标后任务结束）；第 562 帧起摇镜 VOFS 快照 39/23/79/0、第 700 帧 −65/−46/27、第 904 帧终点 −217/−147/−49，摇镜后静态背景节点隐藏并由舞台自绘四层；第 832 帧剪影 (120,160) 0.5× priority0 出现，向左上飞并放大（第 842 帧 pos≈(61,109)），出左边界后切第 2 态（priority3、scale≥2×、重置到 (20,40)），随后继续放大右移，第 1007 帧位于 (50,16) 约 3.2×；第 1008 帧白幕淡出，3 帧全白停留后进入 Scene 2（phase 3、`get_s2_frame()==1027`、未调度标题）。Scene 2：18 精灵 = 6 个角色 / 宝可梦 + 12 棵树，主角初始 (272,100) fast / state 0，BG3=8、BG1=BG2=0；第 1088 帧落雷兽 state 1 x=272、下一帧 x=270（每帧 −2px）；第 1168 帧 state 2 base y=116（pos y=128 含 y2=+12，case 1 同帧 fallthrough）；第 1224 帧火稚鸡 run；第 1394 帧沙漠蜻蜓 state 1 且 x>-96；第 1947 帧开始淡出、第 2068 帧停在 Scene 2 末帧、第 2069 帧进入 Scene 3（s3 帧=1、pokeball/spin、窗口 0、镜头 (120,80)、白幕 y=16）。Scene 3：第 28 帧旋转角 alpha=28×0x400（pan_angle 同值）并启动白幕 0→16（当帧 y=2）；转固拉多（窗口 32、state 0、发光色 RGB(0,32,205)，6 颗岩石生成、进入第 8 态后飞散，发光色按字节偏移渐变）；转盖欧卡（窗口 32、发光色 RGB(180,0,0)、镜头 (336,80)、zoom 256，气泡 18 项 = 身体/鳍各 [0,7,0,7,0,7] 延迟，显形后 state 2..6）；转云层（tCloudPos=16 初始、移动收拢后进入闪电）；闪电（bank5[13] 初始 (9,10,10)、x=200 三节精灵 (200,48)/(200,80)/(200,112)、闪光后停在 RGB(74,82,82)，第二轮 x=40 后转裂空座）；裂空座（bank5[0]=(9,10,10)、bank5[13]=(74,82,82)、云层淡入 fade 颜色 (9,10,10) target 0；攻击 state 0/1/2 写 bank5[14]/[8]=RGB(255,246,123)、[12]=RGB(164,57,49) 并创建能量球 (120,88) 缩放 0.5..1.0；state 3 BlendPalette 后三高亮色固定；state 4 延迟 53 帧后全屏白幕 → task=done 且调度切换标题）；跳过路径（版权阶段 `_primary_action` → out → 24 帧后调度；Scene 3 中跳过记录来源阶段 4 并继续绘制，24 帧后调度）、音乐开关；实机 xvfb 验证完整播放后 `intro.tscn → TitleScreen` 切换，窗口 720×480 / 视口 240×160。
- 启动标题画面（GBA 240×160 原版素材）：工程视口 240×160 / 窗口覆盖 720×480 / `canvas_items` / `keep` / 最近邻过滤；7 份导出素材与 source 源文件、导出脚本、场景 / 脚本 / 音轨存在；素材尺寸（256×64 / 128×32 / 160×24 / 64×64 / 三个 256×256）；节点初始位置（标志 (29,32)、横幅左右 (98,2)/(162,2) 且 AtlasTexture 区域 64×32、PRESS START (64,108) 与版权 (64,148) 区域 160×8 / 160×16）；白色淡入 19/20 帧边界；阶段 1 单扫光（x=0、速度 4、不驱动背景）→ 第 176 帧 DOUBLE（1 不可见驱动 + 2 个 8px/帧）→ 背景灰度升白并闪绿 RGB(24,31,12) → 第 64 帧 SINGLE（速度 4 且驱动背景）→ 256 帧后进入阶段 2；横幅 y 2→34→66、透明度随 `gTitleScreenAlphaBlend` 淡入至 1.0、标志 32→16→0；144 帧后进入阶段 3；BG0/BG1 可见、PRESS START 16 亮 / 16 灭闪烁、云层 35 帧滚动 9px 并同步着色器 scroll_y / wave_frame；剪影标记色 frame 0 = RGB(0,9,12)、frame 128 = RGB(31,31,12)、256 帧周期；音乐 14.5 秒循环 WAV、开关状态文案；`start_game` 触发 once / 白幕 alpha=1 / 不切换；`_primary_action` 阶段 1/2 跳过到标题阶段、标题阶段再次按键开始；进入主界面后逻辑视口仍保持 240×160（窗口 720×480），并由 GbaUi 接管显示。
- 主界面 GBA 240×160 前端：`DesktopLayer` 移出视口且全透明、`GbaUi` 全屏挂载且实际尺寸 240×160、主视口保持 240×160、`set_view` 与主菜单同步；主菜单 8 行滚动（共 9 项）与方向键移动；地图页画布 240×121 加载图集、←→ 换图、Enter 打开列表、详情 BBCode 字号缩放；宝可梦列表 / 详情 / ←→ 换一只、搜索覆盖层 `CHAR` 匹配 3 条并确认过滤、返回清空；训练家列表与详情；道具列表与分类切换；文本列表与详情；培育计算选物种 / 等级 / 性格 / IV / EV 边界、孵 1 枚与孵 100 枚、返回层级；战斗计算等级 / 招式选择 / 伤害结果页；1v1 状态推进 / 自动 / 日志 / 设置等级；2v2 状态 / 自动 / 设置 8 行滚动 / 等级；Esc 层级返回与回到主菜单。
- 战斗计算器：TREECKO POUND 对 BULBASAUR 的 16 档随机 15–18 / 暴击 30–36 与能力值；CHARMANDER EMBER 克制 ×2 + STAB（45–54 / 暴击 91–108）；飘浮 / 幽灵 0× 免疫、神奇守护（燕返突破）、厚脂肪（40→21）、大力士（33→64）、灼伤（18→10）与毅力（26）；晴天 / 雨天（78/30）、反射壁（18→10）、双打反射壁（12）、双打多体（19→10）、暴击无视反射壁；命中（雷雨必中 / 晴天 50% / 普通 70%、能力等级 +1 与闪避 +1、必中招式）与暴击率（1/16、1/8、战斗盔甲）；变化招式；捕捉（精灵球 a=15 / b=32767 / 6.25%、睡眠 30 / 12.33%、高级球、大师球必中、a>254 直接捕获、12 种球条件倍率）；经验（六条曲线 Lv100、BULBASAUR Lv5 45→22/67/100、升级进度、Lv100 满级）；界面默认伤害 / EMBER / 雷雨与晴天命中 / 反射壁 / 招式搜索 5 项与 354 招 / 捕捉面板 / 经验面板 / 无效输入 / `battle:` 元链接与视图切换。

- 对战模拟器：默认招式与能力值（CHARMANDER Lv50 HP114 / 速85、BULBASAUR Lv50 HP120 / 速65）、速度与先制度（QUICK_ATTACK 抢先）、种子 7 伤害 / PP / 回合推进、睡眠与当回合无法行动、火 / 毒属性状态免疫、灼伤 1/8 回合末伤害与剑舞 +2、保护与反射壁、飘浮免疫地震、连续攻击 2 次、吸收回复 / 反作用力、下雨打雷必中、电磁波对地面无效、自动对战升级与能力值重算、回合上限、AI 合法出招与同种子可复现；界面默认对局 / 状态与日志 / 物种与招式设置 / 手动与自动回合 / 无效输入 / 自定义出招 / 结束锁定 / 睡眠 / 下雨 / 能力等级标签 / 种子重置。
- 2v2 双打模拟器：队伍校验（缺数据 / 不足 2 只 / 缺物种）、四只能力值与槽位（CHARMANDER 114 / PIKACHU 110 / BULBASAUR 120 / SQUIRTLE 119）、先制与速度顺序（QUICK_ATTACK → 85 → 65 → 63）、指定目标分别命中、PP 独立消耗、SURF 对手全体逐目标结算、EARTHQUAKE 全场波及同伴与飘浮免疫（含 foes_and_ally 双打减半 84→42）、FOLLOW_ME 掩护、HELPING_HAND 帮手（46→67）、REFLECT 整侧 2/3 减伤与 GROWL 对手全体降攻、PROTECT 只保护自身、先手击倒跳过行动、EXPLOSION 自爆平局、回合末灼伤、SPIKES 提示、AI 合法出招与同种子可复现、自动对战经验平分与升级（各 463 → Lv12 / Lv11）；界面切换 / 四只状态栏 / 默认队伍 / 物种与招式设置 / 招式预览 / 指定目标执行 / 无效招式 / AI 回合 / 自动打完 / 结束锁定 / 种子重置 / 1v1 与 2v2 往返切换。
- 系统层（五十）：数据（`berries.json` 五维口味值与 `stage_duration`）、时钟设置 / 走时 / 格式化、PC 14×30 存入 / 取出 / 移动 / 放生 / 改名与容量、树果四阶段生长 / 浇水上限 / 产量区间 / 采摘 / 重新种植、孵蛋步数（`egg_cycles×255`）/ 火焰之躯 -2 / 孵化 / 培育屋存放与产蛋、方块制作（10 位四舍五入、同种树果 BLACK、feel）/ 投喂 sheen / 选美五类评级与缎带、闪光值公式与必定闪光、四条游戏内交换 / 通信进化 / 联机交换 / 记录混合、Safari 入场条件 / 500 步 / 30 球 / 投饵投石逃跑率 / 战斗扣球与结算、渡轮目的地（多船票组合与通关门控）/ S.S. Tidal 205 步航行到港 / 密语兑换、开拓区记录与 BP / 对战帐篷 / 解密小屋奖励、存档写入 / 读取 / 删除 / 列表、主世界集成（实时时钟、PC 打开、果树脚本种植 / 浇水 / 采摘、Safari 模式与遇敌、密语、渡轮、交换、闪光、方块、选美、开拓区、解密小屋、存档读档、砍树 / 碎岩 / 推石场地效果、缆车传送）、以及训练家使用恢复药水与职业 AI 策略、Safari 战斗模式。
- 全部 310 项道具（`data/items.json`）：覆盖 `names.json` 全部 310 键、字段完整（70 项携带效果 / 58 项 TM·HM / 43 种树果 / 61 件重要物品）、分类与口袋 / 价格 / 中文名、TM01–TM50 与 HM01–HM08 招式映射（FOCUS_PUNCH / DRAGON_CLAW / OVERHEAT / CUT / DIVE）、效果与分类中文映射、47 项战斗可用道具；`use_battle_item`：伤药 / 解毒药 / 醒神药 / 灼伤药 / 解冻药 / 解麻药 / 全复药（回复全部并解异常与混乱）/ 万灵药失败 / 元气药块（半血复活）/ 元气药片（满血）/ PP 单项回复剂与全回复剂（ETHER / MAX_ETHER / ELIXIR / MAX_ELIXIR）/ X 攻击与 X 速度 +1 / +6 失败 / 防御护符 5 回合 / 要害强化聚气 / 精灵球与倒下目标与满血失败；`apply_ev_item`（+10 / 单项 100 / 合计 510 / -10 与 0 下限）、`apply_pp_up`（20→24→28、PP_MAX 5→8、3 次上限）、`apply_rare_candy`（Lv5→6 重算能力 / Lv100 失败）、`evolution_stone_target`（雷之石皮卡丘→雷丘）、`tm_teach_info`（TM01 木守宫可学 / 鲤鱼王不可学）、`repel_steps`（100 / 200 / 250）、`apply_sacred_ash`（全队倒下 2 只满血复活并清异常）；1v1 与 2v2 中力量护腕速度减半（85→42，麻痹后 10）、苹野果 PP 归零回复 10、祝福之果 HP ≤ 1/4 聚气且暴击等级 +2（SLASH 1 + 2 = 3 级 → 1/3）、树果汁 HP ≤ 1/2 回复 20、幸运蛋经验 457 → 685（2v2 平分后 ×1.5）、`ITEM:POTION` / `ITEM:X_ATTACK` 背包行动（先制 6、回复 20、扣减库存、耗尽提示）与 `item:` 行动解析 / 库存查询；道具图鉴界面：310 项列表、按钮与视图切换、`select_item_by_key`（剩饭 / TM01 / HP 增强剂 详情）、搜索过滤与分类筛选（树果 43 项）与恢复。
- 携带道具（BattleItems）：专爱头巾物理攻击 ×1.5（18 → 26）、木炭 / 海之熏香属性增伤（54 → 56 / 105）、电气球 / 心之水滴 / 粗骨头 / 金属粉 / 深海之牙 / 鳞的物种限定、光粉与悠闲熏香命中 ×0.9、焦点镜 / 大葱 / 吉利拳暴击等级；1v1 与 2v2 中剩饭 1/16（50 → 57）、文柚果固定 +30（60 → 59）、橙橙果 +10 / 口味果 1/8 与性格混乱、奇迹果 / 樱子果等治愈树果、专爱头巾锁招、贝壳之铃 1/8 回复（50 → 56）、白色药草恢复降能力、先制之爪 20% 抢速（种子 2）、气势头带 10% 留 1 HP（种子 18 / 3）、王者之证 10% 畏缩（种子 4）、能力激发树果（枝荔果攻击 +1）、星桃果随机 +2；战斗计算器、1v1 与 2v2 界面道具下拉各 310 项、`set_battle_items` / `sim_set_item` / `sim2_set_item` 同步与无效输入、面板道具 / 命中 / 暴击备注与状态栏道具显示；模拟器文案与提示更新为 310 项 / 70 项携带效果。
- 培育 / 个体值计算器：25 种性格与修正文案、TREECKO 100 / 50 级与 252 努力值样本能力值、努力值合计、兼容性 8 种情形（同种 / 异种 × 训练家、百变怪、双百变怪、未发现蛋组、无共同蛋组、性别冲突）、蛋物种反推与熏香 / 电气球 / 尼多兰 / 甜甜萤分支、原版 IV 继承 bug 分布（HP < 防御 < 特防）、不变之石 50% 遗传统计、固定种子模拟结果（IV / 性格 / Lv5 能力值 / 孵化步数）、100 枚批量统计；界面能力值 / 性格修正 / 努力超限 / 亲代切换 / 不相容提示 / 模拟结果 / `calc:` 元链接 / 视图切换。

`tests/test_vm.gd` 覆盖：
- 多选 / 标准字符串数据、变量运算与 16 位回绕、表达式（`MAX_COINS` 等常量、位移 / 位运算 / 函数）、符号常量往返；
- 六种比较分支、无符号比较、变量对变量、`compare + goto_if/call_if`、`switch/case`、标志与训练家击败标志；
- 嵌套 `call/return`、空栈 `return`、缺失标签、递归深度上限、死循环步数上限、数据伪指令与未知指令占位；
- 真实脚本分支：未白镇双胞胎 4 条分支、化石研究员（`bufferitemname` + 占位符）、Energy Guru 商店货单、绿岭市幽灵石 YES/NO 两条路线、已领取分支；自定义文本占位符 / 复数 / 控制码剥离；
- 交互选择：`msgbox YESNO` 暂停与恢复、非法选项、`yesnobox`、`MULTI_BIKE` / `MULTI_YESNOINFO`、`multichoicegrid`；
- 道具 / PC 道具 / 金钱 / 游戏币 / 队伍 / 蛋 / 商店 / 训练家对战（单打、无开场、重赛、双打、CONTINUE_SCRIPT 后续事件脚本）/ 野生战斗 / special 钩子与内置 special；
- 移动脚本坐标模拟、物件显隐、地图物件上下文、传送 / 天气 / 地图块修改；
- 真实剧情脚本（未白镇 / 橙华市 OnTransition、树果粉兑换 `switch/case`、告示牌、华丽大赛奖品树果玩偶、金字塔寻宝 `STD_FIND_ITEM`、对战塔学徒多级菜单、训练家山丘屋顶奖励）；
- 指令钩子：`setwarp` / `warpdoor` / 盲文 / 装饰品与旋转机关 / `checkpartymove` / 名称缓冲；208 种设施、帐篷、训练家山丘、学徒宏的状态与返回值；外部 `set_command_handler` 优先与恢复；
- GBA 字符集：`encode_gba_text` / `decode_gba_text` 样例（`Hello!`、`\n` `\p` `{PLAYER}`、`{PAUSE 15}`、`{COLOR RED}{COLOR_HIGHLIGHT_SHADOW RED BLUE WHITE}{FONT_NORMAL}{CLEAR_TO 10}`、重音字符与 `… “ ” ¥`、`{POKEBLOCK}`、箭头）、`append_eos`、未知控制码 / 占位符 / 字节、四类编码错误；`tokenize_gba_text` 的字符 / 控制码 / 占位符 / 转义 / 多字节符号切分与偏移；7955 条文本全部编码成功且与 `texts.json.gba` 逐条一致、解码往返一致（耗时约 2.2 秒）；对话日志附带可解码的 `gba` 字段；
- 全量冒烟：7,654 段脚本在 120 步上限下 6,639 段正常结束、947 段停在选择、68 段因外部菜单或场景循环触发 `step_limit`（无其它异常），共执行约 6.4 万条指令，剩余占位指令 0 种；
- 界面运行面板：脚本详情「▶ 运行」→ 等待选择并显示 YES/NO 按钮 → 点击 YES 显示获得道具与状态摘要 → GBA 字节预览面板（首条消息、对话文本、十六进制转储行、token 明细与 EOS、字节数 / 重编码校验、新消息自动切换、`◀` 翻页、日志链接跳转、返回脚本后隐藏）→ 返回 / 重跑 / 选 NO 分支 / 非脚本标签隐藏按钮 / 训练家战斗日志展示；
- 调试器（VM 与界面）：标签入口 / 指令级断点暂停与恢复（同一入口不重复暂停）、`clear_breakpoints`、`step_one` 逐步推进、`step_over` 跨过 `call` 子脚本、`snapshot` / `restore`、`record_history` 自动快照与 `rewind` 连续回退、历史为空返回 false；界面断点标记 `○` ↔ `●`、运行暂停显示位置 / 下一指令 / 调用栈、单步 / 步过 / 继续 / 回退按钮状态、调试跳转合法与非法标签、等待选择时禁用单步 / 继续。

- 完整二周目流程 / 全收集（五十二）：`system_gain_mon / _apply_obtained_mon`（未满入队 / 满 6 进 PC / 字段与身份 / 招式去前缀 / 图鉴 seen+owned / 同种不重复 `caught_total` / `already_added` / `_pdx_seed_party_if_needed` / `unknown_species`）；`system_wild_catch`（大师球必定捕获、`BattleCalc.capture` 概率成功 / 失败骰点分支不改状态、图鉴与计数、`method`）；`battle.gd` 捕获回传（队伍 5 只 `caught_in_party=true` 追加 / 满 6 只 `caught_in_party=false` 仅回传 `caught_mon`）；`overworld._ready` 消费 `battle_result.caught_mon` 入 PC / 图鉴 / 计数并清 meta；二周目 special（GameClear 回复 / 冠军缎带去重与蛋跳过 / 双 flags / `game_clear_count` 去重 / 第二次不累计；SetChampionSaveWarp、AccessHallOfFamePC、EnableNationalPokedex=0x302 与全国模式、钩子注册含 `Special_AreLeadMonEVsMaxedOut` 别名）；努力缎带（EV 510/509 边界、授予 / 重复不叠加 / 空队）；选美（`CONTEST_ARTIST_MIN_SCORE=80`、95 分获 ARTIST、65 分夺冠不获、slot / last_contest.slot、重复不叠加、`GiveMonArtistRibbon` 正常 / 重复 / 越界 / 无记录）；对战塔第 56 胜 Lv.50→WINNING / 第 57 胜 Open→VICTORY / 非蛋跳过 / 已持有不重复 / 失败重置 / 非塔设施不授 / Lv.50 别名；宝宝形态（MARILL/AZUMARILL/SEA_INCENSE、WOBBUFFET/LAX_INCENSE、JIGGLYPUFF、WIGGLYTUFF、PIKACHU、RAICHU 及 CLEFFA/TOGEPI/TYROGUE/SMOOCHUM/ELEKID/MAGBY 反查）与主世界培育屋存 2 只 / 产蛋 / 领蛋 / `hatch_egg`；隐藏道具（高度 / 朝向不符不拾取、`interact` 拾取文本 / 标志 / 入包、重拾阻止、合成朝向事件、水下 `surfing=true` 时优先于冲浪判定）；e 卡神秘事件屋 1F（无访客基础布局与 (3,2) 碰撞 1、访客 `STAIRS_UNBLOCKED` 变体与 (3,2)/(2,2)/(4,2) 打开、老人 (3,2) 朝南 FACE_DOWN、返回 STATE=1 老人 (2,2) 朝东 FACE_RIGHT、清访客恢复基础布局与老人 (6,4)、切图布局重置）；移动脚本（OldManMoveAsideLeft → (2,2) 朝东、`copyobjectxytoperm` perm_x/y、`turnobject` 玩家朝向、`PlayerEnterBasementNorth` (3,3)→(3,1)）。
- e 卡 / 联机 / 初始宝可梦 / 完整流程（五十一）：e 卡 64 张数据（字段 / 卡号 19-A001..19-A064 / 6 只 + party_first(3)+party_second(3) 分组 / 33 种职业 / 4 档难度）、查找（数字 / card_id 大小写不敏感 / 训练家名子串 / 未知）、扫描（unknown_card、上限 8 淘汰最旧、访客 / 已扫描列表、清空）、组队（order=second 前 3 只 / order=first 后 3 只、等级钳制 1..100、IV 255、携带物 CHOICE_BAND）；主世界钩子（ValidateEReaderTrainer 0/1、BufferEReaderTrainerName → STR_VAR_1、CopyEReaderTrainerGreeting → runtime_text、SetEReaderTrainerGfxId → VAR_OBJ_GFX_ID_0、frontier_checkvisittrainer、trainerhill_getusingereader、SavePlayerParty / LoadPlayerParty / ChooseHalfPartyForBattle / ReducePlayerPartyToSelectedMons、_clear_temp_event_data 只清 TEMP）；e 卡直接开战（trainer_record / ecard / class=BLACK_BELT / 3 只 Lv.最高等级 / IV 31 / encounter）、战斗场景（ecard_battle、_trainer_party、首发与 order 一致、显示名、按职业匹配立绘、不可逃跑）、第一战（first_battle、不可逃跑、结算 first_battle + outcome_code）；初始宝可梦选择层（打开 / 循环光标 / 取消不发放 / 再次打开 / 确认 → Lv.5 TORCHIC + is_starter + VAR_STARTER_MON=1、_needs_starter_select 条件）；新游戏重置（InsideOfTruck / 队伍空 / starter_choice -1 / 金钱 3000）与 MAP_DYNAMIC 动态传送 LittlerootTown (3,10)；联机单打 / 双打（ok / winner / 回合 / 日志、records 与训练家卡同步、link_battles 累加、空队 empty_party、双打不足 need_two_mons、system_link_record_result）；Cable Club（TryBattleLinkup 单打 / 双打成功、混战 5、空队 / 不足 2 只 5、TryTradeLinkup、HasEnoughMonsForDoubleBattle 0/1/2、CloseLink）；get_choice_options 激活状态门控。

- 存档 / 启动 / 通关（五十六）：v2 校验和（键排序确定性 / 篡改 `bad_checksum`）、`write_save` counter 递增与 `.bak` 生成、主档损坏回退 `.bak`、`delete_save` 清理三文件、v1 旧档兼容；主世界 `SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame` 分区存读档全字段（姓名 / 性别 / 完整 ID / 图鉴 / 开拓区 / 队伍 / 背包 / 金钱 / 变量 / 旗标 / PC / 冠军存档点 / RNG state）与同进程重启；F5 存档确认框（NO 取消 / YES 写入并显示提示 / 对话中禁止 / 120 帧后消失）；标题后主菜单（有存档 CONTINUE+NEW GAME / 无存档仅 NEW GAME / 移动循环 / CONTINUE 写 `overworld_load_save` 且主世界消费读档 / 直接实例化仍走旧开场）；Hall of Fame 自动存档内容及重启后 `FLAG_SYS_GAME_CLEAR / FLAG_SYS_RIBBON_GET / CHAMPION_RIBBON / champion_savewarp` 保留；`test_save_restart.gd` 独立两进程写 / 读（落点坐标朝向、完整 ID 与卡面 IDNo、MAY/FEMALE、变量旗标、金钱背包队伍、图鉴计数、PC、冠军存档点）。
- 加密 / 卡带 .sav 互通（五十七）：`tests/test_save_sav.gd` 覆盖 128 KiB 布局与 14 扇区页脚（id/signature/counter）、逻辑尺寸校验和（末扇区 3848/2000）、空槽全 0、`encryptionKey` 非零/落盘/轮换（密文差分=oldKey^newKey、明文不变）、money/coins/背包/gameStats/berryPowder/宝可梦 secure 子结构排列+XOR+校验和、殿堂扇区 28/29 与 2 队往返、导入全字段与 `normalize_state`、双槽备份与主槽单扇区损坏回退、`corrupt/empty/bad_size`、运行链路二次存档轮转+伴随 `.sav`、`start_map` 轮换、删 JSON 后主菜单 CONTINUE 读 `.sav`、`system_export_sav / system_import_sav / has_valid_save / list_saves`。
- 实机验证与字段补齐（五十八）：`tests/test_save_sav.gd`（86 PASS）覆盖 options 位域与 `@0x13 button_mode`、两处 localTimeOffset、`gcnLinkFlags`、BP/卡片 BP/对战数、7 设施连胜落盘偏移、savedMusic/weather/weatherCycleStage/flashLevel/mapLayoutId、registeredItem、pcItems 50 槽（quantity 明文）、pokeblocks 2 项（BLUE/GOLD color/spicy/dry/sweet/bitter/sour/feel）、berryTrees 2 站（ORAN id7 阶段3/77分/浇水 1-2 位，PECHA id3 阶段5/产量3/四浇）、secretBase[0] 装饰/位置、装饰库存 8 类（PLANT/MAT/DOLL 各自紧凑槽）、DayCare 2 槽 + Mail + steps + offspring 蛋标记（`0xA5000001|PICHU<<8`）、LinkBattleRecords/GiftRibbons/Roamer/TrainerNameRecord/TrainerHillTimes/TrainerHill、gameStats 扩展与 link_draws 反推、解码摘要与往返、VM `pc_items/decorations` 回填、对象事件 `@0xA30` / 模板 `@0xC70` 原字节落盘与解码一致、`sf=0x00`、`_save_build_payload` 同图保留 vs 换图丢弃并强置 `continue_game_warp=true`；并由 `tools/mgba_harness.c` 在 mGBA + 真实 pokeemerald BPEE ROM 上实机验证导出/导入/重导出读档（截图 311–314）。
- 空昵称与背包空槽残留密文（六十·补）：`tests/test_save_sav.gd`（119 PASS）覆盖空昵称规范/全 0 非规范字节往返、`reconcile_bag_slots` 未变化保留 0x24A4/0x1234/0xABCD/0x5555、变化时新物品占首空槽/移除槽位归零/未触碰空槽残留保留，以及 overworld 运行期改背包后 `_save_build_payload` 对账透传；真实存档 payload 仍 0 差异。
- SaveBlock1 剩余区段（六十）：`tests/test_save_sav.gd`（119 PASS）新增覆盖 `mapView[256]`/rematch 表、`bag_slots` 五口袋全槽位（含空槽残留密文 `0xA117`↔明文 `0x24A4`）、`game_stats_all[64]`（idx0=2/idx1=987/idx50 XOR 落盘）、`tvShows[5]`（kind=0x1A/active=0/34B data）、`pokeNews[2]`/`outbreak`、`gabbyAndTy` 两个 bitfield 字节/`easyChat*`/`mail[1]`、trendy sayings/OldMan/DewfordTrend[1]/ContestWinner[0]、`externalEventData`/`externalEventFlags`（padding 0xA8）/`EnigmaBerry`/`mysteryGift`（news/card/metadata/questionnaire/news_metadata/trainer_ids）、`unused_3598`/`ramScript`/`recordMixingGift`/`lilycoveLady`/`registeredTexts`/`unused_3D5A`/`waldaPhrase`、`trainerHillTimes[3]`/`trainerHill.unused+flags`、空昵称保留、全部解码断言与导入→重导出 SaveBlock1 `0x3D88` 逐字节一致，以及 overworld `_sav_sb1_extras` 记录与 `_save_build_payload` 透传；真实 `/tmp/real_rom.sav` 导入→重导出 14 扇区 payload 0 差异，mGBA + 真实 BPEE ROM 实机读档玩家/NPC 正常。
- 对象事件逐字段与扇区 30/31（五十九）：`tests/test_save_sav.gd`（97 PASS）覆盖 ObjectEvent 16 槽逐字段（标志位 u32=0x50418081 / sprite=0 / graphics=0 / movement=11 / local_id=255 / map=9 / 坐标与朝向范围位域 0x1234 / field_effect=33 / warp_arrow=34 / movement_action=35 / trainer_range=36 / metatile 37/38 / prev_move=39 / seq=40 / copyable=41 / padding=7）、ObjectEventTemplate 64 槽逐字段（Littleroot `script=0x0820564C` / `0x00100007` / 负坐标 / `flag_id=0x0666` / padding3）、扇区 30 哨兵 `0xB39D` + header（num_trainers/unused1/num_floors/padding=0x5A/checksum 与 `_byte_sum(floors,4*952)` 一致）+ 2 层（floor padding=0x1234、ARIEL/class/speech 四组、PIKACHU@LIGHT_BALL 招式/等级/pp/EV/IV 位域/特性/personality/SPARKY/亲密度、256B metatile/16×u16 collision/coords/directions/ranges）+ 扇区 31 哨兵 + 双方队伍 100B 字段（status/level/mail/hp..sp_defense）、4 玩家名/性别/ID/语言、rngSeed=0xDEADBEEF、battleFlags=0x14、0xAB 位域、AI_SCRIPTS=0xCAFEBABE、WALLY/学徒、easyChatSpeech 6 项、4×664B battleRecord、前 3964B checksum；导入解码断言与导入→重导出扇区 30/31 逐字节一致；`_apply_save_document / _save_build_payload` 透传与换图丢弃并强置 `continue_game_warp=true`；真实 BPEE 存档 objectEvents/templates 两区导出字节一致，mGBA 加载重导出档显示玩家与 NPC（截图 313/314）。

## 尚未包含（下一步可做）

- **脚本 VM 的进一步对齐**：现有 `script_vm.gd` 是宏调用级解释器，尚未把宏展开并汇编成与原 ROM 逐字节一致的 `SCR_OP_*` 字节码；`special` 的 C 实现（场地效果、菜单、对战、小游戏）、脚本 VM 内尚未接入完整对战流程（道具、徽章、特性触发概率、训练家 / 野生遭遇战；当前另提供单次伤害 / 命中 / 捕捉 / 经验计算器与独立回合制 1v1 单打与 2v2 双打对战模拟器，道具数据库收录全部 310 项、70 项携带效果生效，未计入徽章（第三世代徽章本身不影响对战数值）与部分冷门招式效果）、脚本本地数据寄存器 / 指针操作、对象碰撞与画面动画仍缺失；208 种设施 / 机关类指令已有钩子与内存态模拟，但不还原真实的排队、对阵生成、地图机关与画面动画。
- **中文翻译**：文本已具备 GBA 字符集编解码（`charmap.json`、`encode_gba_text` / `decode_gba_text`）并导出每条文本的 GBA 字节，但界面、对话日志与文本表仍显示英文原文，未提供中文译文；部分运行时生成的文本（如 `gStringVar4` 缓冲区）不在文本表内。
- **ROM 校验**：直接读取 BPEE ROM 并校验 CRC/偏移的流程未做；当前以 pokeemerald（BPEE 反编译）为唯一数据源。
