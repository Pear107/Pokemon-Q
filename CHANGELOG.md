## 2026-12-20（补17）：继续排查修复挂钟指示图标层次 / 查看模式刷新 / 脚本 warp 落地自动离梯口 / VM 快照

在补16基础上继续对照原版 `wallclock.c`、`overworld.c`、`field_specials.c` 主动排查遗漏缺陷：

- **挂钟 AM/PM 指示图标漂浮在表盘上（视觉缺陷）**：原版 `sOam_PeriodIndicator` 优先级 3 高于 BG3 表盘（priority 2），但 BG3 tilemap（`clock_start/view.bin`）只在表盘下方留出一块 22×10 的胶囊透明窗（屏幕坐标 x=109..130、y=105..114，逐行透明区间 `y105:[111,128]` … `y114:[111,128]`）。此前实现把 AM/PM 图标直接画在整张表盘上，未激活的另一个指示图标会以半透明字样漂浮在表盘右侧。`overworld.gd` 新增 `WALL_CLOCK_WINDOW_TOP` / `WALL_CLOCK_WINDOW_ROWS` 与 `_draw_wall_clock_indicator()`，按胶囊窗逐行裁剪绘制指示图标：图标仅在滑入窗内时可见，表盘上不再出现漂浮字样（新增 `/tmp/probe_clock_pm.gd` 截图复核，预览图 `/workspace/preview_wall_clock_ui.png` 已更新）。
- **挂钟界面交互与原版对齐**：
  - 设置模式 `A` 确认增加整分钟对齐门控（原版 `Task_SetClock_HandleInput` 仅当 `tMinuteHandAngle % 6 == 0` 时才处理 `JOY_NEW(A_BUTTON)`）；`press_action()` 挂钟打开时改为走 `_wall_clock_handle_key(KEY_Z)`，不再绕过门控直接确认。
  - 左右键同时按住时改为 RIGHT 优先（原版先判 `DPAD_LEFT` 再判 `DPAD_RIGHT`，后赋值的 RIGHT 生效）。
  - 声明时段变更后同一帧 `SpriteCB_PMIndicator/AMIndicator` 即按新时段目标移动（`RunTasks()` 后同帧 `AnimateSprites()`），`_wall_clock_tick()` 中时段指示更新移到分支外每帧执行。
  - 查看模式每帧调用 `InitClockWithRtc`（抽出 `_wall_clock_refresh_from_rtc()`），打开查看界面时及停留期间指针/时段随系统 RTC 实时刷新。
  - `start_map()` / `_begin_script()` 清理挂钟打开状态、确认状态与 `special_wait`，避免中途换图或重入脚本残留旧挂钟 UI。
- **脚本 `warp` / `warpsilent` 落在楼梯口或门格后不再自动离开（真实缺陷）**：原版 `ScrCmd_warp` 与走门/楼梯同样执行 `FieldCB_DefaultWarpExit → SetUpWarpExitTask`，落地格为 `MB_ANIMATED_DOOR` / `MB_NON_ANIMATED_DOOR` / `MB_WATER_DOOR` / `MB_DEEP_SOUTH_WARP` / `MB_PETALBURG_GYM_DOOR` 时按 `GetAdjustedInitialDirection` 朝南并自动走离入口一格。此前 `_apply_vm_warp()` 仅 `start_map()`，玩家停在梯口格上（如未设时钟直接下楼被妈妈 `GoUpstairsToSetClock` 推回 2F 后仍停在 `(7,1)/(1,1)`）。抽出 `_setup_warp_exit_landing()` 并让 `_apply_warp()` 与 `_apply_vm_warp()` 共用；修复后脚本 warp 回 2F 自动走到男 `(7,2)` / 女 `(1,2)`，继续设时钟 → TV 报告全链路正常。
- **VM 快照补 `special_wait`**：`ScriptVM.snapshot()/restore()` 之前遗漏 `special_wait`，读档/回退后等待中的 special 会丢失挂起态，现已纳入快照。
- **测试**：`tests/test_export.gd` 增补挂钟整分钟门控 / 查看模式 RTC 刷新 / 换图清理 / `special_wait` 快照断言与 `_test_script_warp_landing()`（男/女 2F 脚本 warp 后 `_pdir==DIR_S`、`_auto_step_dir==DIR_S` 并自动走到 `(7,2)/(1,2)`），`test_export.gd` 2141 PASS / 0 FAIL；新增边界探针 `/tmp/probe_backdown.gd`（女/男：新游戏 → 上楼 → 不设时钟直接下楼被推回 2F → 自动离梯口 → 设 10:30 → 下楼触发 TV 报告，ALL PASS）；`probe_full` / `probe_continue_ng` / `probe_descent` 及 `test_vm` 465 / `test_save` 49 / `test_save_sav` 119 / `test_save_restart` 2+7 / `test_extras` 47 / `test_gyms` 64 / `full_playthrough2` 38 SNAPS 0 FAIL 全部通过。

## 2026-12-20（补16）：修复进屋挂钟事件 / 房间莫名对话与瞬移电视格 / 二周目继续游戏错乱

用户实机反馈：进屋没触发挂钟时间事件；男女主角事件疑似混用；房间移动时莫名其妙弹出对话；出来时和二周目事件混乱、莫名跑到电视机上。逐项对照原版并补全自动化回归：

- **进屋挂钟时间事件（`StartWallClock` / `ViewWallClock`）**：`ScriptVM` 新增 `special_wait`，special 置位后 VM 进入 `waiting_special` 挂起等待外部 UI；`overworld` 在对话/过场播完后打开挂钟界面，确认后清空 `special_wait` 恢复脚本继续执行（设置 `INTRO_STATE=6`、`FLAG_SET_WALL_CLOCK` 并触发妈妈上楼对话）。
  - 按原版 `wallclock.c` 复刻界面与操作：`clock_setup_male/female`、`clock_view_male/female` 背景、`hand_minute/hour` 指针、`clock_am/pm` 16×16 指示图标（新增 `assets/gba/overworld/wallclock/` 素材）；设置模式初始 10:00、左右键调时且速度递增（1/2/3/6°）、仅当分针角为 6° 倍数时允许 A 确认；弹出 `Is this the correct time?` YES/NO，NO 返回设置、YES 调 `system_clock_set` 写回系统时钟；查看模式按 RTC 摆指针与时段；AM/PM 指示图标按原版 `SpriteCB_PMIndicator/AMIndicator` 绕表盘中心半径 30 平滑移动（AM 45/90，PM 90/135）；窗口按原版 tile 像素尺寸修正（消息框 `208×32@16,128`、`CONFIRM/CANCEL` `64×32@184,120`、YES/NO 框 `56×48@184,64`）。
- **房间移动莫名对话 / 莫名瞬移到电视格**：根因是楼梯落地后的自动步未完成时，1F `MAP_SCRIPT_ON_FRAME_TABLE` 事件被提前判定触发，脚本从错误起点瞬移玩家并残留自动步。`_check_on_frame_scripts()` 增加自动步/进度/跳跃守卫，`_sync_vm_state()` 在脚本移动玩家时清理残留步进与跳跃状态；修复后男女 2F 下楼、1F 报告事件（新游戏 `PetalburgGymReport` 与二周目 `GetSSTicketAndSeeLatiTV`）终点均正确为男 `(4,5)` 朝东 / 女 `(6,5)` 朝西，不再落到电视格 `(4,4)/(6,4)`。
- **二周目继续游戏错乱（`GameClear` continue warp）**：`GameClear` 按性别设置继续点（男 `LittlerootTown_BrendansHouse_2F`、女 `LittlerootTown_MaysHouse_2F`，均 `(4,2)` 朝南）；存档 `SaveBlock1` 写入 `continue_game_warp` 与 `last_heal_location`，`SaveBlock2.special_save_warp_flags.continue_game_warp` 同步；读档 `_apply_continue_warp_if_needed()` 应用落点并消费清空坐标，之后再次存档不残留继续点。主菜单 CONTINUE → 2F `(4,2)` → 真实下楼触发 1F Lati 事件 → 爸爸送礼并退场、妈妈让位、选项决定 `VAR_ROAMER_POKEMON` → `HOUSES_STATE=4` → 出门箭头 warp `LittlerootTown` 置 5 → 再进屋不重复触发。男女分支核对：`VAR_0x8008` 与性别一致、台词/走位/终点朝向各自正确，未串用。
- **`removeobject` 未写隐藏 flag**：`script_vm._load_map_context()` 对象记录保存对象模板 `flag`；`removeobject` 复刻原版 `RemoveObjectEventByLocalIdAndMap` 同时置该 flag（`showobjectat/hideobjectat` 仅切换可见性不写 flag），修复爸爸退场后离图再进 1F 又重新出现的问题。
- **自动化回归**：`test_vm` 增补 `special_wait/waiting_special` 挂起恢复、`setrespawn` 默认/钩子、`removeobject` 写隐藏 flag 与 `hideobjectat` 区分（465 PASS）；`test_save` 增补通关存档 `continue_game_warp`/`last_heal_location`、读档落 2F `(4,2)` 及消费后再存档不残留、女性通关继续点（49 PASS）；`test_export` 增补 `StartWallClock/ViewWallClock` 集成、确认写回、时段指示角度动画与查看模式（2127 PASS）。新探针 `probe_full`（男女新游戏全流程，含挂钟 10:30 写回、1F TV 报告、出门箭头 warp、对手家 1F/2F）与 `probe_continue_ng`（男女二周目全链路）均 ALL PASS。

## 2026-12-20（补15）：重做主菜单 + 按原版复刻博士精灵球释放莲叶童子动画（60fps 逐帧对齐）

用户实机反馈：PRESS START 后的主菜单非常简陋；博士放出莲叶童子的精灵球动画像用错了素材、观感很怪（末尾“人物shuo”按对白一并排查）。本轮逐步与 mGBA 真机 60fps 同步抓帧对比修正：

- **主菜单（`main_menu.c` 复刻）**：替换旧简陋菜单为原版画面——背景真机色 `#8C94FF`（`main_menu_bg.pal[0]`），窗口用 `window/1.png` 九宫格窗框（`bs_menu_frame.png`），未选中窗按 `BLDY=7` 压暗、选中窗不压暗；标题字 `(99,99,99)`/阴影 `(214,214,206)`；有存档显示 `CONTINUE` 及两行摘要（`PLAYER`/`TIME`、`POKéDEX`/`BADGES`，信息字按存档性别男蓝 `#2184FF`/女粉 `#FF18AD` 着色），无存档仅 `NEW GAME`；`CONTINUE`/`NEW GAME` 交互与读档逻辑不变。与真机无存档菜单帧逐像素对比 mean≈0.062、>20 色差像素 0。
- **精灵球释放莲叶童子（`pokeball.c::CreatePokeballSpriteToReleaseMon` 全链路替换旧实现）**：
  - 删除误用的 `battle_transitions/pokeball.png` 与自造抛物线/旋转压扁 tween，改用原版素材：`bs_pokeball.png`（`balls/poke.png` 16×48 闭合/张开/空白三帧）、`bs_ball_particles.png`（`particles.png` + `circle_impact.png` 调色板三帧 8×8）、`bs_lotad.png`/`bs_lotad_2.png`（`lotad/anim_front.png` 两帧本体）。
  - 时间轴逐帧对齐（显示帧 `t`，真机同步状态见 `IDX=t+160`）：`t=0` 仍为释放前闭合球；`t=1..5` 球张开帧、`t=6..11` 空白帧；开球粒子自 `t=2` 每帧生成 1 个共 16 个，角度 `(i%8)*32`、半径 `r=max(0,(age-1)*2)`、`gSineTable` 8.8 整数 `Sin/Cos`、帧序 `0,1,2,0(hflip),2,1`；莲叶童子 `t=1` 起 `BATTLER_AFFINE_EMERGE`（0x28→1.0 ×12 帧）弹出并沿 `trig=(t-2)*4` 弧线飞 32 帧到 `(100,75)`；`t>=34` 落地接 `ANIM_V_SQUISH_AND_BOUNCE`（`k=t-35=0..48`，`a=256-Sin(8k,32)`、`d=256+Sin(8k,32)`、`data3` 弧线、`y2` 修正、两帧动画 `t=57..111` 切第二帧）。
  - **关键修正**：① 粒子/球/莲叶童子按原版 `BuildOamBuffer→SortSprites` 排序——三者 OAM priority 与 subpriority 均为 0，退化为按 OAM Y 越大越靠前、同 Y 保持低槽位在前，故粒子按 Y 升序、同 Y `i` 降序绘制（彻底消除重叠处 2~9px 橙白互换残差，并保证粒子压在球与莲叶童子之上）；② 白闪改为 BG 调色板 5bit `BlendPalette` 逐色预混（只洗黑底/天空/平台/对话框/文字/箭头，OBJ 不洗白）；③ 莲叶童子粉白复色系数实证为 `clamp(39-t,0,15)`（5bit 混合系数 15 已把 31 映到目标通道，旧 0..16 多一档）；④ 落地压扁弹跳与飞行均按 GBA 仿射矩阵“屏幕→纹理”逆映射逐像素预渲染（避免 Godot `draw_texture_rect` NEAREST 与真机采样错位）。
- **对白句末箭头**：按原版 `text.c::DrawDownArrow` 修正——首现时机 `_pokeball_frame>=99`（`{PAUSE 96}` 结束后，`t=67` 首现，旧实现在 `t=65` 早 2 帧）；步长 `DLG_ARROW_DELAY=9`（原版 counter=8→9 帧一档，旧 8）；x 坐标 `TEXT_X+行宽+1`（红芯 bbox 对齐真机 `x=187..191`，旧左偏 1px）；`{0,1,2,1}` 四档弹跳周期 36 帧不变。对白文字颜色 `(99,99,99)`/阴影 `(214,214,206)`、红 `(231,8,8)` 与 9-slice 边框 5bit 展开同步核准。
- **验证**：原版 60fps 同步抓帧序列 vs 我方 xvfb 抓帧，`t=0..107` 每帧 >20 色差像素数全为 0（含粒子重叠区、白闪、落地待机、箭头四档弹跳；`t=108` 仅因我方自动翻页早于原版等键）；`tests/test_export.gd` 更新素材数 24→27 并回归 **2105 PASS / 0 FAIL**；`test_vm` 459、`test_extras` 47、`test_save` 45、`test_save_sav` 119、`test_gyms` 64、`test_save_restart` WRITE 2 / READ 7、`full_playthrough2.gd` 38 SNAPS / 0 FAIL 全部通过。

## 2026-12-20（补14）：修复跳跃动画误用 FIELD_MOVE（密传机取精灵球）动作

用户实机反馈：跳跃动画压根不对，用的是密传机取精灵球那一瞬间。定位到玩家跳跃时贴图/帧号选择错误：

- **根因**：`overworld.gd::_player_gfx_id()` 在 `_jump.active` 时返回 `OBJ_EVENT_GFX_{BRENDAN,MAY}_FIELD_MOVE`（32×32 五帧，原版 `field_move.png` 正是野外技能/密传机掏出并举起精灵球的正面动作），且 `_sprite_frame` 对 `_FIELD_MOVE` 用 `prog/4` 依次播放帧 0..3，于是 16 帧跳跃变成正面角色循环“取精灵球/举球”；`frames/width` 还从 16×32 变成 32×32，进一步造成“在空中转了一下”的观感。
- **原版行为**（`event_object_movement.c::InitJump` / `InitJumpRegular` / `DoJumpSpriteMovement` / `sAnimTable_BrendanMayNormal`）：跳跃不换贴图，角色仍用 `*_NORMAL` 行走图（9 帧 16×32），只通过 `SetStepAnimHandleAlternation(GetMoveDirectionAnimNum(dir))` 切到 `Go<dir>` 行走动画（帧序列 `7,2,8,2`，每 pose 8 tick，朝东/西用西帧镜像）；16 帧的普通跳只走前两个 pose：`frame 7` 迈步（前 8 帧）→ `frame 2` 并脚（后 8 帧），落地后 `animPaused=TRUE` 停在并脚朝东帧。`FIELD_MOVE` 贴图仅用于密传机/野外技能演出。
- **修复**：`_player_gfx_id()` 移除跳跃→`FIELD_MOVE` 分支；新增 `_player_move_prog()`——跳跃中把 `_jump.prog` 按 `>>3 *4` 映射到行走动画相位（前 8 帧取 `seq[0]`，后 8 帧取 `seq[1]`；2 格远跳 32 帧则 4 个 pose 循环），`_draw_player` 改用该进度绘制，并以 `_player_anim_moving()`（`_pmoving` 或跳跃激活）保证 ledge 跳（`_pmoving=false`）也按行走帧而非站立帧绘制。`_sprite_frame` 既有 `_FIELD_MOVE` 分支保留给未来密传机演出，但不再被跳跃触发。
- **验证**：`tests/test_export.gd` 更新/新增断言——跳台翻越 `player_gfx` 为 `*_NORMAL`、`_player_anim_moving()` 为真、前 8 帧 `frame 3`（朝南迈步）→后 8 帧 `frame 0`（并脚）；开场跳车 16 帧全程 `*_NORMAL` + 朝东翻转，首帧 `frame 7`、末帧 `frame 2`，无 `FIELD_MOVE` 帧 → **2105 PASS / 0 FAIL**。回归 `test_vm` 459 / `test_extras` 47 / `test_save` 45 / `test_save_sav` 119 / `test_gyms` 64 全 PASS，`full_playthrough2` 0 FAIL。xvfb 60fps 逐帧实拍（16 帧 jump）确认人物始终侧身朝右从卡车右侧车尾露出、迈步→并脚，不再出现正面取精灵球/转身；重新生成男女双线 30fps 开场 GIF（`/workspace/preview_truck_intro_male.gif`、`/workspace/preview_truck_intro_female.gif`，各 480×320、14.86s）。

## 2026-12-20（补13）：全包旧代码审计 + 修复残留 VM 方向动作旧实现

用户要求检查压缩包内是否还有别的旧代码。逐项审计并修复两处残留旧实现：

- **压缩包审计**：`/workspace/hoenn_godot.zip` 内 22 个 `scripts/*.gd`、7 个 `.tscn` 及项目配置与仓库 HEAD 逐字节一致（`diff -rq` 排除 `.git/.godot` 零差异）；无备份 / `.bak` / `.orig` / 临时探针 / 嵌套压缩包 / `__pycache__` / 重复旧目录。唯一非 Git 内容是 `.gitignore` 排除的 `.godot/`（7,846 个 Godot 导入缓存与编辑器 folding 配置，不含任何 `.gd/.tscn` 源码；`filesystem_cache8` 仅引用现有 7 个场景脚本，`uid_cache.bin` 无已删探针/旧脚本记录，保留用于干净解压直接运行）。同功能重复实现排查：`_cell_at` 仅在 `overworld.gd` 一处做 2×2 边界循环（已修）；地图浏览器 `map_canvas.gd::_draw` 的边界索引 `((by+2)%2)*2+((bx+2)%2)` 等价于局部坐标奇偶 `(bx&1)+((by&1)<<1)`，核对本已正确；精灵翻转仅 `overworld.gd::_sprite_frame` 一处，已含单帧 inanimate 分支；相机 `_cam_pan` 仅在 `overworld.gd` 经 `_camera()` 统一；开场过场拦截仅 `StepOffTruck*` 与 `*House_1F_EnterHouseMovingIn` 两个 label，无旧同步路径残留；`_apply_intro_enter_flags` 通过 `_vm.set_var/flag` 同步，不会被 VM 回写覆盖。其余源码中“旧”标记（`main.gd` 视口外透明旧桌面控件供回归测试、`battle.gd` 缺素材时的程序化渐变兜底、`door_animation_enabled=false` 测试开关）均为有意保留的兼容/兜底，不影响正常流程。
- **修复 `script_vm.gd` 残留旧实现：`faceplayer` / `face_player` / `face_away_player` 原为空操作**：原版 `ScrCmd_faceplayer` 让 `gSelectedObjectEvent`（对应 `VAR_LAST_TALKED`）面向玩家所朝的反方向；`MovementAction_FacePlayer_Step0 / FaceAwayPlayer_Step0` 用 `GetDirectionToFace`（先比 x 再比 y）面向/背向玩家。旧 VM 把 `faceplayer` 归入 `lock/release` 直接通过、`_apply_movement` 把 `face_*` 一律跳过，导致 568 条 `faceplayer` 指令与 78 处 `Common_Movement_FacePlayer`（如 PetalburgCity_GymBoy、RustboroCity_Rival 等过场）/ `Common_Movement_FaceAwayPlayer` 中 NPC 不转向。现补齐：`faceplayer` 按 `player_facing` 反方向写 `objects[VAR_LAST_TALKED]["facing"]`；`face_player` / `face_away_player` 按原版 `GetDirectionToFace(x,y,playerX,playerY)`（x 优先，同 x 再比 y）写 NPC 朝向，玩家自身跳过。
- **修复 `overworld.gd::_draw` 高优先级精灵原地动画不一致**：普通优先级与门重绘分支都处理 `MOVEMENT_TYPE_*IN_PLACE` 的 `walk_in_place` 动画（`moving or in_place`、`anim_t % 16`），高优先级（elevation 4/5/7/9/11/13/14）分支只传 `moving` 且不传 `anim_t`，导致桥上/高台 NPC 原地踏步不动；现统一为同一逻辑。
- **验证**：`tests/test_vm.gd` 新增 2 项断言（`face_player` 左侧→西 3 / `face_away_player`→东 4；`faceplayer` 玩家朝东时对象转向西 3）→ **459 PASS / 0 FAIL**；`test_export.gd` **2101 PASS / 0 FAIL**；回归 `test_extras` 47 / `test_save` 45 / `test_save_sav` 119 / `test_gyms` 64 全 PASS，`full_playthrough2` 与 `full_playthrough` 均 **0 FAIL**。

## 2026-12-19（补12）：修复地图边界 2×2 树图块错位（旁边的树只显示一半）

用户复测：未白镇旁边的树不对，只显示了一半。定位到 border 边界 2×2 循环索引奇偶写反：

- **根因（原版 `fieldmap.c::GetBorderBlockAt` + `MAP_OFFSET=7`）**：原版 `GetBorderBlockAt(x,y) = border[((x + 1) & 1) + (((y + 1) & 1) << 1)]`，但传入的 `x,y` 是**含 `MAP_OFFSET` 的备份地图坐标**（`gBackupMapLayout` 把地图放在 `(7,7)`，`gSaveBlock1Ptr->pos` 也带 +7），换算回地图局部坐标后 `((lx + 7 + 1) & 1) = lx & 1`、`(ly + 7 + 1) & 1 = ly & 1`。旧实现直接把 `((wx + 1) & 1) + (((wy + 1) & 1) << 1)` 用在局部坐标上，整体奇偶多 +1，导致边界 2×2 树图块序列相对地图边缘错位 1 格：一棵 32×32 树的左上/右上/左下/右下四块被错配（例如左上配到右上、下方配到右下），地图四周（未白镇左右树林、上下边缘）的树都被切掉一半/拼成半棵树。修复：`_cell_at` 边界索引改为 `(wx & 1) + ((wy & 1) << 1)`（`LittlerootTown` 边界 `(-1,0)=469 / (-1,-1)=477 / (0,-1)=476`，与 `border=[468,469,476,477]` 的左上/右上/左下/右下顺序完全对齐）。
- **验证**：`tests/test_export.gd` 新增边界奇偶断言 → **2101 PASS / 0 FAIL**；xvfb 实拍未白镇四周（西/东/南/北边缘）逐图确认所有树均为完整圆树冠+树干（修复前左侧/边缘树只剩半棵竖条）；回归 `test_extras` 47 / `test_save` 45 / `test_vm` 457 全 PASS、`full_playthrough2` 通过（预览对比 `/workspace/preview_tree_border_fix.png`）。

## 2026-12-19（补11）：修复卡车朝向与“跳跃方向”观感（单帧 inanimate 图形被朝东镜像）

用户复测：卡车朝向和人物跳跃方向还是不对。对照原版 `object_event_graphics_info.h` / `object_event_anims.h` / `sprite.c` 定位到同一根因：

- **单帧静止图形被朝向镜像**：`LittlerootTown` 的 `OBJ_EVENT_GFX_TRUCK`（48×48、`frames=1`、`movement_type=MOVEMENT_TYPE_FACE_RIGHT` → 朝向 `DIR_E`）。原版该图形 `inanimate = TRUE`、动画表为 `sAnimTable_Inanimate`（仅 `ANIM_STAY_STILL` 单帧），`SetObjectEventDirection` / `ObjectEventTurn` 对 `inanimate` 不切动画、不设 `hFlip`；原始 `truck.png` 为**车头朝左**（白色驾驶室在左、蓝色货厢与尾门在右，正对右侧 `(5,8)`/`(14,8)` 的房屋门前）。旧 `_sprite_frame` 把所有图形都按 9 帧行走布局处理：`DIR_E` 时取 `frame=2 + flip=true`，`frames=1` 取模回 0 后 **flip 仍为 true**，把卡车水平镜像成“车头朝右、货厢在左”；于是玩家 (3,10)/(12,10) 从货厢车尾 `jump_right` 向右跳出时看起来像从车头/车前方跳出，被同时反馈为“卡车朝向不对 / 跳跃方向不对”。修复：`_sprite_frame` 对 `frames <= 1` 的精灵（共 22 个：TRUCK、SS_TIDAL、CABLE_CAR、CRAFT 等全部原版 inanimate 物件）直接返回 `frame=0, flip=false`，保持原图朝向不镜像；多帧人物/骑行等仍按 `DIR_E` 用西帧镜像。
- **验证**：新增开场断言 `OBJ_EVENT_GFX_TRUCK` 面朝东 `frame=0/flip=false` 且多帧人物 `DIR_E` 仍 `flip=true`，`tests/test_export.gd` **2100 PASS / 0 FAIL**；xvfb 逐帧抓取男女双线跳跃 16 帧（`set_process(false)` 保证逐帧无漂移）：t0–t1 玩家在原版层级（卡车 elevation 4 → priority 1 画在玩家 priority 2 之上）中隐于蓝色货厢后，t2 起从**右侧车尾**逐渐探出，面朝右（`pdir=4`），水平 `x=49→64`（原版 `Step1` 首帧 +1px）、高度逐帧严格对应 `sJumpY_Normal = [-2,-4,-6,-8,-9,-10,-10,-10,-9,-8,-6,-5,-3,-2,0,0]`，落点 (4,10)/(13,10)；一并复查候场朝南、妈妈出门在门之上、1F 两段对话位置朝向均正常（预览 `/workspace/preview_truck_orientation_fix.png`、`/workspace/preview_jump_strip_male.png`）。回归 `test_extras` 47 / `test_save` 45 / `test_save_sav` 119 / `test_vm` 457 / `test_gyms` 64 / `full_playthrough2` / `full_playthrough` 全部通过。

## 2026-12-19（补10）：修复卡车开场四处实机问题（卡车方向反 / 下车跳跃朝向与相机 / NPC 被门遮挡 / 1F 门口对话位置朝向与时机）

用户实机反馈四点：卡车行驶方向反了、人物下车跳跃方向不对、NPC 被门盖住、1F 进屋门口对话时人物位置不对。对照 pokeemerald 逐项定位：

- **卡车方向反了（原版 `field_camera.c::SetCameraPanning / UpdateCameraPanning`）**：原版 `SetCameraPanning(h,v)` 把 pan 同时加进 BG 滚动寄存器（`BGxHOFS/VOFS = fieldOffset + pan`）与精灵偏移（`gSpriteCoordOffsetX = gTotalCameraPixelOffsetX - pan`），BG 与人物精灵的屏幕位移**同为 −pan**；只有卡车三个纸箱另用 `SetObjectEventSpritePosByLocalIdAndMap(…, BOX_X_OFFSET − pan, …)` 写 `sprite->x2/y2` 叠加偏移（`y2` 用于跳动/刹停，`x2` 在刹车时再滑 2px）。旧实现 `cam_spr = cam − _cam_pan * 2.0` 双重补偿，导致行驶颠簸/刹车横移时玩家与 NPC 相对车厢背景反向/错位。改为 `cam_spr = cam`（BG 与精灵共用 `_camera() = ground − CAM + _cam_pan`），箱子仍按原版在 `_truck_box_off` 中写 `基准 − pan`。
- **下车跳跃方向不对（原版 `ResetInitialPlayerAvatarState` / `InitJump` / `DoJumpSpriteMovement`）**：旧实现新游戏初始朝向为东（`DIR_E`），且过场开始前玩家已转向；原版新游戏默认朝南，动态传送落点 (3,10)/(12,10) 为普通地面 → `GetAdjustedInitialDirection` 返回南；15 帧候场后 `jump_right` 的 `InitJump` 才 `SetObjectEventDirection(DIR_EAST)` 转向东起跳。修复：`system_new_game` 默认 `dir = DIR_S`；`_start_intro_cutscene` 置 `_pdir/_move_dir = DIR_S`；`delay15→jump` 时 `_intro_cut.t = 1` 让 `prog = 0..15` 恰好 16 帧对应 `sJumpY_Normal[0..15]`；跳跃水平位移补上原版 `DoJumpSpriteMovement` 首帧 `Step1(+1px)`（`prog+1`/16，x 49→64，第 16 帧落地到 (4,10)/(13,10)）；`_player_ground_pixel()` 与 `_player_pixel()` 拆分，**相机只跟随地面坐标不随跳跃高度上下晃**（旧 `_camera()` 取含跳跃高度的 `_player_pixel()`）。
- **NPC 被门盖住（原版角色是 OAM 精灵，绘制在 BG 门图块之上）**：旧 `_draw()` 在 `_draw_door_anim(cam)` 画完门动画（覆盖门上下两格 BG metatile）后只重绘玩家，妈妈站在门口/走出门时被门板图块遮住。新增 `_draw_npcs_over_door(cam)`：门动画激活时把可见且非 `MOVEMENT_TYPE_BURIED`、精灵包围盒与门格 `(x,y-1..y)` 相交的 NPC（含移动位移与 `IN_PLACE` 动画相位）按 y 排序后在门动画之上重绘，再重绘玩家。
- **1F 进屋门口对话位置/朝向/时机不对（原版 `LittlerootTown_*House_1F_OnFrame → EnterHouseMovingIn → players_house.inc`）**：旧实现由脚本 VM 同步执行：`faceplayer` 不转向、`walk_in_place` 只改朝向、`msgbox` 前玩家已被挪到 (8,7) 且朝向错误。新增 `_movein_cut` 逐帧过场（`_begin_script` 拦截 `LittlerootTown_BrendansHouse_1F/MaysHouse_1F_EventScript_EnterHouseMovingIn` 转 `_script_kind="cutscene"`）：
  1. `dialog1`：玩家停在传送落点 (8,8)/(2,8) 朝北、妈妈在 `MoveMomToDoor` 的 (9,8)/(1,8) 朝北，弹出 `PlayersHouse_1F_Text_IsntItNiceInHere`；
  2. 玩家确认后妈妈 `FacePlayer` 转向玩家（男→朝西、女→朝东），玩家转向妈妈（男→朝东、女→朝西），弹出 `PlayersHouse_1F_Text_MoversPokemonGoSetClock`；
  3. 玩家确认后置 `VAR_LITTLEROOT_INTRO_STATE = 4`，玩家 `walk_up` 16 帧走 1 格到 (8,7)/(2,7) 并朝北，妈妈 `walk_in_place_faster_up` 朝北，结束清空过场状态。
  新增 `_dir_from_to/_open_movein_dialog/_start_movein_cutscene/_advance_movein_dialog/_tick_movein_cutscene/get_movein_cutscene_state`；`_tick` 在 `_intro_cut` 之后接管、`advance_dialog` 接手两段对话的翻页与阶段推进、`start_map/system_new_game` 清理状态。
- **验证**：`tests/test_export.gd` 新增 4 项断言（候场朝南、jump 16 帧 49→64 且相机 y 仅 1 种、1F 两段对话位置/朝向/`INTRO_STATE=4`、过场结束 (8,7) 朝北并清空），**2099 PASS / 0 FAIL**；回归 `test_extras` 47 / `test_save` 45 / `test_save_sav` 119 / `test_vm` 457 / `test_gyms` 64 全 PASS，`full_playthrough2` 与 `full_playthrough` 0 FAIL（开场 → `INTRO_STATE=4` 正常）。xvfb 抓取男女双线 18 帧（卡车刹停 pan、候场朝南、跳跃中段朝东腾空、开门/妈妈走出完整显示在门之上、1F 两段对话妈妈与玩家面对面、最终玩家走上 (8,7)/(2,7) 朝北）逐帧目视核对通过。

## 2026-12-19（补9）：修复新游戏卡车开场（坐车动画 / 下车跳跃与妈妈对话进屋 / 隐藏旗标导致的“两个自己”与堵路）

用户实机反馈：卡车剧情没有坐车动画、下卡车没有跳跃动画、没有和妈妈对话就被拉进屋；进屋后出现两个自己、二楼房门口又有一个自己且无法出门。对照原版 `src/field_special_scene.c`、`data/maps/LittlerootTown/scripts.inc`、`data/scripts/new_game.inc`、`src/field_camera.c`、`src/field_screen_effect.c` 全部复刻：

- **坐车动画（原版 `ExecuteTruckSequence` / `Task_HandleTruckSequence`）**：`overworld.system_new_game` 进入 `InsideOfTruck` 时启动 `_truck_seq` 状态机并锁定玩家：`ExecuteTruckSequence` 先把 `(4,1..3)` 换为 `DoorClosedFloor`（525/533/541）并全黑幕（alpha=1）；`Task_HandleTruckSequence` state0 黑幕 90 帧 → `Task_Truck1` 行驶 451 帧（`GetTruckCameraBobbingY` 纵向颠簸 `t%120==0→-1` / `t%10<=4→+1`，三个箱子按 `GetTruckBoxYMovement((t+120)%180==0)` 1 帧跳动，`BOX_TOP` 相位 +30 且 ×4、`BOTTOM_L` ×2、`BOTTOM_R` ×4，第 150 帧 `FadeInFromBlack` 24 帧淡入）→ `Task_Truck2`/`Task_Truck3` 按 19 项 `sTruckCamera_HorizontalTable` 每项 5 帧横向平移（`pan=2` 起切 Truck3：cameraYpan 归零、箱子 y 回静止偏移，箱子 x = 基准 − pan）→ state4 等 90 帧（SE_TRUCK_UNLOAD）→ state5 等 120 帧后把 `(4,1..3)` 换为 `ExitLight`（520/528/536）并解锁。相机平移按原版 `SetCameraPanning` 分离 BG 与精灵：BG 用 `base+pan`，精灵用 `cam_spr = cam - 2*pan`（= base − pan，盒子再写 `基准 − pan` 从而在屏幕固定）；黑幕/淡入复用 `_fade_alpha`。新增 `_truck_camera_bob/_truck_box_jump/_truck_pose_drive/_truck_pose_stop/_set_local_metatile/_truck_set_door/_truck_boxes_rest/_begin_truck_sequence/_tick_truck_sequence/get_truck_sequence_state`；离开卡车地图时兜底清理坐车状态。
- **下车跳跃 + 妈妈对话 + 一起进屋（原版 `LittlerootTown_OnFrame → StepOffTruckMale/Female → GoInsideWithMom`）**：`_begin_script` 拦截 `LittlerootTown_EventScript_StepOffTruckMale/Female` 转 `_intro_cut` 逐帧状态机（原 VM 同步执行会把 `jump_right`/`walk_*` 当瞬移、`waitmovement/delay/waitdooranim` 空操作，导致无跳跃、无门动画、一帧被拉进屋）：`delay15` 15 帧 → `jump` 玩家 `jump_right` 16 帧按原版 `sJumpY_Normal = [-2,-4,-6,-8,-9,-10,-10,-10,-9,-8,-6,-5,-3,-2,0,0]`（`_jump.arc="hop"`，`_player_pixel` 叠加逐帧高度，1 格 (3,10)→(4,10) / 女 (12,10)→(13,10)）→ 3×`delay_16` → `open1` 开门动画（`_door_anim` open 12 tick 0→2 相位）→ 妈妈 `addobject` 出现在门口 `mom_exit` `walk_down` 出门并关门 → `delay10` → `mom_approach` 再 `walk_down` 面向玩家 → `talk` 弹出原版 `LittlerootTown_Text_OurNewHomeLetsGoInside` 8 页对话并等待玩家确认（期间玩家停在 (4,10)/(13,10)）→ `after_talk` `delay_16+delay_8` 后妈妈 `walk_up` 与玩家 `walk_right` 同步到达门口（玩家转向北）→ `open2` 开门 → `enter` 妈妈 `walk_up` 进门隐形、玩家 `walk_up` 两格到门格（第 32 帧落门）→ `_apply_intro_enter_flags`（`VAR_LITTLEROOT_INTRO_STATE=3`、setflag `FLAG_HIDE_LITTLEROOT_TOWN_MOM_OUTSIDE` 与对应 `..._BRENDANS/MAYS_HOUSE_TRUCK`、clearflag `FAT_MAN` 与 `MAP_NAME_POPUP`）→ `close2` 关门 → `warpsilent` 到 `BrendansHouse_1F (8,8)` / `MaysHouse_1F (2,8)` 朝北。新增 `_start_intro_cutscene/_tick_intro_cutscene/_cut_door_begin_open/close/_cut_tick_door/_cut_npc_walk/_cut_npc_finish_step/_cut_player_walk/_cut_player_finish_step/_begin_intro_hop/_open_intro_dialog/_apply_intro_enter_flags/get_intro_cutscene_state`；`advance_dialog` 在对话最后一页关闭后切 `after_talk` 而不结束脚本/不传送。
- **进屋“两个自己”与房门口堵路（原版 `NewGameInitData → RunScriptImmediately(EventScript_ResetAllMapFlags)`）**：`system_new_game` 之前只清空 flag，未执行 159 个 `setflag` 的隐藏旗标初始化，导致所有“未登场人物/物件”全部可见：1F `LOCALID_RIVALS_HOUSE_1F_RIVAL` 站在与玩家进屋重合的 (8,8)、`LOCALID_PLAYERS_HOUSE_1F_DAD`、二楼楼梯口 (7,1) 的 `RIVALS_HOUSE_2F_RIVAL` 等。`script_vm.gd` 新增 `ScriptVM.initial_map_flags()` 解析 `EventScript_ResetAllMapFlags` 的全部 `setflag`，`system_new_game` 写入 `_vm.flags/_flags`（159 个；不含卡车与在场怪力，符合原版）；进屋/上 2F 后无重复人物，`RIVAL_BEDROOM` 隐藏二楼对手，能正常上下楼。
- **楼梯落地朝向（原版 `GetAdjustedInitialDirection`）**：`MB_NON_ANIMATED_DOOR` 落地曾沿进入朝向（上 2F 后回 1F 会朝北自动多走一格）；改为固定朝南 `DIR_S` 并自动向南走一格离开梯口，避免 1F 楼梯口与 2F 之间反复触发传送。
- 同步调整 `tests/full_playthrough.gd` / `full_playthrough2.gd` 卡车等待上限（300→1100 帧，完整卡车序列约 865 帧），`_pump_ow` 在开场过场期间不提前判 idle；`tests/test_export.gd` 新增 19 项开场断言（159 旗标、门图块 525/533/541→520/528/536、箱子 1 帧跳动、颠簸/淡入、刹车横移表与 Truck3 归零、卸载回静止、下车 jump `sJumpY_Normal` 最大离地 10px、8 页对话等待、进屋后 INTRO_STATE=3/旗标、1F 无重复人物、2F 无对手且 INTRO_STATE=5）。
- 验证：`tests/test_export.gd` **2095 PASS / 0 FAIL**；`tests/full_playthrough2.gd` 0 FAIL（开场到 `VAR_LITTLEROOT_INTRO_STATE=4`）；`tests/full_playthrough.gd` 28 图 / 0 FAIL；`test_extras` 47 / `test_save` 45 / `test_save_sav` 119 / `test_vm` 457 / `test_gyms` 64；xvfb 抓取黑幕 / 行驶 t59-t61 箱子跳动 / 淡入 / 刹车 pan / 开门 / 跳跃 / 妈妈出门 / 对话 / 进屋 / 1F 共 15 帧目视核对（男女双线通过）。

## 2026-12-19（补8）：修复姓名输入画面（双光标 / 光标进按钮列 / 首格下划线动效 / 文字与箭头下标重叠）

用户实机测试反馈命名画面的四个问题，对照原版 `src/naming_screen.c` 与 mGBA 真机帧（`/tmp/kb10` 实拍）逐项修复：

- **文字输入“有两个光标”**：根因为 `ns_kb_page0/1/2.png` 取材自真机“按钮行选中帧”，把烘焙在 A / g / 0 键上的浅色选框像素一并带入素材，代码又动态绘制了一个选中框 → 两个框。重建三页键盘素材（page0 `(252,111,123)/(252,253,255)` → 蓝灰底 `(123,173,198)`；page1 `(255,244,224)`/混色 `(240,216,216)` → 棕橙底 `(214,156,115)`/白；page2 `(255,255,220)` → 绿底 `(148,189,107)`），清导入缓存重新导入；现在选中框/按钮高亮只由代码动态绘制一处。
- **恢复原版光标（不是粉色细框）**：按 `graphics/naming_screen/cursor.png` 第 0 帧（16×16）逐行还原 2px 圆角粗框（墨迹 80 px、中段两侧断开 2 行，x2..13 / y0..15，以字母中心居中），删除旧浅粉 1px 矩形描边（`252,203,216`）；颜色按原版 `SpriteCB_Cursor`：调色板 index1 红 `(255,8,8)`，`sColor` 0→16→0 每 2 帧步进 2、`MultiplyInverted` 逐级混到纯白 `(255,255,255)`（t=8 → `(255,132,132)`、t=12 回落 `(255,189,189)`），移动/隐藏后复位为红色；按钮列高亮同样改为原版 `Task_UpdateButtonFlash`：只重着色按钮素材中调色板 index14 的 78 个深灰 `(57,57,57)` 描边像素（与 `back_button/ok_button.png` 的 index14 数量一致），t=4,+2,delta=4 起步，到 16/delta22 后 -4 回落循环，不再画粉/黄矩形脉冲框。
- **光标无法移到大小写切换 / 确认返回**：旧实现把右侧三按钮当成键盘第 4–6 行（只能上下走）。按原版 `HandleDpadMovement` 重写为二维光标：列 `0..colCount-1` 为字母（大写/小写页 8 列、符号页 6 列），`col == colCount` 为按钮列（row 0..2 = 翻页 lower/upper/others、BACK、OK）；左右越界在字母列↔按钮列间环绕；进按钮列按 `sKeyRowToButtonRow={0,1,1,2}` 映射，离开时 BACK 回到进入前保存的字母行（`tButtonId`）、翻页/OK 按 `sButtonRowToKeyRow={0,0,3}`，并复刻进入翻页/OK 时 `tButtonId` 被覆盖的原版细节；按钮列上下 3 项循环、字母区 4 行循环；按钮列上隐藏字母光标，改为对应按钮原版调色板闪烁高亮（`Task_UpdateButtonFlash`，见下）；`kb_page_next` 按 `MainState_WaitPageSwap` 修正：切页时按钮列保持按钮列（列号随新页列数重对齐），字母列超界才夹到最后一列；满 7 字 / START 自动 `kb_move_to_ok`；按钮列按 A 分别执行翻页 / 退格 / 确认。
- **首个空格下划线没有动效**：背景烘焙帧把第 1 格下划线画成了下沉态，旧代码从不重画下划线。现在每帧按 `SpriteCB_Underscore` 重画 7 条下划线（6×2：暗 `(57,57,57)` / 灰 `(115,115,115)`，基线 y=62），当前输入格（`GetTextEntryPosition`：首个空槽，满 7 字取 6）按 `{2,3,2,1}` 每 9 帧换相位下沉，输入位置变化立即复位；只清 y62-65 并保留 y67 的浅边线（旧清到 y67 会擦掉边框线，已修）。
- **输入文字与 ▶ 箭头、下划线重叠**：旧实现从 x=86 起按比例字宽连写、深蓝 15px 高。改为原版固定 8px 槽位（`inputCharBaseXPos=98`，`IsWideLetter` 恒 FALSE）：从 `gba_font` 图集分离 2bpp 字形主笔画（alpha 255）与内置阴影（alpha 96），生成命名区专用双色贴图缓存——主笔画 `(99,99,99)`、阴影 `(214,214,206)`、其余透明，墨迹落在 y52..61（cell y3..12），与真机帧逐像素一致，不再压住 y62 下划线；▶ 箭头按 `SpriteCB_InputArrow` `{0,-4,-2,-1}` 每 8 帧平移背景切片（真机实测墨迹左沿 x=90/86/88/89，背景烘焙帧为 -1 相位 x=89），擦除区限制在 x84..96，不碰文字 x≥98。
- **验证**：xvfb 实机渲染与真机帧 `t0_00.ppm` 像素级对照（文字列 x98/106/114、墨迹 y52..61、颜色 (99,99,99)/(214,214,206)、箭头/下划线位置一致）；`tests/test_export.gd` 新增 34 条断言（键盘素材无烘焙框色残留、双色字形 A=22 主笔画+24 阴影 px、按钮列进入/映射/循环/返回保存行/翻页保持按钮列与越界夹取、满 7 字自动 OK 与上限、BACK 退格、下划线 `{2,3,2,1}` 相位与复位、箭头 x=86/88/89/90 摆动、原版光标 16×16 80px 形状与红↔白闪烁序列/移动复位、按钮 index14 78px 与闪烁任务重启/离开停止），**2076 PASS / 0 FAIL**；回归 `test_extras` 47、`test_save` 45、`test_save_sav` 119、`test_vm` 457、`test_gyms` 64、`full_playthrough2` 0 FAIL。

## 2026-12-19（补7）：实现华丽大赛 / Easy Chat / Union Room 三个模块（含性别逻辑）

上一轮「补6」确认项目内没有这三个模块的界面与玩法入口，本次按用户要求补齐完整功能，并逐处按原版处理性别：

- **华丽大赛（`scripts/contest_ui.gd`，野外按 `K` 打开）**：对齐 `src/contest.c` 的 5 分类（COOL / BEAUTY / CUTE / SMART / TOUGH）× 4 等级（NORMAL / SUPER / HYPER / MASTER）流程——选择类别 → 选择等级（显示所需前一级缎带 `COOL_RIBBON_NORMAL` 等）→ 选择宝可梦（蛋 / 缺前级缎带拒绝入场并提示 `You need the COOL NORMAL RIBBON to enter!`）→ 确认出场（显示条件加成 `CONDITION BONUS +N`）→ 5 回合表演（每回合从最多 4 个招式选招，显示类别色块 / APPEAL / JAM，顶部 4 人实时总分计分板带性别标）→ 回合结算 → 4 人总分排名结果页（缎带名 / ARTIST RIBBON / MASTER 绘画提示 / 胜者名）。结算仍复用 `GameSystemsScript.contest_run`（界面用 `contest_prepare_npc_rounds` 预生成 NPC 回合、`contest_round_scores` 逐回合计分，交给 `contest_run(..., npc_rounds, player_gender, contestants)` 落账，**显示=结算**）；参赛者由 5 人改为原版的 **4 人**（玩家 + 3 名对手）；结果与 `last_contest` 持久化 `player_gender / trainer_gfx / contestants / rounds`。
  - **性别**：玩家参赛训练家形象按 `CreateContestMonFromParty` —— 男 `LINK_BRENDAN`、女 `LINK_MAY`（立绘 `brendan / may`）；3 名对手各带性别（固定 1 男 1 女 + 第 3 名随机，50% 交换顺序，按固定种子保证可复现），名字从 `assets/gba/intro/birch_speech/bs_meta.json` 的男 / 女名表去重取名，训练家类型按性别取表（男 YOUNGSTER / BUG CATCHER / EXPERT / COOLTRAINER，女 LASS / BEAUTY / HEX MANIAC / COOLTRAINER），`gfx / pic` 随性别。
- **Easy Chat（`scripts/easy_chat_ui.gd`，按 `E` 打开）**：四类短语 PROFILE（4 词）/ BATTLE START / BATTLE WON / BATTLE LOST（各 6 词），主页面右侧为按玩家性别的训练家立绘人物卡；编辑页按词槽显示当前短语（换行最多 2 行），A 进入选词页：22 个词组左右切换、每页 6 词上下滚动、A 选词写入当前槽并自动进下一槽、B 返回；标点词（`? ! !! … . , - ~`）拼接时不加前导空格，默认短语为 `I AM A POKéMON FRIEND` / `ARE YOU READY? HERE I COME!` / `YAY YAY!! I'VE WON!!` / `TOO BAD… WE LOST…`；读写 `SaveBlock1` 的 `easy_chat_profile / easy_chat_battle_start / easy_chat_battle_won / easy_chat_battle_lost`（6×u16，词 ID `(group << 9) | index`，空槽 `0xFFFF`，PROFILE 只用前 4 槽）。
  - **性别**：按 `easy_chat.c::TryAddInterviewObjectEvents` —— 男 `RIVAL_BRENDAN_NORMAL`、女 `RIVAL_MAY_NORMAL`（`get_avatar_gfx()` / `avatar_pic`、人物卡立绘随性别）。
  - 数据 `data/easy_chat.json` 由新增 `tools/export_easy_chat.py` 从 `include/constants/easy_chat.h`、`src/strings.c`、`src/data/easy_chat/easy_chat_groups.h` 与各组词表、`src/easy_chat.c` 的 `sDefault*Words` 导出：22 组 / 1815 词 / `mask_bits 9` / 4 组默认短语（宝可梦 / 招式 / 全国图鉴组用项目 `data/names.json`）。
- **Union Room（`scripts/union_room_ui.gd`，按 `U` 打开）**：原版无线俱乐部离线模拟（3 名本地模拟玩家，固定 1 男 1 女 + 1 随机性别，名字取男女名表去重、类型按性别取表、`gfx` 为 `LINK_BRENDAN / LINK_MAY`、种子 `12345 + trainer_id`）——大厅列表（立绘 / 性别标 / 名字 / 类型 / MET·NEW / ID）→ 对方资料卡 + 动作菜单 GREETINGS / BATTLE / CHAT / EXIT → GREETINGS 对话框（等待 / 展示训练家卡台词 + 训练家卡反应）→ 训练家卡页 → BATTLE（空队伍提示 `TrainerAppearsBusy`，否则按等级 / 随机胜负并写 `records.link_battles/link_wins/link_losses` 与 `records.union_room.battles/wins`）→ CHAT（带入玩家 Easy Chat profile 短语，A 发送并追加对方反应，B 结束显示 `ChatEnded`）→ EXIT 回大厅；首次见面记 `met` 写 `records.union_room.met` 并计入 `greetings / chats / battles / wins`。
  - **性别**：`src/data/union_room.h` 的 13 组按性别索引文本数组全部按 `gender_order ["MALE", "FEMALE"]`（索引 0=男 1=女）选取：`sHiDoSomethingTexts[again][g]`、`sText_WaitOrShowCardTexts[g][i]`、`sStartActivityTexts[again][g][act]`、`sBattleReactionTexts[g][i]`、`sChatReactionTexts[g][i]`（聊天回应存原始文本，绘制时再展开占位符）、`sTrainerCardReactionTexts[g][i]`、`sIfYouWantToDoSomethingTexts[g]`、`sDeclineChatTexts[g]`、`sChatDeclinedTexts[g]`、`sJoinChatTexts[g][i]` 等；对方对话立绘 / 性别标 / 训练家卡性别、玩家顶部 `LINK_BRENDAN / LINK_MAY` 与名字旁性别标均随性别。数据 `data/union_room.json` 由新增 `tools/export_union_room.py` 解析 `src/data/union_room.h` 导出（含 `{STR_VAR_*}` 原文）。
- **接线与互斥（`scripts/overworld.gd` + 公共基类 `scripts/gba_screen.gd`）**：三套界面共用 `setup(ow) → open/close/is_open/handle_key/tick/draw` 的整屏 RefCounted UI 模式；按键 `K` / `E` / `U` 打开，`Z/Enter/Space`=A、`X/Backspace/Esc`=B、方向键 / `WASD` 移动；与训练家卡 / 图鉴 / 领航员 / 对话框 / 脚本 / 淡出 / 碎岩 / 跳跃互斥（`_overlay_ui_available()`），打开期间 `_tick` 优先处理并冻结野外；对外包装 `open_contest_ui / close_contest_ui / is_contest_ui_open / set_contest_ui_state / get_contest_ui_state / contest_ui_handle_key`（`open_easy_chat / ...`、`open_union_room / ...` 同构）；`system_contest` 签名扩展为 `(party_slot, category, rank, moves=[], npc_rounds=[], contestants=[])`，向后兼容旧调用。`gba_screen.gd` 提供文本展开（`{PLAYER}/{STR_VAR_1..3}/{RIVAL}`、控制符清理、`…`→`...`）、裁剪 / 换行、按 16px 行高居中 / 右对齐绘制、面板 / 三角光标、训练家立绘（按性别 `brendan/may`）、宝可梦图标与性别标记。
- **验证**：新增 `tests/test_extras.gd` **47 PASS / 0 FAIL**（数据 22 组 / 1815 词、4 组 defaults、union_room 数组按性别不同；Easy Chat 流程 / 性别头像 / 存档 / 默认短语；Union Room 大厅男女问候、女性 GREETINGS 台词与训练家卡、女性 CHAT 回应、统计、再次见面女性台词、女玩家 gfx；华丽大赛类别→等级→宝可梦（缺缎带拦截）→确认→5 回合→结果、女 / 男玩家 `gfx`、结果 `player_gender/trainer_gfx`、`last_contest` 持久化、直接 `system_contest` 带性别）。回归全绿：`test_export.gd` 2042（RAYQUAZA JUMP KICK 95 / PIKACHU TACKLE 65 不变）、`test_save.gd` 45、`test_save_sav.gd` 119、`test_vm.gd` 457、`test_gyms.gd` 64、`full_playthrough2.gd` 0 FAIL。xvfb 实机渲染三套界面（男女各版、全部页面）核对布局与性别立绘 / 性别标，按 16px 原版字高修正行距与底部提示裁切。

## 2026-12-19（补6）：主菜单底色随存档性别 / 对手名 `rival_name` 改为按性别派生

接着上一轮「发现但未改」的条目收尾（用户要求发现的 3 项一起处理）：

- **主菜单底色固定 `#8C94FF`，未按性别**：原版 `main_menu.c` 在主菜单加载时按 `gSaveBlock2Ptr->playerGender` 设 BG 调色板——男 `RGB(4,16,31)`、女 `RGB(31,3,21)`（无存档时存档块清零，默认男）。修复：`scripts/birch_speech.gd` 新增 `C_MAIN_MENU_BG_MALE = Color8(33,132,255)`（`#2184FF`，按 `(v<<3)|(v>>2)` 5bit→8bit）与 `C_MAIN_MENU_BG_FEMALE = Color8(255,24,173)`（`#FF18AD`）；`_refresh_main_menu_bg_gender()` 在 `_enter_main_menu()` / `refresh_main_menu_save()` 时读取 CONTINUE 存档的性别（`_read_save_player_gender()` 支持 JSON 存档、原版 `.sav`、以及 JSON 缺失时回退同名伴随 `.sav`，取顶层 `player_gender` 或 `SaveBlock2.player_gender`；无存档/读取失败按男），`_draw_main_menu()` 用 `get_main_menu_bg_color()` 取底色；`get_main_menu_state()` 增加 `bg_gender` / `bg_color`。
- **`rival_name` 仍硬编码 `"MAY"`**：原版并没有对手名存档字段，对手名完全由主角性别派生（`string_util.c::ExpandPlaceholder_RivalName`：男→MAY、女→BRENDAN）。修复：`scripts/script_vm.gd` 新增 `static func default_rival_name(gender)` 与 `sync_rival_name()`；`{RIVAL}` 展开改用它；`reset(state)` 改为先解析性别（兼容 `gender` / `player_gender` 键、非 FEMALE 归 MALE）再取 `rival_name`（未显式传入时按性别派生）；`restore()` 旧快照缺 `rival_name` 时同样按性别补默认。`scripts/overworld.gd` 三处把性别同步到 VM 的位置（`_ready` / 读档 / 新游戏）随后调用 `_vm.sync_rival_name()`；`scripts/main.gd` 的脚本运行面板构造 state 时不再传硬编码的 `rival_name`（交给 VM 按性别派生，行为仍默认男 MAY）。
- **华丽大赛 / easy chat / union room**：核对原版 `contest.c`（仅 `CreateContestMonFromParty` 的 `trainerGfxId` 取 LINK_BRENDAN/LINK_MAY）、`easy_chat.c`（仅 profile 卡对手头像）与 `union_room.c`（联机玩家性别提示文本）；项目内无对应 UI/玩法入口（只有 `GameSystemsScript.contest_run` 无画面数值模拟、`mix_records` 秘密基地混合与 easy chat 存档字段，均无显示性别逻辑），无可改处的性别硬编码。
- **验证**：`tests/test_save.gd` 主菜单测试新增 2 条断言——女存档 `MAY` → 底色 `Color8(255,24,173)` / `bg_gender=FEMALE`，无存档 → `Color8(33,132,255)` / `bg_gender=MALE`（43→**45 PASS / 0 FAIL**）；`tests/test_vm.gd` 新增 7 条断言（`default_rival_name`、reset FEMALE/player_gender 键/MALE/显式 rival_name、`sync_rival_name`、restore 缺字段按性别补），450→**457 PASS / 0 FAIL**；`test_export.gd` 2042、`test_save_sav.gd` 119、`test_gyms.gd` 64 均 PASS。

## 2026-12-19（补5）：性别相关 UI 与事件按原版 playerGender 对齐（命名头像 / 文本 / 战斗 / 背包）

用户指出：「输入区人物没考虑到性别，排查跟性别相关的 ui 和事件」。对照 pokeemerald（BPEE）里所有 `playerGender` 依赖点逐项核对，修掉项目里没接性别的几处：

- **命名界面小人头像固定为男孩（布兰登）**：原版 `NamingScreen_CreatePlayerIcon()` 用 `GetRivalAvatarGraphicsIdByStateIdAndGender(PLAYER_AVATAR_STATE_NORMAL, playerGender)` 建头像，选 GIRL 时应为小遥（棕发+绿头巾）。修复：用 mGBA 真机跑 GIRL 线抓取命名帧，取头像区 **x48-63, y32-55（16×24）** 逐像素替换，生成 `ns_background_female.png`（与 `ns_background.png` 同尺寸，仅该区域不同，区外 0 差异）；`scripts/birch_speech.gd::_draw_naming_screen()` 按 `_gender` 选 `ns_background_female` / `ns_background`（缺失回落男版）；`_load_assets()` / `get_asset_paths()` 加入该素材。
- **性别相关事件 special / 占位符错误**：
  - `GetPlayerBigGuyGirlString` 并入 `script_vm.gd`：向 `STR_VAR_1` 写 `Big guy`（男）/ `Big girl`（女），原来缺失导致 `{STR_VAR_1}` 展开为空（如妈妈/博士台词里称呼）。
  - `GetRivalSonDaughterString` 新增：男 → `daughter`、女 → `son`（原版 `field_specials.c`，对手是异性主角）。
  - `_format_text()` 的 `{RIVAL}` 原硬编码 `"MAY"`，改为男 → `MAY`、女 → `BRENDAN`（对应 `ExpandPlaceholder_RivalName`）。
- **战斗玩家背面精灵未接性别**：`overworld.gd::_build_battle_encounter()` 的 enc 增加 `player_gender`；`battle.gd::_ready()` 按它设 `player_trainer_pic = may / brendan`，战斗出场背面条带随之切换（原版 `TRAINER_BACK_PIC_BRENDAN + playerGender`）。
- **背包未用女版绿色背包**：`tools/export_battle_menu.py` 增导 `bag_items_female.png`（`bag_female.png` 帧 1..5 合 64×64）与 `bag_pockets_female.png`（帧 2，64×320），同 `bag.pal` 调色（核对 `menu_female.pal` 前 32 色与 `menu_male.pal` 相同，无需换调色板）；`battle.gd::_draw_bag_screen()` 按 `player_trainer_pic` 为女时选用，缺素材回落男版。
- **排查确认本来就正确、无需改**：性别选择界面主角图、pokenav 地图图标与 Match Call 对手性别过滤、训练家卡女性底图/立绘、图鉴体型对比训练家图、overworld 各形态（骑车/冲浪/钓鱼等）按性别取图、`checkplayergender` 脚本指令、预设男女名表、存档 `player_gender` 读写、`VAR_OBJ_GFX` 解析（`Common_EventScript_SetupRivalGfxId` 可用）。
- **已知未改动（不在本次范围）**：主菜单 BG 色在原版随性别（男 RGB(4,16,31) / 女 RGB(31,3,21)），项目固定 `#8C94FF`；overworld 的 `rival_name` 状态变量仍默认 `"MAY"`（台词里的 `{RIVAL}` 已在 VM 层按性别展开）。项目无华丽大赛 / easy chat / union room，不涉及。
- **验证**：渲染 BOY/GIRL 两版命名界面，头像分别为绿发布兰登 / 棕发小遥，其余布局与背景一致（`preview_naming_gender_fix.png`）；`tests/test_export.gd` 素材数 23→24，新增 `ns_background_female` 头像区差异/区外一致断言、背包女版素材断言、enc 携带 `player_gender` 断言与 `_test_gender_ui()`（BigGuy/SonDaughter 文本、`{RIVAL}` 展开、战斗 `player_trainer_pic`、女背包素材），**2042 PASS / 0 FAIL**；`test_save.gd` 43、`test_save_sav.gd` 119、`test_vm.gd` 450、`test_gyms.gd` 64 均 PASS。

## 2026-12-19（补4）：修掉小写页 / 符号页键盘左侧的蓝色边框残留

用户实机指出：命名界面切到小写页（棕）和符号页（绿）时，键盘区**左侧边框有一条蓝色竖边**，与原版不符（大写蓝页看不出）。

- **根因**：`ns_background.png` 取自蓝页空白真机帧，其键盘区左侧 x17-19 是蓝色边框 `(99,140,165)`/`(156,206,231)`；而三页键盘贴图 `ns_kb_page*.png` 从 x20 才开始绘制，只覆盖 x20-228，于是 x17-19 露出背景的蓝边。大写页恰好也是蓝框所以看不出，小写/符号页就出现蓝边。
- **原版真机取色**（`tools/mgba_harness` 抓帧 `pg*_btn_*.ppm` 的 x17-19）：大写页蓝 `(99,140,165)`/`(156,206,231)`、小写页棕 `(189,132,90)`/`(247,206,165)`、符号页绿 `(123,173,82)`/`(198,231,156)`，三页边框色各不相同。
- **修复**：新增三张左边框条 `ns_kb_edge0/1/2.png`（3×76），逐像素取自真机帧对应页的 x17-19；`scripts/birch_speech.gd::_draw_naming_screen()` 在画键盘贴图前先把边框条画到 Rect2(17,76,3,76) 覆盖背景蓝边，再画 `ns_kb_page` 到 x20-228。`_load_assets()` / `get_asset_paths()` 加载三张边框条；`tools/export_gba_intro_assets.py` 注释记录烘焙来源。
- **验证**：实机渲染三页键盘左侧边框色数值与原版真机帧逐像素一致（蓝/棕/绿各随页，无蓝边残留）；`tests/test_export.gd` 素材数 20→23，新增 6 条断言（三页边框条存在/尺寸/配色），**2025 PASS / 0 FAIL**；输出 `preview_naming_edge_fix.png` 三页对比图。

## 2026-12-19（补3）：命名键盘三页改用真机帧烘焙（解决字母模糊 / sz 位置偏 / upper-others 不像）

上一轮键盘字母仍由代码用 message-box 字体重绘，用户逐像素指出三处问题：①字母模糊（字体与原版命名专用字体不同）；②s/z/标点位置偏（列坐标是实测近似）；③小写页/符号页按钮标签 upper/others 用缩放字体画，与真机帧里的 lower 风格完全不同，且原版三页键盘背景色其实各不相同（大写蓝灰 / 小写棕橙 / 符号绿）、按钮标签依次 lower→others→upper（upper 还是蓝底，之前映射也错了）。

本次彻底改为**真机帧烘焙**：

- **三页素材** `ns_kb_page0/1/2.png`（208×76）：用 `tools/mgba_harness` 抓 pokeemerald 真机命名界面三页帧，键盘区取「光标在按钮行」的纯净帧（字母无选中框）、按钮区取「光标在字母区」的纯净帧（按钮无高亮），拼成完整页面；字母、背景色、按钮标签、SELECT/B BUTTON/START 提示框全部 100% 原版像素。关键：等待 300 帧消除光标淡出残影，并逐一检测浅粉 `(252,203,216)` / 白 `(252,253,255)` 框像素为 0，确保素材无残留选中框。
- `scripts/birch_speech.gd`：`_load_assets()` / `get_asset_paths()` 加载三页素材；`_draw_naming_screen()` 直接按当前页绘制 `ns_kb_page{N}` 到 Rect2(20,76,208,76)，删掉代码重绘字母/按钮标签/`_draw_text_scaled()`；`KB_COL_X` 改为逐像素实测的字母中心 X（37.5/49.5/61.5/93.5/105.5/117.5/129.5/161）；`_draw_kb_cursor()` 改画原版浅粉框（12×16，中心对准字母），按钮行三角同色。
- **验证**：三页键盘+按钮区与原版真机帧逐像素相同率 99.0% / 98.9% / 99.7%；字母清晰锐利、s/z/标点位置正确、三页背景色与按钮标签一致；`tests/test_export.gd` 素材数 17→20，新增 9 条断言（三页素材存在/尺寸/背景色/无选中框残留），**2019 PASS / 0 FAIL**；`test_save.gd` 43、`test_save_sav.gd` 119、`test_vm.gd` 450、`test_gyms.gd` 64 均 PASS。

## 2026-12-19（补2）：命名界面按原版真机帧逐像素重建（蓝条/提示/同框/箭头/下划线/大小写/按钮提示框）

上一轮只修了配色（去深蓝边），但用户逐像素对比指出整体布局与元素仍与原版不符。用 mGBA 真实 ROM 抓取**刚进入、未输入任何字符的空白命名帧**（`n205`，字母区深色像素=0）作为背景基底，逐像素重建命名界面：

- **根因**：上一轮 `ns_background.png` 是 PIL 程序化近似合成，缺顶部操作提示、把 YOUR NAME? 单独画成顶部一个小框（原版是与小人、名字区同在一个大框内）、名字区无 ▶ 箭头与下划线长度条、无顶部三操作提示、键盘初始为小写、按钮无提示框包裹。代码又重复绘制标题和按钮文字，造成重叠。
- **原版真机结构**（逐像素确认）：顶部蓝条 `#1073E7` 高 16px 带 ✛MOVE / ⒶOK / ⒷBACK 三操作提示；大框（银灰圆角 x37-203 y25-70）内含小人头像 + "YOUR NAME?" 标题 + 名字输入区（黑色 ▶ 箭头 x50-62 + 7 格深灰下划线长度条）；键盘蓝灰底 `#7BAAC6`（大写字母白字 + 粉色轮廓光标 `#FC6F7B`）；右侧三组按钮——棕色 lower + 深灰 SELECT 提示框 / 黄色 BACK + B BUTTON / 黄色 OK + START，均带灰色外框。
- **修复**：
  - `ns_background.png` **直接取自真机空白帧 n205**，仅擦除键盘字母区（填蓝灰底，保留外框）；静态部分（蓝条/提示/条纹/大框/小人/标题/箭头/下划线/按钮提示框）100% 逐像素原版。
  - `scripts/birch_speech.gd::_draw_naming_screen()` 重写：删去重复绘制的标题/按钮文字；仅重绘动态部分——键盘字母（实测基准 x32/y79、行距16、白字+深灰阴影、粉色圆角选中轮廓）、已输入名字（x86 起深蓝黑字）、翻页按钮标签（upper/others 用缩放字体覆盖棕色底）。
  - 初始页改为**大写**（`KB_KEYS` 顺序调整为 大写/小写/符号，初始页=0；原版 `currentPage=KBPAGE_LETTERS_UPPER`）；三页标签 lower/upper/others 与原版 `page_swap_*.png` 一致。
  - 新增 `_draw_kb_cursor()` / `_draw_text_scaled()` 辅助函数。
- **验证**：初始空输入帧与原版 n205 **逐像素相同率 93.2%**（剩余差异仅键盘字母字体——项目 message-box 字体比命名专用字体略细）；三页键盘翻页（大写/小写/符号 + lower/upper/others 标签）实机渲染确认无溢出/残留；`tests/test_export.gd` 修正 banner 采样点（y14→y35，真机帧 banner 在 y25-70），新增 4 条断言（初始大写页/ABCDEF 首行/▶箭头/下划线长度条），**2010 PASS / 0 FAIL**；`test_save.gd` 43、`test_save_sav.gd` 119、`test_vm.gd` 450、`test_gyms.gd` 64 均 PASS。

## 2026-12-19（补）：命名界面"白底深蓝边"修掉，按原版真机取色还原

实机测试发现命名界面（选择人物输入姓名）的 banner / 输入框 / 键盘框是"白底 + 深蓝边 `#3152CD`"，与原版绿宝石不符；对照 mGBA 真实 ROM 命名画面帧逐像素取色修复：

- **根因**：`tools/export_gba_intro_assets.py` 合成 `ns_background.png` 时把窗口边框画成深蓝 `(49,82,205)`（早前错误近似，误用 `keyboard.pal` 的深蓝索引），键盘区画成白底、无顶部蓝条；原版命名画面根本没有这个深蓝窗口框。
- **原版真机取色**（mgba 抓帧 `n210`）：顶部 MOVE/OK/BACK 蓝条 `#1073E7`=(16,115,231)；banner / 输入框白底 + 银灰框 `(140,140,132)`/`(198,189,181)`；键盘区蓝灰底 `#7BAAC6`=(123,173,198) + 浅蓝框 `(156,206,231)`/`(181,222,247)`；键盘字母白色 + 深灰阴影。
- **修复**：`tools/export_gba_intro_assets.py` 重写命名背景合成——补顶部蓝条、窗口改白底银灰框、键盘区改蓝灰底 + 浅蓝框、删除全部深蓝 `#3152CD`；重新生成 `assets/gba/intro/birch_speech/ns_background.png`（深蓝像素数归零）。`scripts/birch_speech.gd::_draw_naming_screen()` 键盘字母色由深蓝黑改为 `C_WHITE`（适配蓝灰底），同步更新过时注释。
- **验证**：与 mGBA 真机帧 `full_n210` 并排对比，顶部蓝条 / 白底银灰框 / 蓝灰键盘白字均对齐；xvfb 实机渲染 `naming_after.png` 取色确认键盘底 `(123,173,198)`、无深蓝残留；`tests/test_export.gd` 新增 4 条命名配色断言（顶部蓝条 / 键盘蓝灰底 / banner 白底 / 无 `#3152CD`），**2006 PASS / 0 FAIL**；`test_save.gd` 43、`test_save_sav.gd` 119、`test_vm.gd` 450、`test_gyms.gd` 64 均 PASS。

## 2026-12-19（新游戏开场修复）：主菜单/命名 UI 对齐原版、精灵球尺寸、莲叶童子时序、卡车开场

实机测试发现从标题进入 NEW GAME 后开场流程与原版 BPEE 不符，对照 pokeemerald `main_menu.c` / `naming_screen.c` / `overworld.c` 与 mGBA 真实 ROM 帧逐项修复：

- **主菜单 UI 不一致**：原版 `Task_DisplayMainMenu` 为纯蓝紫渐变底（#8C94FF）+ 左上菜单框（tilemapLeft=2/top=1 → 像素 16,8，宽 26 tile=208px，选中白底、未选中灰底、▶ 箭头），**无游戏 logo、无底部提示**；此前项目画成深蓝底 + "POKéMON EMERALD" 标题 + 居中框 + "A: OK"。`scripts/birch_speech.gd::_draw_main_menu()` 按原版重画，OPTION 作为视觉项补出（不参与光标/确认，避免误触未实现的设置菜单）。
- **博士出现时精灵一起出现**：原版 `AddBirchSpeechObjects` 中博士/莲叶童子/主角全部 `invisible=TRUE`，welcome 阶段只有博士站在平台上，莲叶童子直到 "This is a POKéMON" 才由精灵球释放。`_tick_intro()` 不再令 `_lotad_alpha = _birch_alpha`（intro/welcome 保持 0），仅精灵球释放后 `ST_POKEMON` 阶段才显示莲叶童子。
- **精灵球太大**：原版精灵球 OAM 为 `SPRITE_SIZE(16x16)`，此前项目按 32×32（且放大 1.6×）绘制，约大 3 倍。`_draw_pokeball()` 改为 16×16 基准，抛出点 (112,58)→落点 (100,75) 对齐 `CreatePokeballSpriteToReleaseMon`。
- **命名界面 UI 不对 + 未输入就有字串**：原版命名窗口 banner(0,0)/输入框 tilemapLeft=8,top=4/键盘 tilemapLeft=3,top=10，键盘列偏移 `sPageColumnXPos={0,12,24,56,68,80,92,123}`，光标基准 (38,88)；且 `NAMING_SCREEN_PLAYER.copyExistingString=FALSE`，输入框**初始为空**。`_draw_naming_screen()` 按原版框坐标（素材 ns_background.png 已含蓝边白底框）重排文字/光标/按钮；`_open_naming_screen()` 删除预填随机预设名（此前直接显示 "JAXSON" 等）——预设名仅在玩家跳过命名时作默认值。
- **博士介绍完主角飞出屏幕**：此前 `_draw_player()` 在缩放时额外加 `(1-scale)*40` 下移，导致主角缩小过程中被推到屏幕外。原版仿射精灵以中心 (_player_x,_player_y) 缩放，下移仅由 `SpriteCB_MovePlayerDownWhileShrinking` 每帧 +0.75 完成；移除额外下移项。
- **结束未传送到卡车 / 事件未触发**：原版链路为 `CB2_NewGameBirchSpeech` → `CB2_NewGame` → `NewGameInitData` + `gFieldCallback=ExecuteTruckSequence`，从 InsideOfTruck 货车内部开场（震动/开门/下货 → 动态传送未白镇 → 触发妈妈接进屋、劲敌等开场事件）。此前 birch 结尾错误地把 `overworld_start_map` 与 `overworld_new_game.map` 设为 LittlerootTown，绕过卡车序列和全部开场事件。改为 InsideOfTruck 并带 `run_scripts:true`。
- **验证回归**：`tests/test_export.gd` 2002 PASS（命名预填断言改为"输入框初始为空"，主菜单绘制对齐）；`tests/test_save.gd` 43 PASS；`tests/full_playthrough2.gd` FAIL 0（InsideOfTruck → 未白镇 → 领初始精灵 → 二周目通关全链路正常）；截图逐帧核对主菜单、博士、精灵球、命名、性别、ready 各阶段。

## 2026-12-19（画面修复·补）：标题界面精灵按 GBA 中心坐标定位（修正“歪了”）

- **根因**：原版 `CreateSprite(template, x, y, ...)` 的坐标是精灵**中心点**（运行时 `oam.x = sprite.x + centerToCornerVecX`，64×32 精灵居中偏移 `(-32,-16)`，32×8 字符精灵偏移 `(-16,-4)`）；项目把 `VERSION_LEFT_X=98 / VERSION_RIGHT_X=162 / PRESS_Y=108 / COPYRIGHT_Y=148` 等中心坐标直接当作 TextureRect 左上角使用，导致 `EMERALD VERSION` 整体右移 32px、下移 16px，`PRESS START` 与版权行右移 24px、下移 4px，与标志/画面中心错位而呈现“歪了”。
- **修复**：`scripts/title_screen.gd` 新增 `VERSION_DRAW_OFFSET = (-32,-16)`（两半横幅按中心坐标减半宽/半高定位）与 `BANNER_DRAW_OFFSET = (-24,-4)`（`PRESS START` / 版权行 5 段 32×8 字条按真实 ROM 抓帧对齐），构建节点与 `_update_visuals()` 统一应用；逻辑坐标（横幅 y 2→66 动画、`get_version_pos_y()`）保持不变。
- **验证**：与 mGBA 真实 ROM 标题帧对比，`EMERALD VERSION`（白像素区 y 53–80、横幅 x 72–171）、`PRESS START`（x 76–164, y 106–109）、版权行（x 49–190, y 145–149）及 TM（x 187–198）的像素外框逐项完全一致；重新生成 `preview_title.gif`；`tests/test_export.gd` 更新节点坐标断言，2002 PASS / 0 FAIL。

## 2026-12-19（画面修复）：开场水滴 / 沙漠蜻蜓剪影过大、裂空座标题画面过浅与波浪斜纹

- **根因 1（开场仿射精灵过大/过小）**：`scripts/intro_screen.gd::_draw_matrix_tex()` 把 GBA OAM 仿射矩阵当作纹理→屏幕的正向缩放使用；实际 GBA 矩阵（PA/PB/PC/PD，8.8 定点）是**屏幕偏移 → 纹理偏移的逆变换**（PA=512=0x200 表示纹理缩小 1/2，而非放大 2 倍）。此前叠加 `DROP_DRAW_SCALE=0.5` 的补丁只把大水滴压到约 1.06×/纵向拉伸，仍是约 26×39px 的大椭圆；沙漠蜻蜓剪影第 1 态（矩阵 128）被错误缩成 0.5×、第 2 态（矩阵 512）被错误放大成 2× 黑块。
- **修复 1**：`_draw_matrix_tex()` 改为对矩阵求逆构造 Transform2D（`x_axis=(d/det,-c/det)`、`y_axis=(-b/det,a/det)`，纹理以 center 居中），删除 `DROP_DRAW_SCALE` 与 `_scaled_mat()` 补丁；`get_drop_draw_scale()` 按逆矩阵语义返回 `256 / 矩阵缩放`。效果：大水滴约 13×10px 小圆环（与真实 ROM mGBA 抓帧一致），小水滴/涟漪同步恢复原版尺寸；Scene 1 剪影第 1 态显示为约 128×64px 大剪影自底部飞向左上，第 2 态为约 32×16px 小剪影并藏在前景层后，不再出现巨大黑块。
- **根因 2（裂空座界面颜色太浅）**：原版 `Task_TitleScreenPhase2` 切到最终阶段时设置 `BLDCNT=TGT1_BG1|EFFECT_BLEND|TGT2_BG0|TGT2_BD`、`BLDALPHA=BLDALPHA_BLEND(6,15)`，云层 BG1 以 6/16 权重与 BG0（雷空坐/标记色）或黑色 backdrop 的 15/16 混合；此前 `CLOUD_SHADER_CODE` 直接输出不透明 `bg_clouds.png`（纯白/浅绿），导致白色像素 7298（原版约 1182）与大片浅色云。
- **修复 2**：`scripts/title_screen.gd` 的云层着色器新增 `ray_tex / ray_mark_tex / marking_color` uniform，按原版公式 `out = floor((cloud*6 + bg0*15)/16)` 混合（云透明像素处显示 BG0 / 黑色 backdrop，标记色随 `_update_visuals` 同步）；`bg_rayquaza` / 标记遮罩 / backdrop 合成与 `BLDCNT` 语义一致，出现原版混合色 `(103,241,195)`、`(95,172,234)` 等，直方图与 mGBA 截图对齐。
- **修复 3（标题波浪斜纹/歪斜观感）**：扫描线波浪改为原版 `GenerateWave` 公式 `dx = trunc(sin(2π*4*(y+frame)/256) * 4)`（去掉 `round`、使用整数截断；`wave_frame` 每帧推进一条扫描线、周期 64 行、幅度 4px），并修正纹理采样到像素中心 `(coord+0.5)/256`、云层 256×256 回绕；配合半透明混合后不再出现斜向亮白带造成的“标题歪了”观感。
- **验证与回归**：xvfb 实机截取开场第 205/240/260/280 帧水滴与涟漪、833–855 帧剪影，以及标题 160 帧序列与 mGBA 真实 ROM 帧逐像素对比；`tests/test_export.gd` 更新水滴视觉缩放断言为 `256/576≈0.444×`，**2002 PASS / 0 FAIL**；`tests/test_save_sav.gd` 119 PASS、`tests/test_save.gd` 43 PASS。重建 `/workspace/hoenn_godot.zip` 并干净解压复测。

## 2026-12-19（实机修复）：标题画面回车黑屏 / 无法进入主菜单与新游戏

- **复现**：实机运行 `intro → 标题（裂空座界面）` 按回车后全黑且不出现主菜单，无法选 NEW GAME / CONTINUE。
- **根因 1（主因）**：`scripts/birch_speech.gd` 为纯自定义 `_draw` 界面，`_process()` 只推进状态机帧循环却从未调用 `queue_redraw()`；切入小田卷主菜单时首帧 `_fade_alpha=1` 绘制成全黑，之后状态虽在淡入（`_fade_alpha` 递减）但画面不再重绘，导致永久黑屏（无任何脚本报错）。
- **根因 2**：`scripts/title_screen.gd` 的 `PHASE_OUT` 在淡出满 24 帧后未用 `_scene_switch_scheduled` 约束 `change_scene_to_file`，每帧重复调度切换；现改为只在首次调度时停止音乐、设置 `show_main_menu` 并切到 `birch_speech.tscn`。
- **修复与验证**：`birch_speech.gd::_process()` 每帧 `queue_redraw()`（覆盖主菜单淡入、对话逐字、性别/命名/YES-NO、过场淡入淡出等全部自定义绘制阶段）。xvfb 实机按键链路 `跳过开场 → 标题裂空座界面回车 → 主菜单（CONTINUE / NEW GAME，淡入后正常显示）→ ↓ 选 NEW GAME → 回车 → 小田卷开场（博士/莲叶童子/对话框）` 逐帧截图确认正常。回归：`test_save.gd` 43 PASS、`test_save_sav.gd` 119 PASS、`test_export.gd` 2002 PASS。

## 2026-12-19（六十·补）：空昵称与背包空槽残留密文单独修复

- **空昵称独立修复**：`scripts/save_binary.gd` 新增 `_encode_mon_nickname` / `_put_empty_nickname_raw`：空昵称保留空串且不再回退物种名；当原始昵称字节与规范编码（Box/Pokemon `FF 00...`、殿堂 `00...`）不同（如全 0 非规范 padding），解码时追加 `nickname_raw`（base64），重编码原样写回；覆盖队伍/箱子/培育屋/殿堂路径。对应测试见 `tests/test_save_sav.gd` `_test_empty_nickname_raw`。
- **背包空槽残留密文独立修复**：`scripts/save_binary.gd` 新增 `reconcile_bag_slots`，将 `bag_slots` 完整槽位与当前背包聚合按原版 `AddBagItem/RemoveBagItem` 语义对账——未改动时原样保留槽序与空槽残留 `quantity`；背包变化时仍保留物品原槽位并更新数量、移除物品槽位 `quantity=0`、新增物品写入首个空槽，未触碰空槽残留 `quantity` 保持不变。`scripts/overworld.gd` 运行期改背包后不再丢弃 `bag_slots`，改为调用对账后再透传（未改动时仍逐字节原样保留）。对应测试见 `tests/test_save_sav.gd` `_test_bag_residual_ciphertext` 与 `_test_unmodeled_fields` 中运行期改背包断言。
- **验证**：`tests/test_save_sav.gd` **119 PASS / 0 FAIL**（原 114 + 空昵称非规范原始字节 1 项 + 槽位对账 2 项 + 运行期改背包透传 1 项 + 原空昵称断言）；真实 `/tmp/real_rom.sav` 导入→重导出 14 个逻辑扇区 payload 仍为 **0 差异**（页脚 counter 除外）。

## 2026-12-19（六十）：SaveBlock1 剩余 718 字节按扇区逐段补齐（导入→重导出逐字节一致）

- **需求**：“剩下那 718 字节按扇区逐段补上”——将真实 BPEE 存档 `/tmp/real_rom.sav` 与项目重导出档对比中 `SaveBlock1` 尚余的 718 个差异字节，按对应区段/字段逐段建模，使 `import_sav → export_sav` 往返逐字节一致，并继续兼容既有存档文档。
- **差异定位（718B 全部位于 SaveBlock1）**：`mapView[256]`（`@0x34`，420B）；队伍空昵称被回退物种名（`0x02A4..0x02AB`，8B）；背包五口袋未使用槽位 `quantity` 残留密文 `0xA117`（key 低 16 位 `0x85B3` 解密 `0x24A4`，270B）；`gameStats[0]`（`0x159C`，1B，原档 `GAME_STAT_SAVED_GAME=2`）；`tvShows[5]`（`@0x2880`，17B，`kind=0x1A`、`active=0`、union data 含 `BRENDAN` 与 `0x5A3C` 等）。
- **补齐的字段/区段（ARM `-mabi=apcs-gnu` 布局探针核对偏移）**：
  - `mapView[256]@0x34`、`berryBlenderRecords[3]@0x9BC`、`unused_9C2[6]`、`trainerRematchStepCounter@0x9C8`、`trainerRematches[100]@0x9CA`、`padding@0xA2E`。
  - 背包完整槽位 `bag_slots`（五口袋 30/30/16/64/46 全槽位 `{item_id, quantity}`，含未使用槽位 `quantity` 解密值；重写按当前 key 重新加密，空槽残留密文可逐字节还原）；`gameStats[64]` 全量明文 `game_stats_all`（XOR key，未知/未映射统计项保留原值，`systems.records` 映射项覆盖其上）。
  - `tvShows[25]`（每项 `0x24`：`kind@0 / active@1 / data[34]` 原样保留 union 各变体）、`pokeNews[16]@0x2B50`（`kind/state/dayCountdown`）、`outbreak@0x2B90`（物种/地图/等级/4 招式/概率/剩余天数等）、`gabbyAndTyData@0x2BA4`（含两个 bitfield 字节 `valA_5:3` / `valB_4:4`）、四组 `easyChat*[6]@0x2BB0..0x2BDF`。
  - `mail[16]@0x2BE0`（每项 `0x22`：`words[9] / playerName[8] / trainerId u32 / species u16 / itemId u16`）、`unlockedTrendySayings[5]@0x2E20`、`padding@0x2E25`、`OldMan@0x2E28`（`id + raw[63]`）、`dewfordTrends[5]@0x2E68`（含 7/7/1/1 位域）、`contestWinners[13]@0x2E90`（每项 `0x20` 全字段 + `monName/trainerName` 固定文本）。
  - `externalEventData@0x31B3`（20B packed：`unknown1[7]`、coupons 位域 word1/word2、`unknown4[5]`）、`externalEventFlags@0x31C7`（21B packed：`usedBoxRS:1 / boxRSEggsUnlocked:2 / padding:5`，修正 padding 掩码 `0xFC→0xF8`）、`EnigmaBerry@0x31F8`（Berry2 0x1C + `itemEffect[18]` + `holdEffect/holdEffectParam/checksum`）。
  - `mysteryGift@0x322C`（`0x36C`：`newsCrc / WonderNews(0x1BC) / cardCrc / WonderCard(0x14C 全字段含 8 段文本) / cardMetadataCrc / WonderCardMetadata(0x24, 2×7 stampData) / questionnaireWords[4] / WonderNewsMetadata(位域+berry+padding) / trainerIds[2][5]`）。
  - `unused_3598[0x180]`、`ramScript@0x3728`（0x3EC：checksum/地图/`script[995]`/padding）、`recordMixingGift@0x3B14`（0x10）、`lilycoveLady@0x3B58`（`id + raw[63]`）、`registeredTexts[10][21]@0x3C88`、`unused_3D5A[10]`、`TrainerHillTimes[4]@0x3718`（由 3 扩为 4 模式）、`TrainerHillSave@0x3D64`（补 `unused@0x3D6D` / `flags u16@0x3D6E`）、`WaldaPhrase@0x3D70`（colors/text/iconId/patternId/patternUnlocked/padding）。
- **固定文本与 GBA 字符修正**：新增 `_put_decoded_text / _write_decoded_text / _put_decoded_text_lines / _write_decoded_text_lines`，解码固定长度 GBA 文本时同时比较规范重编码，原始字节不同则追加 `<key>_raw`（base64）保留并优先写回；`decode_gba_name` 将 `0x00` 视为空格（而非终止符）并去除尾部空格，修复真实存档 14 个箱子名 `BOX 1..13` 被截成 `BOX` 的 47 字节 Storage 区差异；`decode_box_mon` 空昵称不再回退物种名。
- **主世界透传**：`overworld.gd` 新增 `_sav_sb1_extras / _sav_bag_snapshot`；`_apply_save_document` 记录上述全部 SaveBlock1 其余区段、完整槽位与全量统计（以及 `trainer_hill* / trainer_name_records / link_battle_records / gift_ribbons / roamer / registered_item / saved_music / weather* / flash_level / map_layout_id`），`_save_build_payload` 原样透传；运行期背包与导入快照一致时保留 `bag_slots`（含空槽残值），改动后回退按当前背包重排；新游戏重置。
- **验证**：
  - 真实 `/tmp/real_rom.sav`：`import_sav → export_sav` 后按页脚 id/counter 选槽拼出 14 个逻辑扇区 payload 与原档逐字节比对 **0 差异**（SaveBlock1 原 718B→0，PokemonStorage 箱子名 47B→0；扇区 30/31 尾部两物理扇区保持一致）；仅页脚 `counter` 9→10 变化。
  - `tests/test_save_sav.gd` 扩充到 **114 PASS / 0 FAIL**：新增 mapView/rematch、TVShows[5]/PokeNews/Outbreak、GabbyAndTy/EasyChat/Mail、Trend/OldMan/ContestWinner、ExternalEventData/Flags、EnigmaBerry/MysteryGift 嵌套、unused_3598/RamScript/RecordMixingGift/LilycoveLady/RegisteredTexts/Walda、gameStats 全 64 项 XOR、bag_slots 空槽残留密文 `0xA117`、TrainerHillTimes[3]/TrainerHill flags、空昵称保留、导入→重导出 SaveBlock1 `0x3D88` 全字节一致、overworld 透传断言。
  - 回归全绿：`test_save.gd` 43、`test_save_restart.gd -- write/-- read` 2+7、`test_vm.gd` 450、`test_export.gd` 2002、`xvfb test_gyms.gd` 64、`xvfb full_playthrough2.gd` 38 SNAPS / 0 FAIL。
  - mGBA + 真实 pokeemerald BPEE ROM 加载 `/tmp/real_roundtrip.sav`（新建重导出档）实机确认主菜单 CONTINUE 与 LittlerootTown 玩家 BRENDAN / NPC 正常显示。

## 2026-12-19（五十九）：对象事件逐字段建模与扇区 30/31（Trainer Hill / Recorded Battle）补齐

- **需求**：“把没建模的扇区和对象事件逐字段补上”——将 `SaveBlock1.objectEvents[16]`（`@0xA30`，16×0x24）与 `objectEventTemplates[64]`（`@0xC70`，64×0x18）从 base64 原字节保留改为逐字段字典编解码；同时补齐此前未建模的特殊扇区 30（Trainer Hill Challenge）与扇区 31（Recorded Battle），并保持对旧文档 base64 字符串/字节数组的兼容。
- **结构核对（pokeemerald 源码 + ARM 静态布局探针，`/tmp/layout_oe.c`）**：
  - `ObjectEvent` 0x24：标志位 u32 @0x00（byte0 `active/single_movement_active/trigger_ground_effects_on_move/trigger_ground_effects_on_stop/disable_covering_ground_effects/landing_jump/held_movement_active/held_movement_finished`；byte1 `frozen/facing_direction_locked/disable_anim/enable_anim/inanimate/invisible/off_screen/tracked_by_camera`；byte2 `is_player/has_reflection/in_short_grass/in_shallow_flowing_water/in_sand_pile/in_hot_springs/has_shadow/sprite_anim_paused_backup`；byte3 `sprite_affine_anim_paused_backup/disable_jump_landing_ground_effect/fixed_priority/hide_reflection/flags_padding`）、`sprite_id@4 / graphics_id@5 / movement_type@6 / trainer_type@7 / local_id@8 / map_num@9 / map_group@10 / current_elevation:4|previous_elevation:4@0x0B`、`initial/current/previous coords`（6×s16）、`facing_direction/movement_direction/range_x/range_y` u16 位域 @0x18、`field_effect_sprite_id@0x1A / warp_arrow_sprite_id@0x1B / movement_action_id@0x1C / trainer_range_berry_tree_id@0x1D / current_metatile_behavior@0x1E / previous_metatile_behavior@0x1F / previous_movement_direction@0x20 / direction_sequence_index@0x21 / player_copyable_movement@0x22 / padding@0x23`。
  - `ObjectEventTemplate` 0x18：`local_id@0 / graphics_id@1 / kind@2 / padding1@3 / x s16@4 / y s16@6 / elevation@8 / movement_type@9 / movement_range_x:4|movement_range_y:4|padding2@0x0A / trainer_type@0x0C / trainer_range_berry_tree_id@0x0E / script@0x10 u32 / flag_id@0x14 / padding3@0x16`。
  - 特殊扇区无普通页脚（id/checksum/signature/counter）：整扇区首 4 字节写哨兵 `SPECIAL_SECTOR_SENTINEL=0xB39D`，随后从 +4 起存 4092B payload（`TryWriteSpecialSaveSector` / `_write_special_sector`、`_read_special_sector_src`）。
  - 扇区 30 `TrainerHillChallenge`（payload 4092B）：header `num_trainers@0 / unused1@1 / num_floors@2 / padding@3 / checksum u32@4`、`floors[4]@8`（`checksum = CalcByteArraySum(floors, 4*0x3B8)`）；`TrainerHillFloor` 0x3B8：`trainer_num1@0 / trainer_num2@1 / padding u16@2 / trainers[2]@4 / map@0x294`；`TrainerHillTrainer` 0x148：`name[11] / facility_class / unused u32 / speech_before[6] / speech_win[6] / speech_lose[6] / speech_after[6] / mons[6]`；`BattleTowerPokemon` 0x2C：`species u16 / held_item u16 / moves[4] u16 / level / pp_bonuses / evs[6] / ot_id u32 / ivs u32（hp:5 attack:5 defense:5 speed:5 sp_attack:5 sp_defense:5 gap:1 ability_num:1）/ personality u32 / nickname[11] / friendship`；`TrainerHillFloorMap` 0x124：`metatile_data[256] / collision_data[16] u16 / trainer_coords[2] / trainer_directions / trainer_ranges`。
  - 扇区 31 `RecordedBattleSave` 0xF80：`playerParty[6]`/`opponentParty[6]`（每个 100B `struct Pokemon`，含 status@80 / level@84 / mail@85 / hp..sp_defense@86..98）、`playersName[4][8] / playersGender[4] / playersTrainerId[4] u32 / playersLanguage[4] / rngSeed u32 / battleFlags u32 / playersBattlers[4] / opponentA / opponentB / partnerId / multiplayerId / lvlMode / frontierFacility / frontierBrainSymbol / battle_scene:1|text_speed:3|options_padding:4 / AI_scripts u32 / recordMixFriendName[8] / recordMixFriendClass / apprenticeId / easyChatSpeech[6] u16 / recordMixFriendLanguage / apprenticeLanguage / battleRecord[4][664] / checksum u32`（前 3964B 字节和；`battleFlags != 0` 且非 invalid 才有效）。
- **实现**：
  - `scripts/save_binary.gd`：新增常量与 `_byte_sum / _write_name_if / _resolve_species_id / _resolve_move_id / _resolve_item_field / _move_field_from_id / _item_field_from_id`；`_decode_object_event / _encode_object_event / _encode_object_events`、`_decode_object_event_template / _encode_object_event_template / _encode_object_event_templates`；扇区 30 的 `_decode/_encode_battle_tower_mon`、`_decode/_encode_trainer_hill_trainer`、`_decode/_encode_trainer_hill_floor_map`、`_decode/_encode_trainer_hill_floor`、`_decode_trainer_hill_challenge / _encode_trainer_hill_challenge`；扇区 31 的 `_decode/_encode_recorded_mon`、`_decode_recorded_battle / _encode_recorded_battle`；`_write_special_sector / _read_special_sector_src`。`_build_blocks` 输出对象事件/模板逐字段（旧 base64 / 原字节数组仍兼容）并在文档含 `TrainerHillChallenge / RecordedBattle` 时生成对应 payload；`export_sav` 写物理扇区 30/31 并返回 `trainer_hill_challenge_written / recorded_battle_written`；`_decode_sb1` 将两区非全 0 解码为逐字段数组写到 `SaveBlock1` 与文档顶层；`import_sav` 读取哨兵并从 payload 还原 `TrainerHillChallenge / RecordedBattle`（摘要新增两项）。
  - `scripts/overworld.gd`：对象事件/模板成员放宽为无类型（支持逐字段数组/字典/旧 base64 字符串），新增 `_sav_trainer_hill_challenge / _sav_recorded_battle`；`_save_build_payload` 同图保存时按类型深拷贝写回两区并透传扇区 30/31；`_apply_save_document` 恢复四者；新游戏重置；换图丢弃旧对象事件并强制 `continue_game_warp=true`。
- **测试**：`tests/test_save_sav.gd` 改用逐字段对象事件/模板构造并新增扇区 30/31 构造、哨兵/padding/字节和校验/字段落盘偏移、导入解码、导入→重导出扇区 30/31 逐字节一致、overworld 透传与换图丢弃断言——**97 PASS / 0 FAIL**；回归全绿：`test_save.gd` 43、`test_save_restart.gd` 2+7、`test_export.gd` 2002、`test_vm.gd` 450、`xvfb test_gyms.gd` 64、`xvfb full_playthrough2.gd` 38 SNAPS / 0 FAIL。
- **实机/字节核对**：真实 BPEE ROM 存档 `/tmp/real_rom.sav` 经 `import_sav → export_sav → import_sav`，`objectEvents@0xA30` 与 `objectEventTemplates@0xC70` 与原始存档逐字节一致（合法解码出 5 个活动 ObjectEvent 与 64 个模板，模板 0 为 Littleroot NPC）；mGBA + 真实 ROM 加载重导出存档主菜单 `CONTINUE / BRENDAN / 0:04 / POKéDEX 239 / BADGES 8`，进入 `LITTLEROOT TOWN` 正常显示玩家与 NPC。真实存档未写入扇区 30/31（全 0），其格式由原版源码 + ARM 布局探针 + 人工构造往返测试验证。
- **仍保留边界**：真实存档 `SaveBlock1` 往返仍余 718 字节差异，来自仍未建模的 TV/邮件/玩家房间装饰/PokeNews/GabbyAndTy/EasyChat/TrendySayings/OldMan/DewfordTrends/ContestWinners/重赛表/BerryBlender 记录/externalEvent/EnigmaBerry/MysteryGift/RamScript/recordMixingGift/LilycoveLady/registeredTexts/WaldaPhrase 等字段；扇区 30/31 尚未在真实 ROM 内实际生成后回读。

## 2026-12-19（五十八）：mGBA + 真实 pokeemerald ROM 实机验证与存档未建模字段补齐

- **需求**：“实机验证一下，把没建模的字段补上”——在真实 BPEE ROM（mGBA/libmgba）上验证项目导出 `.sav`、真实 ROM 游戏内存档经项目导入再导出的完整链路；补上 `save_binary.gd` 中此前以 0 填充/跳过的 `SaveBlock1 / SaveBlock2` 字段并写测试回归。
- **实机环境**：pokeemerald `make -j5 MODERN=1` 产出 16 MiB `pokeemerald_modern.gba`（BPEE）；libmgba 0.10.2 + 新工具 `tools/mgba_harness.c`（交叉编译说明见文件头：`gcc tools/mgba_harness.c -o /tmp/mgba_harness -lmgba -lm`）——无头运行真实 ROM、脚本化按键 `wait/press/shot/dump`、从 libmgba 保存 128 KiB 卡带镜像（`savedataClone` 返回 0 时回退读 `GBASavedata.vf`）。
- **实机验证结果**：
  1. 项目导出 `.sav` → 真实 ROM 主菜单 `CONTINUE`：`PLAYER BRENDAN / TIME 0:02 / POKéDEX 239 / BADGES 8`；按 A 进入 `LITTLEROOT TOWN`，画面含玩家 BRENDAN 与 NPC（`screenshots/311_sav_real_rom_continue.png`、`312_sav_real_rom_littleroot.png`）。
  2. 真实 ROM 游戏内菜单 `SAVE` 覆盖保存 → 产出 128 KiB `.sav`（槽 counter 8/9，最新槽 2）：`import_sav` 成功解析——`BRENDAN / tid 571300412 / LittlerootTown (10,8) / ¥999999 / 队伍 6 / PC 233 / 图鉴 seen 278 owned 239 / HOF 1 队 / options raw=1 / localTime 10:02:16 / play_time 0:04:26 / records{trades1, trainers_defeated854, caught_total138, contests_won20, game_clear, game_clear_count1, pokeblocks_made10, steps2} / frontier 连胜 tower57 其余 3 / registered ITEM_NONE`。
  3. 该档 `export_sav` 重导出 → 真实 ROM 主菜单正常（`TIME 0:04`），但读档后进图只有地图、没有玩家/NPC（问题定位见下）。
- **根因（原版读档路径）**：原版正常存档 `specialSaveWarpFlags = 0`（`CONTINUE_GAME_WARP` 未置位）→ `CB2_ContinueSavedGame` 走 `CB2_ReturnToField` + `InitMapFromSavedGame()` + `LoadSaveblockObjEventScripts()`，**不会**调用 `LoadObjEventTemplatesFromHeader()`；玩家与 NPC 由存档内的 `SaveBlock1.objectEvents @0xA30`（16×36B=0x240）与 `objectEventTemplates @0xC70`（64×24B=0x600）生成（`TrySpawnObjectEvents` / `GetObjectEventTemplateByLocalId` 读存档模板）。项目此前将这两区置 0，且新游戏/项目自存档固定 `continue_game_warp=true`（走 `CB2_LoadMap → LoadMapFromWarp → LoadObjEventTemplatesFromHeader` 从地图头重载模板），所以只有项目自造档能在真实 ROM 显示人物，真实 ROM 存档往返后人物消失。
- **实现**：
  - `scripts/save_binary.gd`：新增 `_slice_b64 / _all_zero / _write_raw_bytes`；`_decode_sb1` 在 `objectEvents@0xA30` / `objectEventTemplates@0xC70` 非全 0 时输出 base64 原字节到 `SaveBlock1` 与文档顶层的 `object_events / object_event_templates`；`_build_blocks` 支持 base64 字符串或字节数组回写两区（截断到 0x240 / 0x600）。
  - `scripts/overworld.gd`：新增 `_sav_object_events / _sav_object_event_templates / _sav_object_map / _continue_game_warp`；`_apply_save_document` 从 `SaveBlock2.special_save_warp_flags` 与 `SaveBlock1` 记录；`_save_build_payload` 仅在仍停留导入来源地图且持有原模板时写回原字节并保持 `continue_game_warp`（真实存档为 false）；换图/无原模板（含新游戏）强置 `continue_game_warp=true`、不写旧对象字节，让真实 ROM 从地图头重载；新游戏重置上述成员。
  - 配合上一段已完成并在本阶段验证的扩展字段建模（`data/save_constants.json` 新增 `berry_trees` 89 / `decorations` 121 / `decoration_categories` 121）：
    - `SaveBlock2`：`options`（`@0x13 button_mode`、`@0x14 u16` 位域 text_speed/window_frame/sound/battle_style/battle_scene_off/map_zoom，缺省 0x0001）、图鉴 order/mode/national_magic/unknown2/unown_personality/spinda_personality/unknown3、`localTimeOffset@0x98`（写两份含 `@0xA0`）、`gcnLinkFlags@0xA8`、`berryPowder@0x1F4`（XOR key）、`BattleFrontier` BP/卡片 BP/对战计数 `@0xEB8/0xEBA/0xEBC` 与 7 设施连胜（tower@0xCE0×8、dome@0xD0C×4、palace@0xDC8×4、arena@0xDDA×2、factory@0xDE2×4、pike@0xE04×2、pyramid@0xE1A×2）。
    - `SaveBlock1`：`savedMusic@0x2C / weather@0x2E / weatherCycleStage@0x2F / flashLevel@0x30 / mapLayoutId@0x32`、`registeredItem@0x496`、`pcItems[50]@0x498`（quantity 原版不加密）、`pokeblocks[40]@0x848`（color/spicy/dry/sweet/bitter/sour/feel）、`berryTrees[128]@0x169C`（berry/stage+stopGrowth/minutes/yield/regrowthCount/watered1..4 位）、`secretBases[20]@0x1A9C`（owner/tid/language/registry/decorations[16]/decorationPositions[16]）、装饰库存 8 类紧凑数组（desks/chairs/plants/ornaments/mats/posters/dolls/cushions）、`DayCare@0x3030`（2×DaycareMon 0x8C：BoxPokemon + DaycareMail + steps；`offspringPersonality@0x118` 蛋标记 `0xA5000001 | species<<8`；`stepCounter@0x11C`）、`linkBattleRecords@0x3150`（5 条 + languages）、`giftRibbons@0x31A8`、`roamer@0x31DC`、`trainerHillTimes@0x3718`、`trainerNameRecords[20]@0x3B98`、`trainerHill@0x3D64`、`gameStats` 扩展（berries_planted/hatched_eggs/evolved_pokemon/contests_entered/ribbons_received、link_draws）、以及本次 `objectEvents / objectEventTemplates` 原字节保留；`_decode_sb1` 同步解码回 `systems / records / SaveBlock1`，摘要新增 `pc_items/decorations/berries/pokeblocks/daycare_mons/daycare_egg/frontier_bp`。`overworld.gd` 存档载荷与 `_apply_save_document` 接入 VM `pc_items / decorations`。
- **复验**：修复后重新 `import_sav(/tmp/real_rom.sav) → export_sav(counter=10)`（`specialSaveWarpFlags=0` + 原对象事件/模板字节），真实 ROM 主菜单 `CONTINUE / BRENDAN / 0:04 / 239 / 8` → 进入 `LITTLEROOT TOWN` 正常显示玩家 BRENDAN 与 NPC（重拍 `screenshots/313_sav_real_rom_roundtrip_continue.png`、`314_sav_real_rom_roundtrip_littleroot.png`）。
- **测试**：`tests/test_save_sav.gd` 新增对象事件/模板原字节落盘与解码往返、`sf=0x00`、`_apply_save_document` 记录与 `_save_build_payload` 同图保留 / 换图丢弃强制 continue warp 用例——**86 PASS / 0 FAIL**；回归全绿：`test_save.gd` 43、`test_save_restart.gd` 2+7、`test_export.gd` 2002、`test_vm.gd` 450、`xvfb test_gyms.gd` 64、`xvfb full_playthrough2.gd` 38 SNAPS / 0 FAIL。
- **仍保留边界**：`SaveBlock1` 的 TV 节目 / 邮件 / 玩家房间装饰与位置 / PokeNews / GabbyAndTy / EasyChat / TrendySayings / OldMan / DewfordTrends / ContestWinners / 重赛表 / BerryBlender 记录 / externalEvent / EnigmaBerry / MysteryGift / RamScript / recordMixingGift / LilycoveLady / registeredTexts / WaldaPhrase、扇区 30（Trainer Hill 独立扇区）/ 31（Recorded Battle）仍未建模；`objectEvents` 未逐字段解析（以原始字节保留）；项目从零新档不写对象事件字节（依赖 `continue_game_warp=true` 由 ROM 按地图头加载）；卡带无朝向/PP/RNG、读档朝南（前条）。

## 2026-12-19（五十七）：原版 encryptionKey 加密与 GBA 128 KiB 卡带存档（.sav）互通

- **需求**：把上一阶段列出的两块边界一起做了——原版 `encryptionKey` 加密机制、与原版 GBA 卡带 128 KiB 存档（`.sav`）二进制互通。
- **原版机制核对（`/tmp/pokeemerald`）**：
  - 128 KiB Flash = 32 扇区×`0x1000`（3968B 数据 + 128B 页脚：`u16 id @0xFF4`、`u16 checksum @0xFF6`、`u32 signature @0xFF8 = 0x08012025`、`u32 counter @0xFFC`）；双存档槽 14 扇区/槽（槽 0=物理 0–13，槽 1=物理 14–27；原版写入时用 `gLastWrittenSector` 在槽内轮转物理位置、读取时按页脚 `id` 映射，导出采用规范顺序 `sid + 14*(counter%2)`，导入兼容任意物理排列），扇区 0=`SaveBlock2`(0xF2C)、1–4=`SaveBlock1`(0x3D88)、5–13=`PokemonStorage`(0x83D0)、28–29=`HallOfFame`、30 Trainer Hill / 31 Recorded Battle 未用。
  - `CalculateChecksum(data,size)`：按小端 u32 累加 `size/4` 个 word，返回 `((sum >> 16) + sum) & 0xFFFF`；`HandleWriteSector` 校验和只覆盖逻辑尺寸（`SaveBlock1` 末扇区 3848B、Storage 末扇区 2000B）；`GetSaveValidStatus` 要求 14 扇区签名+编号合法且校验和一致，选 `counter` 较大槽。
  - `encryptionKey`（`SaveBlock2 @0xAC`）：`MoveSaveBlocks_ResetHeap` 生成 `(Random()<<16)+Random()` 新密钥并 `ApplyNewEncryptionKeyToAllEncryptedData`（重加密=`^=oldKey; ^=newKey`），调用点为地图加载 `ResetMirageTowerAndSaveBlockPtrs`（`DoMapLoadLoop`）与 `CB2_InitBattle`；新游戏 `NewGameInitData` 置 0。加密字段：`SaveBlock1.money` u32、`coins` u16、背包五口袋 `ItemSlot.quantity` u16、`gameStats[64]` u32、`SaveBlock2.BerryCrush.berryPowderAmount` u32（0x1F4）、`BoxPokemon.secure` 48B（四 12B 子结构按 `personality % 24` 的 `SUBSTRUCT_ORDER` 排列后每个 u32 `^= personality ^ otId`）。
  - `BoxPokemon` 80B / `Pokemon` 100B：`personality@0 / otId@4 / nickname[10]@8 / language@0x12(2=ENGLISH) / flags@0x13(bit0 BadEgg, bit1 hasSpecies, bit2 isEgg) / otName[7]@0x14 / markings@0x1B / checksum@0x1C(四子结构 24 个 u16 之和) / unknown@0x1E / secure[48]@0x20`；队伍追加 `status@0x50 / level@0x54 / mail@0x55 / hp@0x56 / maxHP@0x58 / attack@0x5A / defense@0x5C / speed@0x5E / spAttack@0x60 / spDefense@0x62`。
  - 常量导出：新增 `tools/export_save_constants.py` 从 `include/constants/{flags,vars,game_stat,opponents}.h` 与 `data/maps/map_groups.json` 生成 `data/save_constants.json`：**1462 flags / 263 vars / 52 game_stats / 856 trainers / 518 maps**（`flags_count=2400` 位=300B，训练家旗标区 `0x500..0x85F` 映射 `TRAINER_FLAG:<训练家名>` 并兼容 `TRAINER_FLAG:TRAINER_<名>`）。
- **实现（新增 `scripts/save_binary.gd`，约 1400 行）**：
  - **导出 `export_sav(doc, opts) -> {bytes(128 KiB), size, counter, slot, backup_slot, encryption_key, hof_written}`**：由 JSON 文档构造 `SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame` 字节块——`SaveBlock2` 姓名 GBA 字符集 8B、性别、`special_save_warp_flags`（`CONTINUE_GAME_WARP=1<<0`、`CHAMPION_SAVEWARP=1<<7`）、训练家 ID、游戏时间、图鉴 `owned/seen` 各 52B 位图（`(national_dex-1)/8` 位）、时钟 `Time @0x98`、`encryptionKey @0xAC`、`berryPowderAmount @0x1F4`；`SaveBlock1` 坐标/WarpData（地图名经 `save_constants.json` 映射 group/num）、队伍 6×100B（经验由等级按成长曲线换算、能力由 `BreedingCalc.calc_stats` 计算）、加密 money/coins、背包五口袋（items 30 / key 30 / balls 16 / tmhm 64 / berries 46，按原版 id 排序）、`seen1/seen2` 与 SaveBlock2 位图同步、旗标 300B、变量 256×u16（0x4000..0x40FF）、gameStats 64×u32（steps/trainers_defeated/caught_total/contests_won/pokeblocks_made/trades/link_wins/link_losses/game_clear_count）；`PokemonStorage` 当前箱 + 14×30×80B 宝可梦 + 14 箱名 9B + 壁纸；`HallOfFame` 50 队×6 只×20B（`tid/personality/species:9|level:7/nickname[10]`，无 teams 且已通关时用当前队伍生成第 1 队）。
  - 扇区写入：每扇区数据 + 逻辑尺寸校验和页脚；`counter%2` 选物理槽；`opts.backup` 记录写入另一物理槽（`counter-1`，使用备份自身密钥）；`opts.encryption_key` 可覆盖文档密钥（模拟密钥轮换/重加密）；殿堂扇区 28/29 按 `HandleWriteSectorNBytes` 写 `id=CalculateChecksum(data,3968) / checksum=0 / signature / counter=0`。
  - **宝可梦编解码 `encode_box_mon / decode_box_mon / encode_party_mon / decode_party_mon`**：GBA 字符集昵称/OT 名、EV/IV/选美五维/sheen/亲密度/蛋/闪光（`(otid_hi^otid_lo^pid_hi^pid_lo)<8`）/性格 `pid%25`、招式名（`names.json` ↔ 原版招式 ID）、携带物、缎带位字（5 类选美缎带 3bit 最高级 + 单缎带位 15..26，含 `CHAMPION_RIBBON` 等）、meta（地点/等级/球种/OT 性别/蛋位/特性位）；四逻辑子结构按 `SUBSTRUCT_ORDER[pid%24]` 放置并 `XOR (pid^otid)`，校验和按 24 个 u16 之和；解码时检查校验和、按逆排列还原并重建可入队宝可梦字典（含 `species/level/personality/ot_id/shiny/evs/ivs/ribbons/nature/moves/item/hp` 等）。
  - **导入 `import_sav(bytes) -> {ok, data(JSON 语义文档), slot, counter, slots, player_name, ..., encryption_key, coins, hof_teams}`**：尺寸必须 128 KiB（否则 `bad_size`）；两槽逐扇区验签/编号/校验和，完整 14 扇区才有效；`counter` 大者优先；全 0 → `empty`，均坏 → `corrupt`；解密并还原姓名/性别/ID/时间/图鉴（`SaveBlock2.seen & SaveBlock1.seen1 & seen2` 三者一致才算 seen，owned 需与 seen 一致）、坐标与地图（由 group/num 反查）、队伍、背包（道具 ID → 项目键）、variables（0x4000 起非零）、flags（训练家位还原 `TRAINER_FLAG:<名>`）、gameStats 记录、PC 14×30、殿堂队伍、`encryption_key`；输出可直接交给 `_apply_save_document / normalize_state`。
- **接入项目**：
  - `scripts/game_systems.gd`：`generate_encryption_key`（非零 32 位）、`sav_path_for`（`save_N.json ↔ save_N.sav`）、`write_sav_file`（临时文件+原子替换）、`read_sav_file`、`has_valid_save`（JSON 主/备 或 .sav / 伴随 .sav）、`import_sav_to_json`、`list_saves` 为 JSON 槽补 `has_sav/sav_path` 并把仅存在的 `save_N.sav` 以 `from_sav:true` 纳入列表。
  - `scripts/overworld.gd`：新增 `_encryption_key`、`_ensure_encryption_key / _rotate_encryption_key`；`start_map` 与 `_enter_battle` 按原版地图加载 / 战斗初始化轮换密钥；`system_new_game` 归零密钥；`_save_build_payload` 写入 `SaveBlock2.encryption_key`、`SaveBlock1.coins`、`HallOfFame.teams`；`_apply_save_document` 恢复密钥、coins、殿堂队伍；`GameClear` 追加当前队伍到 `_gs.hall_of_fame`（最多 50 队，满移最旧）；`system_save_game` 成功后同步导出同名 `.sav`（counter 与 JSON 一致，旧主档 `.bak` 进备份物理槽），返回 `sav_ok / sav_path / sav_bytes / sav_slot / sav_backup_slot / hof_written`；新增 `system_export_sav / system_import_sav / system_load_sav`；`system_load_game` 支持直接读 `.sav` 及 JSON 缺失时回退同名 `.sav`。
  - `scripts/birch_speech.gd`：主菜单有存档判定改用 `has_valid_save`（仅有 `.sav` 也可 CONTINUE，随后经 `overworld_load_save → system_load_game` 读档）。
- **验证**：
  - 新增 `tests/test_save_sav.gd`：**50 PASS / 0 FAIL**——128 KiB/14 扇区页脚 id/signature/counter、逻辑尺寸校验和（3848/2000 末扇区）、空槽全 0、密钥非零且写入 0xAC/berryPowder、money/coins/背包/gameStats/宝可梦 secure 子结构排列+XOR+校验和、GBA 语言字节、殿堂扇区 28/29 `id=checksum` 及队伍解码；`export_sav` 密钥轮换（密文字段差分=oldKey^newKey、明文姓名不变）、导入还原全字段与 `normalize_state`；双槽写入/主槽单扇区损坏自动回退备份槽/双槽坏 `corrupt`/全 0 `empty`/改尺寸 `bad_size`；berryPowder 4321 与 2 队殿堂往返；运行链路二次存档轮换密钥+双槽备份、伴随 `.sav` 主槽损坏回退、`start_map` 轮换密钥、删除 JSON 后主菜单 CONTINUE 经 `.sav` 读档恢复、`system_import_sav / system_export_sav / has_valid_save / list_saves`。
  - 回归全绿：`tests/test_save.gd` **43 PASS / 0 FAIL**；`tests/test_save_restart.gd -- write` **2 PASS** / `-- read` **7 PASS**；`tests/test_export.gd` **2002 PASS / 0 FAIL**；`tests/test_vm.gd` **450 PASS / 0 FAIL**；`tests/test_gyms.gd` **64 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **38 SNAPS / 0 FAIL**。
- **已知边界**：按 pokeemerald 结构生成/解析，但未在实机 / mGBA+ROM 上启动验证；`SaveBlock1` 未建模字段（ObjectEvent、树果、秘密基地、TV、邮件、混合记录、Trainer Hill 等）以 0 填充，扇区 30/31（Trainer Hill / Recorded Battle）不写；`SaveBlock2.BattleFrontier` 块不写；项目扩展系统状态（树果地、培育屋、选美历史、开拓区、渡轮、Safari 等）不跨 `.sav` 携带；卡带无朝向/招式 PP 列表/RNG，读档朝向默认南（`DIR_S=1`）、招式只保留招式名、RNG 重新随机；背包按原版口袋容量导出，超出（如 Items 口袋 >30 种）按原版 id 排序截断；`.sav` 与 JSON 双写，JSON 仍是主存档格式（校验和/备份/.bak 回退不变）。

## 2026-12-19（五十六）：存档结构（v2 分区 / 校验和 / 备份）与启动流程、跨进程读档、通关存档验证

- **需求**：存档结构是否与原版完全一致；存档创建流程和启动流程是否正常；游戏是否能在每次重启后正确读取存档；通关流程对存档的操作是否正常。
- **与原版结构对比结论**：
  - 原版（`/tmp/pokeemerald` `include/save.h` / `src/save.c`）：128 KiB Flash，扇区 `0x1000`（3968 字节数据 + 128 字节页脚 `id/checksum/signature=0x08012025/counter`）；Slot1 0–13（`SaveBlock2` 扇区 0、`SaveBlock1` 1–4、`PokemonStorage` 5–13）、Slot2 14–27、28–29 `HallOfFame`、30 `Trainer Hill`、31 `Recorded Battle`；`SaveBlock2` 0xF2C、`SaveBlock1` 0x3D88、`PokemonStorage` 14 箱×30；`GetSaveValidStatus` 校验签名 / 校验和并按 `saveCounter` 选新槽，`CalculateChecksum` 按小端 u32 累加折半 u16。
  - 本项目：仍为 `user://saves/save_N.json` 的 **JSON 语义快照**，不是原版 Flash 扇区二进制镜像（无 128 字节扇区页脚逐字节布局、无 `encryptionKey` / 扇区轮转，校验和作用于 JSON 字节而非 C 结构体内存）。本轮把负载按原版分区 `SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame` 命名组织，并补齐原版口径校验和、单调 counter、`.bak` 双份回退、`.tmp` 原子替换，顶层保留兼容镜像键。
- **存档读写（`scripts/game_systems.gd`）**：
  - 常量 `SAVE_MAGIC = "HOENN_SAVE"`、`SAVE_VERSION = 2`、`SAVE_BACKUP_SUFFIX = ".bak"`；`save_checksum(doc)` 删除 `checksum`、递归按键排序后序列化 UTF-8 字节，按 4 字节小端 u32 累加（末尾不足补 0），`((total >> 16) + total) & 0xFFFF`。
  - `_read_save_file`：校验 `magic`、`version`（>2 返回 `bad_version`）、v2 必须含 `checksum` 且等于重算值（否则 `bad_checksum`）；v1（无校验和）仍可读。
  - `write_save`：扫描主档与 `.bak` 取最大 `counter + 1`、写 `saved_at` 与 `checksum`，先写 `.tmp` → 主档有效时把旧主档复制到 `.bak`（主档已损坏时不覆盖旧 `.bak`）→ 删除旧主档并原子重命名；返回 `{ok,path,bytes,counter,checksum}`（失败 `open_failed` / `rename_failed`）。
  - `read_save`：主档无效且 `.bak` 有效时回退备份并标记 `from_backup=true / fallback_error`；`delete_save` 同时清理 `.json / .bak / .tmp`；`list_saves` 仅列有效主档并附 `counter / version / has_backup`。
- **存档创建与读档（`scripts/overworld.gd`）**：
  - `_save_build_payload`：`SaveBlock2`（`player_name / player_gender / player_trainer_id / play_time / pokedex / frontier / special_save_warp_flags{continue_game_warp:true, champion_savewarp} / rng_state`，RNG state 以字符串保存避免 JSON double 丢失 64 位精度）；`SaveBlock1`（`map / x / y / dir / vars / flags / party / bag / money / starter_choice / systems`，`systems` 去掉 `pokedex` 与 `pc`）；`PokemonStorage`（`current_box / boxes` 14 箱）；`HallOfFame`（`records / flag_game_clear`）；顶层保留旧字段镜像。
  - `system_save_game` 写入成功后同步 `Engine.meta overworld_gs`；`_apply_save_document` 优先读 v2 分区、缺键回退顶层，恢复 `_gs`（pokedex/frontier/pc）、RNG state、完整训练家 ID 与卡面低 16 位、姓名/性别、变量/旗标、队伍、`starter_choice`、冠军存档点（`special_save_warp_flags` 优先，否则 `records.champion_savewarp`）及 VM 的 `player_name/gender/player_trainer_id/money/party/bag/vars/flags`；`system_load_game` 读档后按存档 `x/y/dir` 调 `start_map(..., run_scripts:true)`。
  - 主世界 `_ready` 在 `overworld_new_game` 之后、`start_map_name` 之前新增 `overworld_load_save {slot, path}` 分支，消费 meta 后读档进图。
  - **F5 存档菜单**：主世界按 `F5` 打开原版 `Would you like to save the game?`（YES/NO；`↑↓`/`W S` 移动、`Z/Enter/Space` 确认、`X/Esc/Backspace` 取消）；YES 调 `system_save_game` 并显示 `<名> saved the game.` 或 `Save failed: <err>` 约 120 帧（任意确认键提前清除）；未就绪、起始选择、训练家卡、图鉴、领航员、对话、脚本、选择、淡出、碎岩、跳跃期间禁止打开。
  - **通关自动存档**：`_vm_special_game_clear`（`GameClear`）在真实运行链路（`change_scene_on_close`）且 `auto_save_on_hof` 为真时调用 `system_save_game(1, save_auto_path_override)`，日志记录 `殿堂通关存档成功（counter=N）`。
- **启动流程（`scripts/title_screen.gd` / `scripts/birch_speech.gd`）**：
  - 标题 `PHASE_OUT` 不再直接切开场，改为置 `show_main_menu` meta 后切 `birch_speech.tscn`；`birch_speech.gd` 新增 `ST_MENU` 主菜单状态：`main_menu_items()` 有有效存档时 `["CONTINUE","NEW GAME"]`、无存档仅 `["NEW GAME"]`；`move_main_menu / confirm_main_menu / refresh_main_menu_save / get_main_menu_state`；CONTINUE 写入 `overworld_load_save {slot:1, path}` 并切 `overworld.tscn`（`change_scene_on_start=false` 时停在完成态），NEW GAME 走原 `_enter_intro()` 开场；主菜单按原版绘制标题、白框、红色三角光标、`A: OK` 与黑幕淡入；未设置 meta 时直接实例化仍走旧开场（兼容既有测试）。
- **测试**：
  - 新增 `tests/test_save.gd`：**43 PASS / 0 FAIL**——v2 校验和确定性/键排序稳定、counter 递增、`.bak` 生成、主档 checksum 损坏回退 `.bak`、`delete_save` 清理、v1 兼容；主世界存读档全字段往返与同进程重启；F5 菜单（NO 取消 / YES 写入并提示 / 120 帧后消失 / 对话中禁止）；主菜单启动（有/无存档、CONTINUE 写 meta → 主世界消费读档、直接实例化仍开场）；Hall of Fame 自动存档内容与重启后旗标/缎带/冠军存档点保留。
  - 新增 `tests/test_save_restart.gd`（跨进程两阶段）：`-- write` 正常新游戏链路写 `/tmp/hoenn_restart_save.json`（**2 PASS / 0 FAIL**）；`-- read` 全新进程 `show_main_menu` → CONTINUE → 新 overworld 读档（**7 PASS / 0 FAIL**）：落点 LittlerootTown (10,8) dir=2、完整 ID `0xFBC14E2D` / 卡面 IDNo.20013 / MAY FEMALE、`VAR_RESTART_TEST=4242` / 图鉴旗标 / ¥6789 / `ITEM_SUPER_POTION=3` / 队伍 MUDKIP+RALTS、图鉴 seen=3 own=2、PC 1 只、冠军存档点。
  - 回归：`tests/test_export.gd` **2002 PASS / 0 FAIL**；`tests/test_vm.gd` **450 PASS / 0 FAIL**；`tests/test_gyms.gd` **64 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **38 SNAPS / 0 FAIL**（见下）。
- **已知边界**：JSON 语义快照与原版 128 KiB Flash 二进制不是逐字节兼容格式（不能用 GBA 模拟器 / 原版卡带读取）；未实现 `encryptionKey` 扇区加密、扇区磨损轮转、Trainer Hill / Recorded Battle 独立区与混合存档二进制；v1 旧档无校验和仅结构检查；RNG state 字符串化保存；跨进程测试需依次以独立进程运行 `-- write` 与 `-- read`。

## 2026-12-19（五十五）：研究所对手外观（May 素材）修复 / 八道馆机关与道馆训练家全量验证

- **需求**：研究所领图鉴截图（284）右侧女主角/对手外观不对；测试各道馆内部的机关与普通训练家。
- **对手 / 女主角外观修复（`scripts/script_vm.gd`）**：
  - 原版 `Common_EventScript_SetupRivalGfxId`：玩家 `MALE` 时对手为 `OBJ_EVENT_GFX_RIVAL_MAY_NORMAL`（105，May 绿头巾）；玩家 `FEMALE` 时对手为 `OBJ_EVENT_GFX_RIVAL_BRENDAN_NORMAL`（100）。
  - 根因：`LOCALID_BIRCHS_LAB_RIVAL` 使用 `OBJ_EVENT_GFX_VAR_0`，脚本 VM 的 `_const_value()` 未识别 `OBJ_EVENT_GFX_*` 常量，把哈希值直接写入 `VAR_OBJ_GFX_ID_0`，`overworld._resolve_gfx()` 查不到而回退为 `OBJ_EVENT_GFX_BOY_1`（棕发 Brendan 素材）。
  - 修复：`script_vm.gd` 增加静态 `_gfx_consts` 懒加载 `data/overworld/gfx_ids.json`，将全部 `OBJ_EVENT_GFX_*` 解析为原版编号；重跑全流程并确认 `screenshots/284_pokedex_received.png` 右侧对手已为 May。
- **八道馆机关与训练家（`scripts/overworld.gd` / `scripts/script_vm.gd`）**：
  - **Mauville**：`MauvilleGymPressSwitch / SetDefaultBarriers / DeactivatePuzzle`；开关（`PressedSwitch 518 / RaisedSwitch 517`）驱动光束 / 立柱 / 地板翻转；`OnLoad` 按 `VAR_MAUVILLE_GYM_STATE` 重放开关，`FLAG_MAUVILLE_GYM_BARRIERS_STATE` 置位时 `SetAltBarriers` 覆盖。
  - **Petalburg**：8 房间 12 处滑门 `METATILE_PetalburgGym_SlidingDoor_Frame0..4`（536..540）及 `RoomEntrance_Left/Right`（528/529），`PetalburgGymSlideOpenRoomDoors / UnlockRoomDoors` 与 `OnLoad` 按 7 名训练家击败状态开房（state 6）/ 全开（state≥7），`OnWarp` state=1 令玩家朝北；`warpdoor` 支持变量坐标传送。
  - **Fortree**：8 扇旋转门按原版 `rotating_gate.c` 重算 `GATE_ROT_INFO_N/S/W/E`（`GATE_ROT = (rotDir<<4)|(arm<<1)|longArm`，`ROTATE_ANTICLOCKWISE=1 / CLOCKWISE=2`，`GATE_ARM_NORTH..WEST=0..3`），朝向打包进 `VAR_TEMP_0..3`；`can_move` 中可旋转放行并旋转、否则阻挡，带 8 帧动画绘制。
  - **Mossdeep**：5 色旋转地块（`METATILE_MossdeepGym_YellowArrow_Right=592` 起每色 8 块、前 4 块为右/下/左/上箭头）与 `initrotatingtilepuzzle / moverotatingtileobjects / turnrotatingtileobjects / freerotatingtilepuzzle` 事件；对象按所站箭头位移后按新旧图块差转向；色开关与 `WarpToEntrance(21,6)` 传送。
  - **Sootopolis**：`OnTransition` 置 `VAR_ICE_STEP_COUNT=1`、`OnResume` 设 `STEP_CB_SOOTOPOLIS_ICE`、`OnLoad` 楼梯 metatile；薄冰（525/533）/ 裂纹冰（526）/ 破冰（518）状态机与 `VAR_TEMP_1..A` 行变量按 `bit(x-3)` 记录踩踏；`OnFrame` 在计数 8 / 28 / 67 分别解锁三组楼梯、计数 0 触发 `FallThroughIce` → `warphole` 到 B1F（保持落点坐标）。
  - **Lavaridge**：1F / B1F `TRAINER_TYPE_BURIED` 训练家（`OnTransition SetTrainerTempVars / CheckBuryTrainers` 设 `MOVEMENT_TYPE_BURIED`）、四方向视野、`TRAINER_BATTLE_CONTINUE_SCRIPT + EventScript_CheckTrainerScript` 连续训练家（Cole+Gerald 同时发现、战后回调置 `VAR_TEMP_C` 并清 `VAR_TEMP_B`、Auto 显形）。
  - **连续训练家（无事件脚本）**：`check_trainer_sight()` 将同时命中的后续脚本压入 `_pending_chain_scripts`；`script_vm._trainer_battle` 在无事件脚本且 `HasPendingTrainerScript` 为真时压入 `battle_cont_frames` 并跳 `EventScript_TryGetTrainerScript`，`gotobeatenscript -> int` 弹出下一脚本，最后一名战后弹帧回到第一名 `PostBattle` 对话。
- **本轮修复的真实 bug**：
  - `_layout_for_current()` 在无布局变体时直接返回 `_map_cache` 的字典/数组引用，`_gym_set_tile()` 就地修改 `metatiles` 导致机关图块跨 `start_map` 残留（Petalburg state=6 未开门格仍为 Frame4）；现始终复制 base 及 `metatiles / collisions / elevations` 数组后再套 layout variant 与 `_tile_overrides`。
  - `set_var / set_flag` 只写 `_vars / _flags`，`OnFrame` 前 `_sync_vm_state()` 会用陈旧 `_vm.vars` 覆写（Sootopolis 计数 8 被冲回 2）；现同步写入 `_vm`，OnFrame 分支不再调用陈旧同步而是直接 `_begin_script`。
  - `gotobeatenscript` 原为 `void` 被 `int(call)` 调用报错，改为 `-> int`。
- **测试**：
  - 新增 `tests/test_gyms.gd`（SceneTree 实机加载）：**64 PASS / 0 FAIL**——对手 GFX（MALE→RIVAL_MAY_NORMAL / FEMALE→RIVAL_BRENDAN_NORMAL、`_resolve_gfx`）；Mauville / Petalburg / Fortree / Mossdeep / Sootopolis / Lavaridge 各机关；10 张道馆图 **65 个训练家/馆主脚本**（战斗、旗标、奖金、无卡死）；**50/50** NORMAL/BURIED 训练家视野触发战斗并置旗标。
  - `tests/test_vm.gd` **450 PASS / 0 FAIL**（Cole 断言更新为 PostBattle 续跑、`VAR_TEMP_C==1 && VAR_TEMP_B==0`、调用 `ShouldTryGetTrainerScript`）；`tests/test_export.gd` **2002 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **38 SNAPS / 0 FAIL**（新生成 283 / 284 等截图）。
- **已知简化项**：Fortree 旋转门贴图锚点 / 缩放与 8 帧动画未截图视觉细验，Trick House 旋转门 / 地块未接入；Petalburg 滑门简化为直接写 Frame4；Lavaridge 埋地训练家无感叹号 / 灰烬弹出 / 跳跃动画；Sootopolis 冰面无掉落 / 裂纹动画；重战 special（`ShouldTryRematchBattle / IsTrainerReadyForRematch`）恒 0 不实现重战。

## 2026-12-19（五十四）：图鉴列表对齐 / 研究所入馆 / 八道馆真实交互流程 / 卡面金额与时间核验

- **需求**：图鉴界面木守宫被盖住、当前精灵没在光标上；研究所截图人物跑到房间外；第三张 8 徽章流程是否正常；卡面 TIME 0 与金额是否异常。
- **图鉴主列表修复（`scripts/overworld.gd`）**：
  - 行坐标补原版 `initialVOffset=8`：`y = k * 16 + yoff - 8`，选中行（`k=5`）对齐白色高亮条 `y=72..87`；当前选中精灵与右侧列表高亮行一致。
  - GBA OAM 仿射矩阵是逆缩放：显示缩放 = `gSineTable[data5+64] / 256`（中心 `256/256=1.0`，`data5=±32` 邻居 `181/256≈0.707`）；旧实现 `65536 / sine` 把邻居放大 1.414 倍盖住中心，已修正。
  - 三只精灵改为倒序绘制，低 OAM 索引（上方 `selectedMon-1`）在后绘制位于顶层；新增 `_pdx_draw_tex_clipped(tex, dst, clip)`，把精灵裁剪在白色展示窗 `Rect2(64, 24, 64, 112)` 内，杜绝溢出遮住列表文字/边框。
  - 核对 302 实机图：No.001 TREECKO 在高亮行与展示窗居中，下方 GROVYLE 缩 0.707 后在窗内裁切，不再覆盖中心精灵。
- **研究所领图鉴人物出界（`tests/full_playthrough2.gd`）**：
  - 根因：测试 `start_map("LittlerootTown_ProfessorBirchsLab")` 未指定入口，玩家默认落在房间中心，`GivePokedexEvent` 的 `walk_up × 7` 直接走出 13×13 房间顶部。
  - 现改为真实门口 warp 起点 `{"x": 6, "y": 12, "dir": 2, "run_scripts": true}`，7 步上移后落在 Birch (6,4) 前方 `(6,5)`，`283_pokedex_received_dialog.png` / `284_pokedex_received.png` 玩家在室内。
- **八道馆徽章流程（`tests/full_playthrough2.gd`）**：
  - 各馆改为真实地图 warp 入口 + `run_scripts: true`，执行 `OnLoad / OnTransition / OnWarp`（不再 `run_scripts: false` 跳过地图脚本）。
  - 根因定位：`SootopolisCity_Gym_1F` 在跳过 `OnTransition` 时 `VAR_ICE_STEP_COUNT=0`，帧表命中 `SootopolisCity_Gym_1F_EventScript_FallThroughIce` → `warphole` 导致旧 287 截图全黑；现 `OnTransition` 自动置 `VAR_ICE_STEP_COUNT=1`，画面正常。
  - Petalburg 以 Wally 教程完成态 `VAR_PETALBURG_GYM_STATE=2` 开始，前四馆馆主脚本各自 `addvar +1` 自然累计到 6（NormanBattle），胜利后为 7；Fortree / Mossdeep 不改该状态与原版一致。
  - 玩家移动到馆主面前一格朝北调用 `interact()`，由原版馆主 NPC 的脚本触发战斗/胜利剧情（逐个 `交互=true`），替代直接 `run_script(label)`；八徽章全部获得。
- **金额 / 时间 / POKéDEX 核验**：
  - 8 徽章卡面 `MONEY ¥31400` 符合原版公式：初始 3000 + Route103 劲敌 300 + 八馆主 28100；馆主明细 `ROXANNE_1=1500, BRAWLY_1=1900, WATTSON_1=2400, FLANNERY_1=2900, NORMAN_1=3100, WINONA_1=3300, TATE_AND_LIZA_1=8400（双打×2）, JUAN_1=4600`（`4×末位等级×25`）。测试跳过途中的普通训练家，故金额只有道馆 + 劲敌部分；后续 854 训练家清扫及通关后可达上限 999999。
  - 卡面 `TIME` 为原版 `H:MM`（只显示小时/分钟）：8 徽章截图时实际累计约 9 秒，故显示 `0:00` 属正常；测试随后推进 3600 帧（60 秒）断言总秒数 ≥60 且卡面进位为 `0:01`，最终 0:02。
  - 8 徽章时 `POKéDEX 6` 为测试在领图鉴后直接注入 6 只主力进队伍导致 owned=6（并非计数错误）；全流程真实收集后为 239。
- **验证结果**：`tests/test_export.gd` **2002 PASS / 0 FAIL**；`tests/test_vm.gd` **448 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **38 SNAPS / 0 FAIL**，更新 `screenshots/283、284、286、287、288、302` 等实机截图。

## 2026-12-19（五十三）：图鉴显示 / 金钱与时间增长 / 原版训练家 ID / 训练家卡 POKéDEX 行修复

- **需求**：图鉴显示不对；金钱和时间没有增长；ID 是否用原版算法生成；金钱下面是不是少了一项。
- **金钱下面少的一项 = `POKéDEX` 行**：原版 `src/trainer_card.c::PrintAllOnCardFront` 顺序为 `NAME → IDNo. → MONEY → POKéDEX → TIME → PROFILE PHRASE`，`PrintPokedexOnCard` 仅当 `FLAG_SYS_POKEDEX_GET` 时显示。此前训练家卡只有 NAME / IDNo. / MONEY / TIME；现补 `POKéDEX` 行动态渲染：读取 `_gs.pokedex.owned`（`FLAG_SYS_NATIONAL_DEX` 开启时取全国 owned 计数，否则取丰缘 owned 计数，上限 999），不再使用静态默认 0；训练家卡测试注入 `caught_mons` 仍兼容（`tc_caught_override`）。
- **补齐领取图鉴真实流程**：`tests/full_playthrough2.gd` 新增 Route103 劲敌战（`Route103_EventScript_Rival`，胜后 `VAR_BIRCH_LAB_STATE=4`，按原版公式发奖金 ¥3000→¥3300）与回研究所 `LittlerootTown_ProfessorBirchsLab_OnFrame` 领图鉴事件（`FLAG_SYS_POKEDEX_GET / FLAG_RECEIVED_POKEDEX_FROM_BIRCH / FLAG_ADVENTURE_STARTED`，`VAR_BIRCH_LAB_STATE=5`）；初始宝可梦登记 owned，领图鉴后卡面 `POKéDEX` 显示 1，最终全国图鉴模式显示 239。
- **图鉴显示 / 数据持久化修复**：`_gs["pokedex"] = {"seen": {}, "owned": {}}` 为唯一数据源，`_pdx_seen / _pdx_owned` 绑定为同一字典引用（`_pdx_bind_gs_maps`），跨战斗、地图切换、存读档保留；`system_mark_pokedex_seen / owned`、`_pdx_mark_seen_key / owned_key` 规范化物种键并刷新已打开图鉴；获得 / 捕获 / 初始宝可梦写入 owned，野生遇敌、训练家队伍与战斗目击写入 seen；图鉴主界面 SEEN / OWN 按原版口径显示（本次实机 239 种全收集后：丰缘 SEEN 201 / OWN 194（/202）、全国 SEEN 279 / OWN 239（/386）；缺 JIRACHI / LUNATONE / MASQUERAIN / MEDICHAM / MEDITITE / ROSELIA / SURSKIT / ZANGOOSE 8 种，经核对原版野生表与地图脚本单机无常规获取来源）。`system_wild_catch` 失败也会登记 seen。
- **金钱随对战增长**：`scripts/game_systems.gd` 新增完整 `TRAINER_CLASS_MONEY` 倍率表与 `trainer_prize_money(rec, opts)`（原版 `GetTrainerMoneyToGive`：`4 × 敌方末位等级 × 职业倍率`；双打 ×2；双对手分别计算相加；我方队伍持有护符金币 `AMULET_COIN` 时 ×2）与 `add_money_capped`（上限 ¥999999）。`script_vm.gd::_trainer_battle` 在真实训练家战胜利时按公式入账并记日志，battle 日志带 `prize_money / party_species`；全流程 854 名训练家清扫逐场按公式累计（+¥1,304,976，封顶显示 ¥999999）。
- **游戏时间随帧增长**：`_gs["play_time"] = {hours, minutes, seconds, vblanks, maxed}`，`overworld._tick` 每帧调用 `play_time_tick`（60 帧 = 1 秒、60 秒 = 1 分、60 分 = 1 时，999:59:59 封顶）；训练家卡 `TIME` 行与 `system_save_time()` 动态读取真实时间（`H:MM`，分钟两位前导零）；`system_new_game` 清零 / 存档读档保留（实机推进后 `TIME 0:01`）。
- **原版训练家 ID 算法**：`SeedRngAndSetTrainerId` 取 `REG_TM1CNT_L` 低 16 位为种子，`InitPlayerTrainerId` 以 `(Random() << 16) | low` 生成完整 32 位 ID（`Random()` = `ISO_RANDOMIZE1(val) = (1103515245·val + 24691) mod 2^32` 的高 16 位）。`overworld._init_new_trainer_identity` 支持 `trainer_id_low` 注入，正常新游戏取时钟；卡面 `IDNo.` 显示低 16 位 5 位十进制（实测 low=0x5A3C → 高 16 位 0x220D → 完整 ID 0x220D5A3C → `IDNo.23100`），所有获得宝可梦 OT ID 统一使用完整 32 位玩家 ID（TORCHIC `ot_id=0x220D5A3C`）；完整 ID 随存读档及跨战斗场景保留（`overworld_trainer_id`），`system_save_game / load_game` 持久化 `player_trainer_id`；正常 标题 → Birch 开场 → overworld 链路经 `overworld_new_game` 元数据触发 `system_new_game`。
- **完整实机流程 `tests/full_playthrough2.gd`（xvfb 真实渲染 720×480，38 张截图 `screenshots/273..310`，`SNAPS: 38 FAIL: 0`）**：截图重新编号并清理上轮旧编号文件；关键新增截图 `282_route103_rival_defeated`、`283_pokedex_received_dialog`、`284_pokedex_received`、`288_trainer_card_8_badges`（IDNo.23100 / MONEY ¥31400 / POKéDEX 6 / TIME 0:00）、`302_pokedex_after_collection`（SEEN 201/279、OWN 194/239）、`309_final_trainer_card`（IDNo.23100 / MONEY ¥999999 / POKéDEX 239 / TIME 0:01）、`310_final_state`；其余通关 / 全训练家 / 全收集 / 开拓区 / 华丽大赛 / 缎带 / 隐藏道具 / 存读档流程全部保持通过。
- **修改文件**：`scripts/game_systems.gd`、`scripts/script_vm.gd`、`scripts/overworld.gd`、`scripts/birch_speech.gd`、`tests/test_export.gd`（新增 `_test_round53` 及 `overworld_new_game` 正常开局链路测试，共 +29 项 → 2002 项）、`tests/test_vm.gd`（新增 `_test_trainer_prize`，+11 项 → 448 项）、`tests/full_playthrough2.gd`、`README.md`、`CHANGELOG.md`、`screenshots/273..310`（38 张）。
- **验证**：`tests/test_export.gd` **2002 PASS / 0 FAIL**；`tests/test_vm.gd` **448 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **38 SNAPS / 0 FAIL**（IDNo.23100 / POKéDEX 239 / TIME 0:01 / ¥999999 及存读档保留均实机断言通过）。

## 2026-12-19（五十二）：e 卡事件屋入口状态修复 + 完整二周目全流程实机验证（854 训练家 / 239 图鉴 / 7 开拓区设施 / 25 缎带 / 112 隐藏道具）

- **需求**：1）e 卡训练师对战入口「挡住」的状态改一下状态；2）从开始游戏到二周目通关完整实机跑一遍：二周目通关、打完所有训练家、抓完单机绿宝石可抓的宝可梦（船票通过修改方式获取）、对战开拓区 7 设施各打一遍、按游戏计算规则用最佳配置打 5 类华丽大赛并收集所有可获得缎带、收集全部 112 个隐藏道具，全程截图 / 断言 / 统计。
- **e 卡训练家入口状态**：`data/layout_variants.json` 17 个布局变体（读取 pokeemerald `map.bin`）接入 `_layout_for_current / _refresh_active_layout / _reset_map_layout`，`ScriptVM.map_layout_index` 随快照保存，`setmaplayoutindex` 切布局；`setobjectxyperm / setobjectmovementtype / copyobjectxytoperm / turnobject / applymovement` 支持真实站位、朝向与永久坐标，`setobjectmovementtype` 现同时保存 `movement_type` 并由主世界 NPC 采用。神秘事件屋 1F OnTransition 按 `frontier_checkvisittrainer` 与 `VAR_SOOTOPOLIS_MYSTERY_EVENTS_STATE` 复刻原版：无访客基础布局 (3,2) 不可通行、老人原位 (6,4)；访客待机切 `LAYOUT_SOOTOPOLIS_CITY_MYSTERY_EVENTS_HOUSE_1F_STAIRS_UNBLOCKED`（打开 (3,2)/(2,2)/(4,2) 碰撞）、老人 (3,2) 朝南 `FACE_DOWN`、`VAR_TEMP_1=1`；对战返回 STATE=1 老人让到 (2,2) 朝东 `FACE_RIGHT`；清除访客 / 状态归零恢复基础布局与老人原位；切图重置布局变体。`OldManMoveAsideLeft` / `PlayerEnterBasementNorth` / `copyobjectxytoperm` 让路与进入 B1F 已有覆盖；`tests/full_playthrough.gd` 相关实机流程复跑通过，新增单测覆盖上述状态机。
- **统一获得 / 捕获落库**：`overworld.gd` 新增 `_apply_obtained_mon(mon, opts)`（队伍未满入队 / 满 6 进 PC 首个空位；`_pdx_seed_party_if_needed` + 图鉴 seen+owned；可选 `caught_total`；`already_added` 防重复）、`_make_simple_mon`（默认招式取等级学习表末 4 个、`ensure_mon_identity`、可选 `evs`）、`system_gain_mon`、`system_wild_catch`（调用 `BattleCalc.capture`，支持大师球 / 概率骰点 / 失败不改状态）；`battle.gd` 捕获结果回传 `caught_mon` 与 `caught_in_party`（队伍 <6 追加、满 6 由主世界入 PC）；`_ready` 处理 `battle_result` 统一走新函数；`game_systems.gd` 新增 `pc_add_mon`。
- **二周目与缎带规则**：绑定 `GameClear / SetChampionSaveWarp / EnableNationalPokedex / AccessHallOfFamePC / LeadMonHasEffortRibbon / GiveLeadMonEffortRibbon / AreLeadMonEVsMaxedOut（新增 Special_AreLeadMonEVsMaxedOut 别名，Slateport 女士脚本用）/ GiveMonArtistRibbon`；`GameClear` 给队伍非蛋且无 `CHAMPION_RIBBON` 者授予缎带并同步 `FLAG_SYS_RIBBON_GET`（修复此前只写 VM flags 未写主世界 `_flags` 的问题）、`game_clear_count` 仅首通累加；`EnableNationalPokedex` 置 `FLAG_SYS_NATIONAL_DEX` / `VAR_NATIONAL_DEX=0x302` / 全国图鉴模式；`contest_run` Master 夺冠且 `scores[0] >= CONTEST_ARTIST_MIN_SCORE(80)` 授予 `ARTIST_RIBBON`，`system_contest` 写 `slot` 与 `last_contest.slot`；`system_frontier_record` 对战塔连胜 >55（第 56 胜）按 Lv.50→`WINNING_RIBBON` / Open→`VICTORY_RIBBON` 给全队非蛋（每只去重）并记录 `records.tower_*`；`game_systems._daycare_egg_base` 支持 MARILL/AZUMARILL+`SEA_INCENSE`→AZURILL、WOBBUFFET+`LAX_INCENSE`→WYNAUT、JIGGLYPUFF/WIGGLYTUFF→IGGLYBUFF、PIKACHU/RAICHU→PICHU 及其余未发现蛋组幼体按进化目标反查；隐藏道具拾取 `_try_pickup_hidden_item(front)` 置于 `interact()` 最前（朝向 / 高度 / 已拾取标志 / 入包与写标志），水下海床道具先于冲浪 / 下潜判定。
- **完整实机流程 `tests/full_playthrough2.gd`（xvfb 真实渲染 720×480，35 张截图 `screenshots/273..307`，`SNAPS: 35 FAIL: 0`）**：
  - 新游戏 `InsideOfTruck` → 离开卡车 → 妈妈接进屋 `VAR_LITTLEROOT_INTRO_STATE=4`；Route101 Birch 背包选择层选 TORCHIC → 第一战真实战斗 4 回合胜 → 回研究所；主队 6 只为 RAYQUAZA/KYOGRE/PIKACHU/METAGROSS/GROUDON/TORCHIC（最佳招式 + RAYQUAZA EV 510）。
  - 8 道馆真实脚本 / 对话与 `FLAG_BADGE01..08_GET`、训练家卡 8 徽章；四天王 4 房间 → 冠军室 Wallace（63 次对话）→ Hall of Fame（`FLAG_IS_CHAMPION / FLAG_SYS_GAME_CLEAR`、全队 6 只 `CHAMPION_RIBBON`、`VAR_DEX_UPGRADE_JOHTO_STARTER_STATE=1`）；回 LittlerootTown 自动触发 Birch 全国图鉴升级（`FLAG_SYS_NATIONAL_DEX / VAR_NATIONAL_DEX=0x302 / FLAG_SCOTT_CALL_BATTLE_FRONTIER`）——修复了开局未完成妈妈接进屋导致二周目回镇重复触发卡车剧情而错过升级的问题。
  - 训练家：`data/trainers.json` 855 条中 854 名有队伍（单打 777 / 双打 77），`BattleSim` / `BattleSim2` 6v6 / 2v2 模拟 **854/854 全胜**、旗标 854/854、模拟 1642 回合。
  - 船票修改获取：`EON_TICKET / AURORA_TICKET / OLD_SEA_MAP / MYSTIC_TICKET / SS_TICKET` + 4 个 `FLAG_ENABLE_SHIP_*`，实际乘船到达 SouthernIsland / BirthIsland / FarawayIsland / NavelRock；LATIAS 用真实战斗场景大师球捕获，LATIOS / DEOXYS / MEW / LUGIA / HO_OH 用捕获接口，共 6 只。
  - 收集：目标 239 种（野生表 131、赠送 7、化石 2、定点 4、交换 1、FEEBAS 1、宝宝 3、进化 78），239 全部入队 / PC（最终队伍 6 + PC 233）；图鉴 Hoenn 194/202（缺 JIRACHI/LUNATONE/MASQUERAIN/MEDICHAM/MEDITITE/ROSELIA/SURSKIT/ZANGOOSE 共 8 种单机不可得）、National 239/386。
  - 对战开拓区：tower 56 连胜 Lv.50 得 `WINNING_RIBBON`、57 连胜 Open 得 `VICTORY_RIBBON`（各 6 只）；dome/palace/arena/factory/pike/pyramid 各 3 胜（不强制象征 / BP：tower_silver=true、BP=0）。
  - 华丽大赛：5 类方块最佳配方两次投喂推满条件 255 / sheen 116；NORMAL→MASTER 20 场 20 胜，Master 分数 COOL 95 / BEAUTY 105 / CUTE 85 / SMART 105 / TOUGH 105，均获 `ARTIST_RIBBON`；20 条大赛缎带全收；Slateport 努力缎带女士脚本触发，队首 EV 510 获 `EFFORT_RIBBON`；可正常获得缎带 **25/32** 全覆盖（`CHAMPION / ARTIST / EFFORT / WINNING / VICTORY` + 20 大赛；余 7 条 `MARINE/LAND/SKY/COUNTRY/NATIONAL/EARTH/WORLD` 活动 / 纪念向，单机无正常来源，未用修改强加）。
  - 隐藏道具：遍历 40 张地图 112 条 `hidden_item`（46 种），**112/112** 拾取、flag 112/112、入包与清单一致；通关存档写入 `/tmp/hoenn_full_playthrough2_save.json` 并成功读档。
- **口径 / 限制**：剧情道馆 / 四天王 / 冠军 / 二周目由真实地图脚本与 OnFrame 流程推进（该流程下 `change_scene_on_close=false`，训练家战走 VM 原生 `trainerbattle_*` 模拟胜利）；第一战与南方孤岛 LATIAS 用真实 battle 场景逐帧操作，其余 854 名训练家由 `BattleSim / BattleSim2` 真实对战模拟；野生 / 定点 / 宝宝 / 交换 / 进化批次通过公式与系统接口落库（非逐只手动完成战斗 UI）；城都御三家原版需完成丰缘图鉴，单机因 8 只不可得改用 `system_gain_mon` 补发；`records.champion_ribbons=1` 是 GameClear 发放事件计数（实际队伍 6 只各有缎带）；`records.caught_total=138` 只计 `count_caught` 捕获（131 野生表 + FEEBAS + 6 岛），不含赠送 / 化石 / 交换 / 孵蛋 / 进化登记。
- **修改文件**：`scripts/overworld.gd`、`scripts/script_vm.gd`、`scripts/battle.gd`、`scripts/game_systems.gd`、`tests/full_playthrough2.gd`（新增）、`tests/test_export.gd`（新增 `_test_round52` 89 项）、`README.md`、`CHANGELOG.md`、`screenshots/273..307`（35 张）。
- **验证**：`tests/test_export.gd` **1973 PASS / 0 FAIL**；`tests/test_vm.gd` **437 PASS / 0 FAIL**；`tests/full_playthrough2.gd` **35 SNAPS / 0 FAIL**；`tests/full_playthrough.gd`（第五十一轮）保持通过。

## 2026-12-19（五十一）：e 卡训练家接入（简化流程）、联机对战、初始宝可梦修复、新游戏与完整流程

- **需求**：把e卡训练师数据接上，不用原版繁琐的流程，联机对战想法弄通，排查下领取的初始宝可梦流程是否能通，然后进行一次完整的游戏流程，记录截图，观察游戏是否能正常运行。
- **e 卡训练家数据（`data/ecard_trainers.json`，64 张 × 6 只）**：
  - 接入全部 64 张 e 卡（19-A001..19-A064，33 种职业、4 档难度；`party_first`=后 3 只先扫描 / `party_second`=前 3 只后扫描）；`game_systems.gd` 的 `ecard_find / ecard_summary / ecard_scan（最多 8 张，淘汰最旧）/ ecard_clear / ecard_visiting_card / ecard_scanned_cards / ecard_party` 接入主世界 API `system_ecard_list / card / scan / clear / scanned / visiting`。
  - 简化流程：不依赖 eReader 硬件 / 刷卡动画，直接 `system_ecard_battle(ref, {level, order})` 开战（默认等级 = 玩家队伍最高等级、默认 `second` 前 3 只、IV 全 31、保留卡片携带物）；同时保留原版神秘事件屋脚本流程：`ValidateEReaderTrainer / BufferEReaderTrainerName / CopyEReaderTrainerGreeting / SetEReaderTrainerGfxId / frontier_checkvisittrainer / trainerhill_getusingereader / ShowFieldMessageStringVar4 / SavePlayerParty / LoadPlayerParty / ChooseHalfPartyForBattle / ReducePlayerPartyToSelectedMons / DoSpecialTrainerBattle / SaveGame` 钩子全部绑定，1F 老人 3 次 YESNO → B1F 问候 → 3v3 战斗 → 战后 `B_OUTCOME_*` 分支与告别语 → 回 1F 老人评论；`DoSpecialTrainerBattle` 通过 `_battle_resume` 快照 + `overworld_battle_resume` meta 在战后从下一条指令续跑。
  - 战斗场景 `battle.gd` 支持 `trainer_record`（`_apply_trainer_record`，ecard 缺省 IV 255→31）、`ecard`、`first_battle` 标记，`_trainer_front_path` 按职业匹配立绘，`_try_run` 对训练家战 / 第一战禁止逃跑；`_finish_battle` 结果写入 `outcome_code / turns / trainer_id / trainer_name / ecard / first_battle`。
- **联机对战**：`system_link_default_opponent()`（本地第二位玩家 MAY + Lv.50 SWELLOW/MANECTRIC/BRELOOM）、`system_link_battle(other_gs, party, {mode:"single"/"double", seed, max_turns})`、`system_link_battle_default()`；复用 `GameSystems.link_battle` 完成单打 1v1 循环 / 双打 BattleSim2 2v2，胜负写双方 `records.link_battles/link_wins/link_losses` 并同步训练家卡 `tc_link_wins/tc_link_losses`；Cable Club special `TryBattleLinkup`（单打/双打 1、混战或空队/不足 2 只 5）、`TryTradeLinkup`、`HasEnoughMonsForDoubleBattle`、`CloseLink`、`LoadPlayerBag` 绑定；`script_vm.gd` 补 `SPECIAL_BATTLE_* / LINKUP_* / USING_* / PLAYER_HAS_TWO_USABLE_MONS / LINK_GROUP_*` 常量。
- **初始宝可梦流程排查与修复**：`Route101_EventScript_BirchsBag` 交互弹出三选一选择层（`_draw_starter_select`、`starter_select_move/set/confirm/cancel/is_starter_select_open`），确认后走原版脚本 → `ChooseStarter` 钩子发 Lv.5 御三家（TREECKO/TORCHIC/MUDKIP，带 `is_starter` 与 ot_id/personality/shiny）并写 `VAR_STARTER_MON`；脚本结束时 `_finish_script` 记录返回研究所的 warp 并切入第一战（野生 ZIGZAGOON Lv.2，`first_battle` 不可逃跑），战后自动续跑并传送回 `LittlerootTown_ProfessorBirchsLab`；`_needs_starter_select` 在已有 `FLAG_SYS_POKEMON_GET` 或已选时不重复触发。
- **新游戏 / 动态传送 / 临时事件**：`system_new_game()` 重置 VM/存档/队伍/各 pending 状态并从 `InsideOfTruck` 开场；`_apply_warp` 支持 `MAP_DYNAMIC`（读 `aux_state.dynamic_warp` 或 `overworld_dynamic_warp`），卡车开场动态传送 LittlerootTown 后由 `LittlerootTown_OnFrame` 的 `StepOffTruckMale` 推进剧情；`_clear_temp_event_data()` 在切图后清除 `VAR_TEMP_*` / `FLAG_TEMP_*`；修复 `get_choice_options()` 在非激活选择状态返回过期选项的问题（仅 `_choice_active` 时返回，`_confirm_choice` 清空）。
- **完整流程实机验证**：新增 `tests/full_playthrough.gd`（xvfb + 真实场景渲染）：新游戏卡车 → 离开卡车到达 LittlerootTown → Route101 选择层选 TORCHIC → 第一战 4 回合胜 → 回研究所 Birch 对话 → 训练家战 ROXANNE_1 5 回合胜 → 神秘事件屋 1F 老人 → B1F KOUSEI 问候 → e 卡战（Lv.45，8 回合落败，覆盖失败分支）→ 告别语 / 回 1F → 联机单打 / 双打（均完成并记录）→ 存档 / 读档，**28 项断言全部通过**，输出 28 张截图 `screenshots/245..272`（240×160，与既有截图一致）。
- **修改文件**：`scripts/overworld.gd`、`scripts/script_vm.gd`、`scripts/battle.gd`、`scripts/game_systems.gd`、`tests/test_export.gd`（新增 89 项）、`tests/full_playthrough.gd`（新增）、`README.md`、`CHANGELOG.md`、`screenshots/245..272`。
- **验证**：`tests/test_export.gd` **1884 PASS / 0 FAIL**；`tests/test_vm.gd` **437 PASS / 0 FAIL**；`tests/full_playthrough.gd` 实机流程 **28 项通过 / 0 失败，28 张截图**。

## 2026-12-19（五十）：22 项系统层规则与运行时接入、训练家药水 AI、VM 指令补全

- **需求**：仍保留的已知边界修复下，然后检查电脑、箱子、秘密基地、孵蛋、对战开拓区、野生特区、精灵闪光、选美大赛、对战帐篷、游戏存档和读档功能、密语机制、精灵交换、存档混合、方块制作、游戏地图机关和障碍、缆车、解密小屋、联机对战、时钟设置、树果生长、船票、几个小岛、轮船行为是否正常，排除 e 卡训练师数据接口，能否从网上找到 e 卡训练师对战。
- **系统层（新增 `scripts/game_systems.gd`）**：
  - **时钟**：`clock_set / advance_minutes / tick / time / text`；主世界 `_gs_tick_clock` 每 60 秒推进 1 分钟并驱动树果 / 培育屋；VM `initclock / gettime / dotimebasedevents` 从占位改为真实状态（`clock_hour / clock_minute / clock_second`，`gettime` 写 `VAR_0x8000/8001/8002`）。
  - **电脑 / 箱子**：14 盒 × 30 格，`pc_deposit / withdraw / move / release / rename_box / count / free_slots / has_free_space`；VM `ShowPokemonStorageSystemPC / PlayerPC / BedroomPC`（`_vm_state_for` 携带 `bag` / `money`，修复脚本启动清空背包导致 `checkitem` / `PlayerHasBerries` 失败）。
  - **树果生长**：`berry_plot_at / plant / water / watered_count / tick / pick / calc_yield`，阶段 `PLANTED→SPROUTED→TALLER→FLOWERING→BERRIES`，每阶段 `stage_duration` 小时、每阶段可浇水一次、产量在 `[min_yield,max_yield]` 按浇水次数取值；VM `setberrytree` 显式映射 `BERRY_STAGE_*`；主世界树果 special 钩子（读数据 / 种下并扣背包 / 浇水 / 采摘 / 清除）与 `_on_vm_berry_tree` 回写 NPC；主世界按分钟 `berry_tick`。
  - **孵蛋 / 培育屋**：`egg_steps_total`（`egg_cycles×255`）/ `prepare_egg` / `egg_step`（火焰之躯 / 熔岩铠甲 -2）/ `hatch_egg` / `party_has_flame_body` / `daycare_deposit / withdraw / compatibility / tick / collect_egg`；VM `GetDaycareState / GetDaycareMonNicknames / GetDaycareCostAndPrepareString / StoreSelectedPokemonInDaycare / ChooseSendDaycareMon / GiveEggFromDaycare / RejectEggFromDayCare`；主世界按步推进蛋步数。
  - **方块制作 / 选美**：`blender_brew` 按原版 `CalculatePokeblock`（修正四舍五入为 `tens = int(v/10)%10; v=int(v/100); if tens>4: v+=1`，同种树果 → BLACK、feel 公式、颜色 1..14）、`pokeblock_feed`（美丽 / 饱腹 / sheen）、`contest_run / contest_ribbon_key / pokeblock_feed`。
  - **闪光**：`shiny_value(ot,pid) = hi^lo^hi^lo`、`is_shiny_otp / mon_shiny / make_personality / ensure_mon_identity`。
  - **精灵交换 / 联机交换 / 混合存档**：`ingame_trade_info`（4 条原版交换）、`ingame_trade`、`link_trade`、`trade_evolution_in_place`（`trade` / `trade_item` 进化）、`mix_records`；VM `DoInGameTradeScene / GetTradeSpecies / GetInGameTradeSpeciesInfo / CreateInGameTradePokemon`。
  - **野生特区（Safari）**：`safari_can_enter`（500 元、需 `POKEBLOCK_CASE`、队伍有空位）/ `enter / exit / step / use_ball / battle_result / flee_chance`；战斗场景新增 `safari_battle` + `safari_balls`（投球扣球、结算 `safari_outcome`）；VM `EnterSafariMode / ExitSafariMode`；主世界遇敌传入 `safari` 标记并在步数耗尽 / 时间到时退出。
  - **船票 / 小岛 / 轮船**：`ferry_destinations`（兼容 `SS_TICKET` / `S_S_TICKET` / `SSTICKET` 及 `EON_TICKET / AURORA_TICKET / OLD_SEA_MAP / MYSTIC_TICKET`，需通关）；`sstidal_begin / step / arrival`（205 步、状态 1/4/5/8）；VM `SetSSTidalFlag / ResetSSTidalFlag / ScriptMenu_CreateLilycoveSSTidalMultichoice / GetLilycoveSSTidalSelection`；主世界 `system_ferry_sail` / `_gs_on_player_step` 航行与到港传送。
  - **开拓区 / 对战帐篷 / 解密小屋**：`frontier_record / frontier_add_bp / frontier_take_bp`、`tent_battle`、`trick_house_complete / trick_house_claim_reward`。
  - **密语机制**：`mystery_redeem`（兑换码发奖）；VM `SetMysteryEventStatus` 与 `mystery_event_status`。
  - **地图机关与障碍**：VM `dofieldeffect / waitfieldeffect / setfieldeffectargument` 从占位改为真实请求，主世界场地效果钩子实现 `FLDEFF_USE_CUT_ON_TREE`（砍树隐藏 + flag）、`FLDEFF_USE_ROCK_SMASH`、`FLDEFF_USE_STRENGTH`（推石更新 `_vm.objects`）、`SECRET_POWER_*`、`FLDEFF_PCTURN_ON/OFF`、`FLDEFF_DESTROY_DEOXYS_ROCK`、`FLDEFF_POKECENTER_HEAL`；VM `setstepcallback`。
  - **缆车**：VM `CableCarWarp` 按 `VAR_0x8004` 追加传送到 Route112 / MtChimney 缆车站（(6,4)），`CableCar` 记录 `cable_car` 状态；`_apply_vm_warp` 在脚本结束时执行 warp 请求。
  - **存档 / 读档**：`write_save / read_save / delete_save / list_saves`（`user://saves/slot_N.json`）；主世界 `system_save_game / system_load_game / system_list_saves / system_delete_save / system_save_time`。
  - **秘密基地**：`system_secret_base_set / add_decoration`、VM `EnterSecretBase / SetPlayerSecretBase / ClearAndLeaveSecretBase`；与地图脚本 `ON_WARP_INTO_MAP_TABLE` 衔接。
- **训练家 AI 与边界修复**：
  - `battle_sim.gd` 的 `BattleSim.ai_choose_move(battle, side, rng, opts={})` 新增 `smart / aggression / chaos`，按对手血量、状态、能力阶级调整状态 / 回复 / 强化招评分，默认参数保持旧行为兼容。
  - `battle.gd` 新增 `_trainer_bag_items`（从 `trainers.json` 的 `items` 构建敌方背包）、`_trainer_ai_opts`（LEADER/ELITE_FOUR/CHAMPION、RIVAL/COOLTRAINER/EXPERT/DRAGON_TAMER/PSYCHIC、YOUNGSTER/LASS/BUG_CATCHER/SCHOOL_KID/TUBER/TWIN 等职业差异化 `chaos / aggression`）与 `_trainer_item_action`（血量 ≤55% 或异常且 ≤75% 时按回复比例 / 异常状态选最优恢复药水，BOSS 100% / 普通 75% 使用，单打与双打槽位均生效）。
  - `VM CONST_VALUES` 补 `BERRY_STAGE_*`、`CONTEST_CATEGORY / RANK / TYPE_*`、`FRONTIER_LVL / MODE / BRAIN_*`、`SS_TIDAL_*`、`MULTI_B_PRESSED`、`POCKET_*`、`CHALLENGE_STATUS_*`；新增 `Bag_ChooseBerry`（写 `VAR_ITEM_ID`）。
- **修改文件**：`scripts/game_systems.gd`（新增）、`scripts/overworld.gd`、`scripts/script_vm.gd`、`scripts/battle.gd`、`scripts/battle_sim.gd`、`tests/test_export.gd`、`tests/test_vm.gd`、`README.md` / `CHANGELOG.md`。
- **未包含**：按要求排除 e 卡（eReader）训练师数据接口。
- **验证**：`tests/test_export.gd` **1795 PASS / 0 FAIL**（新增 128 项系统层测试）；`tests/test_vm.gd` **437 PASS / 0 FAIL**（新增 13 项 VM 指令 / 钩子测试）；两套测试在干净解压目录复测通过。

## 2026-12-19（四十九）：NPC / 地图事件条件表、训练家真实阵容、定点精灵战斗衔接

- **需求**：当前npc事件和地图事件是否正常，训练家阵容是否正常，野生精灵和定点精灵是否正常。
- **地图事件**：`overworld._run_map_script_table` 实现 `MAP_SCRIPT_ON_FRAME_TABLE`（每帧按变量条件匹配首个 `map_script_2` 条目，Route101 首帧 `VAR_ROUTE101_STATE 0→1` + `FLAG_HIDE_MAP_NAME_POPUP`）、`MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE`（落图执行，未白镇 2F `VAR_SECRET_BASE_INITIALIZED 0→1`）与 `ON_RESUME`；地图脚本 `setobjectxyperm` 生成的 perm 坐标在 `_spawn_npcs` 生效（未救小遥卷时 LittlerootTown `SetTwinPos` 将 TWIN 移至 (7,2)）。
- **NPC 事件**：`_begin_script` 写入 `VAR_FACING`（DIR_SOUTH=1 / NORTH=2 / WEST=3 / EAST=4）与 `VAR_LAST_TALKED`（object index+1）；`ScriptVM.CONST_VALUES` 补 `DIR_*` / `B_OUTCOME_*`（10 项）；VM `objects` 的 `applymovement / setobjectxy / addobject / removeobject / showobjectat / hideobjectat` 改动按 `LOCALID_*` 或数值 localId 回写 `_npcs`（脚本启动时把 NPC 实时坐标传给 VM），修复脚本移动 / 删除 NPC 不生效；`TRAINER_TYPE_NORMAL` 训练家按 `trainer_sight_or_berry_tree_id` 视野直线检测玩家并主动触发 `trainerbattle_*`（`check_trainer_sight()`）；`bg_events` 隐藏道具导出 `item/flag`（`tools/export_pokeemerald.py` 补字段并回填 40 张地图 112 条），按 A 拾取并置隐藏 flag（PetalburgCity RARE CANDY 等）。
- **训练家阵容**：`battle.gd` 新增 `_ensure_trainer_loaded` / `get_trainer_party_info` / `_send_next_foe`：按 `trainer_id` 查询 `data/trainers.json`，构建完整队伍（多只、等级、IV 按原版 `iv*31/255` 换算、自定义招式列表、携带物），单打敌方倒下后自动换下一只直到全灭，双打按 `double_battle` 队伍取前两只（如 TATE_AND_LIZA_1 的 CLAYDOL + XATU Lv.41）；战斗结果记录 `trainer_id`。
- **野生 / 定点精灵**：`ScriptVM` 新增 `battle_requests` / `last_battle_outcome`，`dowildbattle` 与 `BattleSetup_StartLegendaryBattle / StartRegiBattle` 记录战斗请求，`GetBattleOutcome` 返回结果（默认 `B_OUTCOME_WON=1`）；`overworld._run_vm_session` 识别战斗日志并缓存待挑战训练家 / 定点精灵，`_finish_script` 在场景门控开启时切真实战斗（`_build_battle_encounter` 生成 agent 遭遇：训练家带 `trainer_id`/`doubles`/`foe_team`，定点 `method=legendary` 并含物种等级）；修复 `_ready` 未重置 `_battle_entered` 导致只能进入一次战斗的问题，并清理 `overworld_player_name/gender` meta 防止跨场景串档。
- **修改文件**：`scripts/overworld.gd`、`scripts/script_vm.gd`、`scripts/battle.gd`、`tools/export_pokeemerald.py`、`data/maps/*.json`（40 张隐藏道具字段）、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`。
- **验证**：`tests/test_export.gd` **1667 PASS / 0 FAIL**（新增 21 项：隐藏道具字段、ON_FRAME / ON_WARP 条件表与防重复、VAR_FACING / VAR_LAST_TALKED、setobjectxyperm、LOCALID 移动 / 删除同步、训练家视线、训练家战斗遭遇、Regirock 定点战斗请求与 GetBattleOutcome 分支、隐藏道具拾取、ROXANNE_1 3 只队伍连续换宠 / 胜负结算 / IV 与招式、双打 TATE_AND_LIZA_1、DIR / B_OUTCOME 常量）；`tests/test_vm.gd` **424 PASS / 0 FAIL**。

## 2026-12-19（四十八）：特性名标准化修复、特性与招式 effect 补齐、背包 HM/SEL 图标

- **需求**：精灵技能和精灵特性怎么样了，各种道具怎么样了。
- **特性修复与补齐**：
  - **多词特性实战全部失效（核心 bug）**：`data/pokemon.json` 的 `species.abilities` 与 `mon_opts.ability` 使用原版带空格名（`WONDER GUARD` / `THICK FAT` / `BATTLE ARMOR` / `SAND STREAM` 等 45 种），而 `BattleCalc` / `BattleSim` 比较下划线键（`WONDER_GUARD` / `THICK_FAT` …），导致除单词特性外全部匹配失败。`battle_calc.gd` 新增 `BattleCalc.ability_key(raw)`（去 `ABILITY_` 前缀、去空白、`-`/空格转 `_`、大写），`effectiveness / _prepare_mon / _weather_active / critical_info / accuracy_check / _base_damage / _wonder_guard_reason` 与 `BattleSim._make_mon` 统一标准化（对战状态与测试接口均返回 `THICK_FAT` 形式，`overworld._ability_key` 保持带空格显示名不变）。
  - **速度能力等级无效**：`BattleCalc.STAGE_KEYS` 缺 `"speed"`，`龙之舞 / 蝶舞 / 高速移动 / 冰冻之风` 等全部不生效；加入 `"speed"` 后速度等级参与能力计算与 `speed_of`（龙之舞 85 → 127）。
  - **特性效果补齐（`battle_sim.gd`）**：入场 `DRIZZLE / DROUGHT / SAND_STREAM`（设置 5 回合天气，入场日志随下一回合日志输出）+ `INTIMIDATE`（敌攻击 -1）；异常/状态免疫 `INSOMNIA / VITAL_SPIRIT / LIMBER / IMMUNITY / WATER_VEIL / MAGMA_ARMOR / OWN_TEMPO / OBLIVIOUS` 与 `SAFEGUARD` 场地保护；接触特性（招式 `flags.contact`）30% 触发 `STATIC / POISON_POINT / FLAME_BODY / EFFECT_SPORE / CUTE_CHARM / ROUGH_SKIN`；回合末与关联效果 `RAIN_DISH`（雨天回 1/16）、`SPEED_BOOST`（速度 +1）、`SHED_SKIN`（33% 治愈异常）、`SWIFT_SWIM / CHLOROPHYLL`（雨天/晴天速度 ×2）、`SERENE_GRACE`（追加效果概率 ×2）、`ROCK_HEAD`（反伤免疫）、`LIQUID_OOZE`（吸取类反伤）、`CLEAR_BODY / WHITE_SMOKE / HYPER_CUTTER`（降能力拦截）、`STURDY`（一击必杀与满血 1 HP 保护）。
  - **`battle_sim2.gd` 同步**：`sonicboom` 键名、异常/混乱/OHKO 免疫、`OWN_TEMPO`、`SERENE_GRACE`、`ROCK_HEAD`、`RAIN_DISH / SPEED_BOOST / SHED_SKIN`、`speed_of(mon, battle)`。
- **招式 effect 补齐（`battle_sim.gd`）**：
  - **蓄力**：`SOLAR_BEAM`（晴天当回合释放、否则蓄力 1 回合且只扣 1 次 PP）、`FLY / DIG / DIVE`（半无敌 `invulnerable`，非 `earthquake/magnitude` 攻击落空）、`SKULL_BASH / SKY_ATTACK / RAZOR_WIND`；`CHARGE` 电系招式威力 ×2。
  - **固定伤害与保护**：`SONIC_BOOM` 20、`DRAGON_RAGE` 40、`NIGHT_SHADE` 等级、`SUPER_FANG` 半血、`ENDEAVOR`、`PSYWAVE`；`SUBSTITUTE`（1/4 最大 HP 造替身，吸收伤害并挡变化招式/追加效果）、`ENDURE`、`FOCUS_BAND`（统一 `_try_survive_ko`）；`FOCUS_PUNCH`（出招前受击失败）、`FAKE_OUT`（必畏缩）、`SNORE / SLEEP_TALK`（睡眠中可行动，梦话随机放出其他招式）、`TAUNT / TORMENT / DISABLE / ENCORE / ATTRACT / YAWN / NIGHTMARE / CURSE / SPITE / MEAN_LOOK / LOCK_ON / SAFEGUARD / MIST / INGRAIN / TRICK / STOCKPILE / SPIT_UP / SWALLOW / WISH` 等变化招式；`THIEF / COVET` 偷道具、`KNOCK_OFF` 打落道具、`PAY_DAY` 获等级×2 金币；`SPIKES / ROAR / MEMENTO / SKILL_SWAP / ROLE_PLAY / CHARGE / HELPING_HAND` 等日志占位。
- **背包道具展示（原版 `BagMenu_ItemPrintCallback` / `GetItemNameFromPocket`）**：
  - `tools/export_battle_menu.py` 新增导出 `hm.png`（16×16 透明底粉紫字 HM 小图标）与 `select_button.png`（24×16 透明圆角红底黑字 SEL 图标），索引 10 的窗口底色 cream 作透明处理。
  - `battle.gd`：HM 行在屏幕 (120, 16+15j) 绘制 HM 图标、文字经 17px 偏移从 137 开始；行标签对齐原版——TM `No.01 FOCUS PUNCH`、HM `1 CUT`、树果 `No.01 CHERI BERRY`；HM 与 KEY ITEMS（重要道具）不显示数量列；新增 `_bag_registered_item` / `bag_register(key)`，无数量列口袋对已注册道具在 (208, 16+15j) 绘制 SEL 图标，`get_battle_state()` 返回 `bag_registered_item`。
- **修改 / 新增文件**：`scripts/battle_calc.gd`、`scripts/battle_sim.gd`、`scripts/battle_sim2.gd`、`scripts/battle.gd`、`tools/export_battle_menu.py`、`assets/gba/battle/menu/hm.png`（新增）、`assets/gba/battle/menu/select_button.png`（新增）、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `243_battle_bag_tmhm_icons.png`、`244_battle_bag_keyitems_sel.png`。
- **验证**：`tests/test_export.gd` **1646 PASS / 0 FAIL**（新增 26 项：特性名标准化与多词特性、入场/免疫/接触/加速/回合末特性、蓄力/飞翔/替身/音爆/挺住/戏法/小偷/拍落/聚宝功/梦话/哈欠/恶梦/诅咒/怨恨/神秘守护/白雾/蓄力喷出吞下扎根/击掌奇袭/真气拳、TM/HM 行标签与 HM/SEL 素材像素/注册接口）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；目检 243/244 图标与文字对齐无重叠；重打包 `hoenn_godot.zip` 并在 `/tmp/zipcheck` 解压 `--import` 后两套测试复测通过。

## 2026-12-19（四十七）：领航员缎带图标与 Match Call 呼叫界面修复

- **需求**：缎带界面缎带显示有问题，缎带上下放反了，通讯界面大块黑色。
- **原因与修复**：
  - **缎带小图标错位 8px（上下错位/放反的观感）**：原版 `BufferSmallRibbonGfxData()` 的 tile 编号为 `icon*2+1 / +1`，而 `icons.png` 通过 `DecompressAndCopyTileDataToVram(1, ..., 0, 1, 0)` 加载到 VRAM tile 1 起，图标 k 实为源数据 tile `2k`（上 8×8）与 `2k+1`（下 8×8）；`tools/export_pokenav.py` 原取 `2k+1 / 2k+2`，丢了奖章上半并混入下一图标顶部，已改回 `2k / 2k+1` 并重导出 `rib_small.png`。
  - **缎带图标取错帧/配色**：`rib_small.png` / `rib_big.png` 每帧按 `RIBBON_ORDER`（32 种缎带 ID）烘焙调色板，而 `_ribbon_gfx_index()` 原先返回 `ribbon_gfx[].icon`（图形索引 0..11），导致 WINNING / EFFORT 等缎带显示成别的图案（蓝色 / 黄色错图）；改为返回该 ID 在 `ribbon_gfx` 数组中的位置（帧序），小图标与大图标均按 ID 取帧。
  - **Match Call 呼叫 / 近邻大块黑**：原版 `FadeToBlackExceptPrimary()` 仅在 `LoopedTask_OpenMatchCall` state 2 配合 `POKENAV_FADE_FROM_BLACK` 淡入使用，进入界面后 UI 调色板已恢复；呼叫时（`DoMatchCallMessage` / `DoTrainerCloseByMessage`）背景保持列表 + 选项界面，只在底部叠加消息窗。移除 `_draw_mc()` 中 `mc_mode == "call"` 的整屏涂黑，改为先画列表窗 + 选项窗再叠加消息窗。
  - **近邻窗口边框**：原版 `DrawMsgBoxForCloseByMsg` 用 `LoadUserWindowBorderGfx` + `DrawTextBorderOuter`（通用用户窗口边框 3×3 24×24），而非呼叫用的红色 `call_window.png`；`tools/export_pokenav.py` 新增导出 `mc_window_user.png`（`graphics/text_window/1.png`，index 0 透明），`pokenav_ui.gd` 新增 `_draw_frame9()` 九宫格绘制并用于近邻提示。
- **修改文件**：`tools/export_pokenav.py`、`assets/gba/overworld/pokenav/rib_small.png`、`assets/gba/overworld/pokenav/mc_window_user.png`（新增，共 81 张）、`scripts/pokenav_ui.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；重拍截图 `215`–`242`（`231`–`233` 图标、`239`–`241` 呼叫 / 近邻背景与窗框更新）。
- **验证**：`tests/test_export.gd` **1620 PASS / 0 FAIL**（新增 `mc_window_user.png` 尺寸与缎带帧索引断言：CHAMPION 0 / COOL_SUPER 2 / WINNING 21 / EFFORT 24 / WORLD 31）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；目检 `231`–`233` 缎带小 / 大图标与说明一致，`239`–`241` 呼叫 / 近邻保留列表 + 选项界面、近邻为通用窗框；重打包 `hoenn_godot.zip` 并在 `/tmp/zipcheck` 解压 `--import` 后两套测试复测通过。

## 2026-12-18（四十六）：领航员（POKéNAV）界面

- **需求**：领航员界面如何（按原版补齐绿宝石的 **POKéNAV** 完整界面：主菜单与 Condition 二级 / 搜索菜单、区域地图全图 / 放大 / 城市缩放 / 路线地标、Condition 雷达图 / 搜索列表 / 搜索雷达与标记菜单、缎带列表 / 摘要 / 展开大图标、Match Call 列表 / 选项 / 检查页 / 呼叫 / 近邻提示，以及无缎带胜者提示）。
- **原版依据**：`src/pokenav.c`、`src/pokenav_menu_handler.c`（`POKENAV_MENU_FUNC_NO_RIBBON_WINNERS` / `PrintNoRibbonWinners` / `HandleCantOpenRibbonsInput`）、`src/pokenav_conditions.c` / `pokenav_conditions_gfx.c`、`src/pokenav_condition_search.c`、`src/pokenav_region_map.c` + `src/region_map.c`（`UpdateMapSecInfoWindow` / `DrawCityMap` / `Task_ChangeBgYForZoom`）、`src/pokenav_ribbons_list.c`（队伍 + 盒子缎带过滤 `InitBoxMonRibbonList`）、`src/pokenav_ribbons_summary.c`（`PrintRibbonNameAndDescription` / `PrintRibbbonsSummaryMonInfo` / `PrintRibbonsMonListIndex` / `DrawAllRibbonsSmall` / `DrawRibbonsMonFrontPic`）、`src/pokenav_match_call*.c`（列表 / 选项 / 检查页 / 呼叫与近邻 `PrintTrainerIsCloseBy` / `DrawMsgBoxForMatchCallMsg` / `PrintCallingDots`、`TryDrawRematchPokeballIcon`）、`src/pokenav_list.c`、`src/mon_markings.c`、`src/window.c` / `sprite.c`（GBA OAM 中心偏移 `sCenterToCornerVecTable`）。
- **实现**：
  - 新增 `tools/export_pokenav.py`：从 `graphics/pokenav`（各页 tilemap / tiles / pal、`ribbons/icons_small.png` 与 `icons_big.png`、`city_maps/*`）与 `src/data/region_map/*`、`src/pokenav_match_call_data.c`、字符串表导出 `assets/gba/overworld/pokenav/` **80 张 PNG**（各页 240×160 底图、搜索 / 缎带列表 / Match Call 底图右侧列表透明洞、`map_full.png` / `map_window.png`、22 张 80×80 城市缩放图、主 / 子 / 地图标题横幅 `lh_*.png`、光标 / 精灵球 / 旋转领航员 8 帧 / 九宫格窗框 / 滚动箭头 / 缎带图标 / 主角头像等）与 `data/pokenav.json`（`descriptions` 15、`help` 11、`match_call` 21 含 `call_text` / `check` / `front_pic` / `strategy` / `pokemon` / `intro1` / `intro2`、`options` 13 + `option_banks`、`ribbon_gfx` 32 / `ribbon_order` 32、`city_maps` 16 / `city_map_order` 22）。
  - 新增 `scripts/pokenav_ui.gd`（由 `overworld.gd` 以 240×160 逐像素自绘）：主菜单 5 项（HOENN MAP / CONDITION / MATCH CALL / RIBBONS / SWITCH OFF）与描述窗、Condition 二级菜单 PARTY / SEARCH / CANCEL 与 COOL / BEAUTY / CUTE / SMART / TOUGH / CANCEL；区域地图全图（480×320 滚动、玩家 / 光标图标、A 放大 B 取消）与放大视图（2× 地图滚动 `map_sx = cx*8-0x34, map_sy = cy*8-0x44`、玩家 `(x*16-0x30-2*map_sx-8, y*16-0x42-2*map_sy-8)`、32×32 光标 `(32,48)`、右侧信息窗 `(136,32,96,104)` 按 `CITY_CANFLY` / `CITY_CANTFLY` / `ROUTE` 绘制城市图 + 循环标签 / 名称 / 地标 `y=49+16i`）；Condition 队伍（6 项循环、名字窗 / 序号窗 / 6 个球槽 + Cancel、立绘 OAM 左上 `(spriteX-32, 72)` 从 -80 滑入 38、五轴雷达图中心 `(155,91)` R35 10 帧插值、4 标记）、搜索结果（五维降序稳定排序 + 并列名次、蓝色列表底 `(98,172,230)`、8 行滚动）、搜索雷达（`IN PARTY` / 盒名、蓝字 `No.` + 名次、SELECT MARK 标记菜单 4 标记与翻转）、缎带列表（队伍 + 盒子共 6 只示例、8 行滚动、底色 `(255,156,106)`、序号 `%03d/%03d`）、缎带摘要（名字 112 / 性别等级 172、说明 105 / 121、小图标 9 列网格、A 展开 32×32 大图标 9×2 网格；展开态方向限界不循环、未展开态首尾不循环，无缎带红字 `No RIBBONS`）、Match Call 列表（男主出 MAY / 女主出 BRENDAN 的对手性别过滤、检查页排除 MR. STONE / MOM / SCOTT 后 20 人、右窗 `(96,0,144,144)` 九宫格外框 + `(104,8,128,128)` 底 `(246,197,123)`、8 行滚动、职业 / 姓名截断列 x 112 / 181、再战球 x=232 闪 5/8 帧、右侧选中箭头 + 上下滚动箭头、左侧位置窗 / 信息窗 / 选项窗）、选项游标抖动、检查页（立绘左上 `(x,72)` 从 -68 每帧 +8 滑入 12、首行红橙底 `(255,74,16)` + 白字、字段标签白字红影 y=25/57/89、正文 y=41/73/105/121）、呼叫（整屏黑底、白窗 `(8,96,224,32)` + 九宫格外框、`· · ·` + 32×32 旋转领航员图标 `(8,96)` 8 帧每 6 帧切换、36 帧切文本、按 `\p` 分段每页 2 行 16px、A 翻页 / 末页回列表、`▶` 多页标记、近邻 `nearby` 直接提示）、无缎带胜者按 A 提示 `There are no RIBBON winners.`。
  - 修正：`overworld._load_font()` 启动即加载窄体字库 `font_narrow.png` 与 `font_narrow_widths.json`（原先只在打开图鉴时懒加载，导致领航员窄体文本空白）；标题横幅按 OAM 修正为左侧主标题 `(0,0)` / 子标题 `(0,26)` / 右侧 `(128,0)`；立绘按 64×64 OAM 中心 -32 改为左上 `(x-32, 72)`（Condition 38 / 缎带 40 / 检查页 12 滑入目标）；地图全图玩家 `(x*8-4, y*8-4)`、放大玩家与缩放光标按 OAM 修正；Match Call 列表窗改为整窗九宫格外框 + 统一底色，修正列对齐、精灵球 x=232、位置窗 / 信息窗 / 选项窗底色与行 y=73/105、选项游标 `(bob, 72+16*opt)`、检查页布局与呼叫 / 近邻黑底白窗；`set_state()` 先应用选中索引再进入页面（修复 `mc_call` / `rib_summary` 使用旧条目打开的问题）；缎带摘要切换宝可梦时同步 `rib_list_sel`。
- **修改 / 新增文件**：`tools/export_pokenav.py`（新增）、`data/pokenav.json`（新增）、`assets/gba/overworld/pokenav/`（新增 80 张 PNG，含 22 张城市缩放图）、`scripts/pokenav_ui.gd`（新增）、`scripts/overworld.gd`（`N` 键与运行时接口 / 窄体字库启动加载 / 绘制委托）、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `215`–`242`（28 张）。
- **验证**：`tests/test_export.gd` **1619 PASS / 0 FAIL**（新增 `_test_pokenav()` 66 项：数据与素材尺寸 / 透明洞 / 烘焙检查、打开互斥、主菜单、区域地图全图 / 放大 / 路线地标 / 缩回 / 返回、Condition 队伍与 Cancel、COOL / BEAUTY 排序与并列名次、搜索雷达与标记翻转、缎带列表 6 只 / 摘要展开 / 不循环移动、Match Call 男女主各 20 人过滤 / 选项 / 滚动 / 检查页立绘目标 / 呼叫 `\p` 5 页与翻页 / 近邻 / 无缎带提示、标题 OAM 坐标、关闭）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 215–242 逐张目检通过（标题 / 子标题位置、立绘、地图玩家与光标、列表窗与列对齐、检查页、呼叫黑底白窗与旋转图标、无缎带提示）；重打包 `hoenn_godot.zip`，在干净目录 `/tmp/zipcheck` 解压 + `--import` 后两套测试复测通过。

## 2026-12-18（四十五）：宝可梦图鉴（POKéDEX）界面

- **需求**：图鉴界面如何（按原版补齐绿宝石的 **POKéDEX** 完整界面：主列表 / 信息页 / 区域页 / 叫声页 / 尺寸比对页 / 搜索页）。
- **原版依据**：`src/pokedex.c`（`CreatePokedexList` 6 种排序与 Hoenn/National 过滤、`Task_LoadInfoScreen` / `PrintMonInfo` / `PrintMonHeight` / `PrintMonWeight`、`LoadScreenSelectBarMain/Submenu` 标签、`Task_LoadSizeScreen` + `SetOamMatrix`、`Task_LoadPokedexStartMenu`、搜索菜单 `HighlightSelectedSearchTopBarItem` / `HighlightSelectedSearchMenuItem` / `DrawOrEraseSearchParameterBox` / `sSearchMovementMap_*` / `DoPokedexSearch` / `SetDefaultSearchModeAndOrder`、`Task_WaitAndCompleteSearch` 等）；`pokedex_area_screen.c`（`BuildAreaGlowTilemap` 边缘位与去角、`DoAreaGlow` 64 帧 BLDALPHA 与 13 帧标记闪烁、`area unknown`）；`pokedex_cry_screen.c`（`DrawWaveformSegment` 1px 列 + 蓝白 8 色渐变带 `sWaveformColor`、`SpriteCB_CryMeterNeedle` 指针轨迹 `rotation(32-peak*208/256)` 与 `x2/y2`）；`pokedex_entries.h`（`pokemonScale` / `pokemonOffset` / `trainerScale` / `trainerOffset`，原版体型公式 `像素 = 64 * 256 / scale`）。
- **实现**：
  - 新增 `tools/export_pokedex.py`：读取 `graphics/pokedex`（各页底图 / 标签条 / 开始菜单 / 滚动条 / 箭头 / 球 / 脚印图集 / 区域高亮 tile / 标记 / 叫声 VU 与指针 / `search_menu.png/.pal/.bin`）与 `src/data/pokemon/pokedex_entries.h`、`pokedex_orders.h`、`pokedex_text.h`、`src/data/region_map/*`、`src/data/pokemon/species_info.h`，导出 `data/pokedex.json`（`hoenn_order` 202、`orders.alphabetical/weight/height` 各 386、`species` 386 条含 category/height_dm/weight_hg/description/pokemon_scale/pokemon_offset/trainer_scale/trainer_offset/footprint、`region_sections`、`region_layout` 15×28、`areas` 118 种、`footprint_cols` 32、`glow_mapping` 256）与 `assets/gba/overworld/pokedex/` 130 张 PNG：按 `search_menu.pal` 4 bank 语义预渲染搜索高亮底图 48 张 `search_bg_{hoenn,national}_tb{0..2}_f{0..7}.png`（顶部 3 按钮与 7 个菜单项标题 / 值区 / 左右 TYPE / OK 的选中白底橙框 / 未选中黑底 / 禁用灰框）与 14×14 tile 弹窗 `search_option_bg.png`（112×112），以及 `bg_*_{national,search}` 三态变体、`tabs_*`、`start_menu_*`、`area_glow.png` / `area_marker.png` / `area_unknown_0..2.png` / `cry_needle.png` / `footprints.png` 等。
  - `scripts/overworld.gd` 新增图鉴运行时（`open_pokedex() / close_pokedex() / is_pokedex_open() / set_pokedex_state() / get_pokedex_state() / pokedex_seen_owned()` 与 `P` 键路由；与对话框 / 脚本 / 淡出 / 碎岩 / 跳跃 / 训练家卡互斥；打开期间 `_tick` 只推进图鉴计时并冻结野外移动）：主列表 11 行窗口 / 左右跳 7 / 上下原版变速滚动 / 三精灵正弦纵缩放 / 旋转球 / 滚动条 / 浮动箭头 / SEEN·OWN 计数与全国四组标签；`Tab` 开始菜单（主列表 4 项、结果列表 5 项）；信息页 4 标签 / 新条目无标签条与顶部提示 / HT·WT 格式与效果字符 / 未拥有文本 / 描述 / 脚印 / 立绘；区域页 `region_layout` 映射 + 边缘位 / 去角高亮 + BLDALPHA 正弦 64 帧 + 特殊区标记 13 帧闪烁 + AREA UNKNOWN；叫声页 WAV 转 `AudioStreamWAV` 播放 + VU 指针 + 波形逐列重建；尺寸页倒数缩放公式；搜索页完整状态机（顶部栏 / 菜单移动表 / 参数弹窗 6 行滚动窗与 B 恢复 / 24 帧 Searching 倒计时 / 成功与失败提示 / 结果列表与 5 项菜单 / SHIFT 应用排序 / B 恢复备份 / CANCEL 退出恢复）。
  - 修正：`get_pokedex_state()` 增加 `search_timer`；搜索参数弹窗按 B 取消时滚动位置恢复（原先被末尾统一写回覆盖）；区域页 tilemap 行偏移 `r+2` 与边缘位 L/R/T/B 方向；未知身高引号使用 `??'??”`；信息页新条目时不画标签条。
- **修改 / 新增文件**：`tools/export_pokedex.py`（新增）、`data/pokedex.json`（新增）、`assets/gba/overworld/pokedex/`（新增 130 张 PNG，其中 48 张 `search_bg_*` 与 `search_option_bg.png`）、`scripts/overworld.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `183`–`214`（32 张）。
- **验证**：`tests/test_export.gd` **1553 PASS / 0 FAIL**（新增 `_test_pokedex()` 51 项：数据 / 素材齐全与尺寸、打开与初始状态、丰缘/全国计数与全国数值列表 293、左右跳 7 与 Down 滚动 + 三精灵 data5、开始菜单滑入 80 / LIST TOP / LIST BOTTOM / CLOSE POKéDEX、信息页四标签与新条目、TREECKO 无分布 AREA UNKNOWN、ZIGZAGOON 5 处高亮、ZUBAT 6 处标记 13 帧闪烁计数、PIKACHU 叫声 20 帧指针 -32 与约 47 帧播完、WAILORD 尺寸缩放数据、未拥有 MEW 禁入 SIZE 与 AREA UNKNOWN、搜索菜单全部交互（S 打开 / CANCEL / NAME GHI 弹窗 / COLOR 9 次 Down 滚动 4 格与 B 取消 / SHIFT 应用最重排序 31 项首项 SWAMPERT / 菜单 B 恢复备份 2 而保留其他参数 / 重开搜索保留排序 / ABC 匹配 7 项成功流程与结果 5 项菜单关闭 / YZ+PINK+DARK 无结果失败流程）、冻结移动、P 键打开与 Esc 关闭）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 183–214 目检（主列表 / 菜单 / 新条目 / 信息页四标签 / 未拥有 / 区域高亮·标记·AREA UNKNOWN / 叫声波形与 VU / 三档尺寸剪影 / 搜索菜单·弹窗·滚动·SHIFT·成功失败流程与结果列表）通过；重打包 `hoenn_godot.zip`，在干净目录 `/tmp/zipcheck` 解压 + `--import` 后两套测试复测通过。

## 2026-12-18（四十四）：训练家卡（TRAINER CARD / 玩家信息界面）

- **需求**：玩家信息界面如何（按原版补齐绿宝石的 **TRAINER CARD**，即野外 START 菜单的玩家信息卡）。
- **原版依据**：`src/trainer_card.c`（`sTrainerCardBgTemplates` / `sTrainerCardWindowTemplates`：`WIN_CARD_TEXT (1,1) 28×18` → 像素偏移 (8,8)、`WIN_TRAINER_PIC (19,5)` → (152,40)；五档星级卡面调色板 `sHoennTrainerCardPals[]` = green / bronze / copper / silver / gold，每份 48 色 3 bank（bank0 卡面、bank1 条纹底、bank2 备用）；`female_bg.pal` 覆盖 bank1 索引 12/13 为粉纹；`DrawStarsAndBadgesOnCard`（星 tile 143 × stars @ 格 (15,7)、徽章第 i 枚 2×2 图块 @ 格 (4+3i,15..16)）；`DrawCardBackStats` / `PrintAllOnCardBack` 背面 6 行按 `hasHofResult / hasLinkResults / hasTrades / pokeblocksWithFriends / contestsWithFriends / frontierBP` 非零才显示；`CountPlayerTrainerStars` 四条件；`sTrainerPicOffset` Hoenn (1,0) → 立绘 @ (153,40)；`Task_TrainerCard` 输入（正面 A 翻面 / B 关闭，背面 B 翻回 / A 关闭）；`Task_DoCardFlipTask`（`Task_AnimateCardFlipDown` cardTop += 7 至 `CARD_FLIP_Y=77`、`Task_DrawFlippedCardSide` 清 BG3 只画目标面、`Task_SetCardFlipped` 中点换面、`Task_AnimateCardFlipUp` cardTop -= 5 至 ≤5 归零，`UpdateCardFlipRegs` `BLDY=(cardTop+40)/10` 压暗 BG0、翻面期间 HideBg(1)/HideBg(3)）；`BlinkTimeColon` 每 >60 帧切换 TIME 冒号；`gText_*` 字符串（`NAME: ` / `IDNo.` / `MONEY` / `POKéDEX` / `TIME` / `{名}'s TRAINER CARD` / `HALL OF FAME DEBUT` / `LINK BATTLES` / `POKéMON TRADES` / `{POKEBLOCK}S W/FRIENDS` / `WON CONTESTS W/FRIENDS` / `BATTLE POINTS WON` / `{bp}BP`）与 `sTrainerCardTextColors`（深灰 98,98,98 / 浅灰 213,213,205）、`sTrainerCardStatColors`（红 230,8,8 / 浅红 255,189,115）。
- **实现**：
  - 新增 `tools/export_trainer_card.py`（`--src /tmp/pokeemerald --out assets/gba/overworld/trainer_card`）：按图块地图（tile bits 0-9、hflip bit10、vflip bit11、palette bank bits12-15，像素索引 & 0xF、索引 0 透明）导出 `bg.png` / `bg_female.png`（240×160 蓝/粉横纹底）、`front_0..4.png` / `back_0..4.png`（五档星级卡面）、`badges.png`（128×16 八枚 16×16 徽章帧）、`star.png`（8×8 金星，tile 143 + star.pal）；立绘复用 `assets/gba/battle/trainers/front/{brendan,may}.png`。
  - `scripts/overworld.gd`：野外按 `T` 打开训练家卡（`_open_trainer_card()` / `close_trainer_card()` / `trainer_card_action()` / `trainer_card_cancel()`；对话框 / 脚本 / 淡出 / 碎岩 / 跳跃期间不可打开，打开期间冻结野外移动、`_tick` 只推进卡片计时与翻面动画）；`_unhandled_input` 卡内 `Z`/`Enter`/`Space`=A、`X`/`Backspace`=B、`Esc`/`T` 关闭；`_draw` 置顶绘制卡片：BG2 条纹底 → BG0 卡面（正面叠 BG3 徽章/金星/立绘，背面无立绘/徽章/星）→ BG1 文字（`_tc_draw_text` 阴影 (+1,+1)，`{POKEBLOCK}` 展开为原版 5 字形连字 0x55..0x59，宽 8+7+8+8+4=35）；翻面动画按原版带内扫描线压缩 + `BLDY` 压暗（27 帧：11 帧下压 + 1 帧换面 + 15 帧上翻），动画期间忽略输入；冒号每 >60 帧闪烁显隐；星级按四条件自动累计；徽章读取 `FLAG_BADGE01_GET..08`，图鉴行读取 `FLAG_SYS_POKEDEX_GET`，金钱读取 `_vm.money`，姓名 / 性别读取 `player_name / player_gender`；新增 `set_trainer_card_stats({...})` 注入 ID / 游玩时间 / 图鉴数 / 殿堂 / 联机胜负 / 交换 / 方块 / 华丽大赛 / BP / 三项星级条件，`get_trainer_card_state()` 导出 `open / on_back / flip_phase / card_top / animating / stars / badges / has_pokedex / caught_mons / play_time / back_rows / bg_path / card_path / pic_path / colon_invisible`。
  - 正面坐标：`NAME: {名}` (24,41)；`IDNo.{5 位}` x=128+(96-w)/2、y=17；`MONEY` (24,65) + `¥{金额}` 右对齐 136；`POKéDEX` (24,81) + 数量右对齐 136；`TIME` (24,97) + `hh:mm`（x0=136-(冒号宽 3+30)=103，小时右对齐至 x0+18、冒号 x0+18、分钟 x0+21）。背面：`{名}'s TRAINER CARD` 右对齐 224、y=17；六行 `top*16+41`，标签 x=24、值右对齐 224（红字浅红影，LINK 仅 `W:`/`L:` 数字与胜负、BP 仅数字红字，其余标签深灰、`BP` 深灰）。
- **修改 / 新增文件**：`tools/export_trainer_card.py`（新增）、`assets/gba/overworld/trainer_card/`（新增 14 张 PNG：`bg.png`、`bg_female.png`、`front_0..4.png`、`back_0..4.png`、`badges.png`、`star.png`）、`scripts/overworld.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `177`–`182`。
- **验证**：`tests/test_export.gd` **1502 PASS / 0 FAIL**（新增 31 项：素材存在/尺寸/像素、默认正面状态、旗标与注入数据、冒号 60/61/122 帧闪烁、翻面 5→35 / 77 / 换面 / 77→7 / 归零各阶段与动画期屏蔽输入、6 行背面统计内容与显示条件、星级 1/4 星与卡面档位、背面 B 翻回 / 背面 A 关闭 / 正面 B 关闭、女性粉纹底 + may 立绘 + 8 徽章掩码、`{POKEBLOCK}` 连字与字宽、按键路由 T/Z/X/Esc、卡内冻结移动）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 177–182 目检（绿/铜/银/金卡面与粉纹底、徽章/星位、立绘 (153,40)、正背面文字与配色对齐、翻面中带压缩+压暗）通过。

## 2026-12-18（四十三）：树果切换滚动过渡完整序列截图（说明 173/174 中途帧）

- **疑问**：后面两张图片（`173` / `174`）为什么那么奇怪——它们不是静止界面，而是树果切换整屏滚动过渡的中途截帧（t=4 / t=5，即下键上移 64px / 上键下移 80px 的瞬间）：窗口文字与树果精灵正按原版阈值逐项清空/刷新、BG1/BG2 正滚到地图空白段，所以出现标题条下被截断的文字与大片蓝纹底。
- **核对原版**：`berry_tag_screen.c::Task_DisplayAnotherBerry` 每帧 `tBerryY += 16; tBerryY &= 0xFF`，`ChangeBgY(1/2, 0x1000, ADD/SUB)` 共 16 帧滚 256px 回原位，`berry_tag.bin` 仅行 3..18（y 24..152）有卡片，BG3 蓝纹固定、BG0 标题条固定——因此过渡中点必然出现卡片离屏的蓝纹空白与新卡底部/顶部滚入；文字清空/打印阈值 48/64/80/96/112/128/144/160/176/192（下滚）与逆序（上滚）已逐项对照通过。
- **新增截图**：`175_berry_tag_scroll_up_seq.png`（下键 CHERI→CHESTO 16 帧序列 4×4）、`176_berry_tag_scroll_down_seq.png`（上键 CHESTO→CHERI 16 帧序列 4×4），并在 README 截图表登记。
- **验证**：序列帧抓取日志 `down f1..f16 dir=1 t=0..15`、`up f1..f17 dir=-1 t=0..15 → dir=0` 与动画状态机一致；未改运行时代码，重打包 zip 后 `/tmp/zipcheck` 复测 `tests/test_export.gd` 1471 PASS / 0 FAIL、`tests/test_vm.gd` 424 PASS / 0 FAIL。

## 2026-12-18（四十二）：树果介绍（BERRY TAG）背景去除黑块（原版 BG3 蓝纹底）

- **需求**：树果介绍界面太多黑色区域了，继续优化下。
- **成因**：原版 `berry_tag.bin` 图块地图未覆盖区域（顶部/底部/边缘空白）entry 为 0，对应 `check_berry.png` 全索引 0 的空白 tile；GBA 上 BG 索引 0 透明，透出的是最底层 BG3——`LoadBerryTagGfx` case 3 把 BG3 整屏填满 `(bank<<12)|0x42`（男性 bank 4 蓝纹 / 女性 bank 5 粉纹）。此前导出把 BG2/BG0 索引 0 直接填成调色板黑色，导致卡片外约 18% 面积为黑块，滚动动画里更是大片黑边。
- **实现**：
  - `tools/export_battle_menu.py::export_berry_tag`：新增导出 `berry_tag_floor.png`（8×8，`check_berry.png` tile 0x42 × bank 4：浅蓝 106,180,213 / 深蓝 41,123,164 横纹）；`berry_tag_bg.png` 改为先平铺蓝纹底 → BG2/BG0 图块地图索引 0 透明叠加 → 米黄标题窗 + 三个白窗（暗像素占比 0）；新增 `berry_tag_scroll.png` 240×256 RGBA 透明滚动层（BG2 标签卡 + BG1 白窗，窗外透明）。
  - `scripts/battle.gd`：树果切换动画先平铺 `berry_tag_floor.png` 作固定 BG3 底，再用 `berry_tag_scroll.png` 按 256px 高地图循环滚动（`_draw_berry_tag_bg_scrolled` 重写为按 `(y+v) mod 256` 显示整张 240×256 滚动层，透明处透出蓝纹底）；BG0 标题条仍置顶固定；静态画面直接用合成后的 `berry_tag_bg.png`。
- **修改 / 新增文件**：`tools/export_battle_menu.py`、`scripts/battle.gd`、`tests/test_export.gd`、`assets/gba/battle/menu/`（新增 `berry_tag_floor.png`、`berry_tag_scroll.png`，重导出 `berry_tag_bg.png`）、`README.md` / `CHANGELOG.md`；重拍截图 164–174。
- **验证**：`tests/test_export.gd` **1471 PASS / 0 FAIL**（新增 6 项：新素材尺寸、背景无黑像素、卡片外浅蓝 106,180,213、蓝纹 tile 双色、滚动层透明/白窗/卡片 alpha）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 167/169/173/174 目检：静态界面背景为原版蓝纹条纹、滚动过渡帧空白区均为蓝纹底无黑块。

## 2026-12-18（四十一）：背包/树果介绍对齐修正与树果切换整屏滚动动画

- **需求**：继续优化（延续四十：打磨背包与 BERRY TAG 界面的像素对位与切换动效）。
- **实现**：
  - `scripts/battle.gd` 背包对位修正（对照原版 `item_menu.c` / `item_menu_icons.c`）：选中道具图标由 (12,76) 改为 (8,72)（原版 32×32 OAM 中心 (24,88)，24×24 图贴 OAM 左上，修正原先右侧/底部溢出白框）；口袋名页签 y 10→9；列表首行 y 20→17（`upText_Y=1` + 窗顶 16，行高 15）、行文字 x 121→120、▶ 光标 113→112；数量 `×n` 右对齐 226→231（窗内 `GetStringRightAlignXOffset(..., 119)`）；行宽截断上限按是否显示数量取 96 / 111；说明文字 (4,105)→(3,105)。
  - **BERRY TAG 切换整屏滚动动画（原版 `Task_DisplayAnotherBerry`）**：`_bag_tag_anim_dir / _bag_tag_anim_t / _bag_tag_anim_from` 状态；有效切换触发 16 帧过渡，每帧背景滚动 16px 共 256px（32×32 图块地图循环）——下键 BG 上移、上键 BG 下移，BG0 标题条 + `BERRY TAG` 标题窗固定置顶，树果大图与 5 个口味环精灵同步移动不循环；`_draw_berry_tag_bg_scrolled` 以 256px 虚拟地图（行 0..15 黑、16..159 底图、160..255 黑）绘制循环滚动；`_berry_tag_part_mode` 复刻原版阈值逐项清空/写入（下滚：名称 48/64、树果 80、尺寸硬度 96/112/128、口味 144、说明 160/176/192；上滚：说明 48/64/80、口味 96、尺寸硬度 112/128/144、树果 160、名称 176/192）；窗口文字在 BG1 上随地图循环滚动（`_berry_tag_text_y`），动画期间忽略按键（原版动画任务不读输入）。
  - BERRY TAG 静态对位修正：标题 y 2→1；名称 (89,33)→(88,33)；`SIZE /` 与 `FIRM /` 标签 x 89→88；说明两行 x 33→32（均为原版窗口内文字偏移 + 窗坐标）。
  - `get_battle_state()` 两分支新增 `bag_tag_anim_dir / bag_tag_anim_step / bag_tag_anim_from`。
- **修改 / 新增文件**：`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `173_battle_berry_tag_scroll_up.png`、`174_battle_berry_tag_scroll_down.png`（并重拍 164–172）。
- **验证**：`tests/test_export.gd` **1465 PASS / 0 FAIL**（新增 7 项：滚动方向/进度与上下滚阈值断言、动画期间 B 键忽略、结束复位、边界不触发动画）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 164–174 目检（背包图标入框、列表/数量右对齐、树果介绍文字贴窗位、上下滚过渡帧逐层对齐）通过。

## 2026-12-18（四十）：背包五口袋与树果介绍（BERRY TAG）界面

- **需求**：背包界面和树果介绍界面如何（按原版补齐 5 口袋背包切换与 BERRY TAG 树果介绍）。
- **实现**：
  - 新增 `tools/export_berries.py`：从原版 `src/berry.c` 的 `gBerries[]` 解析 43 条树果（id / 名称 / 硬度 / 尺寸 / 产量 / 两段说明 / 五口味 / 光滑度），与 `data/items.json` 的 berries 口袋道具（id 133..175）配对，写 `data/berries.json`。
  - 扩展 `tools/export_battle_menu.py`：`bag_pockets.png`（`bag_male.png` 帧 1..5 → 5 个口袋各 64×64）、`pocket_dot_on.png`（`menu.png` tile 0x2B + bank1 8×8 红色口袋指示方块）、`bag_arrows.png`（`graphics/interface/scroll_indicator.png` 两帧按 `sSpriteAnimTable_ScrollArrowIndicator` 翻转组合烘焙成 16×64 四帧 LEFT/RIGHT/UP/DOWN，`red.pal` 调色板）、`berry_tag_bg.png`（原版 `berry_tag.bin` + `berry_tag_title.bin` 图块地图按 `check_berry.png` / `check_berry.pal` 6 组 bank 渲染 240×160，叠米黄标题窗 (238,222,172) 与三个白色窗口框）、`flavor_circle.png`（`check_berry_circle.png` 64×64 红橙椭圆环）、`berries/<KEY>.png` 43 张 64×64 树果大图（`graphics/berries/<name>.png` 48×48 居中 + 8px 透明边）。
  - `scripts/battle.gd` 背包升级为原版 5 口袋：`BAG_POCKETS` / `BAG_POCKET_LABELS`（ITEMS / POKé BALLS / TMs & HMs / BERRIES / KEY ITEMS），←→ 循环切换（`_bag_pocket_cursors` 各口袋独立记忆光标）；绘制页签口袋名（黑字金影）、左右切换箭头 @ (20,8)/(92,8)、口袋指示红块 @ (40+8p,24)、背包图案按帧切换、列表 8 行行名（`_bag_row_label` 按道具 pocket：树果 `No.%02d 名称`、TM `TM01 招式名`、其余原名并超 100px 截断）、数量 ×n（KEY ITEMS 不显示）、滚动提示改为原版上下居中弯曲箭头 @ (164,4)/(164,140)（仅超出 8 行时按滚动位置显示）；新增 BERRY TAG 界面：标题 `BERRY TAG`、`No.%02d 名称`、树果大图 (24,32)、`SIZE / 硬度` 数值（`_berry_size_text` 复刻原版 PrintBerrySize，0 → `???`）、5 个口味椭圆环与两行原版说明；树果口袋按 A 打开，↑↓ 在同一树果口袋内切换（同步列表光标，边界停住），A/B 返回背包；`get_battle_state()` 增加 `bag_pocket / bag_pocket_key / bag_pocket_label / bag_pocket_items / bag_tag_open / bag_tag_key`（双打分支补 `bag_cursor`）；默认背包装入 13 种树果（CHERI / ORAN 各 2，其余 1）。
- **修改 / 新增文件**：`tools/export_berries.py`（新增）、`data/berries.json`（新增）、`tools/export_battle_menu.py`、`assets/gba/battle/menu/`（新增 `bag_pockets.png`、`pocket_dot_on.png`、`bag_arrows.png`、`berry_tag_bg.png`、`flavor_circle.png`、`berries/*.png` 43 张）、`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；新增截图 `164`–`172`。
- **验证**：`tests/test_export.gd` **1458 PASS / 0 FAIL**；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 164–172 目检（口袋页签 / 切换箭头 / 指示红块 / 5 帧背包 / 列表与数量 / 滚动箭头 / 空口袋白框，BERRY TAG 标题 / 名称 / 尺寸硬度 / 口味环 / 两行说明）通过。

## 2026-12-18（三十九）：缎带详情背景视觉优化

- **需求**：缎带背景优化下（上一版缎带详情外底米绿纯色、内容区近白纯色与 cream 面板均无纹理，观感偏平）。
- **实现**：`tools/export_battle_summary.py` 新增 `export_ribbon_bg` → `assets/gba/battle/summary/ribbon_bg.png`（240×160 程序化像素背景）：深绿 2×2 斜纹织纹底（(28,88,68)/(24,78,60)）+ 1px 边线与四角亮饰点；圆角纸卡 (8,8,224×144) 带 2×2 偏移投影与深绿 2px 外框 / 中绿边 / 米白高光内边 / 暖白纸底；网格区 8px 间隔淡点阵纸纹；绿色标题条圆角渐变（顶部亮绿高光 → 中绿 → 暗绿底边）+ 金色细线收边；底部说明框 2px 绿框 + cream 底细横纹与高光 / 暗边。`_draw_summary_ribbon_detail` 改为直接绘制该背景纹理（缺失时回退纯色矩形），选中格加内侧白高光与底边暗红描边，分页圆点改写为 4×4 深描边/红色高亮两点式并加 inactive 顶部高光；说明面板文字与图标下移 1–2px 适配 2px 内框（名称 y107、序号 y109、说明 121/134 行距 13、图标 y109），空缎带 `No ribbons.` 居中 y120。
- **修改 / 新增文件**：`tools/export_battle_summary.py`、`assets/gba/battle/summary/ribbon_bg.png`（新增）、`scripts/battle.gd`、`tests/test_export.gd`（`sum_need` 增加 `ribbon_bg.png` 240×160）、`README.md` / `CHANGELOG.md`；重拍截图 `158`–`161`。
- **验证**：`tests/test_export.gd` **1424 PASS / 0 FAIL**；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 158–161 目检（织纹底/圆角纸卡投影/渐变标题条/点阵网格/cream 细纹面板/选中框/分页圆点/空缎带）通过。

## 2026-12-18（三十八）：华丽大赛招式页、缎带详情与叫声播放

- **需求**：做华丽大赛招式页、缎带详情与叫声播放（在精灵详情中补齐原版第四页 CONTEST MOVES、SKILLS 页可打开缎带详情子界面，并在进入详情时播放该宝可梦叫声）。
- **原版依据**：`src/pokemon_summary_screen.c`（页枚举 `PSS_PAGE_INFO/SKILLS/BATTLE_MOVES/CONTEST_MOVES`；`PSS_LABEL_WINDOW_CONTEST_MOVES_TITLE (0,0) 11×2` 标题 `gText_ContestMoves`、提示窗 (22,0) 8×2 → INFO `A CANCEL` / SKILLS `A RIBBONS` / 两招式页 `A INFO`；两招式页共用 `sPageMovesTemplate`；`SetContestMoveTypeIcons` → `NUMBER_OF_MON_TYPES + gContestMoves[move].contestCategory` 32×16 图标 (85,32+16i)；`PrintMoveNameAndPP` 的 PP 连字与四档色；`PSS_LABEL_WINDOW_MOVES_APPEAL_JAM (1,15) 5×4 → (8,120)`、`gText_Appeal`/`gText_Jam` (0,1)/(0,17) 白字灰影；`DrawContestMoveHearts`：`gContestEffects[effect].appeal|jam` 为 `0xFF` 记全空否则 ÷10，APPEAL 8 颗 (x=6..9,y=15..16 像素 48..80,120..136)、JAM 8 颗 y=136..152，空心底图烘焙 + 满心 tile `0x103A`/`0x103C`；`PrintContestMoveDescription` 选招模式打印 `gContestEffectDescriptionPointers` 到 DESCRIPTION 窗 (86,121)；`PrintRibbonCount`：`ribbonCount==0` → `NONE`，否则 `RIBBONS: {STR_VAR_1}` 居中于 x=166 宽 70；`SpriteCB_Pokemon` → `PlayMonCry` → `PlayCry_ByMode(CRY_MODE_NORMAL)`）、`include/constants/pokemon.h`（32 个 `RIBBON_*` 0..31：CHAMPION、COOL/BEAUTY/CUTE/SMART/TOUGH 各 4 档、WINNING/VICTORY/ARTIST/EFFORT、MARINE..WORLD 赠品类）、`data/text/ribbon_descriptions.h` / `gift_ribbon_descriptions.h`（各缎带两行原版说明与 `gRibbonDescriptionPointers`）、`src/pokenav_ribbons_summary.c`（`sRibbonGfxData` 32 个 key → `graphics/pokenav/ribbons/icons_big.png` 12 帧 32×32 + 调色板 1..5）、`src/data/contest_moves.h` / `contest_text_tables.h` / `data/text/contest_strings.inc`（354 招分类 / 效果 / appeal / jam 与 48 个竞赛效果说明）。
- **实现要点**：
  - 新增 `tools/export_contest_data.py`：解析原版 `contest_moves.h`、`contest_text_tables.h`、`contest_strings.inc`、`ribbon_descriptions.h`、`gift_ribbon_descriptions.h` → `data/contest.json`（5 分类、48 效果、354 招 `{category, effect, appeal, jam}`，appeal/jam 已 ÷10，`-1` 表示全空）与 `data/ribbons.json`（`order` 32 项 + `ribbons[key] = {id, name, desc, icon}`，gift ribbons 用通用纪念缎带说明）。
  - 扩展 `tools/export_battle_summary.py`：`bg_outputs` 按地图合成 4 张 240×160 底图（新增 `bg_contest.png`）；导出 5 个分类图标 `contest/<CATEGORY>.png` 32×16、填心贴图 `heart_appeal_filled.png`（tile 0x103A）/ `heart_jam_filled.png`（0x103C）8×8（bank1 索引 0 用 `palette[0xE]` 橄榄底色）、32 个缎带大图标 `ribbons/<KEY>.png` 32×32（`icons_big.png` 索引 1..15 映射 `icons1..5.pal`）。
  - `scripts/battle.gd`：
    - 摘要扩展为四页：`SUMMARY_BG / SUMMARY_TITLES / SUMMARY_PROMPTS` 数组化，`_summary_page` 0..3 循环（←→ 或 -2/2），`_set_summary_page` 夹取到 3；提示窗按页显示 `A CANCEL / RIBBONS / INFO / INFO`；`_summary_page < 2` 时才画 `/物种`、Lv、性别与收服球，使 CONTEST 页与 BATTLE MOVES 页一致。
    - 新增 `_draw_summary_move_selector / _draw_summary_move_rows` 供两个招式页共用（4 行招式名白字灰影、`{PP}` 连字 + PP 四档色右对齐 236、空槽 `-`/`--`、10 段红橙选中框）；重写 `_draw_summary_moves` 复用；新增 `_summary_contest_info(mid)`（读 `contest.json`）与 `_draw_summary_contest(data)`（分类图标 32×16 (85,32+16i)、APPEAL / JAM 白字灰影 (8,121)/(8,137)、`_draw_summary_contest_hearts` 叠画填心、DESCRIPTION 两行原版竞赛效果说明）。
    - 缎带：`_ribbon_defs / _normalize_ribbon_key`（支持 KEY / 简写 / `_RIBBON` 补全 / 分类前缀 / 带后缀归一化）、`_summary_ribbons_of(nd)`（数组 KEY / 数字 ID / 字典开关 → 按原版 ID 排序定义数组）、`_summary_mon_data` 返回 `ribbons / ribbon_count`；SKILLS 页 RIBBON 槽显示 `NONE` 或 `RIBBONS: %2d` 居中槽；新增 `_draw_summary_ribbon_detail(data)`（米绿底 + 近白框 + 绿色标题条 `RIBBONS` / `昵称 LvN` / `B` `BACK`、6×2 网格 32×32 图标、选中格浅黄底 + 红橙 (255,82,49) 2px 框、每页 12 枚的分页圆点、底部 cream 面板图标 / 红字橙影名称 / `n/total` / 两行说明、空时 `No ribbons.`）；`_handle_summary_input` 在详情中用 ←→ 顺序切格、↑↓ 跨行 ±6（>6 枚时）、A / B 返回 SKILLS；`_open_summary / _set_summary_page / _exit_summary` 重置状态；状态导出 `summary_ribbon_detail / summary_ribbon_cursor`。
    - 叫声：新增 `_ensure_summary_cry_player / _load_summary_cry_stream / _play_summary_cry / _stop_summary_cry`，进入详情（及切换查看对象）时按 `pokemon.json.cry.file` 加载 `data/cries/*.wav`（RIFF 解析、8 位无符号 PCM 翻转符号位、单次播放、缓存复用），缺文件回退 `cries/<species>.wav`，退出详情停止；状态导出 `summary_cry / summary_cry_species / summary_cry_playing / summary_cry_play_count`。
    - `_summary_mon_data` 支持队伍条目显式 `moves` 覆盖（在场槽位同样生效）。
- **修改 / 新增文件**：`tools/export_contest_data.py`（新增）、`data/contest.json` / `data/ribbons.json`（新增）、`tools/export_battle_summary.py`、`assets/gba/battle/summary/`（新增 `bg_contest.png`、`contest/*.png` 5 张、`heart_*_filled.png` 2 张、`ribbons/*.png` 32 张）、`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`；重拍 `150_battle_summary_skills.png`，新增截图 `156_battle_summary_contest.png`、`157_battle_summary_contest_move2.png`、`158_battle_summary_ribbons.png`、`159_battle_summary_ribbons_sel.png`、`160_battle_summary_ribbons_page2.png`、`161_battle_summary_ribbons_empty.png`、`162_battle_summary_contest_move3.png`、`163_battle_summary_contest_move4.png`。
- **验证**：`tests/test_export.gd` **1423 PASS / 0 FAIL**（原 1391，+32：新素材 / 数据文件、四页循环与 CONTEST 光标、`_summary_contest_info` 多招样本、缎带 key / ID / 字典解析与排序、SKILLS 打开缎带详情 / 光标导航 / 跨页 / B 返回、进入详情叫声文件与播放计数、切换对象播放 MUDKIP 叫声）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 150 / 156–163 目检（四页循环与分页圆点、分类图标 / APPEAL·JAM 心数 / 竞赛说明、缎带网格 / 选中框 / 分页点 / 说明面板 / 空缎带、SKILLS 缎带计数）通过。

## 2026-12-18（三十七·补丁）：精灵详情（SUMMARY）与队伍操作菜单视觉打磨

- **需求**：精灵详情再打磨一下，精灵界面操作框打磨一下（对上一版摘要三页与队伍操作菜单做原版观感与布局精修）。
- **原版依据**：`src/pokemon_summary_screen.c`（`InitWindows(sSummaryTemplate)` 透明文本窗口、`sTextColors[colorId]` 与 `sTextColorTable`/窗口 bank6 调色板、`PrintNotEggInfo`/`PrintGenderSymbol`、`PrintMonOTName`（OT 性别 0→colorId5 青蓝 / 否则 6 粉红）、`PrintMonOTID` 右对齐 232、`PrintLeftColumnStats`/`BufferRightColumnStats`/`PrintExpPointsNextLevel` 3 位右对齐槽、`DrawExperienceProgressBar` 8×8 图块 64 tick、`PrintMoveNameAndPP`（`sMovesPPLayout="{PP}{DYNAMIC 0}/{DYNAMIC 1}"`，`GetCurrentPPToMaxPPState` 四档色）、`CreateMoveSelectorSprites`/`SetMainMoveSelectorColor`（10 段 16×16 红橙 (255,82,49) 选中框，x 81..241）、`PrintMovePowerAndAccuracy`、`HiddenPage`/SwitchToMoveSelection 中 `ClearWindowTilemap(PSS_LABEL_WINDOW_PORTRAIT_SPECIES)` 让位给 POWER/ACC 窗）、`src/text.c` / `include/constants/characters.h`（`CHAR_EXTRA_SYMBOL=0xF9`：`{PP}` 为 0x100|0x06 额外符号区 PP 连字 glyph，宽 10）、`src/party_menu.c`（`DisplaySelectionWindow`：窗 (19,19-2n) 10×2n、`DrawStdFrameWithCustomTileAndPalette(0x4F,13)`、`sFontColorTable[3]` 深灰字 (96) + 浅灰影 (208,200) + 近白底 (248,248,248)、`▶` `gText_SelectorArrow3`、`cursorDimension=8`）。
- **实现要点**（`scripts/battle.gd`）：
  - **摘要底图不再盖窗口**：移除原先标题 / 提示 / 三页内容上的蓝色九宫格边框与白底紫框，三页改为透明文本窗按模板坐标直接叠在原版底图上；页眉标题 `POKéMON INFO/SKILLS`、`BATTLE MOVES` 白字灰影，右上 `A CANCEL` / `A INFO`（`a_button.png` + 黑字浅灰影），页眉 4 个分页圆点按当前页动态重画（当前页白芯浅紫边，其余深芯）
  - **配色按 bank6/7/8 精确分层**：新增 `C6_*`（黑/浅灰/白/灰/红/橙/蓝系/粉系/青系等）与 `C8_PP_COLORS`（PP 四档：黄 (213,197,0)/(255,246,139)、橙、红、灰 (74,74,74)/(222,222,222)）；白字灰影 / 黑字浅灰影 / 性别蓝粉 / OT 青粉 / 性格红字橙影按原版 `sTextColors` 与 `{COLOR}/{SHADOW}` 动态色还原。
  - **INFO**：重写 `_draw_summary_info()`：OT/ 与名字（`ot_gender` 支持青/粉）、IDNo. 右对齐 232、TYPE/ + 32×16 属性图标 (120/160,48)、ABILITY 名 (88,73) 与说明 (88,89)、TRAINER MEMO `HARDY nature,`（性格红字橙影 + 其余黑字浅灰影）与 `met at Lv.5.`（等级数字红字橙影）。
  - **SKILLS**：重写 `_draw_summary_skills()`：ITEM / RIBBON 居中（宽 72 / 70，超宽降级小字）、STATS 两列标签居中（白字灰影）、黑字数值（HP `cur/ max` 两位值 3 位右对齐槽至 174，攻击/防御 174，右列 SP.ATK/SP.DEF/SPEED 右对齐 236）、EXP. POINTS / NEXT LV. 右对齐 236；新增 `_draw_summary_exp_bar()` 按 8 个 8×8 图块绘制 64 tick（紫框 / 白高光 / 紫边 / 填充或空槽明暗交替竖纹），0 tick 时保持空槽。
  - **MOVES**：重写 `_draw_summary_moves()`：属性图标 (85,32+16i)；接入原版 `move_sel_left/mid/right.png` 10 段选中框（x 81..241）；招式名白字灰影（超 72 降级小字）；PP 用 `{PP}` 连字符 `glyph 0x106`（宽 10）+ 两数值右对齐槽至 236，按 `_summary_pp_state()` 四档着色，空槽 `-` / 居中灰色 `--`；POWER / ACCURACY 标签 (8,121)/(8,137) 白字灰影 + 数值右对齐 79（<2/0 显示 `---`）；描述黑字浅灰影 2 行。
  - **修 3 个上一版缺陷**：① `_char_code("\u0006")` 误当字符 6（È）→ 改为 0x106 额外符号区 PP 连字；② PP 布局右缘按连字宽 10 校为 196..236，不再溢出屏右缘；③ 按原版 MOVES 页隐藏 `/物种`、Lv、性别（及收服球），消除与 POWER / ACCURACY 面板的叠字；另支持 `ot_gender` 粉/青 OT 名。
  - **队伍操作菜单**：`_draw_party_action_menu()` 改为 `_draw_sum_frame(content)`（8px 九宫格边框外扩贴屏右下）→ 内容铺近白 (248,248,248) → `▶` 光标在 content.x、条文字 content.x+8、色 (96,96,96) / 影 (208,208,200)（`sFontColorTable[3]`），行高 16、偏移 +1；两 / 三项菜单高度自适应。
- **修改 / 新增文件**：`scripts/battle.gd`、`tests/test_export.gd`（+10 断言：选中框三段 16×16 及红橙 (255,82,49)、`_summary_pp_state` 四档规则 5 组、单只队伍菜单 2 项）、`README.md` / `CHANGELOG.md`；新增截图 `154_battle_summary_info_mudkip.png`、`155_battle_summary_moves_mudkip.png`，重拍 `147`–`153`。
- **验证**：`tests/test_export.gd` **1391 PASS / 0 FAIL**（原 1381，+10）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 147–155 目检（透明文本窗与底图对齐、文字/数值右对齐与配色、分页圆点、EXP 空槽、PP 连字与四档色、红橙选中框、MOVES 页物种行隐藏、操作菜单边框/白底/▶ 光标）通过。


## 2026-12-18（三十六）：精灵操作菜单与精灵详情（SUMMARY）界面

- **需求**：精灵操作界面和精灵详情界面如何（队伍界面按 A 后缺少原版操作菜单，也没有可查看的精灵详情/摘要界面）。
- **原版依据**：`src/party_menu.c` + `src/data/party_menu.h`（`sCursorOptions` / `sPartyMenuActions`：战斗内多只精灵 `sPartyMenuAction_ShiftSummaryCancel = {MENU_SHIFT, MENU_SUMMARY, MENU_CANCEL1}`、单只 `SummaryCancel`，文案 SHIFT / SUMMARY / CANCEL；`DisplaySelectionWindow` 窗口 tile (19, 19 - numActions*2) 宽 10 高 numActions*2、光标 ▶、可见选项上限 3；`CursorCb_Summary` → `ShowPokemonSummaryScreen`）、`src/pokemon_summary_screen.c`（`sSummaryTemplate` 标题窗 (0,0) 11×2 / 提示窗 (22,0) 8×2 / 肖像 DEX (1,2) 4×2、昵称 (1,12) 9×2、物种 (1,14) 9×4；`sPageInfoTemplate` OT (11,4) 11×2、ID (22,4) 7×2、TYPE (11,6) 18×2、ABILITY (11,9) 18×4、MEMO (11,14) 18×6；`sPageSkillsTemplate` ITEM (10,4) 10×2、RIBBON (20,4) 10×2、STATS 左右标签 (10,7)/(22,7) 与数值 (16,7)/(27,7)、EXP 标签 (10,14) 11×4 与数值 (24,14) 6×4 + 底部经验条；`sPageMovesTemplate` 招式名 (15,4) 9×10、PP (24,4) 6×10、DESCRIPTION (10,15) 20×4、POWER/ACCURACY 窗 (1,15) 9×4；`PrintPageNamesAndStats` / `PrintNotEggInfo` / `PrintGenderSymbol` / `PrintMonOTName` / `PrintMonOTID` / `PrintMonAbilityName` / `PrintMonAbilityDescription` / `PrintMonTrainerMemo` / `PrintLeftColumnStats` / `PrintRightColumnStats` / `PrintExpPointsNextLevel` / `PrintMoveNameAndPP` / `PrintMovePowerAndAccuracy` / `SetMonTypeIcons`（属性标签 (120,48)/(160,48) 32×16）/ `SetMoveTypeIcons`（(85,32+16i)）/ `CreateMonSprite`（64×64 中心 (40,64)）/ `CreateCaughtBallSprite`（16×16 球中心 (16,136)））、`src/graphics.c`（`gSummaryScreen_Gfx/Pal` 取自 `tiles.png` 128 色 palette、`gSummaryPage_{Info,Skills,BattleMoves}_Tilemap`）、`graphics/summary_screen/*`、`graphics/types/*.png`。
- **实现要点**：
  - 新增 `tools/export_battle_summary.py`：按 32×32 tilemap（bits 12-15 选 16 色 bank，tile 0 索引 0 填 backdrop 米绿 (180,180,115)）渲染并裁出 `bg_info.png` / `bg_skills.png` / `bg_moves.png` 240×160；导出 18 个属性标签 `types/<TYPE>.png` 32×16 与 `a_button.png` / `b_button.png` 16×16。
  - `scripts/battle.gd` 新增 `party_action` / `summary` 阶段：队伍界面按 A 打开原版操作菜单（单打多只 SHIFT / SUMMARY / CANCEL，单只或双打 SUMMARY / CANCEL；窗 (152,104,80,48) 或 (152,120,80,32)，▶ 光标，B 取消；SHIFT 走原 `_party_action_shift()` 换宠与"已在场 / 不能战斗 / 双打不可换"提示）；`_open_summary()` / `_set_summary_page()` / `_exit_summary()` 与 `_handle_summary_input()` 支持 ←→（含 L / R）循环切 INFO / SKILLS / MOVES、↑↓ 在 MOVES 页移动招式光标、A 在 INFO 页退出 / MOVES 页回 INFO、B 返回队伍。`_draw_summary_screen()` 按页绘制原版底图（技能 / 招式页左侧复用信息页精灵背景框），`_draw_summary_portrait()` 三页共用左侧肖像（`battle/mons` 64×64 大图 (8,32)、No.xxx 图鉴号、昵称、`/物种` + Lv + ♂/♀、16×16 收服球 (8,128)，MOVES 页左下为效果窗故不画球）；`_draw_summary_info()`（OT/名字、IDNo.、TYPE/ + 属性图标、ABILITY 特性名与说明、TRAINER MEMO 性格红字绿影与 `Met at Lv.x.`）、`_draw_summary_skills()`（ITEM / RIBBON、六项能力两列白窗、EXP. POINTS / NEXT LV.、底部 EXP 槽蓝色进度）、`_draw_summary_moves()`（4 行招式名 + 属性图标 + 按剩余比例黑/橙/红的 `PP 当前/最大`、紫色选中框、EFFECT POWER / ACCURACY、DESCRIPTION 自动换行且 `description` 的字面 `\n` 转真换行、`'`→`’`）。
  - `_summary_mon_data(slot)` 统一整理物种 / 图鉴号 / 名字 / HP / 性格 / 特性与英文说明 / 类型 / 能力值 / 招式与 PP / 经验与下一级差值 / OT 名字与 ID / 性别 / 球种：在场槽位取 `_battle["a"]` 实时数据，其余槽位按队伍条目经 `BattleSim._make_mon` 补算并沿用 `_party_slot_info` 的 HP（含 0 血濒死）；`get_battle_state()` 增加 `party_action / party_action_cursor / summary_page / summary_slot / summary_move_cursor`。
  - **测试**：`tests/test_export.gd` 的 `_test_battle_menu_ui()` 追加 33 条断言（导出工具、5 项素材尺寸、18 个属性标签与 FIRE 32×16、操作菜单打开 / SHIFT·SUMMARY·CANCEL 列表与光标、进入 SUMMARY、INFO 页字段（物种 / 图鉴号 / 特性 / 属性 / 实时 HP / 招式 / 能力值 / 经验）、翻页循环与 MOVES 招式光标、MOVES 页 A 回 INFO、取消返回队伍、第 2 只受伤与道具性格、濒死槽位 0/22、操作菜单 SHIFT 换宠生效为 MUDKIP）。
- **修改 / 新增文件**：`tools/export_battle_summary.py`（新增）、`assets/gba/battle/summary/*`（3 底图 + 18 属性标签 + 2 按键图标）、`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`、新增截图 `148_battle_party_action.png`、`149_battle_summary_info.png`、`150_battle_summary_skills.png`、`151_battle_summary_moves.png`、`152_battle_summary_skills2.png`、`153_battle_summary_moves2.png`。
- **验证**：`tests/test_export.gd` **1381 PASS / 0 FAIL**（原 1348，+33）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 148–153 目检（操作菜单、三页布局、受伤 / 道具 / 性格、第二招选中与描述 / 威力 / 命中切换）通过。
- **说明**：详情界面实现 INFO / SKILLS / BATTLE MOVES 三页，未做华丽大赛招式页、缎带详情与宝可梦叫声播放（项目无华丽大赛 / 缎带数据）；MOVES 页左下 EFFECT 窗在普通查看模式下原版隐藏、这里保留显示 POWER / ACCURACY 并在该页隐藏左下精灵球避免遮挡；性格 / 性别 / OT / ID 在队伍数据缺省时使用确定性默认值（`BRENDAN` / `12345` / 按性别比例与槽位）展示。

## 2026-12-18（三十五）：背包界面与精灵（队伍）界面改用原版素材与布局

- **问题**：战斗里按 BAG / POKéMON 只有一个九宫格白盒 + 几行小号文字（道具名 + 数量 / 名字 + Lv），没有道具图标、精灵图标、HP 条和说明文本，与上几轮已原版化的战斗画面不协调。
- **原版依据**：`src/item_menu.c`（`sDefaultBagWindows`：列表窗 (14,2) 15×16、说明窗 (0,13) 14×6、页签窗 (4,1) 8×2；`MAX_ITEMS_SHOWN=8`、`sItemListMenu` 的 FONT_NARROW / item_X=8 / cursor_X=0；`BagMenu_ItemPrintCallback` 数量右对齐 119；`PrintItemDescription` FONT_NORMAL 黑字浅灰阴影）、`src/item_menu_icons.c`（背包图案精灵中心 (68,66) 64×64 取 ITEMS 帧；道具图标精灵 x2=24,y2=88 → 左上 (12,76)）、`src/data/item_icon_table.h` + `src/data/graphics/items.h`（道具图标与共享图形/调色板映射）、`src/party_menu.c` + `src/data/party_menu.h`（单打槽位：左大框 (1,3) 10×7、右 5 条 (12,1/4/7/10/13) 18×3、`sSlotTilemap_*`、`sPartyBox*PalIds` 调色板覆盖、`sPartyMenuSpriteCoords` 精灵球/图标中心、`sPartyBoxInfoRects` 名字/等级/HP/血条局部坐标、`DisplayPartyPokemonHP` / `DisplayPartyPokemonHPBar` 数字与血条 48×3、`CreateCancelConfirmWindows` CANCEL 按钮、`gText_Cancel`）、`src/pokemon_icon.c`（`gMonIconPaletteIndices` 与 32×64 图标两帧）、`graphics/bag/*`、`graphics/party_menu/*`、`graphics/items/*`、`graphics/fonts/latin_narrow.png`。
- **实现要点**：
  - 新增 `tools/export_battle_menu.py`：渲染 `bag_bg.png` / `party_bg.png`（240×160）、`bag_items.png`（64×64 ITEMS 帧）、`slot_main{, _sel, _faint, _sel_faint}.png`（80×56）与 `slot_wide{, _sel, _faint, _sel_faint}.png`（144×24）、`slot_wide_empty.png`、`pokeball.png`（32×64 两帧）、`icons/<SPECIES>.png` 386 张（32×64，含 CASTFORM / UNOWN 路径处理）、`items/<KEY>.png` 310 张（24×24，按 `item_icon_table.h` 处理 SUPER_POTION 等共享图形 + 独立调色板）、`font_narrow.png` + `font_narrow_widths.json`（512 项）。
  - `scripts/battle.gd`：加载 `data/items.json` 与窄体字；`_draw()` 在 `bag_menu` / `party_menu` 阶段整屏切换为新界面；`_draw_bag_screen()` 按原版布局绘制页签（黑字金阴影 ITEMS）、左侧背包图案与选中道具 24×24 图标、右侧 8 行列表（窄体字名称、右对齐 ×数量、▶ 光标、超出滚动三角）、下方说明框（`desc_en` 自动换行）；`_draw_party_screen()` 绘制 6 槽位（普通 / 选中橙色框 / 濒死棕橙框 / 选中濒死粉橙框）、先精灵球后 32×32 小图标（按原版 subpriority）、名字 / Lv / HP 数字（hp/max 居中于血条下）、48×3 血条（绿 / 黄 / 红阈值同血条框）、空槽框与 CANCEL 文字；`_party_slot_info()` 对在场槽位取战斗实时 HP/名字，其余槽位缺 HP 数据时用 `BattleSim._make_mon` 补算；临时消息（不能捕捉 / 不能换宠 / 已在场等）以底部消息框叠加显示；`get_battle_state()` 增加 `bag_cursor` / `party_cursor`。
  - **测试**：`tests/test_export.gd` 新增 `_test_battle_menu_ui()` 35 条断言（导出工具、20 项素材与尺寸、图标 386 / 道具 310 / 字宽 512、窄体字与道具英文说明加载、槽位 HP 数据 12/26、0/22、在场实时满血、BAG / POKéMON 进入与取消返回、背包光标导航）。
- **修改 / 新增文件**：`tools/export_battle_menu.py`（新增）、`assets/gba/battle/menu/*`（2 底图 + 背包帧 + 精灵球 + 9 槽位框 + 窄体字 + 386 图标 + 310 道具图标）、`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`、新增截图 `146_battle_bag.png` / `147_battle_party.png`。
- **验证**：`tests/test_export.gd` **1348 PASS / 0 FAIL**（原 1313，+35）；截图 146 / 147 目检（背包八行列表 + 说明框、队伍 6 槽位 + 绿 / 黄 / 红 / 濒死血条与选中框）通过；`tests/test_vm.gd` 回归通过；干净目录解压复测通过。
- **说明**：背包 / 队伍界面沿用单打战斗背包（ITEMS 口袋）与战斗换宠场景，未实现口袋左右切换（L/R）与道具使用确认弹窗（沿用直接使用流程）。

## 2026-12-18（三十四·补丁）：修复双打血条框文字 / HP 条压左边框被遮挡

- **问题**：双打（2v2）四个血条框的名字首字母与 HP 标签压在左边框上，部分被边框遮挡；原因是双打血条框沿用了过小的水平偏移（名字 +6、HP 图标 +7、血条 +23）。
- **修复**：`scripts/battle.gd` 的 `_draw_doubles_healthbox()` 改用与单打相同的框内偏移——名字玩家 `x+14` / 对手 `x+8`，等级右对齐 `x+84`，HP 图标 `x+24`、48px 血条从 `x+40` 起，与双打框内区（玩家 x+12..97、对手 x+4..89）完全吻合；重拍 `screenshots/140_battle_doubles_menu.png` 与 `141_battle_doubles_target.png` 目检，四个框内名字、等级、HP 字样与血条均完整可见。
- **验证**：`tests/test_export.gd` 1313 PASS / 0 FAIL，`tests/test_vm.gd` 424 PASS / 0 FAIL。

## 2026-12-18（三十四）：战斗精灵站位修复 + 其他场地 / 天气 / 双打 / 训练家人物

- **需求**：我方精灵被场地盖住了，另外其他场地、天气、双打、人物也得看下。
- **原版依据**：`src/battle_anim_mons.c`（`sBattlerCoords` 单打 / 双打站位表、`GetBattlerSpriteFinal_Y` = `y_offset + coords.y`，玩家 +8 并封顶 `160-64+8=104`，敌方扣 `gEnemyMonElevation`）、`src/data/pokemon_graphics/{front,back}_pic_coordinates.h`、`src/data/pokemon_graphics/enemy_mon_elevation.h`、`src/battle_interface.c`（`InitBattlerHealthboxCoords` 单打 / 双打血条框中心、`sHealthbox*SpriteTemplates` 64×32 OAM、`UpdateHpTextInHealthboxInDoubles`、`UpdateLvlInHealthbox`）、`src/battle_setup.c`（`BattleSetup_GetEnvironmentId` 场地判定）、`src/battle_controller_{player,opponent}.c`（训练家正面中心 (176,40) / 玩家背面中心 (80,80)）、`src/data/trainer_graphics/{front,back}_pic_tables.h`、`src/data/trainers.h`、`graphics/weather/*`。
- **实现要点**：
  - **精灵站位修复**：`tools/export_battle_sprites.py` 解析 `gMonFrontPicCoords` / `gMonBackPicCoords` 的 `y_offset` 与 `gEnemyMonElevation` 写入 `data/battle/sprites.json`（386 种全部带 `front_y_offset / back_y_offset / elevation`）；`battle.gd` 新增 `_mon_sprite_pos()` 按 `sBattlerCoords + y_offset`（我方 +8 封顶 104、敌方减 elevation）与 64×64 OAM 中心锚点计算左上角：单打 TREECKO 背面 (40,62)、POOCHYENA 正面 (144,20)，替代原固定 (40,44)/(144,4)；此前我方精灵底边恰好停在平台边缘 y=101、看起来像下半身被平台挡住，现在自然站在平台上（底部与原版一样由下方窗口面板遮住），浮空物种如 WINGULL 正确上移 16px。
  - **其他场地**：`overworld._terrain_for_encounter()` 按原版 `BattleSetup_GetEnvironmentId` 实现 10 种环境（高草 / 长草 / 沙 / 地下室内 / 地下洞窟 / 室内 / 水下 / 海面 / 池塘 / 山顶岩石 / 平地，含 Route113 与沙暴→sand），替换原来仅 water / tall_grass 两种；重新生成 10 种场地对照截图确认平台与精灵站位一致；`export_battle_ui.py` 已导出各场地前景层 `<env>_fg.png` 备用（原版正片清空 BG1 前景层，故战斗画面按原版不叠草叶）。
  - **天气**：`battle_weather`（`sun/rain/sandstorm/hail` 或 `WEATHER_*`）归一化带入 `BattleSim` / `BattleSim2` 的 `weather` + `weather_turns=5`，换宠时保留天气与剩余回合；`battle.gd` 用刚导出的 `weather/{rain,sandstorm,snow0,snow1}.png` 绘制雨丝（6 帧斜落）、沙暴（5 帧横向流沙）、冰雹（飘雪）与晴天暖色滤镜；`overworld` 遇敌时通过 `_battle_weather_for_encounter()` 把暴雨 / 沙暴 / 冰雹等具战斗效果的野外天气写入 `battle_encounter.weather`。
  - **双打（2v2）**：`battle.gd` 接入 `BattleSim2`——`doubles=true`（或 `battle_encounter` 传 `doubles / foe_team`）时创建两支 2 只队伍；4 只精灵按原版双打站位表（我方左 (32,80)、敌左 (200,40)、我方右 (90,88)、敌右 (152,32)）绘制；4 个原版双打血条框（`healthbox_doubles_player/opponent.png`，玩家左/右中心 (159,76)/(171,101)、敌方左/右 (44,19)/(32,44)，可视内区 100×26，名字 / 等级 / 48px HP 条，无经验条）；我方两只依次选指令（FIGHT 单体招式在 2 敌存活时进入 `target_select` 目标选择：`Choose a target.` + 红色倒三角，←→ 切换 / A 确认 / X 返回；范围、全场、自身招式自动结算；背包道具以 `ITEM:` 行动；双打禁投球与换宠，训练家双打不可逃跑）；敌方两只各自 `BattleSim2.ai_choose_action` 选招，回合日志逐条播放，HP 平滑按槽位维护，全员倒下后结算胜利经验 / 失败。
  - **训练家人物**：新增 `tools/export_trainer_pics.py`，解析原版数据导出 93 张训练家正面立绘（`assets/gba/battle/trainers/front/*.png`）、8 张背面多帧条带（`back/*.png`，brendan / may 为 64×256 四帧）和 `data/battle/trainer_pics.json`（855 名训练家 → 立绘 / 职业 / 名称 / 双打标记）；`battle.gd` 的 `trainer_id` 生效时开场按原版流程显示敌方训练家正面（左上 (144,8)）与玩家背面（左上 (48,48)，4 帧动画），文本三段：`{TRAINER} wants to battle!` → `{TRAINER} sent out ...!` → `Go! ...!`。
  - **测试**：`tests/test_export.gd` 新增 `_test_battle_ext()` 39 条断言（双打血条框 / 天气粒子 / 前景层 / 训练家立绘素材与映射、单打 / 双打 / 浮空站位公式、天气归一化与带入战斗、训练家开场文本与三段文本、双打目标选择与完整回合流程）。
- **修改 / 新增文件**：`tools/export_battle_sprites.py`、`tools/export_battle_ui.py`、`tools/export_trainer_pics.py`（新增）、`data/battle/sprites.json`、`data/battle/trainer_pics.json`（新增）、`assets/gba/battle/ui/*`（+5 双打素材）、`assets/gba/battle/bg/*_fg.png`（10 张）、`assets/gba/battle/weather/*`（4 张）、`assets/gba/battle/trainers/{front,back}/*`（101 张）、`scripts/battle.gd`、`scripts/overworld.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`、截图 127–133 重新生成 + 140–145 新增。
- **验证**：`tests/test_export.gd` **1313 PASS / 0 FAIL**（原 1274，+39）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 127–133 重拍目检（单打站位修复）、140–144（双打菜单 / 目标选择 / 训练家出场 / 沙暴 / 冰雹）、145 十种场地拼图逐格目检通过；临时验证 / 截图脚本已清理。
- **仍未实现**：双打换宠（当前提示不可切换）、训练家战结果写回事件脚本流程（脚本解释器仍模拟胜利）、战斗技能动画与音效、异常状态图标叠加、训练家立绘入场滑入动画。

## 2026-12-18（三十三）：战斗界面改用原版素材

- **需求**：用原版素材优化战斗界面（替换此前的程序化色块背景 / 白底文字框 / 程序化 HP 条与精灵球）。
- **原版依据**：`src/battle_bg.c`（`gBattleBgTemplates` BG0 为 32×64 图块三页虚拟画布，随 `gBattle_BG0_Y` = 0 / 160 / 320 切换消息框 / 行动菜单 / 招式菜单；`sStandardBattleWindowTemplates` 的 B_WIN_MSG / ACTION_MENU / MOVE_NAME / PP 布局；`DrawMainBattleBackground` 环境表）、`src/battle_interface.c`（`InitBattlerHealthboxCoords` 单打敌方中心 (44,30)、我方 (158,88)，64px OAM 中心转左上角；`sHealthBar_Subsprites_*`；`MoveBattleBarGraphically`：HP 条 `B_HEALTHBAR_PIXELS=48` 6 段、阈值 >50% 绿 / >20% 黄 / 否则红，EXP 条 `B_EXPBAR_PIXELS=64` 8 段；`UpdateLvlInHealthbox` / `UpdateNickInHealthbox` 用 FONT_SMALL）、`src/battle_message.c`（`sTextOnWindowsInfo_Normal`：消息框 fg 白 / bg 青绿 / 阴影灰紫；窗口菜单 fg 深灰 / bg 白 / 阴影浅灰）、`src/battle_anim_mons.c`（`sBattlerCoords` 单打玩家 x=72 / 敌方 x=176）。
- **实现要点**：
  - 新增 `tools/export_battle_ui.py`：导出 `assets/gba/battle/ui/` 21 项（`healthbox_singles_opponent/player.png`、`hpbar.png` 96×8（HP 标签 + 9 档 8px 填充切片）、`hpbar_anim.png` 144×8（黄 / 红条切片）、`expbar.png` 72×8、`textbox_bg.png` / `action_bg.png` / `moves_bg.png` 240×48 三页 BG0 底图（由 `textbox.png` + `textbox_map.bin` + `textbox_0/1.pal` 按 32×64 图块地图渲染）、`window_frame.png` 24×24 九宫格窗口边框、`font_small.png` + `font_small_widths.json`（`latin_small.png` 4bpp 字体按 1=前景 / 2=阴影 / 0·3=透明导出，字宽取 `gFontSmallLatinGlyphWidths`）、`ball_display/ball_status_bar/enemy_mon_shadow/level_up_banner/misc/status*` 等）；`balls/` 13 张（`graphics/balls/*.png` 索引色转 RGBA）；`assets/gba/battle/bg/` 10 张 240×112 背景（`battle_environment/<env>` 的 `tiles.png` + `map.bin` 两个 32×32 screenblock + `palette.pal` 三个 16 色 bank 预渲染；`plain` 复用 building 的 tiles/map + 自身调色板）。
  - `scripts/battle.gd` 绘制重写：环境背景 `bg/<terrain>.png` 铺 240×112；血条框按原版坐标绘制（敌方 `124×32` 贴图于 (12,14)、我方 `128×40` 于 (126,56)），名字 / 等级用原版小号字体，HP 条 6 段 × 8px 用 `hpbar` / `hpbar_anim` 切片按比例与绿黄红阈值拼接，我方经验条 8 段 × 8px 用 `expbar` 切片；行动菜单 / 招式菜单 / 消息框切换三页底图，消息文字白字灰紫阴影并改为按词换行，行动菜单深灰字 + 左侧青绿提示框（FIGHT/BAG/POKéMON/RUN 2×2）；招式菜单左窗 2×2 招式名、右窗 `PP 当前/最大` + 属性；背包 / 队伍弹窗改用 `window_frame.png` 九宫格边框与小号字体；捕获动画改用原版精灵球帧（`balls/<key>.png` 16×48 三帧，按球种选择，缺失时回退程序化圆球）；伤害跳字 / 向下箭头改为原版配色绘制。敌方大图 (144,4)、我方背面 (40,44) 对齐原版平台站位。
  - 保留全部测试接口（`get_phase / get_battle_state / press_action / step_frames ...`）与转场逻辑；`tests/test_export.gd` 的 `_test_battle()` 新增 4 条素材存在性 / 尺寸断言。
- **修改 / 新增文件**：`tools/export_battle_ui.py`（新增）、`assets/gba/battle/ui/*`（21 项 + `balls/` 13 张 + `.import`）、`assets/gba/battle/bg/*.png`（10 张 + `.import`）、`scripts/battle.gd`、`tests/test_export.gd`、`README.md` / `CHANGELOG.md`、截图 127–133 重新生成。
- **验证**：`tests/test_export.gd` **1274 PASS / 0 FAIL**（原 1270，+4）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 127–133 已重新生成并目检（消息页 / 行动菜单 / 招式菜单 / 伤害跳字与黄绿红 HP 条 / 捕获精灵球 / 胜利结算），并额外检查 10 种地形背景与洞穴黄红低血量条渲染正常；临时截图脚本与产物已清理。
- **仍未实现**：NPC 阴影、多只轮换的个性化敌方 AI、战斗技能动画与音效、状态异常图标（`status*.png` 素材已导出但血条框尚未叠加显示）、血条平滑增长逐帧动画（仍为按帧逼近 HP 值）。

## 2026-12-18（三十二）：碎岩与门开合进场动画

- **需求**：接着做碎岩和门开合的进场动画（承接战斗流程之后的两类地图交互演出）。
- **原版依据**：`src/fldeff_rocksmash.c`（`EventScript_RockSmash` / `CheckObjectGraphicsInFrontOfPlayer` / 野外招式姿势）、`src/wild_encounter.c`（`RockSmashWildEncounter`：`WildEncounterCheck(rate, ignoreAbility=TRUE)` + `WILD_AREA_ROCKS` 5 槽 + `WILD_CHECK_REPEL | WILD_CHECK_KEEN_EYE`）、`src/data/object_events/object_event_anims.h`（`sAnim_RockBreak` 4 帧各 8 tick）、`src/field_door.c`（`sDoorOpenAnimFrames` / `Task_AnimateDoor` 4 相位各 4 tick、`sDoorAnimGraphicsTable` metatile→门样式、`FieldSetDoorOpened/Closed`）。
- **实现要点**：
  - **碎岩**：地图上的碎岩是 `OBJ_EVENT_GFX_BREAKABLE_ROCK` 对象事件（如 Route111 (18,101)/(19,100)）；`interact()` 检测面前岩石 → `use_rock_smash()` 启动 4 帧破碎动画（复用已导出的 `breakable_rock.png`），动画期间冻结玩家（`LockPlayerFieldControls`），32 tick 结束写岩石 flag 隐藏对象 → 按该地图 `rock_smash_mons` 表判定：rate×16/2880（自行车 ×80% / 白黑笛 / 洁净符修正，跳过特性）、5 槽 `[60,30,5,4,1]`、喷雾 / 锐利目光过滤，命中则触发 `Wild {SPECIES} appeared!` 并复用战斗场景衔接（`method=rock_smash`）。未学会碎岩（`set_has_rock_smash(false)`）则拒绝。
  - **门开合**：新增 `tools/export_door_anims.py`，从 `graphics/door_anims/*.png` 导出 51 种门动画（16×96 索引色转 RGBA），解析 `sDoorAnimGraphicsTable` + `metatile_labels.h` 生成 `data/overworld/doors.json`（styles 调色板 / by_metatile 53 条 / 3 开合相位）。撞 `MB_ANIMATED_DOOR` 时进入 `door_open` 相位机（12 tick 三帧 block(0,1)/(2,3)/(4,5) 覆盖门上下两格 metatile），门在 BG 层、角色绘制其上，开门完成再淡出传送；落到动画门格则淡入后播 `door_close` 反向动画再自动步出。`set_door_animation_enabled(false)` 可关闭走旧版直接淡出。门样式按落点 metatile 匹配（如 mt=33→general、584→littleroot），缺失时按上方格兜底再回退 general。
  - **测试接口**：`set_has_rock_smash / get_has_rock_smash / use_rock_smash / is_rock_smashing / get_rock_smash_state / set_rock_smash_rolls / clear_rock_smash_rolls`；`set_door_animation_enabled / get_door_animation_enabled / get_door_anim_state / get_door_style_for_tile / get_door_style_count`；`get_field_state` 追加 `rock_smashing / rock_smash / door_animating / door_anim`。
- **修改 / 新增文件**：`tools/export_door_anims.py`（新增）、`assets/gba/overworld/doors/*.png`（51 张）、`data/overworld/doors.json`（新增）、`scripts/overworld.gd`（碎岩状态机 + 门动画状态机 + 绘制 + 接口）、`tests/test_export.gd`（新增 `_test_rock_smash()` / `_test_door_anim()`）、`tests/gen_screenshots.gd`（新增截图工具）、`README.md` / `CHANGELOG.md`、截图 134–139。
- **验证**：`tests/test_export.gd` **1270 PASS / 0 FAIL**（原 1230，+40）；`tests/test_vm.gd` **424 PASS / 0 FAIL**；截图 134–139 已生成（碎岩起手 / 破碎 / 遇敌对话、门开启始 / 中段 / 完成）。
- **仍未实现**：NPC 阴影、战斗技能动画 / 音效、骑行专用音效、开门 / 碎岩音效（原版 door open / rock smash SE）、多只敌方 AI 的完整个性化。
- **修正**：门动画绘制层级——门动画原本绘制在玩家精灵之后，面朝北紧贴门站立时门板下沿会盖住角色头顶；现改为绘制门动画后在动画激活期间重绘玩家（`_draw_player`），使角色作为 OAM 恒定显示在 BG 门板之上，与原版层级一致。截图 137–139 已重新生成确认头部完整，两套测试仍 1270/424 PASS。
- **全覆盖复核**：用 `behavior==MB_ANIMATED_DOOR(105)` + 门格 warp + 南邻可站立精确扫描出 41 种可触发门的样式，批量生成「开门中段」截图并放大逐格核对门板下沿与角色帽顶交界处：40 种成功触发的样式中角色白色帽子全部完整、位于门板之上，无遮挡（剩余 1 种 battle_palace_lobby 因用例站位 elevation=0 与门格 elevation=3 不匹配未触发 warp，属用例构造问题，非渲染缺陷）。修复在 `_draw()` 中无条件重绘玩家、与门样式无关，故对全部 51 种门样式一致生效；临时验证脚本与截图已清理。

## 2026-12-18（三十一）：战斗进场与完整战斗流程

- **需求**：接着做战斗进场和流程（承接野外遇敌之后缺失的战斗环节）。
- **原版依据**：`src/battle_transition.c`（野生转场 `ANGLED_WIPES` / `CLOCKWISE_WIPE` / `GRID_SQUARES`）、`src/battle_setup.c`（`GetWildBattleTransition`）、`src/wild_encounter.c`（遇敌文本）。战斗数值复用项目已有的 `BattleCalc` / `BattleSim` / `BattleItems` / `BreedingCalc`（第三世代伤害 / 命中 / 状态 / 相性 / 特性 / 携带物 / 捕获 / 经验，与主界面战斗计算器同源）。
- **实现要点**：
  - `tools/export_battle_sprites.py`：从 `graphics/pokemon/<species>/{front,back}.png` 导出 386 正面 + 386 背面战斗大图（64×64 索引色转 RGBA，多帧取首帧，CASTFORM=normal、UNOWN=a），写出 `data/battle/sprites.json`。
  - `scenes/battle.tscn` + `scripts/battle.gd`：240×160 独立战斗场景，程序化绘制战斗背景（草丛 / 水面 / 洞窟）、敌我大图与 HP / 经验框、GBA 像素字体文字框；进场转场 72 帧三种随机擦除 + 敌方剪影。
  - 流程状态机：`transition → intro(Wild/Go 文本) → menu(FIGHT/BAG/POKéMON/RUN) → move/bag/party → execute(逐条日志 + 伤害跳字 + HP 平滑) → faint/catch/run → result → 返回野外`；招式按速度 / 优先度排序、敌方 AI 选招、属性相克跳字；捕获走 `BattleCalc.capture()` 4 次摇晃（大师球必中）；逃跑按速度判定（速度高必逃）；换宠保留敌方 HP / 状态；背包内置精灵球 / 治疗道具。
  - 衔接：野外遇敌（明雷 / 暗雷 / 钓鱼）对话结束后在真实流程下切入战斗（`Engine.meta.battle_encounter` 传敌方 / 队伍 / 返回坐标），战斗结束写 `battle_result` 并由 `overworld._ready()` 恢复队伍 / 经验 / 原地图原坐标。测试用 `change_scene_on_close=false` / `return_to_overworld=false` 门控，不自动切场景。
- **修改文件**：`tools/export_battle_sprites.py`（新增）、`assets/gba/battle/mons/*.png`（772 张）、`data/battle/sprites.json`（新增）、`scenes/battle.tscn` / `scripts/battle.gd`（新增）、`scripts/overworld.gd`（遇敌切入与返回恢复）、`tests/test_export.gd`（新增 `_test_battle()` 33 条断言）、`README.md` / `CHANGELOG.md`。
- **验证**：`tests/test_export.gd` 1230 PASS / 0 FAIL（原 1197，+33）；`tests/test_vm.gd` 424 PASS / 0 FAIL；截图 127–133 已目检（进场斜条纹、出场文本、主菜单、招式菜单、伤害日志、精灵球抛出、胜利结算）；端到端验证遇敌 → 战斗 → 返回坐标 (10,9) 正确恢复。
- **仍未实现**：碎岩、门开合动画、NPC 阴影、战斗技能动画 / 音效、骑行专用音效、多只敌方 AI 的完整个性化（当前 AI 按威力 × 相性 × STAB × 命中评分）。

## 2026-12-18（三十）：自行车骑行 / 跳台翻越 / 冲浪 / 钓鱼四套场地玩法

- **需求**：把自行车、钓鱼、冲浪、跳台也一起做了（承接此前被打断的请求，并在自行车遇敌率修正之外补齐骑行表现）。
- **实现要点**（对齐 pokeemerald `src/field_player_avatar.c` / `event_object_movement.c` / `metatile_behavior.c` / `wild_encounter.c`）：
  - **主角形态贴图**：新增 `tools/export_player_forms.py`，从 `graphics/object_events/pics/people/{brendan,may}/` 导出 `{mach_bike,acro_bike,surfing,fishing,field_move}.png` 共 10 套（32 宽索引色转 RGBA，追加到 `data/overworld/sprites.json` 的 162 项）。
  - **自行车骑行**：`B` 键除遇敌率 ×80% 外，切换 Mach / Acro 骑行贴图，移动速度提到 4 / 3 像素每帧（普通 1、跑步 2）；`_player_gfx_id()` 按 fishing > surfing > jumping > bike > normal 优先级选形态。
  - **跳台翻越**：`_ledge_jump_dir()` 将 `MB_JUMP_S/E/N/W`（56–59）映射为方向，站在对应格朝对应方向走出触发 `_start_ledge_jump()` 2 格跳跃（`JUMP_DISTANCE_FAR`），`_jump` 状态 16 帧抛物线（`_player_pixel()` 用 sin 弧顶），`field_move` 贴图，落点不可通行 / 被 NPC 占据则不跳；`_forced_move_dir()` / `_is_slide_behavior()` 处理 `MB_WALK_*`（64–67）/ `MB_SLIDE_*`（68–71）强制位移（冰面滑行禁用动画）。
  - **冲浪**：`_is_surfable()`（SURFABLE + 水流 / 瀑布 / 无浮出）与 `_is_fishable()`（`IsSurfableFishableWater`）；陆地朝水面按 A 上浪、水面朝可站陆地按 A 下浪（`CanStopSurfing`），冲浪忽略高度差可自由进出水面；`_draw_player()` 在角色脚下画坐骑宝可梦图标（默认队伍首只水属性，回退 WAILMER，`set_surf_mon()` 指定）；踩水遇敌沿用暗雷 `water_mons`；warp / 切图重置瞬态状态。
  - **钓鱼**：`start_fishing()` 校验面向 `IsSurfableFishableWater` 且地图有 `fishing_mons`；三档竿 `old / good / super`（`set_fishing_rod()`）；`_tick_fishing()` 复刻 `Task_Fishing` 的 cast → wait（minRounds 旧 1 / 好 2 / 超 3 + 随机）→ 咬钩（首宠 Illuminate 85% / 其余 50%）→ bite 窗口（`reelTimeouts` 旧 100 / 好 90 / 超 75 帧）→ 收竿；`reel_in()` 从对应竿档 `fishing_mons` 按累计概率选槽位与等级（复用 `_choose_slot_by_roll` / `_choose_wild_mon_level`）直接触发 `Wild {SPECIES} appeared!` 并同步 `ScriptVM.wild_battle`；超时 / 未咬钩为 toast `IT GOT AWAY...` / `NOT EVEN A NIBBLE...`。快捷键 `F` 抛竿 / 收竿。
  - **帧映射**：`_sprite_frame()` 为 surfing（静止/划水双帧 + 东向翻转）、fishing（四方向举竿 + 咬钩帧）、field_move（随跳跃进度）单独取帧，骑行复用 9 帧行走布局。
  - **查询接口**：`set_surfing / get_surfing / set_surf_mon`、`set_fishing_rod / get_fishing_rod / start_fishing / reel_in / is_fishing / get_fishing_state / set_fishing_rolls / clear_fishing_rolls`、`get_field_state / force_player_tile`；调试 HUD 末尾追加 `SURF` / `BIKE:X` / `FISH:phase` / `JUMP`。
- **修改 / 新增文件**：

| 文件 | 变更 |
|---|---|
| `tools/export_player_forms.py` | **新增**：导出主角 10 套形态贴图并追加 `sprites.json` 索引 |
| `scripts/overworld.gd` | **修改**：新增 surfing / fishing / jump / forced 状态；`_beh` 分类 helper（`_ledge_jump_dir / _forced_move_dir / _is_slide_behavior / _is_surfable / _is_fishable / _player_gfx_id`）；`can_move` 冲浪越高差、`_try_move` 跳台触发、`_tick_player` 跳台动画 / 强制位移 / 自行车速度、`_player_pixel` 抛物线、`interact` 上下浪、`press_action` 收竿、`_tick` 接入 `_tick_fishing`、`_unhandled_input` 加 `F` 键、`_sprite_frame` 多形态帧映射、`_draw_player` 画冲浪坐骑、HUD 状态、切图 / warp 重置、查询接口 |
| `tests/test_export.gd` | **扩展**：新增 `await _test_field_moves()`（35 条断言）：10 套贴图与索引、跳台 behavior / 方向 / 2 格落点 / FIELD_MOVE 贴图 / 非法方向不跳、自行车形态与速度（5 帧走满一格）、冲浪形态 / 坐骑 / 越水、钓鱼岸边判定 / 三档竿 / 咬钩 / 收竿遇敌（MAGIKARP old_rod Lv5 / CORPHISH super_rod Lv25）/ 未咬钩 / F 键；精灵断言 152 → 162 |
| `assets/gba/overworld/sprites/*.png` | **新增**：10 张主角形态贴图（mach_bike / acro_bike / surfing / fishing / field_move × 男女） |
| `README.md` | **更新**：素材表、场地玩法说明、操作（`F` 键）、截图 122–126、测试数 1197 / 截图 121、工具列表 |
| `screenshots/122_bike_mach.png` 等 5 张 | **新增**：四套玩法截图，均经目检 |

- **验证结果**：
  - `tests/test_export.gd`：**1197 PASS / 0 FAIL**（原 1162，+35）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
  - 截图 122（Mach 骑行，放大确认车把 / 前轮）、123（冲浪 MARILL 坐骑 + SURFING 提示）、124（举竿抛线）、125（OH! A BITE! PRESS A）、126（悬崖边 2 格跳跃悬空）均目检通过。
  - 说明：战斗进场 / 战斗流程、碎岩、门开合动画、NPC 阴影仍未实现。

## 2026-12-18（二十九）：暗雷遇敌修正（自行车 / 香水 / 喷雾 / 首宠特性与携带物）

- **需求**：把自行车、香水、首宠遇敌修正也加上。
- **实现要点**（对齐 `src/wild_encounter.c` 的 `WildEncounterCheck` / `TryGenerateWildMon` / `IsWildLevelAllowedByRepel` / `IsAbilityAllowingEncounter` 与 `AllowWildCheckOnNewMetatile` 之后流程）：
  - **遇敌率**：`rate×16` 后依次整数运算：① 自行车（`player_bike` 为 `mach` 或 `acro`）`er = er * 80 / 100`；② 香水（笛）`FLAG_SYS_ENC_UP_ITEM`（白笛）`er += er / 2`，否则 `FLAG_SYS_ENC_DOWN_ITEM`（黑笛）`er = er / 2`；③ 首宠携带 `ITEM_CLEANSE_TAG`（洁净之符）`er = er * 2 / 3`；④ 首宠特性：Stench `÷2`、Illuminate `×2`、White Smoke `÷2`、Arena Trap `×2`、Sand Veil 且天气 `WEATHER_SANDSTORM` `÷2`；⑤ 封顶 2880 后 `Random() % 2880 < er`。
  - **喷雾**：`use_encounter_item("REPEL" / "SUPER_REPEL" / "MAX_REPEL")` 写 `_vars["VAR_REPEL_STEP_COUNT"] = 100 / 200 / 250`；每落步 −1，归零当步弹出原版提示 `REPEL's effect wore off…` 并中止该步遇敌判定；生效时野怪等级 `<` 队首存活非蛋宝可梦等级则不遇敌（`level >= 队首等级` 才允许）。
  - **首宠等级特性**：`ChooseWildMonLevel` 中 Hustle / Vital Spirit / Pressure 在 `rand = Random() % range` 后再 `Random() % 2`：为 0 直接返回 `max_level`，否则 `rand != 0` 时 `rand--`；蛋不触发。
  - **首宠属性/等级特性**：磁力（Magnet Pull，陆地钢属性槽）/ 静电（Static，陆地与水面电属性槽）先 `Random() % 2 == 0` 再在匹配属性槽位中随机（有效槽位为空或全满时不生效且不消耗随机数）；锐利目光 / 恐吓（Keen Eye / Intimidate）在首宠 >5 级且野怪等级 ≤ 首宠等级 −5 时 `Random() % 2 == 0` 跳过遇敌。
  - **状态来源与接口**：
    - 自行车：`player_bike`（`none` / `mach` / `acro`），`set_player_bike(mode)` / `toggle_bike()` / `get_player_bike()`；`B` 键开关并提示 `BIKE ON` / `BIKE OFF`。
    - 香水 / 喷雾：`use_encounter_item(item)`（白笛 / 黑笛设置并互斥 `FLAG_SYS_ENC_UP_ITEM` / `FLAG_SYS_ENC_DOWN_ITEM`；喷雾写入 `VAR_REPEL_STEP_COUNT`）；也可由脚本 `setflag` / `setvar` 操作。
    - 首宠与队伍：`player_party` 与 `ScriptVM.party` 双向同步（`_vm_state_for` 传入、`_sync_vm_state` 回写），`set_player_party(party)` / `get_player_party()`；成员 `{species, level, item, ability?, hp?, egg?}`，特性缺省取 `data/pokemon.json` 该物种第一特性，可用 `ability` 显式覆盖。
    - 天气：`current_weather` 与 `ScriptVM.weather` 双向同步（`script_vm.gd` reset 增加从 state 读取 `weather`），`set_weather(w)` / `get_weather()`。
    - 调试：`get_encounter_rate(rate)` 返回修正并封顶后的遇敌率数值。
  - **判定顺序**：`_after_land_checks` 现在为 coord event → 喷雾步数递减（耗尽提示并 return）→ 暗雷 `_check_standard_wild_encounter`（免疫 → 遇敌格 → 新行为 60% → `WildEncounterCheck` → 槽位（含磁力 / 静电偏置）→ 等级（含 Hustle 等）→ 喷雾等级过滤 → 锐利目光 / 恐吓）。
- **修改 / 新增文件**：

| 文件 | 变更 |
|---|---|
| `scripts/overworld.gd` | **修改**：新增 `player_bike` / `player_party` / `current_weather` 与物种特性 / 属性懒加载；`_calc_encounter_rate` 全量遇敌率修正、`get_encounter_rate`；`_choose_wild_mon_level` 加 Hustle / Vital Spirit / Pressure；`_choose_wild_mon_slot` 加磁力 / 静电偏置；`_standard_wild_encounter` 加槽位偏置、喷雾等级过滤、锐利目光 / 恐吓；`_dec_repel_step` 与 `_show_system_message`；`_after_land_checks` 顺序调整；`_vm_state_for` / `_sync_vm_state` 同步 party 与 weather；`_unhandled_input` 新增 `B` 键；`set_player_bike / toggle_bike / get_player_bike / set_player_party / get_player_party / set_weather / get_weather / use_encounter_item` |
| `scripts/script_vm.gd` | **修改**：`reset(state)` 从 state 读取 `weather`（使 overworld 天气跨脚本保留） |
| `tests/test_export.gd` | **扩展**：新增 `await _test_wild_modifiers()`（54 条断言）：基础率 320 与封顶 2880；Mach / Acro Bike 256 阈值（255 / 256）、无车 300 通过 / 有车 300 不通过、非法模式拒绝、`B` 键切换；白笛 480（479 / 480）与旗标互斥、黑笛 160（159 / 160）、双旗标 UP 优先、洁净之符 213（212 / 213）且仅首宠；Stench 160 / Illuminate 640 / White Smoke 160 / Arena Trap 640（显式特性覆盖）、Sand Veil 无沙暴 320 与沙暴 160、STICKY_HOLD 覆盖无修正、空队伍基准；Hustle / Vital Spirit / Pressure 水面 Lv30 与 Hustle roll 非 0 时 24、蛋不触发；喷雾 100 / 200 / 250、Lv 过滤（2 < 10 不遇敌 / 2 ≥ 2 可遇敌）、步进 3→2→1→0 与耗尽文本、跳过遇敌检查；Keen Eye / Intimidate 50% 跳过与首宠 Lv5 不触发；Static（Route110 槽 1 ELECTRIKE / roll 非 0 回 POOCHYENA）、Magnet Pull（Route113 槽 11 SKARMORY 1% Lv16） |
| `README.md` / `CHANGELOG.md` | **更新**：遇敌率修正说明、操作（`B` 键）、说明（战斗进场 / 冲浪 / 钓鱼 / 跳台仍未实现；修正未含金字塔 Stench 3/4）、测试数（1162）与本次变更条目 |

- **验证结果**：
  - `tests/test_export.gd`：**1162 PASS / 0 FAIL**（原 1108，+54）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
  - 说明：遇敌修正作用于暗雷踩格遇敌（明雷模式仍按 A 交互，但喷雾步数与耗尽提示照常生效）；尚未接入战斗进场、自行车骑行表现与速度、钓鱼 / 冲浪 / 跳台玩法。

## 2026-12-18（二十八）：野生精灵明雷 / 暗雷开关（`V` 键 + 原版踩格随机遇敌判定）

- **需求**：给明雷精灵添加明雷 / 暗雷开关。
- **实现要点**：
  - 新增配置 `wild_mode`（默认 `"visible"` 明雷）。`V` 键（`_unhandled_input`）或 `toggle_wild_mode()` / `set_wild_mode("visible" | "hidden")`（别名 `light / dark / 明雷 / 暗雷`）切换；切换后遍历 `_wild_entities` 更新 `visible`，重置遇敌免疫状态，并在画面顶部显示 90 帧提示条 `WILD VISIBLE` / `WILD HIDDEN`。
  - **明雷**（保持原有行为）：1449 只预放置精灵可见，面向按 A 弹出 `Wild {SPECIES} appeared!`，走草不随机遇敌。
  - **暗雷**（对齐原版 `src/field_control_avatar.c` / `src/wild_encounter.c`）：隐藏全部可见实体（放置数据保留），不再响应 A 交互与调试青框；落到遇敌格后在 `_after_land_checks`（coord event 之后、与 `ProcessPlayerFieldInput` 顺序一致）执行原版判定链：
    1. 前 4 步免疫：`_wild_immunity_steps < 4` 时递增并记录上一格行为，不遇敌（地图加载 / 传送 / 跨界 / 切换模式时清零）。
    2. 当前格为陆地遇敌格（`encounter_tiles.land`，非冲浪 + HAS_ENCOUNTERS）或水面遇敌格（`encounter_tiles.water`，可冲浪 + HAS_ENCOUNTERS）才判定；取对应地图原版表 `land_mons` / `water_mons`（`get_wild_table`）。
    3. 行为与上一格不同时 `AllowWildCheckOnNewMetatile`：`Random() % 100 < 60` 放行（否则跳过本次）。
    4. `WildEncounterCheck`：`encounterRate = rate × 16`（上限 2880），`Random() % 2880 < encounterRate`（rate 20 ≈ 11.1%/步）。
    5. 槽位：`Random() % 100` 按草地 `20/20/10/10/10/10/5/5/4/4/1/1` 或水面 `60/30/5/4/1` 累计区间选槽；等级在槽位 `min_level..max_level` 闭区间随机（未含首宠 Hustle / Vital Spirit / Pressure 与自行车 / 香水等修正）。
    6. 命中后免疫计数归零、记录落点为玩家当前格，弹出同一原版文本 `Wild {SPECIES} appeared!`，写入 `_last_wild_encounter` 并同步 `ScriptVM.wild_battle`。
  - 调试叠加：HUD 末尾追加 `VIS` / `HID`（如 `Route101 (10,9) el3 MB_NORMAL w12 HID`），暗雷不绘制精灵与青框。
  - 调试 / 测试接口：`set_wild_mode / toggle_wild_mode / get_wild_mode`、`set_wild_rolls / clear_wild_rolls`（固定随机序列注入）、`evaluate_wild_encounter(cur_behavior, prev_behavior)`（纯判定，返回遭遇信息或空字典）、`get_wild_immunity_steps`。
- **修改 / 新增文件**：

| 文件 | 变更 |
|---|---|
| `scripts/overworld.gd` | **修改**：新增 `wild_mode` 与遇敌状态成员（遇敌格 id 集合、槽位概率、免疫步数、上一格行为、`_wild_rng`、roll 队列、提示条）；`_load_static_data` 读取 `encounter_tiles` / `rates`；`_spawn_wild` 按模式设置 `visible`；新增 `_apply_wild_visibility`、`_reset_wild_encounter_state`、`_roll`、`_allow_wild_check_on_new_metatile`、`_wild_encounter_check`、`_choose_slot_by_roll`、`_choose_wild_mon_index_land`、`_choose_wild_mon_index_water_rock`、`_choose_wild_mon_level`、`_wild_behavior_kind`、`_standard_wild_encounter`、`_check_standard_wild_encounter`、模式切换与测试接口；`start_map / _switch_map / _apply_warp` 重置遇敌状态；`_after_land_checks` 暗雷判定；`_unhandled_input` 新增 `V` 键；`_tick` 递减提示计时；`_draw` 提示条与 HUD 模式显示、暗雷跳过青框 |
| `tests/test_export.gd` | **扩展**：新增 `await _test_wild_mode()`（20 条断言）：默认明雷、`V` 键切换、实体隐藏但数据保留、非法模式拒绝、暗雷按 A 不交互 / 切回明雷恢复、相邻同行为草格搜索、前 4 步免疫（0→4）、第 5 步踩草遇敌（roll=0 → WURMPLE 槽 0 / 20% / Lv2 / 落点 / 原版文本 / VM `SPECIES_WURMPLE` / 免疫归零）、遇敌后重新 4 步免疫、换行为 60% 阈值（roll 60 跳过 / 59 放行）、rate 20 的 320 阈值（roll 320 失败）、槽位 roll 90 → 槽 8 ZIGZAGOON 4%、roll 99 → 槽 11 1%、Route102 水面 rate 4 的 64 阈值（64 失败 / 63 通过）、水面槽位 roll 60 → MARILL 槽 1 30% Lv10–20 level 10、roll 99 → GOLDEEN 槽 4 1% Lv30、明雷走草 6 步不随机遇敌 |
| `screenshots/117_wild_debug_overlay.png`、`119_wild_route102_debug.png` | **更新**：HUD 增加 `VIS` 模式显示 |
| `screenshots/120_wild_mode_hidden.png`、`121_wild_mode_hidden_debug.png` | **新增**：暗雷模式草丛无精灵 + 顶部 `WILD HIDDEN` 提示；暗雷调试叠加（HUD `w12 HID`、无青框） |
| `README.md` / `CHANGELOG.md` | **更新**：明雷 / 暗雷开关说明、操作（`V` 键）、说明（暗雷随机遇敌已实现、战斗进场 / 冲浪 / 钓鱼 / 跳台仍未实现）、截图清单（120–121）、测试数（1108）、截图数（116 张 = 113 PNG + 3 GIF）与本次变更条目 |

- **验证结果**：
  - `tests/test_export.gd`：**1108 PASS / 0 FAIL**（原 1088，+20）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
  - 截图目检：`120_wild_mode_hidden.png`（草丛空无精灵、顶部 `WILD HIDDEN`）、`121_wild_mode_hidden_debug.png`（HUD `Route101 (10,9) el3 MB_NORMAL w12 HID`、无青框）、`117_wild_debug_overlay.png`（`w12 VIS` + 青框）、`119_wild_route102_debug.png`（`w20 VIS` + 青框）。
  - 说明：暗雷当前实现踩格遇敌判定（陆地 / 水面表）与原版文本提示，尚未接入战斗进场；冲浪移动、钓鱼玩法、跳台翻越、碎岩、自行车、首宠特性 / 香水等遇敌修正仍未实现。

## 2026-12-18（二十七）：原版野生精灵分布研究与地图放置（386 图标 / 1449 只可见精灵 / 遇敌交互）

- **需求**：研究原版精灵分布，放置精灵。
- **原版研究结论**（`src/data/wild_encounters.json`、`src/wild_encounter.c`、`src/metatile_behavior.c`、`src/field_control_avatar.c`、`graphics/pokemon/*/icon.png`）：
  - **遇敌表**：116 张地图有野生遇敌表 —— 草地 87 / 水面 55 / 钓鱼 53 / 碎岩 6；槽位概率：草地 12 槽 `20/20/10/10/10/10/5/5/4/4/1/1`、水面 5 槽 `60/30/5/4/1`、碎岩 5 槽同水面、钓鱼 10 槽分三档（破旧 2 槽 `70/30`、好 3 槽 `60/20/20`、厉害 5 槽 `40/40/15/4/1`）。例：Route101 草地 12 槽 = WURMPLE（4 槽）/ POOCHYENA（4 槽）/ ZIGZAGOON（4 槽）；Route102 水面 = MARILL 4 槽 + GOLDEEN 1 槽，钓鱼 good_rod = MAGIKARP 60 / GOLDEEN 20 / CORPHISH 20，super_rod 全为 CORPHISH。
  - **遇敌格**：`sTileBitAttributes` 的 `TILE_FLAG_HAS_ENCOUNTERS` / `TILE_FLAG_SURFABLE` 决定 —— 陆地 `IsLandWildEncounter` = 非可冲浪且 HAS_ENCOUNTERS（`TALL_GRASS / LONG_GRASS / DEEP_SAND / CAVE / INDOOR_ENCOUNTER / ASHGRASS / FOOTPRINTS / UNUSED_05`）；水面 `IsWaterWildEncounter` = 可冲浪且 HAS_ENCOUNTERS（`POND_WATER / INTERIOR_DEEP_WATER / DEEP_WATER / OCEAN_WATER / SEAWEED / SEAWEED_NO_SURFACING`）；`LONG_GRASS_SOUTH_EDGE / SHALLOW_WATER / PUDDLE` 等不带遇敌标记。
  - **触发与抽取**：`ProcessPlayerFieldInput` 在 `tileTransitionState == T_TILE_CENTER` 置 `checkStandardWildEncounter` → `CheckStandardWildEncounter` 前 4 步免疫（`sWildEncounterImmunitySteps < 4`）→ `StandardWildEncounter`：当前格为陆地/水面遇敌格 → metatile 行为与上一格不同时 `AllowWildCheckOnNewMetatile` 60% 才继续 → `WildEncounterCheck(rate)` = `Random() % 2880 < rate × 16`（`MAX_ENCOUNTER_RATE = 2880`，rate 20 ≈ 11.1%/步）→ `ChooseWildMonIndex_Land`（0–99 累计概率）/ `ChooseWildMonIndex_WaterRock` / `ChooseWildMonIndex_Fishing(rod)`（三档共用 rand 0–99 区间）→ `ChooseWildMonLevel` 在 `min_level..max_level` 闭区间随机（特性 Hustle / Vital Spirit / Pressure 时 1/2 取 max）。`GetCurrentMapWildMonHeaderId` 按 `mapGroup + mapNum` 匹配。
  - **图标素材**：`graphics/pokemon/<species>/icon.png` 为 32×64 索引色 PNG（**两帧垂直排列**各 32×32，透明索引 0），386 种全部可用（UNOWN 取 `unown/a/icon.png`）。
- **实现要点**：
  - 把原版分布投影为地图上的可见精灵：陆地 12 槽各 1 只、水面 5 槽各 1 只、钓鱼三档竿各取概率最高槽位 1 只；选位优先与已有精灵切比雪夫距离 ≥ 3（32×32 图标不重叠），不足放宽到 ≥ 2 / 相邻，避开 object / warp / coord / bg 事件格；坐标与等级用地图名 + 槽位 + 坐标的固定种子，可复现。
  - 覆盖 116 张遇敌地图，共放置 **1449 只**（陆地 1032 / 水面 264 / 钓鱼 153）；3 条跳过记录（Route130 无陆地遇敌格，ShoalCave_LowTideEntranceRoom / InnerRoom 无水面遇敌格），小图截断 1 只（AbandonedShip_HiddenFloorCorridors 8 水格放 7 只）。
  - 运行时生成 `_wild_entities`（进入地图 / 跨界换图 / warp 后重建），图标 32×64 垂直两帧 32×32 每 32 帧切帧，统一绘制在草丛顶层之上（避免被高草顶层完全遮住）并按 y 参与排序；不参与碰撞 / 空气墙判定，玩家可穿过草丛精灵格；`_find_spawn_tile` 避开野生精灵格。
  - 面向野生精灵按 A → 弹出原版文本 `Wild {SPECIES} appeared!`（原版像素字体 + 白底绿边边框），记录最近遭遇（species / level / slot / chance / method / rod / x,y）并写入 `ScriptVM.wild_battle`（`SPECIES_*` / level），A 关闭；调试叠加新增野生精灵青色框与 HUD `wN` 计数。
- **修改 / 新增文件**：

| 文件 | 变更 |
|---|---|
| `tools/export_overworld_wild.py` | **新增**（约 360 行）：解析 `data/wild_encounters.json` / `maps_index.json` / 地图 metatiles / `attributes.json` / `pokemon.json`；导出 386 张宝可梦图标（32×64 RGBA，UNOWN 用 A 形态）；按 `sTileBitAttributes` 的陆地 / 水面遇敌格计算并放置野生精灵，输出 `wild_spawns.json`（含统计、跳过记录、槽位 / 概率 / 等级 / 坐标 / elevation） |
| `assets/gba/overworld/pokemon/` | **新增**：386 张 PNG（1.6 MB，32×64 两帧 32×32）及 `.import` |
| `data/overworld/wild_spawns.json` | **新增**（436 KB）：`encounter_tiles`、`rates`、`stats`、`skipped`、`maps`（116 张地图的 `land_cells / water_cells / stats / spawns[]`） |
| `scripts/overworld.gd` | **修改**：加载野生分布 / 原版表；新增 `_spawn_wild`、`_wild_icon_tex`、`_wild_at_tile`、`_begin_wild_encounter`、`_draw_wild`；`start_map / _switch_map / _apply_warp` 后重建野生精灵；`_tick` 推进两帧动画；`interact()` 优先检测面前野生精灵；`_draw` 将野生精灵加入 y 排序并画在顶层之上、调试 overlay 青框 + HUD `wN`；新增查询接口 `get_wild_spawns / get_wild_count / get_wild_stats / get_wild_encounter / get_wild_table / get_wild_icon_path / trigger_wild_encounter` |
| `tests/test_export.gd` | **扩展**：新增 `await _test_wild_spawns()`（30 条断言）：导出文件 / 386 图标计数、原版遇敌表 116 图与各类数量（87 / 55 / 53 / 6）、概率表（草地 / 水面 / 钓鱼）、Route101 12 槽物种与概率、Route102 水面 5 槽与钓鱼三档、放置统计 1449（1032 / 264 / 153）与跳过 3、Route101 12 只按槽位匹配且等级 2–3、全图 1449 坐标唯一、避开事件格、Route102 20 只（12 + 5 + 3）及钓鱼槽位物种、运行时 Route101/102 野生精灵落在对应可通行遇敌格、`get_wild_table` / `get_wild_stats` / 图标路径、面向精灵按 A 弹出 `Wild POOCHYENA appeared!` 与 `get_wild_encounter` / VM `wild_battle` 同步、对话框关闭、不阻挡 `can_move`、`trigger_wild_encounter` 直接触发与越界返回 false、LittlerootTown 无野生精灵 |
| `README.md` / `CHANGELOG.md` | **更新**：原版野生精灵分布与放置说明（含研究结论、数据格式 `wild_spawns.json`、操作与接口）、素材表 / 目录树 / 测试数（1088）/ 截图清单（107–119）与本次变更条目 |
| `screenshots/115_wild_route101.png` 等 5 张 | **新增**：Route101 草丛野生精灵、面向土狼犬遭遇文本、Route101 调试叠加、Route102 水塘（水面 + 岸边钓点）、Route102 调试叠加 |

- **验证结果**：
  - `tests/test_export.gd`：**1088 PASS / 0 FAIL**（原 1058，+30）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
  - `tools/export_overworld_wild.py --src /tmp/pokeemerald`：386 张图标缺失 0；放置 1449 只（陆地 1032 / 水面 264 / 钓鱼 153），116 张地图，跳过 3 条、截断 1 只；独立校验 1449 个坐标全部为合法遇敌格、0 重复、等级均在槽位区间、Route101 / Route102 每只的物种 / 槽位 / 概率 / 等级区间与原版表一致。
  - 截图目检：`115_wild_route101.png`（草丛中可见土狼犬 / 蛇纹熊 / 刺尾虫，图标被草格分层遮挡自然）、`116_wild_encounter.png`（"Wild POOCHYENA appeared!" 原版像素字体）、`117_wild_debug_overlay.png`（青框 + HUD `w12`）、`118_wild_route102.png`（水面玛力露 / 角金鱼 / 鲤鱼王 / 龙虾小兵按岸边-水面分区）、`119_wild_route102_debug.png`（HUD `w20` + 20 个青框）。
  - 说明：本次聚焦「按原版分布在地图上放置可见精灵」；随机踩草 / 冲浪遇敌的概率判定与战斗进场、冲浪 / 钓鱼玩法、跳台翻越、碎岩遇敌仍属后续玩法层，尚未实现。

## 2026-12-18（二十六）：原版地图运行时（overworld）——地图拼接 / 切换 / 分层 / 空气墙 / 事件触发 / NPC 放置 1:1 还原

- **需求**：研究原版地图拼接、切换、分层、空气墙、事件触发和 NPC 放置，按 pokeemerald 1:1 还原地图。
- **原版源码研究结论**（`include/global.fieldmap.h`、`src/fieldmap.c`、`src/field_camera.c`、`src/event_object_movement.c`、`src/metatile_behavior.c`、`src/field_player_avatar.c`）：
  - 块数据 `u16`：metatile `0..9` 位 | collision `10..11` 位（实际 0/1）| elevation `12..15` 位；metatile 属性 `u16`：behavior `0..7` 位 | layerType `12..15` 位（`NORMAL=0 / COVERED=1 / SPLIT=2`）；高度 `0=TRANSITION(兼容一切) / 1=SURF / 3=DEFAULT / 15=MULTI_LEVEL`。
  - `DrawMetatile`：`NORMAL` 底层→BG2、顶层→BG1（物件之上）；`COVERED` 底层→BG3、顶层→BG2（都在物件之下）；`SPLIT` 底层→BG3、顶层→BG1。
  - `fieldmap.c` 连接偏移（邻居地图原点）：东 `(w, offset)`、西 `(-nw, offset)`、南 `(offset, h)`、北 `(offset, -nh)`；地图外无连接 → border 不可通行。
  - `GetCollisionAtCoords` 顺序：越界 → border / `collision != 0` / `IsMetatileDirectionallyImpassable` → elevation 不匹配 → 物件占位；方向阻挡表：离开当前格用 `gOppositeDirectionBlockedMetatileFuncs = {IsSouthBlocked, IsNorthBlocked, IsWestBlocked, IsEastBlocked}`，进入目标格用 `gDirectionBlockedMetatileFuncs = {IsNorthBlocked, IsSouthBlocked, IsEastBlocked, IsWestBlocked}`。
  - `TryDoorWarp`：朝北撞 `MB_ANIMATED_DOOR`；`TryArrowWarp`：站在箭头 warp 格按与箭头一致方向键；踩到 `LADDER / ESCALATOR / NON_ANIMATED_DOOR / WATER_DOOR / DEEP_SOUTH_WARP` 等 warp 行为格即触发；`SetUpWarpExitTask`：落在 `ANIMATED_DOOR` 上自动向下走一格、`NON_ANIMATED_DOOR` 系沿当前朝向走一格。
  - coord trigger：`elevation==0 || == 玩家高度` 且 `VarGet(var)==var_value`；bg sign：按 `player_facing_dir`（NORTH/SOUTH/EAST/WEST/ANY）匹配；`OBJ_EVENT_GFX_VAR_x` 取 `VAR_OBJ_GFX_ID_x` 变量选择实际精灵。
  - 精灵动画：闲置朝南 `[0]` / 朝北 `[1]` / 朝西 `[2]` / 朝东 `[2]` 水平翻转；行走 `GoSouth=[3,0,4,0]`、`GoNorth=[5,1,6,1]`、`GoWest=[7,2,8,2]`、`GoEast` 同西侧翻转；每帧 8 帧、每格 16 帧（普通步速）；精灵偏移 `(-(fw-16)/2, -(fh-16))`；优先级高度 `{4,5,7,9,11,13,14}` → 1（画在 BG1 顶层之上）。
- **修改 / 新增文件**：

| 文件 | 变更 |
|---|---|
| `tools/export_gba_overworld_assets.py` | **新增**（约 420 行）：解析 pokeemerald tileset（`tiles.png` 索引色 + `palettes/NN.pal` + `metatiles.bin` + `metatile_attributes.bin`），按 `(主, 副)` 组合渲染 75 组分层图集 `_b.png`（底层）/ `_t.png`（顶层）；解析 `metatile_behaviors.h`、`object_event_graphics_info.h` / `object_event_pic_tables.h` / `object_event_graphics.h` / `object_event_graphics_info_pointers.h` / `event_objects.h`，导出 152 张 object_event 精灵帧表（索引色→RGBA，索引 0 透明） |
| `assets/gba/overworld/` | **新增**：`atlases/` 150 张 PNG（75 组 × 2 层，4.3 MB）、`sprites/` 152 张 PNG |
| `data/overworld/attributes.json` | **新增**：`behaviors`（241 项 `MB_*` → id）、`tilesets.primary`（3 组）/ `secondary`（70 组）的 `behavior[]` / `layer[]`、`atlases`（75 组图集元数据） |
| `data/overworld/sprites.json` | **新增**：`fallback=OBJ_EVENT_GFX_BOY_1`、152 个 `OBJ_EVENT_GFX_*` 的 `file/width/height/frames/source/info`、`missing=[]` |
| `data/overworld/gfx_ids.json` | **新增**：252 个 `OBJ_EVENT_GFX` 编号（`BRENDAN_NORMAL=0` 等） |
| `scenes/overworld.tscn` | **新增**：原版地图漫游场景（Control 自绘，`scripts/overworld.gd`） |
| `scripts/overworld.gd` | **新增**（约 1680 行）：地图世界拼接 / 跨图无缝切换 / warp 黑幕传送 / 分层绘制 / 碰撞与方向阻挡 / elevation / coord trigger / sign / NPC 脚本 / 原版像素字体分页对话 + YES-NO 选择框 / NPC 放置与移动 AI / 调试叠加；`use_input`、`change_scene_on_close`、`start_map_name`、`run_map_scripts` 等可配置项与完整查询 / 驱动测试接口 |
| `scripts/birch_speech.gd` | **修改**：开场介绍 + 主角设置淡出完成后，从 `main.tscn` 改为带着姓名 / 性别 / 起点（`LittlerootTown`）切到 `overworld.tscn`（Engine meta 传递）；新增 `get_overworld_scene_path()`，保留 `MAIN_SCENE` 与 `get_main_scene_path()` |
| `scripts/gba_ui.gd` | **修改**：主界面地图页新增 `W` 键与底部可点击「W 漫游」按钮，从当前地图进入 `overworld.tscn`；`_ready` 读取 `overworld_return_map`，从漫游 `Esc` 返回时直接停回上次地图页 |
| `tests/test_export.gd` | **扩展**：新增 `await _test_overworld()`（52 条断言）：运行时文件 / 属性数据 / 150 张图集 / 152 张精灵 / 252 编号、link 链路、Engine meta 带入、地图脚本旗标同步、连接原点（LittlerootTown↔Route101、PetalburgCity↔Route104/Route102、Route102↔OldaleTown）、border / collision / 方向阻挡 / elevation 空气墙、跨图往返无缝切换、动画门 warp 与南箭头 warp 往返自动步出、coord trigger（含变量不匹配不触发）、sign 朝向、YES/NO 选择、NPC 放置 / 朝向 / 3 个游走 / 隐藏旗标、主界面返回地图页与漫游入口 |
| `README.md` / `CHANGELOG.md` | **更新**：新增「原版地图漫游」说明 / 操作 / 素材清单与本次变更条目 |

- **运行时实现要点**：
  - **世界拼接**：`_build_world()` 以当前地图为原点，把全部 `connections` 邻居按原版偏移拼入世界；`_cell_at(wx, wy)` 在所有成员图中查格，图外取当前图 2×2 循环 border 并查主 tileset 属性。跨边界落格 `_check_connection_transition()` 找落入的邻居 → `_switch_map()` 重锚定局部坐标 / 重建世界 / 重跑地图脚本 / 重生 NPC。
  - **渲染分层**：每张地图按 `atlas_key` 缓存底层 / 顶层纹理；可见格先画 `_b`，`layer==COVERED` 立刻画 `_t`，`NORMAL/SPLIT` 的顶层延迟到精灵之后；普通精灵（优先级 2）按脚底 Y 排序，高优先级精灵（elevation ∈ {4,5,7,9,11,13,14}）在顶层之后绘制；玩家精灵 `MAY_NORMAL` / `BRENDAN_NORMAL`，NPC 按 `sprites.json` 的帧数取帧 / 翻转（东向用多边形 UV 镜像）。
  - **碰撞**：`can_move(tile, dir, elevation)` 顺序：border → collision → 方向阻挡（当前格离开 / 目标格进入）→ elevation → NPC 占位；玩家步进严格 16 帧 / 格（Shift + `allow_running` 8 帧 / 格）。
  - **warp**：`_apply_warp()` 落目标图 `warp_events[dest_warp_id]`，更新高度 / `warps` 计数 / 地图脚本 / NPC，并设置 `_auto_step_dir`（动画门 / 道馆门 → 向南；非动画门 / 水门 / 深南 warp → 当前朝向），淡入结束后自动走一格；公开 `warp_to(map, warp_id)`。
  - **事件与对话**：`_begin_script(label, kind, target)` 启动现有 `ScriptVM`，从 `log` 收集 `say` 文本经 `_wrap_text(204px)` 折成每页 ≤2 行；`is_dialog_open()/get_dialog_text()/advance_dialog()/move_choice()/choose_option()` 可驱动；选择框显示 `input_options` 并用三角光标高亮。
  - **NPC**：`_spawn_npcs()` 按 `object_events` 生成并解析 `VAR` 精灵、隐藏旗标（`set_flag()` 实时刷新）、初始朝向 / 移动类型；`_npc_tick()` 支持 LookAround / Face* / Wander* / Walk*And* / Rotate / CopyPlayer / InPlace / Invisible，游走受 `movement_range_x/y` 与碰撞 / 高度 / 玩家占位约束。
  - **调试**：`C` 键叠加不可通行红框、trigger 橙框、warp 黄框、bg 事件紫点与顶部 HUD（地图名 / 坐标 / 高度 / 行为名）。
- **验证结果**：
  - `tests/test_export.gd`：**1058 PASS / 0 FAIL**（原 1006，+52）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
  - `tools/export_gba_overworld_assets.py` 重跑：75 组 × 2 层 = 150 张图集、152 张精灵（缺失 0）、241 项行为、252 个 GFX 编号，全部导入成功。
  - xvfb 逐帧截图目检并保存 `screenshots/107_overworld_littleroot.png`（未白镇，含 NPC / 房屋 / 主角）、`108_overworld_petalburg.png`（PetalburgCity 分层）、`109_overworld_debug_overlay.png`（调试叠加）、`110_overworld_house_warp.png`（室内）、`111_overworld_trigger_dialog.png`（coord trigger 对话）、`112_overworld_sign_dialog.png`（道馆告示牌）、`113_overworld_choice.png`（YES/NO 选择框）、`114_overworld_route101.png`（Route101 草丛 / NPC）。
  - 行为验证：LittlerootTown 北 ↔ Route101 南跨图往返（tile (10,0) ↔ (10,19)）；PetalburgCity (10,20) 朝北撞动画门 → PetalburgCity_House1 (3,8) → 按 ↓ 箭头 warp 回 PetalburgCity (10,19) 并自动步出到 (10,20)；PetalburgCity (8,10) trigger 弹 "Hiya! Are you maybe… A rookie TRAINER?" 6 次翻页结束；Gym 告示牌两页文本；Choice 脚本 YES/NO 两分支；LittlerootTown 3 个 WANDER_AROUND NPC 900 帧内均移动且不越界，隐藏旗标切换 8↔7。
  - 说明：运行时聚焦「地图本身 1:1」——地图拼接 / 切换 / 分层 / 空气墙 / 事件触发 / NPC 放置；跳台翻越（ledge hop）、冲浪 / 钓鱼、自行车、野生遇敌、门开合动画与 NPC 阴影属玩法层，暂未实现。

## 2026-12-18（二十五）：小田卷介绍场景体验深挖（5 项 UI/动画缺陷修复 + 多页对话 + 字体像素语义修正）

- **问题（用户反馈 5 项 + 深挖 3 项）**：① 命名画面背景不对（半透明黑幕盖在博士场景上）；② 文字框不是白色（深蓝黑底）；③ 确认/取消键跑到键盘下面；④ 精灵球动画无缩放；⑤ 主角设置完成后博士没有淡出、与主角同屏。深挖发现：字体像素索引语义错导致字形发虚/实心、性别选择后主角提前移到中心 x=120、`\p` 多页对话后续内容永远不显示。
- **修正**：
  - **字体像素语义**（`tools/export_gba_intro_assets.py`）：确认 `FONT_NORMAL` 查找表 `fgColor=2,bgColor=1,shadowColor=3`，经 `sFontHalfRowOffsets` 后像素 0/3=背景透明、1=前景笔画、2=阴影；导出 alpha 映射改为 `fidx==1 → alpha 255`、`fidx==2 → alpha 96`，修复整格实心块。
  - **对话框白底**（`ui_border.png` 重写）：从 `graphics/text_window/message_box.png` 裁 14 个 tile 拼 40×24 9-slice（薄荷绿/青绿圆角角块 16×8 + 拉伸边 + **白底填充 RGB(248,248,248)**），`_draw_border()` 重写为角块 + 拉伸边 + 白底中心；对话 / 性别 / YES-NO 全部深色字（`C_TEXT` RGB(28,41,82)）。对话框全宽 240×48 贴底（对齐 `text_window.c` 的 tilemapLeft-2/top-1/width+3/height+2）。
  - **命名画面独立背景**（新增 `ns_background.png` 240×160）：米黄横条纹纸背景 + 蓝框白底标题栏/输入框/键盘框（`_win_frame`）+ 右侧三按钮底板（`_btn`）；`_load_assets` / `get_asset_paths` 加入该素材，导出清单 16 → 17 项。
  - **命名键盘与按钮布局**：键盘改为原版分组三页模型（`KB_KEYS` 小写 / 大写 / 符号，每页 4 行 × 8 列，`KB_COL_X` 分组列位），绘图框 `20,70,160,78`；右侧竖排 **Lower 翻页 (204,76) / BACK 退格 (204,110) / OK 确认 (204,136)** 独立按钮，选中红底白字，`_kb_activate_button()` 处理按钮动作，不再与键盘重叠。
  - **精灵球动画**：`_draw_pokeball()` 重写——`T_FLIGHT=0.55` 抛物线飞行 + `0.35+0.65*abs(cos(ft*PI*3))` 旋转压扁；`T_OPEN=0.78` 到位放大 `1.0+ot*0.6` 并闪烁；莲叶童子 `ease_out_back(emerge)` 从 0.3 → 1.0 缩放弹出并上浮。
  - **博士/主角不同屏**：`answer_yesno(true)` 后 `_player_alpha=0`（主角先淡出）、`_birch_alpha=0` 待回归；`choose_gender` 主角保持 `PLAYER_REVEAL_X=180` 右侧原版位置；`_tick_ready()` 重写为平台/博士/莲叶童子按 `PLATFORM_FADE_FAST*8` 淡出、主角中心淡入，完成且 `alpha>=1` 后 `_shrink_t` 启动，每帧 scale `-2/256` 共 `SHRINK_FRAMES=48` 帧 + `y += 0.75px/帧`（对齐 `AFFINEANIMCMD_FRAME(-2,-2,0,0x30)` 与 `SpriteCB_MovePlayerDownWhileShrinking`），`max(0.0625, …)` 后进入淡出白。
  - **多页对话系统**（`_build_pages` / `_page_flat` / `_advance_typing` / `_next_page` / `advance_dialogue_input`）：解析 `\n` 同页换行、`\p` 换页清框、`\l` 换页保留上一行；每页逐字打印 ≤2 行并按宽度裁剪，页尾 `PAGE_HOLD_FRAMES=42` 自动翻页，全部页完才返回 true；未打完按键立即补完、打完再按翻下一页；新增 `get_page_count()` / `get_page_index()` / `get_player_x()`。
- **验证**：
  - `tools/export_gba_intro_assets.py` 重跑，`birch_speech/` 现为 14 张 PNG + `bs_meta.json` + 3 份字体/字符 JSON，`screenshots` 102–106 重新截取、`67_birch_new_game.gif` 重生成（112 帧，240×160，约 29 秒）。
  - `tests/test_export.gd` 新增断言 `welcome` 分 4 页（`get_page_count()==4`）、性别选择后 `get_player_x()==180`，素材项数 16 → 17；结果 **1006 PASS / 0 FAIL**；`tests/test_vm.gd` **424 PASS / 0 FAIL**（无回归）。
  - xvfb 逐帧诊断：精灵球飞行→压扁→放大→莲叶童子缩放弹出、主角缩小 scale 1→0.625→淡出、命名画面按键与三按钮交互均确认正常。

## 2026-12-18（二十四）：小田卷介绍 UI 复刻修正（原版像素字体 / 9-slice 边框 / 命名键盘 / 性别切换）

- **问题**：上一版「小田卷介绍 + 主角设置」的文字用的是 Godot 系统字体自绘、边框是纯色矩形，导致对话文本 / 性别文本溢出边框、命名键盘布局与原版不符。
- **修正**：
  - `tools/export_gba_intro_assets.py` 新增 `export_birch_ui()`：从 pokeemerald 导出原版 **latin_normal 像素字体**（转 RGBA，`gba_font.png` + `gba_font_widths.json` 512 项字宽 + `gba_charmap.json` 字符映射）、**text_window/1.png 的 9-slice 边框**（`ui_border.png`，白外框 / 深蓝边 / 红角 / 透明外圈）、命名画面光标 / OK / BACK / 下划线按钮（`ui_cursor/ok/back/underscore.png`）。
  - `scripts/birch_speech.gd` 新增 `_gba_draw_text()` 逐字按 charmap + 宽度表用原版字体绘制、`_draw_border()` 9-slice 绘制窗口；对话窗口 / 性别菜单 / 命名窗口 / YES-NO 全部改用原版字体 + 边框，文本严格落在边框内。
  - 命名画面改为原版 `sNamingScreen` **4 行 × 8 列三页键盘**（小写 / 大写 / 符号）、OK/BACK 独立按钮、L/R 翻页、下划线光标；上下键选行、左右选列、Tab 翻页。
  - **性别切换修正**：选性别后主角精灵保持显示（原先被错误重置为 alpha=0 消失），BOY=布兰登（蓝衣）/ GIRL=小遥（红帽），光标黄色高亮随选择切换；YES/NO 选 NO 返回性别菜单也保持主角显示。
- **验证**：xvfb 逐帧截图目检对话 / 性别 / 命名画面，白字像素字体清晰、文本在框内、性别切换左右对比确认两精灵不同；`test_export.gd` 加入性别光标循环 / 主角保持显示断言，总数 1000 → **1004 PASS / 0 FAIL**，`test_vm.gd` 424 PASS / 0 FAIL；重生成 `67_birch_new_game.gif`。

## 2026-12-18（二十三）：启动动画接入新游戏开场（小田卷介绍 + 主角设置），裂空座过场搁置

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/birch_speech.gd` | **新增**（约 700 行）：独立场景脚本，忠实复刻 pokeemerald `src/main_menu.c` 的 `Task_NewGameBirchSpeech_*` 全流程。黑幕淡入 → 博士站黄色平台（莲叶童子）→ 逐字对话（Welcome / This is a POKéMON + 精灵球释放莲叶童子 / 长演讲 / And you are → 平台滑走 + 主角淡入）→ BOY/GIRL 性别菜单（切换 brendan/may 精灵）→ 命名画面（GBA 字母键盘，预设名建议、自定义输入）→ So it's {PLAYER} YES/NO（NO 返回性别选择）→ You're {PLAYER}（平台滑回 + 博士回归）→ Are you ready（主角 affine 缩小下移）→ 淡出白进入主界面。完整 `step_frames` / `get_stage` / 各查询测试接口与 `change_scene_on_start` 开关；240×160 |
| `scenes/birch_speech.tscn` | **新增**：新游戏开场场景（Control 自绘，载入 7 张导出素材） |
| `tools/export_gba_intro_assets.py` | **扩展**：新增 `export_birch_speech()`，从 `graphics/birch_speech/`（map.bin + shadow.png + 3 pal）分层导出 `bs_sky.png`（顶部绿渐变天空条）/ `bs_platform.png`（黄色椭圆平台），并转 RGBA 导出博士 `bs_birch.png`、主角 `bs_brendan.png` / `bs_may.png`、莲叶童子 `bs_lotad.png`、精灵球 `bs_pokeball.png` + `bs_meta.json`（逐句文本 / 预设名 / 时序 / 调色板），`source/birch_speech/` 保留溯源 |
| `scripts/intro_screen.gd` | **修改**：`_s3_finish_intro()` 与 `get_next_scene_path()` 从「切裂空座过场」改回「切标题画面」；裂空座过场场景/脚本/素材全部保留，仅从链路断开 |
| `scripts/title_screen.gd` | **修改**：新增 `BIRCH_SCENE` 常量，PRESS START 后从「切主界面」改为「切新游戏开场 birch_speech.tscn」；开场完成后再由其进入主界面 |
| `tests/test_export.gd` | **扩展**：新增 `_test_birch_speech()`（素材/场景/脚本齐全、GBA 尺寸、淡入→welcome→pokemon→main_speech→and_you→gender→whats_name→naming→so_its→youre→ready→fade_out→done 全阶段推进、逐字打印、性别切换、命名输入、YES/NO 两分支、done 调度），并更新 intro 接入断言为「直接进标题」；总数 976 → **1000** |
| `assets/gba/intro/birch_speech/` | **新增**：7 张 PNG + `bs_meta.json` + `source/` 源文件 |
| `screenshots/` | **新增 5 张** 240×160 关键帧（`102_birch_welcome.png` … `106_birch_naming.png`）：博士介绍 / 精灵球 / 平台滑走+主角 / 性别菜单 / 命名画面；**新增** `67_birch_new_game.gif`（480×320，去重后 44 帧 / 3.5 秒，新游戏开场全流程概览） |

### 说明

- 完整链路调整为：`intro.tscn`（启动动画 Scene 0–3）→ `title.tscn`（标题画面，开始游戏）→ `birch_speech.tscn`（小田卷介绍 + 主角设置）→ `main.tscn`（主界面）。
- 裂空座过场（`rayquaza_cutscene.tscn`）按用户要求「放在一边」：场景、脚本、29 张素材、测试、文档全部保留，仅从启动链路断开，日后可随时接回。
- 原版「小田卷介绍」与「主角设置」实为同一段 `NewGameBirchSpeech` 流程，性别/姓名设置嵌入在演讲之后，故合并为一个场景忠实复刻。
- 背景 `map.bin`（32×20 tilemap）+ `shadow.png`（16×3 图块）按调色板索引分离：pal 9–14 = 顶部绿渐变天空条、pal 1–8 = 中央黄色椭圆平台，平台可独立做淡入淡出（bank1 调色板明暗）与水平滑动（BG1HOFS 0→−60）。精灵由 4bpp PNG 自带调色板转 RGBA（索引 0 透明）。
- 逐字打印把 `\\p` 作分页停顿、`\\n`/`\\l` 作换行；命名画面用原版预设名作初始建议，支持方向键选字母 / 翻页、OK/BS 页、确认后 YES/NO。

### 验证结果

- `tests/test_export.gd`：**1000 PASS / 0 FAIL**（原 976，新增 24）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 逐帧驱动新游戏开场约 3000 帧至 `stage=done`，采集 5 张关键帧目检：博士站平台、对话逐字显示、性别菜单 + 主角精灵、命名画面均正常，无黑屏/错位。
- 实机验证链路：intro 结束 → 标题画面 → PRESS START → 小田卷介绍 → 主角设置 → 主界面。

## 2026-12-18（二十二）：裂空座过场动画 Scene 1–5 完整实现（rayquaza_scene.c）

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/rayquaza_cutscene.gd` | **新增**（约 950 行）：独立过场场景脚本，完整复刻 pokeemerald `src/rayquaza_scene.c` 的 5 段（共 2019 帧约 34 秒）。Scene 1 双神对峙（三层云 text16 + 扫描线波浪 BG1HOFS、雨幕滚动、固拉多 4 部件 + 盖欧卡 8 部件 / 胸鳍 / 背鳍相向逼近、第 32/112/216/220 帧闪电 gradual 闪白闪黑、380 帧摇镜淡出）；Scene 2 起飞（裂空座 8bpp affine BG2 `SetBgAffine` scale 0→256 飞入 → 上下浮动 → 放大飞离、10 颗烟雾精灵 affine 缩放）；Scene 3 降临（光柱 HBlank 逐行揭示 `revealedLightLine`、裂空座 64×64 + 尾巴 16×32 按帧 0/256/268/280/292/304/320 加速下降）；Scene 4 蓄力（orbs/streaks/rayquaza/bg 四层滚动、镜头每 4 帧随机 ±4 震动、先后退再俯冲）；Scene 5 驱赶（光柱 alpha blend 9/14 抖动、裂空座 anim 0..3 入场咆哮、金色光环 8bpp affine 两轮缩放推开双神、固拉多左移下沉 / 盖欧卡右移溅水、每 144 帧闪白闪黑）。精确复刻 `palette.c` 淡入淡出（BG/OBJ toggle + delay + finishing），任意键跳过，完整 `get_*` 测试接口（stage / frame / fade / flash / 各段状态）|
| `scenes/rayquaza_cutscene.tscn` | **新增**：过场场景（Control，assess 29 张素材自绘），接入 intro → 过场 → 标题链路 |
| `tools/export_gba_intro_assets.py` | **扩展**：新增 `export_rayquaza_scene()` 与 `_rq_text_map` / `_rq_affine_map` / `_rq_sheet` / `_load_pal_banks`，从 `graphics/rayquaza_scene/scene_1..5/` 导出 29 张 PNG（`rq1_*` 云层/双神、`rq2_*` 起飞、`rq3_*` 降临、`rq4_*` 蓄力、`rq5_*` 驱赶）+ `rq_meta.json`（5 组调色板），4bpp text16 按 palette bank 上色、8bpp affine 单字节 tilemap、`source/` 保留全部原始 PNG/bin/pal |
| `scripts/intro_screen.gd` | **修改**：新增 `CUTSCENE_SCENE` 常量与 `get_next_scene_path()`；`_s3_finish_intro()` 自然结束从「切标题」改为「切裂空座过场」（保留 `get_title_scene_path()` 返回标题不变，跳过路径仍切标题）；现有 951 项测试无回归 |
| `assets/gba/intro/*` | **重新导出**：新增 `rq_*` 29 张 PNG + `rq_meta.json` + `source/rq_scene_*` 源文件 |
| `tests/test_export.gd` | **扩展**：新增 `_test_rayquaza_cutscene()`（25 项）——素材 / 场景 / 脚本存在、GBA 尺寸与默认切换、5 段顺序推进（duo→flight→descend→charges→chases→done）、Scene 1 雨幕滚动与双神相向移动 / 闪电闪光、Scene 2 裂空座 scale 0→256 与 10 颗烟雾、Scene 3 光柱揭示与裂空座下降、Scene 4 黄球蓝纹滚动与俯冲、Scene 5 光环 / 双神退场 / 裂空座 anim、done 调度标题、任意键跳过、intro 接入过场；总数 951 → **976** |
| `screenshots/` | **新增 10 张** 720×480 截图（`92_intro_rq_duo_fight.png` … `101_intro_rq_chases_away.png`）：双神对峙 / 闪电 / 起飞 / 浮动 / 光柱 / 降临 / 蓄力 / 俯冲 / 光环 / 退场；**重生成** `66_intro_anim.gif`（480×320，30fps，77.8 秒，1849 显示帧 / 2592 采样帧，覆盖 intro + 过场全流程） |
| `README.md` | 开场说明加入裂空座过场小节（5 段详细流程）、截图表新增 92–101 并更新 GIF 时长 / 帧数、目录结构与测试数 976 / 截图 95 张 |

### 说明

- 裂空座过场是原版标题画面前播放的独立过场动画（`DoRayquazaScene`），与开场 `intro.c` 的 Scene 0–3 是两段不同源码，本工程将其串成完整播放链路：`intro.tscn`（Scene 0–3）→ `rayquaza_cutscene.tscn`（Scene 1–5）→ `title.tscn`。
- 素材 4bpp text16 tilemap 按每个 tile 的 palette bank（entry 高 4 位）从整段 bg.pal 取色合成；8bpp affine tilemap（Scene 2 裂空座 / Scene 5 光环）为单字节 tile 索引，按自带调色板合成。Scene 4 的 orbs / streaks 共用 charBase 2 的 streaks.png 图块，按各自 bank 上色。
- Scene 1 盖欧卡由 8 个 32×16 部件 + 胸鳍 / 背鳍按原版 `CreateKyogreSprites` 网格坐标拼装（初版误排成一横条，已修正为可辨认身体）。
- 闪电闪白 / 双神闪黑用 `_flash_bg` / `_flash_obj` 的全屏白色叠加与精灵 modulate 变暗近似 `BlendPalettesGradually`；光柱逐行揭示用裁剪矩形高度近似 HBlank reveal。
- 过场任意键 / 点击跳过（立即调度标题）；开场 Scene 3 自然结束进入过场，跳过开场仍直接标题（保留跳过语义）。

### 验证结果

- `tests/test_export.gd`：**976 PASS / 0 FAIL**（原 951，新增 25）；`tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 逐帧驱动过场 2019 逻辑帧至 `stage=done`，Scene 1–5 采集 19 张关键帧截图并拼图目检：双神雷雨对峙 / 闪电、裂空座起飞放大 / 浮动、光柱降临 / 裂空座下降、黄球蓝纹蓄力 / 俯冲、金色光环 / 双神退场均正常，无全黑 / 全白 / 空白 / 错位。
- 实机验证场景链路：`intro.tscn` Scene 3 完成（937 帧）后真实切换到 `RayquazaCutscene`（而非标题），过场结束后切标题。
- `screenshots/66_intro_anim.gif` 按秒抽帧目检：版权 → GF 标志 → 骑行 → 精灵球 / 三神兽 → 白幕 → 双神对峙 → 起飞 → 降临 → 俯冲 → 驱赶 → 淡出，时间轴正确、过场衔接正常。

## 2026-12-17（二十一）：水滴绘制缩放、Scene 2 骑行与 Scene 3 三神兽完整开场

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/intro_screen.gd` | **扩展**（约 1370 → 3350 行）：① 水滴绘制缩放 `DROP_DRAW_SCALE := 0.5`（状态机 / 逻辑缩放不变，仅渲染尺寸减半：大水滴 ≈1.06×、小水滴 ≈2.06×、涟漪 2×）；② **Scene 2 骑行**（1027..2068 帧）：`BicycleBgAnimationTask` 三层 16.16 背景滚动（BG1 0x4000 / BG2 0x400 / BG3 0x10，初值 BG3=8）、12 棵树 3 种动画视差（xOff 0x2000/0x1000/0x800）并在 `TIMER_TORCHIC_EXIT` 后冻结，主角（fast，state 0..4，每 8 帧随机 ±1 颠簸）+ 自行车跟随、落雷兽（1088 进入左移 2px/帧，1168 上移 12px 圆周跑，case 1 同帧 fallthrough）、火稚鸡（1224 run、1576 walk、1735 加速 + delay 80 后 trip、1856 离场）、电萤虫（待机 180 帧后 60..124 间移动 / 悬停 / 8 字形 3 圈飞离）、沙漠蜻蜓（1394 从 x=-96 以 x2+=8 入场、减速悬停 Sin 0x30 浮动）；第 1946 帧后 8 帧白幕淡出，全白停留至 2068 帧；③ **Scene 3 三神兽**（2069 帧起，938 帧）：精灵球 256×256 仿射自转放大（`tAlpha += 0x400` 作为旋转角、`tZoomDiv` 变速缩放、第 28 帧白幕淡出）→ 固拉多（窗口黑边收窄到 32px，legend 反色底 + bank1 索引 17 剪影 / 31 动态发光色，镜头 state 0..9，6 颗岩石 `S3_ROCK_DATA` 上浮 / 飞散，0x1E2..0x1EC 发光色往返，BG1HOFS 扫描线波浪，白幕 `PALETTES_ALL & ~1` delay 3）→ 盖欧卡（海洋 legend bank4，bank2 索引 33 剪影 / 47 发光，BG1VOFS 波浪，state 0..13，12 气泡 = 身体 6 + 鳍 6 延迟 [1,8,1,8,1,8] 且非 BUGFIX 鳍沿用第一组，0x1EA→0x1E0→0x1EE 发光色，缩放白幕）→ 云层（`clouds_sun/left/right` text BG，`tCloudPos` 16 等待后 80<<8 每帧 -128 收拢，`PALETTES_BG & ~1` delay 3 淡到 (9,10,10)）→ 闪电（`LoadLightning` 载入裂空座 BG2 + 云层 BG0、不重载调色板，bank5 索引 13 灰→白闪光 0x1C2→0x1CC 再 delay 4 降到 0x1C0，两轮 x=200 / x=40 各 3 节精灵 y=48/80/112）→ 裂空座攻击（`PALETTES_BG & ~0x21` 只淡入云层 bank4/7；7 色索引蒙版按 `_s3_bank5` 上色；`Task_RayquazaAttack` state 0/1/2 依次写 bank5 索引 14/8（黄绿渐变末色 255,246,123）、12（红棕末色 164,57,49）并创建能量球 (120,88)（奇数帧隐藏、偶数帧显形，缩放 256−sin/2 → 0.5×~1.0×）；state 3 BlendPalette 重算整 bank5 并回写 3 个高亮色；state 4 等待 53 帧 → 全屏白幕 → `_s3_finish_intro` 调度标题）；④ 调色板淡入淡出重写为 `src/palette.c` 精确时序（`BeginNormalPaletteFade` active 时忽略、当帧立即 Update 一次；`UpdateNormalPaletteFade` 的 BG/OBJ toggle、delayCounter、deltaY=2、finishing 计数 4 → 每步约 delay+2 帧）；新增 `_s3_pal_entry`（全局索引直取，修正固拉多 / 盖欧卡初始发光色）、`_s3_blend_toward`、`_s3_bank5`；新增 `get_s3_*` 全套测试查询接口与 `get_drop_draw_scale` |
| `tools/export_gba_intro_assets.py` | **扩展**：新增 Scene 2 十张贴图（`s2_trees/trees_alt/grass/brendan/bicycle/flygon/volbeat/torchic/manectric/trees_small.png`）与 Scene 3 全套素材（`s3_pokeball/groudon/groudon_glow/kyogre/kyogre_glow/legend_groudon/legend_kyogre/clouds_sun/clouds_left/clouds_right/rayquaza/ray_mask/ray_sky/rayquaza_clouds/ray_clouds_mask/lightning/bubbles/orb/rocks.png`、`s3_meta.json` 的 bg.pal 256 色）；新增 `_text16_index_map` 合成 4bpp 图块 + 16 位 text tilemap 并按调色板索引导出裂空座 7 张透明蒙版 `s3_ray_i1/2/3/8/12/13/14.png`（256×256） |
| `assets/gba/intro/*` | **重新导出**：新增 Scene 2 十张与 Scene 3 二十六张 PNG、`s3_meta.json`、裂空座 7 色索引蒙版；`source/` 保留原始 PNG / bin / pal |
| `tests/test_export.gd` | **扩展**：`intro_files` 追加 Scene 2 / Scene 3 全部素材并校验 `get_asset_paths()`（52 项全部存在）；新增水滴绘制缩放断言；Scene 1 收尾改为进入 Scene 2；新增 Scene 2 段断言（18 精灵 / 12 棵树、主角与背景初值、1088 / 1168 / 1224 / 1394 / 1947 / 2068 帧、2069 帧转 Scene 3）；新增 Scene 3 全流程断言（精灵球第 28 帧旋转与白幕、固拉多黑边 / 初始发光色 / 岩石 / 发光渐变 / 飞散、盖欧卡发光色 / 镜头 / 18 气泡延迟 / 显形、云层、闪电 x=200 三节精灵 / bank5 索引 13 变化与结束色、裂空座 bank5 初始 / 淡入 / 攻击 0..5 态高亮色 / 能量球 / 白幕 / done 调度）与 Scene 3 跳过路径；总数 905 → **951** |
| `README.md`、`CHANGELOG.md` | 开场说明更新为完整 Scene 0–3（含 Scene 2 骑行与 Scene 3 六段、精确调色板时序、52 项素材清单）、截图表新增 77–91 并更新 66–69、目录结构、测试数 951 / 截图 85 张 |
| `screenshots/66_intro_anim.gif` | **更新**：完整开场动画（480×320，30fps，47.5 秒，1582 采样帧 / 去重 1237 显示帧）：版权 → 黑幕 → 字母 → 徽标 → 变蓝 → 扩散 → 水滴 / 涟漪 → 闪光 → 摇镜 → 剪影 → 白幕 → Scene 2 骑行 → 精灵球转场 → 固拉多 → 盖欧卡 → 云层 → 闪电 → 裂空座 / 能量球 → 白幕 |
| `screenshots/67–70` | **重截**：水滴按 0.5× 绘制缩放后的实际画面（大水滴、涟漪、两枚小水滴、闪光与摇镜） |
| `screenshots/77_intro_s2_ride.png` … `91_intro_s3_white_fade.png` | **新增 15 张** 720×480 截图：Scene 2 骑行 / 落雷兽 / 圆周跑 / 火稚鸡 / 沙漠蜻蜓 / 白幕过渡；Scene 3 精灵球 / 固拉多 / 岩石与发光 / 盖欧卡 / 云层 / 闪电 / 裂空座蓄力 / 能量球 / 白幕 |

### 说明

- 水滴渲染缩放由 `DROP_DRAW_SCALE := 0.5` 统一控制：只缩放绘制尺寸，`_tick_drop` 的矩阵 / 落点 / 涟漪时序与测试查询接口保持原版数值不变（`get_drop_draw_scale(0)` 返回逻辑缩放 × 0.5）。
- Scene 3 的 BG 调色板不再直接取 `bg.pal` 原始颜色：`LoadLightning` 在原版中不重载调色板，云层淡出已把 BG 全部覆盖为 RGB(9,10,10)，裂空座 / 天空 / 闪电全部通过 `_s3_bank5` 动态维护（初始 16 色全 (9,10,10)，闪电写索引 13，攻击写索引 14/8/12 并对整 bank 做 `BlendPalette` 近似），裂空座按 7 个调色板索引的透明蒙版分层上色。
- 固拉多 / 盖欧卡的初始发光色改用 `_s3_pal_entry(31)` / `_s3_pal_entry(47)` 直接取全局 256 色索引（此前按字节偏移取到索引 15/23 导致盖欧卡初始发光色变蓝）。
- 精灵球转场按 BgAffineSet 语义把 `tAlpha` 用作旋转角（`draw_set_transform` 旋转绘制 256×256 纹理），逐帧自转并缩放。
- 调色板淡入淡出按 `palette.c` 精确重写后，Scene 3 自进入起 938 帧结束（固拉多 186 帧、盖欧卡 243 帧、云层 180 帧、闪电 121 帧、裂空座至白幕结束 206 帧），与原版节奏对齐；`_s3_start_fade` 在已 active 时忽略新请求。
- Scene 2 / 3 使用原版完整素材（pokeemerald `graphics/intro/` 导出），原版细节如非 BUGFIX 的鳍气泡延迟、落雷兽 case 1 同帧 fallthrough 均按原版保留。
- 开场任意键 / 点击 / 手柄键跳过（Scene 1 / Scene 2 / Scene 3 中跳过均按 16 帧白幕淡出直接进标题）；`M` 开关原创循环音轨，`Esc` 退出；完整播放约 53 秒后进入标题画面。

### 验证结果

- `tests/test_export.gd`：**951 PASS / 0 FAIL**（原 905，新增 46）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 逐帧驱动完整 3164 逻辑帧（Scene 0 156 + Scene 1 1027 + Scene 2 1042 + Scene 3 938 + 转场）至 `task=done` / 调度标题，Scene 3 采集 171 张关键帧截图（720×480）并拼图目检：精灵球逐帧旋转放大、固拉多熔岩背景 / 蓝黑剪影 / 发光色渐变 / 岩石上浮飞散 / 上下 32px 黑边、盖欧卡海洋背景 / 红色轮廓 / 身体与鱼鳍气泡 / 发光色转蓝、云层太阳与左右云收拢 / 暗幕、闪电灰暗天空 / 闪白 / 两轮 x=200 与 x=40、裂空座 7 色轮廓逐色显现 / 天空转亮 / 能量球闪烁缩放、白幕淡出均与原版一致，无渲染异常。
- Scene 1 水滴 / 涟漪 / 小水滴与 Scene 2 关键帧重截目检：水滴尺寸减半后不再遮挡画面，Scene 2 主角骑行、落雷兽进入 / 绕圈、火稚鸡跑动 / 绊倒、沙漠蜻蜓入场悬停、白幕过渡均正常。
- `screenshots/66_intro_anim.gif` 按时间点抽帧目检：版权 → GF 标志 → 摇镜剪影 → Scene 2 骑行 → 精灵球 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座 / 能量球 → 白幕，时间轴与画面一致（全解码验证 0 个错位帧）。

## 2026-12-17（二十）：Scene 1 后半——水滴、水面闪光、向上摇镜与沙漠蜻蜓剪影

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/intro_screen.gd` | **扩展**（640 → 约 1370 行）：补齐 Scene 1 后半至第 1027 帧。`_create_drop` / `_tick_drop` 复刻 `CreateWaterDrop` 与 `SpriteCB_WaterDrop` 全状态机（water → slide → reach → dangle → fall → ripple / short）：每枚水滴 3 个精灵（反射体 + 上半 + 下半）各自维护 OAM 仿射矩阵，Slide 阶段用 `gSineTable` 逐帧计算旋转/上下拉伸，ReachLeafEnd 缩放 2.25×，落水后 3 个涟漪按 8/16/24 帧延迟显形并以 data2×0.95 收缩；`_tick_sparkles` 复刻 `Task_CreateSparkles`（11 处坐标、每 13 帧一枚、`timerSteps` 每 2 帧 +1、12 帧生命周期、5 帧循环动画）；`_tick_pan` 用 16.16 定点复刻 `Task_Scene1_PanUp`（BG0 −0.75 / BG1 −0.5 / BG2 −0.375 px/帧，562..903 帧，VOFS 取整后按 256×512 回绕）；`_tick_flygon` 复刻 `SpriteCB_FlygonSilhouette`（第 1 态 −Sin/−Sin 左上方飞行、飞出后第 2 态 priority 3 藏于叶片后并以 Sin/Cos 摆动放大）；新增内嵌 `Stage` 自绘节点按 GBA 优先级绘制「BG3 → 剪影(p3) → BG2 → BG1 → 闪光 → BG0 → 剪影(p0) → 水滴」；第 1008 帧起 16 帧白幕淡出 + 3 帧停留后切换；新增 `get_drop_*` / `get_sparkle_*` / `get_bg_vofs` / `is_pan_active` / `get_flygon_*` 等测试接口 |
| `tools/export_gba_intro_assets.py` | **扩展**：修正 `scene1_bg.png` 合成为 GBA 语义（屏幕 y 取 map[(y+VOFS) mod 512]，而非 np.roll 反向），新增导出 `scene1_bg0..3.png`（4 层 256×256 RGBA）、`drop_reflection/upper/lower.png`（32×32，按 drops.pal 绿白高光上色）、`drop_ripple.png`（64×32）、`sparkle.png`（80×16 五帧）、`flygon_silhouette.png`（64×32）；`source/` 额外保留 `sparkle.png`、`flygon.png` |
| `assets/gba/intro/*` | **重新导出**：静态背景按正确方向重算，新增 10 份后半素材（4 层 BG / 4 帧水滴 / 闪光 / 剪影） |
| `tests/test_export.gd` | `_test_intro_screen()` 重写标志段收尾并新增后半段断言（约 36 项）：素材与尺寸、大水滴 slide/reach/dangle/fall/ripple 时序与坐标、涟漪延迟与显形/销毁、小水滴 368/384 帧与落水点、闪光坐标与轮播统计、摇镜三个时间点 VOFS 精确值、剪影三态位置/缩放/priority、白幕淡出第 15/16/19 帧；总数 869 → **905** |
| `README.md`、`CHANGELOG.md` | 开场说明改为完整 Scene 0 + Scene 1（补充 Scene 1 后半五个子项与素材清单）、目录结构、测试数 905、截图 70 张与测试覆盖；截图清单新增 67–76 并更新 66 |
| `screenshots/66_intro_anim.gif` | **更新**：完整开场动画（480×320，601 帧 / 30fps，约 20 秒，覆盖版权 → 标志 → 水滴 / 涟漪 → 闪光 → 摇镜 → 剪影 → 白幕） |
| `screenshots/67_intro_big_drop.png` … `76_intro_white_fade.png` | **新增 10 张** 720×480 截图：大水滴、落水涟漪、两枚小水滴、闪光与摇镜、摇镜中途 / 后段、剪影第 1 态 / 第 2 态 / 天空放大、白幕淡出；63–65 因背景方向修正而重截 |

### 说明

- 修正上一轮静态背景的合成方向错误：GBA VOFS 表示屏幕 y 显示图层 (y+VOFS) 行，之前用 `np.roll(+vofs)` 方向相反，导致顶部出现原版不存在的黑边。
- 向上摇镜时不再使用烘焙的 240×160 静态图，而是由 `Stage` 直接绘制 4 层 256×256 原图并按原版 256×512 地图（下半 256 行为空）回绕，因此能真实呈现「前景叶片下移 → 露出天空远山」。
- 水滴图形使用 `drops.pal`（绿白高光）而非 drops_logo.png 的 PNG 调色板（logo.pal）；涟漪按原版 3 个矩阵各带 8/16/24 帧延迟依次显形，用透明度模拟原版 palette bank 15→9 的渐隐。
- 剪影第 2 态按原版设置 OAM priority 3，舞台按 GBA 优先级把它夹在 BG3 天空与 BG2/BG1/BG0 植物之间（只在天空区域可见，被叶片遮挡）。
- 原版第 1027 帧后进入 Scene 2 骑行，本工程仍未实现 Scene 2 / Scene 3，因此在白幕停留结束后切入现有标题画面。
- 开场任意键 / 点击 / 手柄键跳过；`M` 开关原创循环音轨，`Esc` 退出。

### 验证结果

- `tests/test_export.gd`：**905 PASS / 0 FAIL**（原 869，新增 36）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 逐帧驱动完整 1202 帧（版权 156 + Scene 1 1027 + 淡出 19）并截取 14 个关键帧目检：GF 字母与水滴、三环涟漪、两枚大水滴、天空远山摇镜、剪影在前景 / 天空两层、白幕淡出均正常无截断。
- xvfb 实测实时 `_process` 推进与真实播放 20 秒后 `current_scene` 切换为 `TitleScreen`（`res://scenes/title.tscn`，窗口 720×480、视口 240×160）。

## 2026-12-17（十九）：开场前段——版权画面与 Game Freak 标志

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/intro_screen.gd` | **新增**（约 640 行）：原版开场前段状态机。Scene 0 版权画面（16 帧白幕淡入 → 停留至第 140 帧 → 16 帧黑幕淡出，共 156 帧）；Scene 1 前段 Game Freak 标志：16 帧黑幕淡入、植物背景、9 个字母精灵按原版延迟（0/23/23/49/62/36/36/10/10）逐个弹出并有 2×→0.67×→1× 回弹仿射动画（`GrowAndShrink`）、第 128 帧 32×64 蓝色 G 徽标出现、第 144 帧起按 `text.pal` 48 色三段渐变每 2 帧一步把字母索引 15/4/10 染蓝（RGB(24,57,255)）再恢复、第 272 帧字母按 `sGameFreakLettersMoveSpeed` 向外扩散 + `GrowBig` 缩小、徽标 `GrowMedium` 缩小、48 帧后消失；结束后 24 帧白幕淡出切换 `scenes/title.tscn`；任意键 / 点击跳过、Esc 退出、M 开关原创音轨；提供 `step_frames` / `get_phase*` / `get_letter_*` / `get_emblem_scale` / `get_palette_stage` 等测试接口 |
| `scenes/intro.tscn` | **新增**：开场前段场景（根 Control 全屏，挂 `intro_screen.gd`），并设为 `project.godot` 的 `run/main_scene` |
| `project.godot` | `run/main_scene` 由 `scenes/title.tscn` 改为 `res://scenes/intro.tscn`（标题画面场景保留，开场结束后切入） |
| `tools/export_gba_intro_assets.py` | **新增**：从 pokeemerald `graphics/intro/` 导出 `copyright_screen.png`（copyright.png + copyright.bin 拼合 240×160）、`scene1_bg.png`（bg.png + bg0..3_map.bin 按初始 VOFS 40/24/80/0 四层叠合）、`gf_letters.png`（G/A/M/E/F/R/K 七帧 16×16 条带，按 1D OBJ 图块顺序重排）、`gf_emblem.png`（32×64 蓝色 G 徽标）、`fade_palette.json`（logo / drops / text 调色板，text 48 色）；原始 PNG / bin / pal 复制到 `assets/gba/intro/source/` |
| `assets/gba/intro/*` | **新增**：开场前段导出素材与 `fade_palette.json`、`source/` 源文件 |
| `tests/test_export.gd` | 主场景断言改为 `res://scenes/intro.tscn`；新增 `_test_intro_screen()` 35 项断言（素材 / 版权时序 / 字母延迟与回弹 / 徽标出现 / 调色板三段渐变与恢复 / 扩散缩小消失 / 淡出切换 / 跳过 / 音乐）；总数 834 → **869** |
| `README.md`、`CHANGELOG.md` | 更新启动流程（开场 → 标题 → 主界面）、开场操作与素材导出说明、目录结构、测试覆盖；截图清单新增 62–66 |
| `screenshots/62_intro_copyright.png` … `66_intro_anim.gif` | **新增**：版权画面、字母弹出完成、徽标出现、扩散消失四张 720×480 截图与开场动画 GIF（480×320，258 帧 / 30fps） |

### 说明

- 本轮只实现原版开场中的 Scene 0 版权画面与 Scene 1 的 Game Freak 标志段；Scene 1 后半（水滴 / 向上摇镜 / 沙漠蜻蜓剪影）、Scene 2 骑行与 Scene 3 三神兽冲突尚未接入，标志段结束后直接白幕淡出进入现有标题画面。
- 开场沿用原创循环芯片音轨（`assets/audio/title_theme.wav`，非原版 BGM），`M` 开关。
- Scene 1 背景为原版四层 BG 在初始滚动偏移下的静态合成；字母缩放按原版仿射动画语义（显示缩放 = 256 / anim_scale）逐帧计算，调色板渐变直接更新 ImageTexture 实现蓝白过渡。

### 验证结果

- `tests/test_export.gd`：**869 PASS / 0 FAIL**（原 834，新增 35）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 实测主场景 `intro.tscn`（窗口 720×480、视口 240×160）→ 版权画面 → 逐字母弹出 → 徽标出现 / 变蓝 → 扩散消失 → 白幕淡出；`_primary_action` 跳过后 `current_scene` 成功切换为 `TitleScreen`（`res://scenes/title.tscn`），标题画面保持 240×160 并进入淡入阶段。
- 截图与动画 GIF 目检：版权文字、植物背景上的 GAME FREAK 字母与蓝色 G 徽标、扩散消失帧均无错位或截断。

## 2026-12-17（十八）：主界面 GBA 240×160 重做

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/gba_ui.gd` | **新增**（约 2550 行）：主界面 GBA 240×160 像素前端。自绘固定 15px 行高列表控件 `GbaRow`（选中底色 / 左金条 / 橙色 ▶ 光标 / 文本截断 / 点击）与 `GbaArrow`（◀ ▶ 切换箭头）；顶栏标题 + `当前/总数`、121px 内容区、底部单行键鼠提示 + 「搜索」按钮、右侧 3px 滚动条；页面状态机覆盖主菜单、地图浏览 / 列表 / 信息、宝可梦列表与详情、训练家列表与详情、道具列表与详情（分类循环）、文本列表与详情、培育计算（能力值 / 个体与努力 / 孵蛋）、战斗计算（设置 / 伤害 / 捕捉 / 经验）、1v1 与 2v2 模拟器（状态 / 日志 / 设置）、统一物种 / 招式 / 道具 / 性格 / 状态 / 天气 / 特性选择器；独立搜索覆盖层（`LineEdit` + 实时匹配数 + Enter 确认 / Esc 取消）；全部数据与操作复用 `main.gd` 既有接口，文本详情复用主控制器 BBCode 并按 0.78 缩放字号，保留 `meta_clicked` 链接（内部导航加 `_internal_nav` 防递归） |
| `scripts/main.gd` | 删除 `_apply_desktop_display()`，改为 `_apply_gba_display()`：启动即强制 `content_scale_size = 240×160`、`canvas_items` / `keep`，窗口 720×480；`_build_ui()` 将原桌面控件全部移入 `DesktopLayer`（位于 `(-4096,-4096)`、`1280×800`、`modulate.a = 0`、`visible = true`），仅作数据 / 逻辑与旧测试回归兼容层；`_ready()` 末尾通过 `_build_gba_ui()` 创建全屏 `GbaUi`；`set_view(mode)` 同步调用 `GbaUi.on_set_view(mode)`；地图画布直接复用 `MapCanvas` |
| `tests/test_export.gd` | 原「主界面切回 1280×800」断言改为保持 240×160（窗口 720×480）；新增「主界面 GBA 240×160 前端」59 项断言（`_gba_rows` / `_gba_texts` / `_gba_find_canvas` / `_gba_find_rich` 辅助），覆盖兼容层、主菜单、地图页、宝可梦 / 训练家 / 道具 / 文本列表与详情、搜索覆盖层、培育计算、战斗计算、1v1 与 2v2 模拟器、返回层级与视图同步；总数 775 → **834** |
| `README.md` | 分辨率段落改为主界面全程 240×160（`_apply_gba_display()`、`DesktopLayer` / `GbaUi`）；新增「GBA 主界面」操作说明（键鼠、`/` 搜索、`Tab` 翻子页、孵蛋与模拟器快捷键）；目录结构加入 `gba_ui.gd`；测试数 834、截图 54 张、测试覆盖补充 |
| `screenshots/38_menu.png` … `60_text_detail.png` | **新增 17 张**主界面截图（720×480 = 240×160 ×3）：主菜单、地图页、地图信息、搜索覆盖层、宝可梦详情、训练家详情、道具列表、培育能力值 / 个体努力、战斗设置 / 伤害、1v1 状态 / 日志 / 设置、2v2 设置、文本列表 / 详情 |
| `screenshots/61_title_anim.gif` | **新增**：由引擎逐帧捕获合成的启动标题画面动画 GIF（480×320，255 帧 / 30fps，淡入 → 标志扫光 → 横幅下降 → 标题循环），便于静态预览动效 |

### 说明

- 主界面所有页面（包括此前需要宽屏的地图 / 详情 / 列表 / 计算器 / 模拟器）都在 240×160 内以 GBA 像素风重排：列表每页 8 行、固定 15px 行高避免中文字体撑高重叠，长文本自动省略号并提供滚动条；详情与设置以 8 行滚动窗口翻页。
- 搜索不再内嵌列表挤压布局，改为底栏「搜索」按钮或 `/` 打开的覆盖层，输入时实时显示匹配条数，`Enter` 确认、`Esc` 取消。
- 旧桌面控件仍保留并保持可查询状态（`visible`、文本、`item_count` 等），既有 700+ 项界面测试与脚本 VM 测试全部原样通过。
- 快捷键：`Enter/Space/Z` 确认、`Esc/Backspace/X` 返回、←→ 切换 / 调值、↑↓ 移动 / 滚动、PageUp/PageDown 翻页、`Tab` 翻子页、`/` 搜索；模拟器 `A` 下回合 / `S` 自动 / `R` 重开；孵蛋页 `A` 孵 1 枚 / `S` 孵 100 枚。

### 验证结果

- `tests/test_export.gd`：**834 PASS / 0 FAIL**（原 775，新增 59）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 实测窗口 (720,480)、逻辑视口 (240,160)；键盘 ↓↓ Enter 进入训练家、`/` 聚焦搜索并输入 `CHAR` 匹配 3 条、Enter 确认得首项 `#004 CHARMANDER`、Enter 进详情、Esc 逐层返回；鼠标点击窗口行进入道具图鉴、点击底栏「搜索」打开覆盖层；`TitleScreen.start_game()` 切换后 `Main` 窗口 720×480、视口 240×160、`GbaUi` 位于主菜单。
- 截图目检 720×480：主菜单、列表、搜索覆盖层、详情、地图页、培育 / 战斗计算、1v1 / 2v2 模拟器与文本页均无重叠截断。

## 2026-12-17（十七）：GBA 240×160 分辨率与原版素材启动标题画面

### 修改文件

| 文件 | 变更 |
|---|---|
| `project.godot` | 逻辑分辨率由 1280×800 改为 GBA 原生 **240×160**，窗口默认 **720×480**（`window_width_override` / `window_height_override` 3× 整数放大），`stretch/aspect = keep`，最近邻过滤 |
| `scripts/title_screen.gd` | 重写为 GBA 240×160 原版标题画面：直接绘制 pokeemerald 导出的原版素材，状态机复刻 `src/title_screen.c`（淡入 20 帧 → 标志扫光 256 帧：首扫 SINGLE_NO_BG、第 176 帧 DOUBLE（1 个不可见背景亮度驱动 + 2 个 8px/帧快速扫光，背景灰度升至 31 并在 x=132/136/140/144 闪翡翠绿）、第 64 帧 SINGLE → EMERALD VERSION 横幅 144 帧下降 y 2→66 并按 `gTitleScreenAlphaBlend` 淡入、标志每 2 帧上滑 32→0 → 标题阶段：BG0/BG1 显示、云层 4 帧 1px 滚动 + 64 扫描线周期 4px 扫描线波浪、Rayquaza 剪影 `UpdateLegendaryMarkingColor` 呼吸变色、PRESS START 16/16 帧闪烁、版权行常显）；标志扫光与亮度由 canvas_item 着色器实现，云层滚动 / 波浪由着色器实现；`_primary_action` 在阶段 1/2 跳过到完整标题、标题阶段淡出切换主界面；保留 `toggle_music` / `start_game` / `change_scene_on_start` 等测试接口，并新增 `step_frames` / `get_phase*` / `get_visible_shine_positions` / `marking_color_for` 等状态查询 |
| `scripts/main.gd` | 新增 `_apply_desktop_display()`：`_ready()` 时将逻辑尺寸切回 1280×800（非 headless 同时调整窗口），供浏览器界面使用 |
| `assets/gba/title/*` | **新增**：从 pokeemerald `graphics/title_screen/` 导出的 7 份原版素材（`pokemon_logo.png` 256×64、`emerald_version.png` 128×32、`press_start.png` 160×24、`logo_shine.png` 64×64、`bg_rayquaza.png` / `bg_rayquaza_mark.png` / `bg_clouds.png` 各 256×256，透明索引 0 与剪影标记色索引 15 已处理）；`source/` 保留原版 PNG 与 `rayquaza.bin` / `clouds.bin` 供溯源 |
| `tools/export_gba_title_assets.py` | **新增**：按原版 4bpp 图块集 + 32×32 tilemap 拼合 BG0/BG1，导出 RGBA 素材并生成剪影遮罩（`python3 tools/export_gba_title_assets.py --src /path/to/pokeemerald --out assets/gba/title`） |
| `tests/test_export.gd` | 重写标题测试（34 项）：工程分辨率 / 窗口 / 过滤设置、原版素材与 source 源文件、节点布局与 AtlasTexture 帧区域、淡入、三阶段时序（扫光触发 / 背景亮度与闪绿 / 横幅下降与透明度 / 标志上滑 / 云层滚动 / 闪烁 / 剪影变色周期）、音乐开关、跳过与开始；新增主界面切回 1280×800 的断言；总数 740 → **775** |
| `README.md`、`CHANGELOG.md` | 更新分辨率、启动画面与素材导出说明、目录结构、测试覆盖；截图清单更新为 37 张 |
| `screenshots/35_title_gba_logo.png`、`36_title_gba_version.png`、`37_title_gba_title.png` | 替换旧 1280×800 标题截图：阶段 1 标志扫光、阶段 2 横幅下降、阶段 3 完整标题画面（720×480 = 240×160 ×3） |

### 说明

- 标题画面所有像素均来自原版素材（Pokémon / EMERALD VERSION / PRESS START / ©2005 GAME FREAK / Rayquaza 剪影 / 云层），不再使用自绘宝石、文字标签或 119 号道路背景。
- 音乐仍为项目原创芯片音轨（不包含原版 BGM），开关不显示在画面上，按 `M` 切换。
- 操作：任意键 / 点击 / 手柄键在阶段 1/2 直接跳到完整标题画面，在标题阶段触发 24 帧白幕淡出并进入主界面；`Esc` 退出。

### 验证结果

- `tests/test_export.gd`：**775 PASS / 0 FAIL**（原 740）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；xvfb 实测标题窗口 720×480、逻辑视口 240×160；跳过 → 开始 → 主界面（窗口与逻辑视口均切为 1280×800，标题节点已释放）。
- 截图目检 720×480：原版标题完成态与参考拼图一致（标志 / 横幅 / 剪影 / 云层 / PRESS START / 版权行），无溢出或黑块。

## 2026-12-17（十六）：原版风格启动标题画面

### 修改文件

| 文件 | 变更 |
|---|---|
| `scenes/title.tscn` | **新增**：标题画面场景（根 Control 全屏，挂载 `scripts/title_screen.gd`），并设为 `project.godot` 的 `run/main_scene`（主界面仍可直接加载 `scenes/main.tscn`） |
| `scripts/title_screen.gd` | **新增**：原版绿宝石风格标题画面。背景实时绘制真实导出的 **Route119** 地图（40×140 元瓦片按 1280 宽度铺满为 32 px/格，缓慢上下往返卷轴），叠加翡翠色调、3 道斜向光束、48 个漂浮微尘 / 叶片 / 光斑粒子、标题区径向暗衬、上下渐隐与暗角；手绘切面翡翠宝石（八边形外层 8 切面 + 台面高光 + 呼吸辉光 + 星芒闪烁，浮动 5 px）；标题 Logo（POKéMON / EMERALD / 丰缘地图浏览器 / 副标题 / 数据统计 518 地图 · 386 宝可梦 · 355 招式 · 310 道具 · 7,955 文本）；**PRESS START** 与「按任意键或点击画面开始」以 0.55 秒闪烁；顶部角标、右上角音乐按钮、左下地图标签、右下操作提示；任意键 / 点击 / 手柄按键 → 0.4 秒黑幕淡出 → `change_scene_to_file("res://scenes/main.tscn")`；`M` 切换音乐，`Esc` 退出；`change_scene_on_start = false` 供测试只停留在淡出完成态；`start_game()` 幂等并触发 `started` 信号；提供 `toggle_music` / `is_music_enabled` / `get_press_start_visible` / `has_started` / `is_starting` / `get_stats_text` / `get_background_map_name` |
| `assets/audio/title_theme.wav`（+ `.import`） | **新增**：原创循环芯片风格标题音轨（14.55 秒、22050 Hz 单声道 16 位，8 小节 132 BPM，D–Bm–G–A 进行；方波主旋律含颤音与附点回声 + 25% 占空比琶音 + 三角波低音 + 合成底鼓 / 军鼓 / 踩镲，环尾回卷无缝循环），非任天堂原曲，无版权素材 |
| `project.godot` | `run/main_scene` 由 `scenes/main.tscn` 改为 `scenes/title.tscn` |
| `tests/test_export.gd` | 新增 14 项标题画面断言（主场景指向、资源存在、Route119 背景与粒子、标题与统计文案、PRESS START 与页脚 / 按钮、循环 WAV 参数、音乐开关、闪烁、`start_game` 幂等与淡出态）；总数 726 → **740** |
| `README.md`、`CHANGELOG.md` | 新增标题画面操作说明、目录结构（`title.tscn` / `title_screen.gd` / `assets/audio`）、截图 35 与测试覆盖；测试数更新为 740 |
| `screenshots/35_title_screen.png` | **新增**：标题画面截图（1280×800） |

### 交互与流程

- 启动：`godot --path .` 进入标题画面；任意键 / 点击 / 手柄键 → 0.4 秒淡出 → 主界面（地图浏览）。已验证 `TitleScreen → Main` 真实场景切换并在切换后释放标题节点。
- 音乐：默认循环播放；右上角按钮或 `M` 键切换开 / 关（`stream_paused`，按钮文案与字色同步）；`Esc` 退出。
- 测试隔离：自动化测试直接加载 `scenes/main.tscn`，不受标题画面影响；标题测试以 `change_scene_on_start = false` 实例化，不触发场景切换。

### 验证结果

- `tests/test_export.gd`：**740 PASS / 0 FAIL**（原 726）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析无脚本错误；`TitleScreen.start_game()` 实测 0.8 秒后 `current_scene` 为 `Main` 且标题节点已释放。
- 截图目检 1280×800：标题、宝石、PRESS START、顶部角标 / 音乐按钮与底部提示无重叠溢出，文字在复杂地图背景上清晰可读。

## 2026-12-17（十五）：全部 310 种道具数据库、效果与道具图鉴

### 修改文件

| 文件 | 变更 |
|---|---|
| `data/items.json` | **新增**：由 pokeemerald `gItems[]` / `item_descriptions.h` / `gItemEffectTable[]` / `tms_hms.h` 导出的 310 项道具数据库。每项含 `id / key / name / cn / price / pocket / category / category_cn / desc / desc_en / hold_effect / hold_param / battle_kind / field_kind / effect`，TM/HM 另含 `tm_move`；统计：精灵球 12 / 回复药 11 / 状态药 11 / 复活药 4 / PP 回复 4 / 战斗道具 11 / 强化剂 9 / 树果 43 / 携带道具 53 / 邮件 12 / 进化石 6 / 招式学习器 58 / 素材 14 / 重要物品 61 / 其他 1，共 70 项携带效果、47 项可对宝可梦战斗使用的道具、58 项 TM/HM |
| `scripts/battle_items.gd` | `UI_ITEMS` 由 57 项扩展为 **310 项**（`NONE` → 70 项有携带效果的道具 → 47 项战斗可用消耗品 → 其余按原版 ID 排序）；新增数据库查询层 `_db` / `all_items` / `item_info` / `item_category(_cn)` / `item_price` / `item_effect` / `battle_kind` / `field_kind` / `hold_effect` / `tm_move` / `pocket_of` / `all_categories` / `category_cn` / `hold_effect_cn` / `battle_kind_cn` / `field_kind_cn` / `has_item_key`，`normalize_item` / `is_supported` / `mon_item` / `item_cn` / `item_desc` / `option_text` 改为查数据库（移除旧 `ITEM_INFO` 常量）；树果新增 `BERRY_JUICE`（HP ≤ 1/2 回复 20）与 `LANSAT_BERRY`（HP ≤ 1/4 聚气）；新增 `speed_percent`（力量护腕 50%）、`exp_percent`（幸运蛋 150%）、`on_pp_depleted`（苹野果 PP 归零回复 10）、`battle_usable_items`（47 项）；新增战斗内使用接口 `use_battle_item` / `can_use_battle_item`（回复药 / 状态药 / 全复药 / 复活药 / PP 单项与全体回复 / X 强化 +1 级 / 防御护符 5 回合 / 要害强化聚气，失败返回原因）；新增场地使用接口 `apply_ev_item`（+10 单项上限 100、合计上限 510；-10 下限 0）、`apply_pp_up`（`base_pp + base_pp*20*n/100`，0–3 次）、`apply_rare_candy`（升级并重算能力）、`evolution_stone_target`、`tm_teach_info`、`repel_steps`（100 / 200 / 250）、`apply_sacred_ash`（全队倒下满血复活并清异常 / 混乱） |
| `scripts/battle_calc.gd` | `critical_info` 新增 `focus_energy` 参数（聚气 +2 暴击等级，上限 4 级，返回 `focus_stage`）；`calculate_damage` 读取攻方 `volatile.focus_energy` 传入 |
| `scripts/battle_sim.gd` | `_make_mon` 新增 `max_pp` 映射与 `volatile.focus_energy` / `volatile.guard_spec`；`speed_of` 在能力等级之后、麻痹之前应用 `BattleItems.speed_percent`（力量护腕减半）；`_award_exp` 传入幸运蛋 ×1.5；`_execute_move` 在 PP 归零时触发苹野果；`new_battle` 支持 `bag_a` / `bag_b` 背包字典；新增 `item_action` / `is_item_action` / `item_from_action` / `bag_stock` / `available_item_actions` / `_use_item_action`，`simulate_turn` 支持 `ITEM:<道具键>` 行动（先制度 6、消耗库存、失败提示原因且不扣库存） |
| `scripts/battle_sim2.gd` | `_award_exp` 传入幸运蛋 ×1.5；`_execute_move` 触发苹野果；`new_battle` 支持 `bag_a` / `bag_b`；新增 `_use_item_action2`，`simulate_turn` 支持槽位 `ITEM:<道具键>` 行动（先制度 6、不参与先制之爪判定、共享该方库存） |
| `scripts/main.gd` | 顶部新增「道具图鉴」按钮与 `items` 视图：左侧 310 项列表（搜索中文名 / 英文名 / 说明，16 种分类筛选，显示 N / 310），右侧详情（编号、分类、口袋、价格、中文与原版英文说明、携带效果中文解释与树果自动发动提示、战斗 / 场地使用方式、TM/HM 对应招式与效果数据）；新增 `select_item_by_key` 与 `item:` 元链接；模拟器 rules / tooltip / 页脚 / 排序提示文案更新为 310 项与 70 项携带效果、力量护腕速度顺序、幸运蛋 / 苹野果 / 树果汁 / 祝福之果 |
| `tests/test_export.gd` | 新增 74 项断言：数据库完整性 / 分类 / TM·HM / 中文映射 / 战斗目录 21 项、`use_battle_item` 与场地接口 31 项、1v1 与 2v2 新效果与背包行动 17 项、道具图鉴界面 5 项；旧 57 项与 `ITEM_INFO` 断言更新；总数 652 → **726** |
| `README.md`、`CHANGELOG.md` | 新增「道具（data/items.json）」数据格式、道具图鉴说明、截图 32–34、测试覆盖与目录结构更新 |
| `screenshots/32_items_dex.png`、`33_items_dex_tm.png`、`34_items_dex_berry.png` | 新增 3 张截图：道具图鉴剩饭详情、TM01 教授招式详情、兰萨果树果详情 |

### 道具规则（对齐 pokeemerald）

- **携带效果**（70 项）：原有 57 项全部保留；新增力量护腕（`GetBattlerSpeed`：能力等级 → ÷2 → 麻痹 ÷4）、幸运蛋（`Cmd_getexp` ×1.5）、苹野果（`CalculatePPWithBonus` / PP 归零回复 10）、树果汁（HP ≤ 1/2 回复 20）、祝福之果（HP ≤ 1/4 进入聚气，`Cmd_critcalc` 中 `2 * FOCUS_ENERGY`，与易击中要害招式 / 焦点镜叠加后查表，上限 4 级）；学习装置、护身金币、洁净之符、安抚之铃、烟雾球、不变之石、龙之鳞片等在数据与图鉴中完整展示，队伍 / 收服 / 亲密度等场地流程由接口层处理。
- **战斗内使用**（47 项）：伤药 / 好伤药 / 全复药 / 万灵药等回复与状态解除；元气药块（半血复活）/ 元气药片 / 活力碎片（满血复活并清异常）；PP 单项与全体的 10 点 / 全满回复；X 攻击 / 防御 / 速度 / 特攻 / 命中各 +1 级（+6 失败）；防御护符 5 回合；要害强化进入聚气。精灵球仅野生对战、逃走类训练家对战不可用、倒下目标不可使用回复药。
- **场地使用**：努力值药剂 +10（单项 100、合计 510）、降努力树果 -10、PP 提升剂线性 +20% × 次数（最多 3 次，PP 极限提升剂直接满 3 次）、神奇糖果升 1 级并重算能力、进化石按 `evolutions` 的 `method=item` / `item` 匹配、TM/HM 按物种 `tmhm` 判定可学、驱虫喷雾 100 / 200 / 250 步、圣灰复活全队。

### 验证结果

- `tests/test_export.gd`：**726 PASS / 0 FAIL**（原 652）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 编辑器解析检查无脚本错误；截图目检 1280×800 下顶栏 8 个按钮、道具图鉴列表滚动定位与详情排版无溢出。

## 2026-12-17（十四）：携带道具（Held Items）接入战斗计算器与 1v1 / 2v2 模拟器

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/battle_items.gd` | **新增**：纯逻辑携带道具模块。`UI_ITEMS` 57 项目录（`NONE` + 剩饭 / 贝壳之铃 / 专爱头巾 / 物种限定 6 种 / 17 种属性增强 + 海之熏香 / 光粉 / 悠闲熏香 / 焦点镜 / 大葱 / 吉利拳 / 先制之爪 / 王者之证 / 气势头带 / 白色药草 / 24 种树果）；`normalize_item` / `is_supported` / `mon_item` / `item_cn` / `item_desc` / `option_text`；`stat_modifier`（专爱头巾攻击 ×1.5、粗骨头 2×、金属粉 2×、电气球 / 深海之牙 / 鳞 2×、心之水滴特攻特防 1.5×，按物种限定）；`type_boost_percent` / `type_boost_note`（17 属性道具 ×1.1、海之熏香水 ×1.05）；`accuracy_modifier`（光粉 / 悠闲熏香 ×0.9）；`crit_stage_bonus`（焦点镜 +1、大葱 / 吉利拳对应物种 +2）；`try_cure_berry`（奇迹果 / 樱子果 / 零余果 / 桃桃果 / 莓莓果 / 利木果 / 柿仔果）；`try_berry`（橙橙果 +10、文柚果 +30、口味果 1/8 + 讨厌口味性格混乱、枝荔 / 龙睛 / 沙鳞 / 龙火 / 杏仔 HP ≤ 1/4 对应能力 +1、星桃果随机 +2）；`try_white_herb`、`leftovers_heal`（1/16）、`shell_bell_heal`（1/8，至少 1） |
| `scripts/battle_calc.gd` | preload `BattleItems`；`_prepare_mon` 输出 `item` 并修正 `species` 缺省回退到物种记录名；`critical_info` 叠加道具暴击等级（返回 `item_stage`）；`accuracy_check` 在 clamp 前追加守方光粉 / 悠闲熏香 ×0.9 并拼接备注；`_base_damage` 按物理 / 特殊套用攻守能力道具倍率、属性增强道具 ×1.1 / ×1.05 并写入 notes；`calculate_damage` 结果字典保留攻守 `item` |
| `scripts/battle_sim.gd` | preload `BattleItems`；`_make_mon` 读取 `item` 并新增 `choice_lock`；`_change_stage` / `_apply_status` / `_confuse` 触发白色药草与治愈树果；`_execute_move` 实现专爱头巾锁招（非该招则无法选择，PP 耗尽挣扎）、气势头带 10% 保留 1 HP、王者之证 10% 畏缩（排除本身带畏缩判定的招式）、命中后目标树果与攻击方贝壳之铃回复；`_end_of_turn` 结算剩饭与树果；`simulate_turn` 同优先度先各掷先制之爪 20% 抢速；`ai_choose_move` 在锁招时只保留锁定招式 |
| `scripts/battle_sim2.gd` | preload `BattleItems`；`_build_team` 复用 `BattleSim._make_mon` 获得 `item` / `choice_lock`；`_change_stage` / `_apply_status` / `_confuse`、专爱头巾锁招、逐目标气势头带、王者之证、目标树果与贝壳之铃（固定伤害路径同样结算）、回合末剩饭 / 树果；`simulate_turn` 行动排序条目新增 `qc` 字段实现先制之爪抢速；`ai_choose_action` 锁招 |
| `scripts/main.gd` | preload `BattleItems`；战斗计算器攻守各新增 57 项道具下拉与 `set_battle_items(atk, def)`，面板显示「道具 xx」、暴击「+ 携带道具」、命中备注与页脚说明；1v1 双方新增道具下拉与 `sim_set_item(side, item)`，状态栏与 rules 提示显示道具；2v2 四槽位新增道具下拉与 `sim2_set_item(side, slot, item)`；`_battle_state` / `_sim_setup` / `_sim2_setup` 持久化道具选择 |
| `tests/test_export.gd` | 新增 46 项断言：计算器 12 项、1v1 逻辑 13 项、2v2 逻辑 10 项、三处界面共 15 项；总数 606 → **652** |
| `README.md`、`CHANGELOG.md` | 补充携带道具说明、截图清单、目录结构、测试覆盖与限制说明 |
| `screenshots/29_battle_items.png`、`30_sim_items.png`、`31_sim2_items.png` | 新增 3 张截图：战斗计算器木炭 + 光粉、1v1 剩饭 + 文柚果、2v2 四槽位道具 |

### 道具规则（对齐 pokeemerald）

- **伤害阶段**（`CalculateBaseDamage`）：专爱头巾物理攻击 ×1.5；粗骨头 / 金属粉 / 电气球 / 深海之牙 / 深海之鳞对应物种 ×2；心之水滴拉帝欧斯 / 拉帝亚斯特攻与特防 ×1.5；17 种属性增强道具对应属性招式 ×1.1、海之熏香水属性 ×1.05。
- **命中 / 暴击**（`Cmd_accuracycheck` / `Cmd_critcalc`）：守方光粉 / 悠闲熏香使命中 ×0.9；焦点镜暴击等级 +1，大葱（大葱鸭）/ 吉利拳（吉利蛋）+2，与易击中要害招式叠加后按原版表查暴击率。
- **回合中触发**（`ItemBattleEffects`）：剩饭回合末回复 1/16 最大 HP；贝壳之铃造成伤害后回复 1/8（至少 1）；先制之爪同优先度内 20% 抢先行动；王者之证造成伤害时 10% 使目标畏缩（招式本身带畏缩时不再判定）；气势头带受到致命伤害 10% 保留 1 HP；白色药草在能力被降低后恢复全部负等级并消耗。
- **树果**：橙橙果 +10 HP、文柚果 +30 HP（第三世代固定值）；5 种口味果 HP ≤ 1/2 时回复 1/8 最大 HP，性格下降项对应该口味时混乱（无花果果→攻击、维基果→特攻、芒芒果→速度、乐芭果→特防、芭亚果→防御）；奇迹果解除任意异常与混乱，樱子果 / 零余果 / 桃桃果 / 莓莓果 / 利木果 / 柿仔果对应单一状态；枝荔 / 龙睛 / 沙鳞 / 龙火 / 杏仔在 HP ≤ 1/4 时对应能力 +1，星桃果随机一项 +2。异常与混乱治愈在施加后立即判定，其余树果在受伤后与回合末判定。
- **顺序**：回合末依次结算 剧毒 / 束缚 / 寄生 → 剩饭 → 树果 → 天气；1v1 先制之爪与 2v2 行动排序均在优先度之后、速度之前比较 `qc` 标记。

### 验证结果

- `tests/test_export.gd`：**652 PASS / 0 FAIL**（原 606）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归，全量冒烟剩余占位指令 0 种）。
- 编辑器解析检查无脚本错误；截图目检 1280×800 下三处道具下拉、状态栏道具标注与日志无截断。

## 2026-12-17（十三）：2v2 双打对战模拟器

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/battle_sim2.gd` | **新增**：纯逻辑 2v2 双打对战模块。`new_battle` 接收双方各 2 只配置（物种记录、等级、特性 / 性格 / 个体努力 / 招式等）并建立 4 只状态；`simulate_turn` 为四个槽位解析行动（留空由 AI 选择）并按先制 → 速度（麻痹 1/4）→ 同速随机排序；`_execute_move` 处理 PP、异常 / 混乱 / 畏缩、保护、命中、暴击、16 档随机伤害、连续攻击、固定伤害、一击必杀、吸收 / 反作用力 / 爆炸等；`_resolve_targets` 支持 `user` / `selected`（敌方① ② 槽位）/ `both`（对手全体）/ `foes_and_ally`（全场除自身）/ `random` / `opponents_field`，并处理 FOLLOW_ME 掩护重定向与目标倒下改选；`_status_move` 支持全体异常 / 降能力（GROWL 等）、掩护、帮手（同伴下一招威力 ×1.5）、撒菱提示及 1v1 已有全部变化招式；`_secondary_target` / `_secondary_self` 按目标与自身拆分追加效果；`_end_of_turn` 遍历四只结算灼伤 / 中毒 / 剧毒 / 束缚 / 寄生种子、天气伤害与屏障倒计时，回合结束统一清理掩护 / 帮手标记；`_award_exp` 让获胜方存活的两只平分经验并逐只升级重算能力值；`ai_choose_action` 按威力 / 相性 / 本系 / 命中 / 范围评分选招与目标；`simulate_battle` 自动打完 |
| `scripts/battle_calc.gd` | 双打范围招式减伤从仅 `target == "both"` 扩展到 `both` 与 `foes_and_ally`（EARTHQUAKE / EXPLOSION 等全场招式同样减半，备注改为「双打范围招式：伤害减半」） |
| `scripts/main.gd` | 对战模拟头部新增「2v2 双打」切换按钮；新增 `_sim2_body` 与 `sim2` 视图（左侧四个槽位的物种搜索 / 选择、等级、默认招式预览，随机种子、开始新对战，我方两只的招式与目标下拉，执行一回合 / 自动打完与规则提示；右侧四只 HP 条 / 特性 / 状态 / 能力等级 / 天气 / 屏障回合状态面板与可滚动日志）；新增 `sim2_set_species` / `sim2_set_levels` / `sim2_set_moves` / `sim2_set_action` / `sim2_start_battle` / `sim2_step` / `sim2_auto` / `get_sim2_state` / `get_sim2_log_lines` / `get_sim2_log_text` / `get_sim2_status_text` 接口；`_sim_status_line` 支持槽位标记 |
| `tests/test_export.gd` | 新增 `_test_battle_sim2()`（+36 项逻辑断言）与 2v2 界面断言（+20 项），总数 550 → **606** |
| `README.md`、`CHANGELOG.md` | 补充 2v2 双打说明、截图清单、目录结构、测试覆盖并更新「尚未包含」说明 |
| `screenshots/28_battle_sim2.png` | 新增 2v2 截图：SQUIRTLE / PIKACHU 对 CHARMANDER / BULBASAUR，SURF 同时命中两只对手与四只 HP 条状态栏 |

### 双打规则

- 双方各 2 只同时在场，四个槽位按招式先制度 → 速度（能力等级修正、麻痹 1/4）→ 同速随机依次行动；先手击倒的目标跳过本回合行动，使用者倒下则其行动取消。
- 单体招式可指定敌方 ① / ②；范围招式（`target` 为 `both` 的 SURF / ROCK_SLIDE / GROWL 等与 `foes_and_ally` 的 EARTHQUAKE / EXPLOSION / MAGNITUDE 等）逐目标判定命中、相性、暴击与随机伤害，并按第三世代双打规则伤害减半；`foes_and_ally` 会波及同伴，`LEVITATE` 等特性免疫与保护逐目标独立判定。
- 双打反射壁 / 光墙为整侧建立，物理 / 特殊伤害 ×2/3，持续 5 回合（暴击无视），两侧各自倒计时。
- 帮手（HELPING_HAND，+5 先制）让同伴下一招威力 ×1.5 并在使用后清除标记；掩护（FOLLOW_ME，+3 先制）把当回合指向己方一侧的单体招式重定向到自己身上，回合末清除。
- 一只倒下后另一只继续战斗；一方两只全部倒下即结束，双方同时全员倒下判平局；获胜方存活的宝可梦平分被击败方的经验并逐只升级重算能力值。

### 验证结果

- `tests/test_export.gd`：**606 PASS / 0 FAIL**（原 550）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 截图目检 1280×800 下 2v2 界面四只状态栏、招式 / 目标下拉、日志滚动与左侧说明完整无截断。

## 2026-12-17（十二）：对战模拟器（回合制 1v1）

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/battle_sim.gd` | **新增**：纯逻辑回合制对战模块。`new_battle` 建立双方状态（能力值、HP、PP、招式、能力等级、异常 / 场地 / 天气 / 经验）；`default_moves` 取升级表当前等级最后 4 招；`simulate_turn` 按先制 → 速度（麻痹 1/4）→ 同速随机排序并推进回合；`simulate_battle` 自动打完；`ai_choose_move` 按威力 / 属性相性 / 本系 / 命中评分选招；`_execute_move` 处理 PP、睡眠 / 冰冻 / 麻痹 / 畏缩 / 混乱（50% 自伤）、保护、命中、暴击、16 档随机伤害、连续攻击、固定伤害、一击必杀、吸收 / 反作用力 / 大爆炸 / 蓄力休息等；`_status_move` 处理睡眠 / 混乱 / 麻痹 / 剧毒 / 灼伤 / 寄生种子 / 回复 / 休息 / 保护 / 反射壁 / 光墙 / 天气 / 剑舞等组合能力变化 / 黑雾 / 自我暗示 / 腹鼓 / 痛苦平分 / 回复铃；`_end_of_turn` 结算灼伤 / 中毒 / 剧毒、束缚、寄生种子、沙暴 / 冰雹、天气与屏障回合；`_award_exp` 用 `BattleCalc.exp_gain` / `level_progress` 结算经验、升级并重算能力值 |
| `scripts/main.gd` | 顶栏新增「对战模拟」按钮与 `sim` 视图（顶栏按钮间距 12→8、全局搜索宽度 196→172 以容纳 7 个视图按钮与统计）；新增 `_build_sim_body`（左侧控制面板：双方物种搜索 / 选择、等级、默认招式预览、随机种子、开始新对战、我方招式下拉、执行一回合、自动打完与状态规则说明；右侧状态面板与可滚动日志）；新增 `sim_set_species` / `sim_set_levels` / `sim_set_moves` / `sim_set_my_move` / `sim_start_battle` / `sim_step` / `sim_auto` / `get_sim_state` / `get_sim_log_lines` / `get_sim_log_text` / `get_sim_status_text` 等接口；状态栏显示 HP 条（■ / □）、特性、异常状态、混乱 / 寄生 / 束缚 / 休息 / 防御标签、能力等级、天气与屏障剩余回合、胜负结果；日志按回合着色并自动滚动到底部 |
| `tests/test_export.gd` | 新增 `_test_battle_sim()`（+29 项逻辑断言）与对战模拟器界面断言（+21 项），总数 500 → **550** |
| `README.md`、`CHANGELOG.md` | 补充对战模拟器功能说明、截图清单、目录结构、测试覆盖并更新「尚未包含」中的完整对战流程说明 |
| `screenshots/26_battle_sim.png`、`27_battle_sim_status.png` | 新增 2 张截图：CHARMANDER vs BULBASAUR 三回合对战与胜负结算、灼伤 / 剑舞攻击 +2 的状态栏展示 |

### 回合与出招顺序

- 每回合按招式优先度（如 QUICK_ATTACK +1、PROTECT +3）排序，同优先度按当前速度（能力等级修正，麻痹后降为 1/4），同速随机；先手可令后手畏缩或睡眠而无法行动。
- 命中、暴击、伤害与属性相性直接调用 `BattleCalc.calculate_damage` / `accuracy_check`，随机抽取 16 档 85–100% 伤害与暴击判定；PP 逐次消耗，耗尽后改用挣扎（50 威力并承受 1/4 反作用）。
- 支持连续攻击（2 击 / 2–5 击 / 三连踢）、固定伤害（龙之怒 40、音爆 20、地球上投 / 黑夜魔影 = 等级、精神波随机、愤怒门牙半血、手下留情留 1 HP、绝境反击）、一击必杀、大爆炸自爆、吸收回复、反作用力（1/3 / 1/4）、蓄力休息、愤怒 / 金属爪 / 古代之力等追加效果。

### 状态、场地与结算

- 异常状态：灼伤（物理伤害减半，回合末 1/8 最大 HP，火属性免疫）、中毒 / 剧毒（回合末 1/8 / 递增 1/16，毒与钢属性免疫）、麻痹（25% 无法行动且速度 1/4，电属性变化招式对地面无效）、睡眠（2–5 回合）、冰冻（每回合 20% 解冻，冰属性免疫）；混乱 50% 自伤（40 威力物理），寄生种子每回合吸取 1/8 并回复对方（草属性免疫），束缚每回合 1/16。
- 场地与天气：反射壁 / 光墙持续 5 回合（物理 / 特殊伤害减半，暴击无视），保护拦截当回合指向招式，晴天 / 下雨 / 沙暴 / 冰雹（5 回合，沙暴对岩 / 地 / 钢、冰雹对冰属性外每回合 1/16），回复招式随天气变化比例（光合作用等晴天 2/3、其它天气 1/4）。
- 能力等级：通用 `*_up` / `*_down` 解析与剑舞、龙之舞、冥想、健美、宇宙力量、腹鼓、黑雾、自我暗示、挠痒、吹嘘 / 挑衅等组合招式。
- 击败结算：调用 `BattleCalc.exp_gain` / `level_progress` 显示获得经验与升级提示，升级后按 `BreedingCalc.calc_stats` 重算六项能力值并补足 HP 上限。

### 验证结果

- `tests/test_export.gd`：**550 PASS / 0 FAIL**（原 500）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。
- 60 组随机物种 / 等级自动对战压力测试：全部正常结束（含 1 场同归于尽平局），双方 HP 始终在 0–上限范围内。
- 截图目检 1280×800 下顶栏 7 个按钮 / 搜索 / 统计完整，模拟器状态栏、日志滚动与左侧说明无截断。


## 2026-12-17（十一）：战斗计算器（伤害 / 命中 / 捕捉 / 经验）：战斗计算器（伤害 / 命中 / 捕捉 / 经验）

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/battle_calc.gd` | **新增**：纯逻辑战斗计算模块。能力等级表（`gStatStageRatios` 攻防与命中闪避，-6…+6）、属性克制与特性免疫（飘浮 / 蓄水 / 蓄电 / 引火）、`effectiveness`（逐属性倍率与说明）、`critical_info`（`sCriticalHitChance` 1/16 起，高暴击招式 1/8，战斗盔甲 / 贝壳盔甲免疫暴击）、`accuracy_check`（必中 / 打雷天气 / 命中闪避等级 / 复眼 / 沙隐 / 活力 / 沙暴）、`calculate_damage`（`CalculateBaseDamage` + `Cmd_typecalc` + `ApplyRandomDmgMultiplier`：本系 1.5×、双打 / 反射壁 / 光墙修正、灼伤 / 毅力 / 大力士 / 纯力 / 厚脂肪 / 硬爪类特性、茂盛类濒血增伤、爆炸减防、天气与 `solar_beam` 修正、暴击 2× 并无视攻降防升、16 档 85–100% 随机伤害、可击倒比例与暴击范围）、`ball_multiplier`（12 种球倍率与条件）、`capture`（`Cmd_handleballthrow`：状态修正、`isqrt` 摇晃阈值、四次摇晃捕获率、必定捕获）、`exp_for_level`（六条成长曲线）、`exp_gain`（基础经验、参战平分、幸运蛋 / 训练家 / 交换连锁加成）、`level_progress`（经验条进度与连续升级）、`exp_summary` |
| `scripts/main.gd` | 顶栏新增「战斗计算」按钮与 `battle` 视图（标题缩为 18px、徽标缩为 `pokeemerald · BPEE`、搜索框缩至 196px 以容纳 6 个视图按钮）；新增 `_build_battle_body`（可滚动的三段面板：伤害 / 命中、捕捉、经验 / 升级）：攻守双方各支持 386 物种搜索、等级、25 种性格、特性、状态、HP%、六项能力等级；招式搜索与 354 个招式下拉，天气 / 反射壁 / 光墙 / 双打开关；球种、回合数、潜水、已捕获选项；参战数、训练家战、幸运蛋、交换选项；三个富文本结果面板实时重算；宝可梦图鉴底部新增 `battle:<物种>` 快捷链接；新增 `select_battle_species` / `select_battle_move` / `set_battle_move_search` / `set_battle_levels` / `set_battle_natures` / `set_battle_abilities` / `set_battle_statuses` / `set_battle_hp_percent` / `set_battle_stages` / `set_battle_options` / `set_capture_options` / `set_exp_options` 与三个结果读取接口 |
| `tests/test_export.gd` | 新增 `_test_battle_calc()`（+约 40 项逻辑断言）与战斗计算器界面断言（+约 27 项），总数 433 → **500** |
| `README.md`、`CHANGELOG.md` | 补充战斗计算器功能、操作说明、截图清单、目录结构、测试覆盖，并更新「尚未包含」中的完整对战流程说明 |
| `screenshots/24_battle_damage.png`、`25_battle_capture_exp.png` | 新增 2 张截图：伤害 / 命中与捕捉判定、滚动到底部的捕获率与经验 / 升级结果 |

### 伤害 / 命中

- 依据 `CalculateBaseDamage`：伤害 = (⌊(⌊2×等级/5+2⌋ × 威力 × 攻 / 防) / 50⌋ + 2) × 本系 1.5 × 属性倍率（逐属性取整）× 随机 85–100%，暴击 ×2 且无视攻方下降 / 守方上升等级；双打多体招式 ×0.5、反射壁（物理）/ 光墙（特殊）双打 ×2/3、灼伤物理 ×0.5（毅力除外）。
- 特性与状态：飘浮 / 蓄水 / 蓄电 / 引火与 0× 属性直接免疫并说明原因；神奇守护仅效果绝佳才可造成伤害；厚脂肪、大力士 / 纯力、毅力、活力、茂盛 / 猛火 / 激流 / 虫之预感、沙隐、复眼、天气（晴雨对火水、非晴雨对日光束）、无关天气 / 神秘守护均按原版处理。
- 界面显示招式属性 / 分类 / 威力 / 命中 / PP / 目标 / 效果说明，攻击与防御方六项实数、普通 16 档伤害范围与平均、可击倒比例、暴击范围与暴击率、命中率及所有修正备注；变化招式标注不造成直接伤害。

### 捕捉

- 依据 `Cmd_handleballthrow`：`odds = ⌊捕获率 × 球倍率 / 10⌋ × (3×最大HP − 2×当前HP) / (3×最大HP)`，睡眠 / 冰冻 ×2、其它异常 ×1.5，`odds > 254` 直接捕获；否则 `b = 1048560 / ⌊√⌊√(16711680 / odds)⌋⌋`，单次摇晃概率 `b / 65536`，捕获概率为四次方。大师球必定捕获。
- 球种倍率：精灵 / 豪华 / 先机 1×、超级 1.5×、高级 2×、狩猎 1.5×，捕网球（水 / 虫 3×）、潜水球（水中 3.5×）、巢穴球（Lv<40 按等级）、重复球（已捕获 3×）、计时球（回合加成，最高 4×）。
- 界面显示目标当前 HP、状态、球种倍率、判定值算式以及摇晃阈值与单次 / 总捕获概率。

### 经验 / 升级

- 六条成长曲线（快、中快、中慢、慢、 erratic、 fluctuating）与 `Cmd_getexp`：`⌊基础经验值 × 击败等级 / 7⌋`，参战宝可梦平分（至少 1），再依次应用幸运蛋、训练家战、交换各 ×1.5（向下取整）。
- 界面显示击败目标、逐步骤算式、实际获得经验、当前等级进度（当前级内经验 / 距下一级还需 / 升级后等级 / 是否满级）以及该成长曲线 Lv50 / Lv100 所需总经验。

### 验证结果

- `tests/test_export.gd`：**500 PASS / 0 FAIL**（原 433）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归；全量冒烟剩余占位指令 0 种）。
- 截图目检 1280×800 下伤害面板（喷火龙火花对妙蛙种子 45–54 / 暴击 91–108、捕捉 6.25%）与滚动到底部的捕捉（高级球 + 睡眠 62.42%）/ 经验面板，排版完整无截断。


## 2026-12-17（十）：培育 / 个体值计算器

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/breeding_calc.gd` | **新增**：纯逻辑计算模块。25 种性格表（`gNatureStatTable`）与修正文案；第三世代能力值公式 `calc_stats` / `stat_floor`；兼容性 `compatibility`（`GetDaycareCompatibilityScore` 全部规则与评分 0/20/50/70）；蛋物种反推 `build_parent_map` / `base_egg_species` 与 `child_species`（基础形态、尼多兰 / 甜甜萤性别分支、Lax / Sea Incense、Light Ball）；性格遗传 `roll_nature`（母方 / 百变怪携带不变之石 50%）；原版 IV 继承 `inherit_ivs`（含 `RemoveIVIndexFromList` 删除下标 bug）；`simulate_egg` / `simulate_eggs` 单枚与批量模拟 |
| `scripts/main.gd` | 顶栏新增「培育计算」按钮与 `calc` 视图；新增 `_build_calc_body`（左侧 386 物种列表 + 搜索，右侧能力值表格、性格 / 等级 / IV / EV 输入与培育区）；新增 `select_calc_species` / `set_calc_inputs` / `set_calc_parents` / `set_calc_parent_ivs` / `simulate_calc_egg` / `simulate_calc_eggs` 等接口；宝可梦图鉴底部新增 `calc:<物种>` 链接；顶栏压缩统计文案与搜索框宽度以适配 5 个视图按钮 |
| `tests/test_export.gd` | 新增 `_test_breeding_calc()`（+25 项逻辑断言）与培育计算器界面断言（+32 项），总数 376 → **433** |
| `README.md`、`CHANGELOG.md` | 补充计算器功能、截图清单、目录结构、测试覆盖并移除待办中的培育计算项 |
| `screenshots/21_calc_stats.png` … `23_calc_egg.png` | 新增 3 张截图：能力值计算、亲代与兼容性信息、模拟孵蛋结果 |

### 能力值计算

- 公式对齐 `CalculateMonStats` / `ModifyStatByNature`：HP = ⌊(2×种族 + 个体 + ⌊努力/4⌋) × 等级 / 100⌋ + 等级 + 10；其余 = (⌊…⌋ + 5) × 性格修正 / 100（向下取整，性格 +10% / -10%）。
- 界面选择物种（386 种实时搜索）后显示基础种族值，等级 1–100、25 种性格下拉，六项个体值 0–31 与努力值 0–255 输入，实时显示六项实数值、性格 ↑ / ↓ 标记、性格说明与六项合计；努力值合计超过 510 时标红并提示「超出上限」；提供「个体全 31」「努力清零」。

### 培育 / 孵蛋模拟

- 亲代 A / B 各自选择物种、性格、携带道具（无 / 不变之石 / Lax Incense / Sea Incense / Light Ball）与六项个体值，并可勾选「亲代来自不同训练家」。
- 兼容性按原版评分：同种同训练家 50、同训练家异种 20、不同训练家同种 70、不同训练家异种 50、百变怪 20 / 50；双百变怪、未发现蛋组、无性别、同性别、无共同蛋组均判为不相容并给出原因。
- 后代物种从母方（或百变怪时的另一方）沿进化链反推基础形态，处理 `NIDORAN_F ↔ NIDORAN_M`、`ILLUMISE ↔ VOLBEAT` 各 50% 分支，`WYNAUT / AZURILL` 需 Lax / Sea Incense（否则为 WOBBUFFET / MARILL），`PICHU` 配合 Light Ball 提示学会 VOLT TACKLE；显示孵化轮数 × 255 步及熔岩铠甲 / 火焰身躯减半提示。
- 模拟孵化：IV 继承复刻绿宝石原版 `InheritIVs` 的列表删除下标 bug（HP 仅第 1 次可被选中、防御不参与第 3 次、特防可重复选中），3 项分别 50% 取自亲代 A / B，其余随机 0–31；性格按母方（或百变怪）携带不变之石 50% 遗传；结果展示后代物种、性别、性格、特性、六项 IV 与合计、Lv5 能力值与孵化步数，并支持 100 枚批量统计（平均个体、最高、单项 31 次数、5V 数量、后代分布）。

### 验证结果

- `tests/test_export.gd`：**433 PASS / 0 FAIL**（原 376）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归；全量冒烟剩余占位指令 0 种）。
- 截图目检计算器初始布局、培育信息与模拟结果，排版清晰无截断；顶栏 5 个视图按钮与统计完整显示。


## 2026-12-17（九）：叫声目录补齐未引用的 unused wav

### 修改文件

| 文件 | 变更 |
|---|---|
| `tools/export_pokeemerald.py` | `_parse_cries()` 在按物种拷贝 386 个 wav 后，遍历 `sound/direct_sound_samples/cries/` 下全部 `.wav`，把未被物种引用的 `unused_265.wav`、`unused_268.wav` 一并拷贝到 `data/cries/`（源目录 388 个 wav 全部到位） |
| `data/cries/unused_265.wav`、`data/cries/unused_268.wav` | 新增 2 个未引用叫声（4708 B / 8860 B），目录共 388 个 wav |
| `tests/test_export.gd` | 新增 2 项断言（`data/cries` 共 388 个 wav、两个 unused 文件字节数与 RIFF/WAVE 头），总数 374 → **376** |
| `README.md`、`CHANGELOG.md` | 同步叫声目录数量与测试数字 |

### 验证结果

- `tests/test_export.gd`：**376 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归）。


## 2026-12-17（八）：宝可梦数据再补全（叫声 / 形态差异 / 招式机制）

### 修改文件

| 文件 | 变更 |
|---|---|
| `tools/export_pokeemerald.py` | 新增 `_parse_cries()`（解析 `src/data/pokemon/cry_ids.h` 与 `sound/cry_tables.inc`，为 386 种写入 `cry{id, file, bytes}` 并把 `sound/direct_sound_samples/cries/*.wav` 拷贝到 `data/cries/`）；新增 `_parse_forms()`（CASTFORM 天气 4 形态、DEOXYS 解析 `sDeoxysBaseStats`、UNOWN 28 形态、SPINDA 斑点参数）；新增 198 项 `MOVE_EFFECT_CN` 与 `MOVE_TARGET_CN` 中文映射、`_move_damage_class()` 第 3 世代类别判定；`export_moves()` 新增 `damage_class / effect_desc / target_name / target_desc / flags` 字段 |
| `data/pokemon.json`、`data/moves.json`、`data/cries/*.wav` | 386 种新增 `cry` 与 `forms`；355 招新增类别 / 目标说明 / 效果说明 / 6 项标志；新增 386 个 GBA 原始叫声 wav（8 位单声道 10512 Hz，共约 3.8 MB） |
| `scripts/main.gd` | 图鉴详情新增「形态差异」块（天气 4 形态 / 固定速度形态种族值 / 28 字母表 / 斑点组合）与叫声行（`▶ 播放叫声` / `■ 停止叫声`，`cry:` / `stopcry:` 元链接）；新增 `_load_cry_stream()`（手工解析 RIFF/WAVE 为 `AudioStreamWAV`，无符号 8 位转有符号）、`play_species_cry()`、`stop_species_cry()`；招式行新增机制行（类别 · 目标 · 追加概率与效果说明 · 标志） |
| `tests/test_export.gd` | 新增 `_test_pokemon_extras()`（+16 项数据断言）与图鉴界面断言（+23 项），总数 335 → **374** |
| `README.md`、`CHANGELOG.md` | 补充叫声 / 形态 / 招式字段说明、数据格式、截图清单、测试项与待办调整 |
| `screenshots/18_pokemon_forms.png` … `20_pokemon_deoxys.png` | 新增 3 张截图：CASTFORM 形态与叫声行、WURMPLE 招式机制行、DEOXYS 固定速度形态 |

### 叫声

- 导出器按 `SpeciesToCryId` 语义计算 1 基叫声编号：1–251 直接用物种编号（BULBASAUR #1 … CELEBI #251），旧版未知图腾（252–276）用 UNOWN #201，277 起（丰缘新增）查 `gSpeciesIdToCryId`（TREECKO #273 … CHIMECHO #387）。
- 每个物种的 `cry` 记录 `{id, file, bytes}`，`file` 指向 `data/cries/<物种小写>.wav`；386 个 wav 全部拷贝自 pokeemerald 的 GBA 原始取样。
- 图鉴「叫声」行点击 `▶ 播放叫声` 时，前端读取 wav 头部的 `fmt `/`data` 块构造 `AudioStreamWAV`（`FORMAT_8_BITS`、`mix_rate = 10512`、单声道、禁用循环；WAV 无符号 8 位采样逐字节加 128 转为 Godot 有符号 8 位），播放中该行变为 `■ 停止叫声`，播放结束或停止后自动恢复。

### 形态差异

- **CASTFORM**：`{kind: "weather", ability: "FORECAST", items: [NORMAL / SUNNY→FIRE / RAINY→WATER / SNOWY→ICE]}`，对应 `CastformDataTypeChange` 与 `graphics/pokemon/castform/*`；图鉴显示形态名、属性与触发天气（无天气 / 晴天 / 雨天 / 冰雹）。
- **DEOXYS**：绿宝石通过 `GetDeoxysStat` 在战斗中使用 `sDeoxysBaseStats`（速度形态 50 / 95 / 90 / 95 / 90 / 180，合计 600），`forms` 以 `{kind: "fixed", items: [{key: "SPEED", types, base_stats, total, sprite}]}` 记录，图鉴显示形态与六项数值并注明来源。
- **UNOWN**：`{kind: "letters", selector: "personality", count: 28, items: [A–Z, !, ?]}`，形态由性格值经 `GET_UNOWN_LETTER` 计算。
- **SPINDA**：`{kind: "spots", spot_count: 4, bits_per_spot: 8, positions_per_spot: 256}`，图鉴显示「4 个斑点 · 每斑点 8 位（256 个位置）· 共 4,294,967,296 种组合」。

### 招式机制

- 新增字段：`damage_class`（威力 0 为 `status`，其余按第 3 世代属性划分 `physical` / `special`；355 条中物理 137 / 特殊 79 / 变化 139）、`effect_desc`（198 种实招效果的中文机制说明）、`target_name` / `target_desc`（8 种 `MOVE_TARGET_*` 的中文短名与说明）、`flags{contact, protect, magic_coat, snatch, mirror_move, kings_rock}`。
- 图鉴升级招式在原有参数行与英文效果描述下方新增机制行，例如 `物理 · 目标 单体 · 普通攻击，无追加效果 · 接触 / 可保护 / 可被模仿 / 王者之证`、`变化 · 目标 对手全体 · 降低目标攻击 1 级 · 可保护 / 吃魔法反射 / 可被模仿`、`物理 · 目标 单体 · 追加 30%：攻击并可能使目标中毒 · 可保护 / 可被模仿`。

### 验证结果

- `tests/test_export.gd`：**374 PASS / 0 FAIL**（原 335）。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（无回归；全量冒烟剩余占位指令 0 种）。
- 截图目检 CASTFORM 形态差异、WURMPLE 招式机制行与 DEOXYS 固定速度形态，排版正常无截断。


## 2026-12-17（七）：文本表浏览器、全局搜索与脚本调试器

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/script_vm.gd` | 新增调试支持：`breakpoints` / `set_breakpoint` / `clear_breakpoints`（标签入口与 `label:pc` 指令级断点，`paused` 状态与 `breakpoint` / `step` / `rewind` 结束原因）；`step_one` / `step_over` 单步与步过；`snapshot` / `restore` 完整状态快照；`record_history` 自动历史与 `rewind(steps_back)` 回退；`run()` 支持从 `paused` 继续且同一标签入口不重复暂停；`reset()` 清空历史但保留断点 |
| `scripts/main.gd` | 新增「文本表」视图：7,955 条文本的 `ItemList` 列表、按标签 / 内容 / 文件搜索、详情面板（来源、原文、预览、GBA 十六进制转储、逐 token 字节明细、重编码校验与分类统计）；新增顶栏全局搜索（0.18 秒防抖 / 回车 / Esc，跨地图 / 训练家 / 宝可梦 / 脚本 / 文本分类结果面板与 `map:` `trainer:` `species:` `script:` `text:` 链接）；新增脚本调试器（脚本视图 `○` / `●` 断点标记与 `bp:` 元链接、运行面板调试工具条：单步 / 步过 / 继续 / 回退 / 跳转标签、断点暂停位置与下一指令显示、状态监视扩展为变量 24 项与标志 12 项）；顶栏整合全局搜索并压缩统计文案以适配 1280 窗口 |
| `tests/test_export.gd` | 新增文本表浏览器与全局搜索界面断言（+30 项），总数 305 → **335** |
| `tests/test_vm.gd` | 新增 `_test_debugger()`（+17 项 VM 断点 / 单步 / 步过 / 快照 / 回退）与调试器界面断言（+24 项），总数 383 → **424** |
| `README.md`、`CHANGELOG.md` | 补充文本表、全局搜索、调试器说明与调试 API、截图清单、测试项与待办说明 |
| `screenshots/12_text_browser.png` … `17_debug_watch.png` | 新增 6 张截图：文本表详情、字节明细滚动、全局搜索、脚本断点标记、调试器暂停面板、状态监视 |

### 文本表浏览器

- 顶部新增「文本表」按钮，视图复用 `texts.json` 与 `charmap.json`：左侧列出 7,955 条文本（`ItemList`，可搜索标签 / 正文 / 来源文件，计数显示「显示 N / 7955」），右侧为完整详情。
- 详情包含：标签、来源 `文件:行号`、字符数、GBA 字节数、盲文标记；源码原文与解码换行后的预览；按 8 字节/行着色的十六进制转储（`FC`/`FD`/`F9`–`FE` 控制字节为蓝色、`FF` 结束符为金色）；逐 token 字节明细（偏移 / 原始字节 / 含义；超过 240 个 token 时截断并提示剩余数量）；字节总数、结束符、重编码一致性校验与 token 分类统计（字符 / 转义 / 占位符 / 控制码 / 符号 / 多字节 / 结束符）。
- 脚本视图中的参数与「引用文本」标签改为可点击的 `text:` 链接，跳转到文本表并选中对应条目；提供 `select_text_by_label()` / `set_texts_search_text()` 供测试与界面调用。

### 全局搜索

- 顶栏右侧搜索框输入即搜（`Timer` 0.18 秒防抖，回车立即执行，Esc 或清空关闭结果面板），结果以浮层按 **地图 / 训练家 / 宝可梦 / 脚本 / 文本** 分类显示命中总数与最多 8 条示例，超出显示「另 N 项」。
- 索引首次搜索时构建：地图匹配名称 / ID；训练家匹配名称 / ID / 职业与队伍物种；宝可梦匹配名称 / 物种键 / 全国图鉴编号；脚本匹配标签与全部指令参数；文本匹配标签与正文。
- 结果均为元链接（`map:` / `trainer:` / `species:` / `script:` / `text:`），点击后切换对应视图并选中，同时关闭结果面板；提供 `set_global_search_text()` 同步接口。

### 脚本调试器

- **断点**：脚本详情每条指令前显示 `○`（未设置）/ `●` 红色（已设置），点击切换；断点同步到 `vm.breakpoints`（`label:pc`），运行到该指令前暂停，日志输出 `● 命中断点：标签:指令`，运行面板显示当前标签、指令序号、调用栈深度与下一条指令；同一标签入口断点恢复后不在入口重复暂停。
- **单步 / 步过 / 继续 / 回退**：运行面板新增调试工具条。单步执行一条指令后暂停（`step`）；步过跨过 `call` / `callstd` 子脚本回到调用点下一条指令；继续从暂停处运行至结束 / 等待选择 / 下一个断点；回退恢复上一步操作前的完整状态（变量、标志、背包、日志与 GBA 预览同步回退），历史为空时禁用按钮。
- **跳转标签**：工具条第二行输入任意事件脚本标签并点击「跳转」（或回车），即可从该标签重新开始运行；不存在的标签输入框标红且不改变当前脚本。
- **状态监视**：运行面板状态区列出本次运行修改的变量（最多 24 项，超出折叠）、置位 / 清除的标志（最多 12 项）、背包、金钱与队伍；等待选择时禁用单步 / 继续按钮。

### 验证结果

- `tests/test_export.gd`：**335 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**424 PASS / 0 FAIL**（全量冒烟剩余占位 0 种）。
- 截图目检文本表、全局搜索面板、断点标记、调试器暂停面板与状态监视布局，无溢出或截断。


## 2026-12-17（六）：宝可梦扩展数据与图鉴补全

### 修改文件

| 文件 | 变更 |
|---|---|
| `tools/export_pokeemerald.py` | 新增 C 文本字面量解析、图鉴条目 / 全国图鉴编号解析、特性说明、招式描述、属性相性表解析与野生分布聚合；`export_pokemon` 写入图鉴字段、`ability_details`、`wild_locations`；`export_moves` 写入 `description`；新增 `export_type_chart` 输出 `type_chart.json`；主流程与 manifest 记录 `type_chart` 与文件清单 |
| `data/pokemon.json` | 386 种新增 `national_dex / category / height_dm / weight_hg / pokedex_text / ability_details / wild_locations` |
| `data/moves.json` | 354 条实招新增 `description` 效果描述（`MOVE_NONE` 为空） |
| `data/type_chart.json` | 新增 17×17 属性相性表（`types` 与 `chart`，倍率 0 / 0.5 / 1 / 2） |
| `scripts/main.gd` | 加载 `type_chart.json`；宝可梦详情新增图鉴介绍、特性说明、攻防属性相性、野生分布（可点击地图链接）与升级招式效果描述；图鉴编号改用全国图鉴编号；`_on_meta_clicked` 支持 `map:` 链接跳转地图浏览 |
| `tests/test_export.gd` | 新增 `_test_pokemon_extra()`（+25 项数据校验）与宝可梦图鉴界面断言（+15 项）；总数升至 305 项 |
| `README.md`、`CHANGELOG.md` | 补充新数据格式、界面说明、截图清单、测试项，更新「宝可梦扩展数据」待办 |
| `screenshots/10_pokemon_browser.png`、`screenshots/11_pokemon_wild_moves.png` | 更新 / 新增宝可梦图鉴截图（展示图鉴介绍、属性相性、野生分布与招式描述） |

### 导出数据

- **图鉴数据**：按 `include/constants/pokedex.h` 的全国图鉴枚举与 `pokedex_entries.h` / `pokedex_text.h` 解析 386 种宝可梦的编号、分类、身高（dm）、体重（hg）与 4 行介绍文本；修复物种 ID 与图鉴编号不一致的情况（如 CHIMECHO 物种 ID 411、图鉴编号 #358）。
- **特性说明**：解析 `src/data/text/abilities.h` 的 78 条描述并按 `gAbilityDescriptionPointers` 挂到物种的 `ability_details`（id / name / description）。
- **招式描述**：解析 `src/data/text/move_descriptions.h` 的 354 条实招描述并写入 `moves.json` 的 `description`。
- **属性相性**：解析 `src/battle_main.c` 的 `gTypeEffectiveness`，生成 17×17 矩阵（17 种实属性，不含 `???`；过滤 `TYPE_FORESIGHT` 行）。
- **野生分布**：由 `wild_encounters.json` 按物种聚合到 `wild_locations`：805 条记录、覆盖 132 种宝可梦，含地图名 / 地图 ID / 方式 / 等级区间 / 几率；方式含草丛、冲浪、碎岩与三档钓竿。

### 界面

- 宝可梦详情头部显示全国图鉴编号；新增「图鉴介绍」区块（分类、身高、体重与介绍段落）。
- 特性一栏直接附带效果说明；新增「属性相性」区块，列出每个属性的攻击效果（2× / ½× / 0×）与综合防御弱点 / 抵抗 / 免疫。
- 新增「野生分布」区块：按地图 + 方式列出等级区间与遭遇几率，地图名可点击跳转到地图浏览并选中对应地图；超过 12 处折叠为「…另 N 处未显示」。
- 升级招式在参数行下方以小字显示效果描述；代码统一替换 `\n`、合并断行连字符（如 `full-\nbody` → `full-body`）。

### 验证结果

- `tests/test_export.gd`：**305 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**383 PASS / 0 FAIL**（全量冒烟剩余占位 0 种）。
- 重新截图目检图鉴介绍、属性相性、野生分布与招式描述布局。

## 2026-12-17（五）：运行面板新增 GBA 字节预览界面

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/script_vm.gd` | 新增 `tokenize_gba_text(bytes)`，把 GBA 字节切分为 `{offset, hex, text, kind}` token（字符 / 转义 / 占位符 / 控制码 / 符号 / 多字节符号 / EOS / 未知字节）；`decode_gba_text` 改为拼接 token 文本，行为不变 |
| `scripts/main.gd` | 运行面板底部停靠「GBA 字节预览」面板：对话切换（`◀` / `▶`）、当前对话文本、8 字节/行十六进制转储（控制字节高亮）、逐 token 字节明细滚动区、字节数与重编码一致性校验；日志中的 GBA 摘要缩短为单行可点击链接并接入 `gba:` 元链接，新消息产生时自动切到最新一条 |
| `tests/test_vm.gd` | 新增 `tokenize_gba_text` 切分断言与 GBA 预览面板界面断言（+22 项）；全量测试升至 383 项 |
| `README.md`、`CHANGELOG.md` | 补充运行面板字节预览说明、API、测试项与截图描述 |
| `screenshots/08_script_runner_done.png` | 重截：展示停靠的 GBA 字节预览面板、十六进制转储与字节明细 |

### 界面与交互

- 面板固定停靠在运行面板底部（不随日志滚动消失），仅在运行视图且有可用对话字节时显示；返回脚本详情后隐藏。
- 每条 `say` 日志的 GBA 摘要显示为 `GBA C2 D9 E0 …（N 字节）` 可点击链接，点击后预览面板跳转到对应对话。
- 十六进制转储按 8 字节一行排版，含 4 位十六进制偏移；`FC`/`FD`/`F9`/`FA`/`FB`/`FE` 等控制与占位字节以蓝色显示，`FF` 结束符以金色显示。
- 字节明细逐 token 列出偏移、原始字节与含义（如 `字符 'I'`、`换行 \n`、`占位符 {PLAYER}`、`控制码 {PAUSE 15}`、`符号 {POKEBLOCK}`、`结束符 EOS（FF）`），支持独立滚动并带悬停提示。
- 底部元信息显示总字节数、是否含 `FF` 结束符，以及解码后重新编码是否与原始字节一致。

### 验证结果

- `tests/test_export.gd`：**265 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**383 PASS / 0 FAIL**（全量冒烟剩余占位 0 种）。
- 重新截图目检面板布局无溢出或重叠。

## 2026-12-17（四）：GBA 字符集映射与文本字节导出

### 修改文件

| 文件 | 变更 |
|---|---|
| `tools/export_pokeemerald.py` | 新增 `charmap.txt` 解析（字符 / 转义 / 常量 / 反向表 / 控制码长度 / 占位符与符号）、`encode_gba_text` / `decode_gba_text` 与 `export_charmap`；`export_scripts` 为每条文本写入 `gba` 十六进制字节并统计编码结果；主流程导出 `charmap.json` 并写入 manifest |
| `data/charmap.json` | 新导出字符映射表：309 字符、3 转义、741 常量、25 种 `FC` 控制码、13 个文本占位符及解码反向表 |
| `data/scripts/texts.json` | 每条文本新增 `gba` 字段（大写十六进制 GBA 字节，含 `FF` 终止符）；7955 条全部编码成功（总字节 749,686） |
| `scripts/script_vm.gd` | 新增 `charmap_data` / `encode_gba_text` / `decode_gba_text` / `gba_hex` 与 `last_gba_error`；对话日志 `say` 条目附带 `gba` 字段；新增 `_emit_say_raw` 统一运行时台词编码 |
| `scripts/main.gd` | 运行面板每条对话下方显示 GBA 字节预览（前 24 字节） |
| `tests/test_export.gd` | 新增 `_test_charmap()` 及字符表 / `gba` 字段校验（+30 项） |
| `tests/test_vm.gd` | 新增 `_test_gba_text()`（样例编码、往返、错误处理、全部 7955 条与导出 `gba` 逐条一致、日志 `gba`）与界面 GBA 预览断言 |
| `README.md`、`CHANGELOG.md` | 补充 GBA 字符集数据格式、VM API、运行面板说明，更新测试数字与待办（移除字符集映射，保留中文翻译待办） |
| `screenshots/08_script_runner_done.png` | 重截：运行面板对话含 GBA 字节预览 |

### 导出与编解码规则

- 解析自 pokeemerald `charmap.txt`：带引号条目归入 `chars`（字符 → 字节，`$` → `FF`）或 `escapes`（`\n`/`\p`/`\l` → `FE`/`FB`/`FA`），标识符条目归入 `constants`（`PKMN`、`POKEBLOCK`、`PLAYER`/`STR_VAR_1..3` 等占位符、`PAUSE`/`COLOR`/`CLEAR_TO` 等控制码与颜色 / 字体参数）。
- 同一字节对应多个字符时按 **ASCII > 拉丁字符 / 通用标点 > 日文假名** 消解（`B4` → `'`、`1B` → `é`），并排除控制字节；`placeholders` / `named_symbols` / `multi_symbols` 用于把 `FD xx`、箭头、`F9xx` 符号与 `POKEBLOCK` 还原为 `{NAME}`。
- 控制码参数长度按 `string_util.c` 的 `sTextControlCodeLengths`：`COLOR`/`HIGHLIGHT`/`SHADOW`/`PAUSE`/`CLEAR_TO` 等 1 字节，`COLOR_HIGHLIGHT_SHADOW` 3 字节，`PLAY_BGM`/`PLAY_SE` 2 字节；解码输出 `{COLOR RED}`、`{PAUSE 15}`、`{CLEAR_TO 10}` 等可再编码的源码标签。
- 导出器对 7955 条文本做编码并与解码往返校验（0 失败、0 不一致）；VM 侧采用同一映射，测试逐条比对 `texts.json` 的 `gba` 字段。

### 验证结果

- `tests/test_export.gd`：**265 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**361 PASS / 0 FAIL**（全量冒烟剩余占位 0 种）。

## 2026-12-17（三）：导出宝可梦详细数据并新增宝可梦图鉴

### 修改文件

| 文件 | 变更 |
|---|---|
| `tools/export_pokeemerald.py` | 新增物种信息、进化表、升级 / TM·HM / 蛋招式、招式参数、特性名解析，输出 `pokemon.json` 与 `moves.json`；主流程改为 8 步并写入 manifest 统计 |
| `data/pokemon.json`、`data/moves.json` | 新导出 386 种宝可梦详细数据与 355 条招式参数（重新导出全部数据） |
| `scripts/main.gd` | 顶部新增「宝可梦图鉴」视图；新增宝可梦列表、搜索、详情面板（属性标签、能力值条、概览、进化、招式表）；训练家队伍与地图遭遇中的物种名可点击跳转 |
| `tests/test_export.gd` | 新增 31 项宝可梦数据校验与 15 项宝可梦图鉴界面断言 |
| `README.md`、`CHANGELOG.md` | 补充数据格式、界面说明、截图清单与测试项 |
| `screenshots/10_pokemon_browser.png` | 宝可梦图鉴界面截图 |

### 导出数据

- `pokemon.json`：`count = 386`，每项包含编号、名称、属性、六项种族值与总和、捕获率、基础经验、努力值、特性、性别比例、孵化周期、亲密度、成长速度、蛋组、体色、常见 / 稀有携带道具、进化链、升级招式、TM/HM 招式与蛋招式。
- `moves.json`：`count = 355`，每项包含名称、属性、威力、命中、PP、效果标识、追加效果几率、目标与优先度。
- 数据全部校验：386 种均有属性 / 特性 / 能力值 / 升级招式，学习表与进化目标引用均有效。

### 界面

- 顶部视图按钮扩展为「地图浏览 / 训练家图鉴 / 宝可梦图鉴」。
- 宝可梦列表按编号排序，可按中英文属性、名称、编号与特性搜索，显示「显示 N / 386」。
- 详情面板：彩色属性标签、六项能力值数值与条形图、合计；特性、性别比例、捕获率 / 基础经验、成长速度、蛋组、孵化周期与步数、亲密度、体色、携带道具；带中文条件的进化链（可点击跳转）；升级招式逐条显示等级、属性、威力、命中、PP 与优先度，另列 TM/HM 与蛋招式。
- `species:` BBCode 链接接入 `_on_meta_clicked`，训练家详情与地图遭遇表的物种名均可跳转到宝可梦图鉴。

### 验证结果

- `tests/test_export.gd`：**235 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**325 PASS / 0 FAIL**。

## 2026-12-17（二）：新增训练家图鉴界面

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/main.gd` | 加载完整 `trainers.json`；顶部新增「地图浏览 / 训练家图鉴」视图切换；新增训练家列表、搜索、详情面板与公开方法 `set_view` / `select_trainer_by_id` / `set_trainer_search_text` |
| `tests/test_export.gd` | 新增 15 项训练家图鉴界面断言（列表数量、视图切换、详情内容、搜索、返回地图） |
| `README.md` | 补充训练家图鉴说明、截图清单与测试项，移除「训练家浏览界面」待办 |
| `screenshots/09_trainer_browser.png` | 训练家图鉴界面截图 |

### 界面

- 顶部提供「地图浏览」「训练家图鉴」两个视图按钮，切换时保留地图与训练家各自的选中状态。
- 训练家列表展示 854 名带队伍训练家（跳过 `NONE` 占位），行文本为「名字 · 职业」；可按训练家名、ID、职业、队伍物种实时搜索并显示「显示 N / 854」。
- 详情面板显示名字、ID、职业（英文名与符号 ID）、单打 / 双打、持有道具，以及队伍配置：物种、等级、IV 字段、携带道具、自定义招式（无自定义招式时标注「按等级默认学习」）。
- 道具名经 `names.json` 的 `items` 表还原为英文显示名。

### 验证结果

- `tests/test_export.gd`：**189 PASS / 0 FAIL**。
- `tests/test_vm.gd`：**325 PASS / 0 FAIL**。

## 2026-12-17：补齐事件脚本 208 种占位指令钩子

### 背景与口径

全量脚本冒烟此前记录的 `stub_calls` 实际累计触发 **2135 次调用，覆盖 208 种不同 opcode**（`waiting_input` 的脚本数为 939，并非占位指令数）。本次为这 208 种指令全部实现内置钩子，使全量冒烟不再产生占位记录，同时在运行面板中保留可读的结果。

### 修改文件

| 文件 | 变更 |
|---|---|
| `scripts/script_vm.gd` | 新增指令钩子分发、外部钩子 API、状态字段、208 种指令的内置语义，以及 `checkitemtype` / `bufferdecorationname` 修正 |
| `tests/test_vm.gd` | 新增 `_test_command_hooks()`，更新占位断言与全量冒烟断言，补充真实脚本用例 |
| `README.md` | 更新状态字段、钩子说明、限制、测试项与冒烟数字 |

### `scripts/script_vm.gd`

- **钩子分发与外部 API**
  - `_exec` 的未知指令分支先调用 `_exec_command_hook(op, c)`，命中则写入 `handled_ops`，未命中才记入 `stub_calls`。
  - 新增 `set_command_handler(op, handler)` / `clear_command_handler(op)`，外部处理器（`handler(vm, cmd)`）优先于内置实现，可覆盖或扩展任意指令。
  - 新增 `command_hooks`、`facility_data`、`aux_state`、`decorations`、`runtime_text`、`pending_warp` 状态字段，`reset()` 会一并清空。
- **通用指令钩子**
  - 传送：`setwarp` 记录 `pending_warp` 与日志；`warpdoor`、`warpwhitefade`、`warphole`、`warpmossdeepgym` 追加 `warp_requests`。
  - 文本 / 名称：`messageinstant`、`braillemessage`、`closebraillemessage`、`buffercontestname`、`buffertrainername`、`buffertrainerclassname`；`msgbox` 支持显示 `gStringVar4` 等运行时文本缓冲区。
  - 背包 / 队伍：`checkpartymove`（按队伍招式查找并写 `VAR_RESULT` / `VAR_0x8004`）、`buffertrainer*`、`checkdecorspace`、`adddecoration`（去重计数）、`givedecoration`（经 `Std_ObtainDecoration` 发奖）。
  - 其他：`checkpartymove`、`getpokenewsactive`、旋转机关四指令、华丽大赛三指令、`choosecontestmon`、`trywondercardscript`、`selectapproachingtrainer`、`lockfortrainer`。
  - `callstd`：支持标准脚本常量（`STD_SCRIPTS`）、标准脚本序号（`STD_SCRIPT_LIST`）与标签名，跳转执行真实 `Std_*` 脚本。
- **对战设施**
  - 通用 `*_set` / `*_get` / `*_save` / `*_init` 以 `family_FRn_DATA_*` 键存入 `facility_data`，模拟 `CHALLENGE_STATUS`、`BATTLE_NUM`、`LVL_MODE`、`PAUSED`、连胜、积分、奖章、保存与初始化。
  - `frontier_*`：状态、结果、积分上限 9999、奖章上限 2、连胜递增、对手 / 训练家名称缓冲、参赛资格检查。
  - `tower_*`、`dome_*`、`arena_*`、`factory_*`、`palace_*`、`pike_*`、`pyramid_*` 各自的数据、回合 / 对手 / 提示文本、房间状态、连胜与奖励钩子。
  - 三座战斗帐篷（`slateporttent_*`、`verdanturftent_*`、`fallarbortent_*`、`battletent_*`）：奖品抽取、领取入包、对手文本与队伍生成占位。
  - `trainerhill_*`：奖励领取（`ITEM_RARE_CANDY`）、计时、胜负与存档标志模拟。
  - `apprentice_*`：问答计数、等级模式、文本缓冲与 `YES_NO` / 等级 / 赠予 / 物种 / 招式多选菜单。
- **修正**
  - `checkitemtype` 不再固定返回 `1`，按道具名返回 `POCKET_ITEMS` / `POCKET_TM_HM` / `POCKET_BERRIES` 的常量 ID，使 `STD_FIND_ITEM` 等真实脚本能走通分支。
  - `bufferdecorationname` 使用变量值解析装饰名。
  - 新增 `VAR_ALIASES`（`ITEMID`、`AMOUNT`、`NUM_OPPONENTS`）与 `MULTI_PARTY_SIZE`、`FRONTIER_PARTY_SIZE` 等常量。

### `tests/test_vm.gd`

- 新增 `_test_command_hooks()`，覆盖通用钩子、三座帐篷、训练家山丘、学徒，以及真实脚本：华丽大赛树果玩偶领取、金字塔寻宝 `STD_FIND_ITEM`、对战塔学徒多级菜单、训练家山丘奖励文本；并验证外部 `set_command_handler` 的优先级与恢复。
- 原「未实现指令记入 `stub_calls`」用例改用未知指令 `totally_unknown_op`。
- 全量冒烟增加 `stub_ops.is_empty()` 断言；断言数字更新为 6,639 结束 / 947 等待输入 / 68 步数上限，剩余占位 0 种。

### 验证结果

- `tests/test_vm.gd`：**325 PASS / 0 FAIL**（冒烟 64,277 步，占位 0 种）。
- `tests/test_export.gd`：**174 PASS / 0 FAIL**。
- 压缩包排除 `.godot` 与 `__pycache__`，在干净目录导入后两项测试均通过。
