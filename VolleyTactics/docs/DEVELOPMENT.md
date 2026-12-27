# VolleyTactics · 开发与测试

[返回项目首页](../README.md)　·　[玩家手册](PLAY.md)　·　[v1.4.1 版本记录](RELEASE-v1.4.1.md)　·　[实测对比](COMPARISON.md)

## 版本与兼容性

首个公开版本是 [VolleyTactics v1.4.1](https://github.com/mxjjk/JustVolleyball-Mods/releases/tag/v1.4.1)。复现发布版请使用公开仓库的 `v1.4.1` 标签。标签之后的 `77b9513` 统一了三个 CMD 文件在 Git 中的换行，Windows 检出时仍为 CRLF。

| 用途 | 名称 |
| --- | --- |
| 玩家下载和解压 | `VolleyTactics-v1.6.1-Windows.zip`、`VolleyTactics-Setup-v1.6.1` |
| 游戏运行目录与自动加载项 | `FixedSetter/`、`JVFixedSetter`，沿用旧版以支持覆盖升级 |
| 运行日志与导出包 | `fixedsetter.log`、`fixedsetter.previous.log`、`VolleyTactics-Diagnostics-*.zip` |

[VolleyTactics v1.6.1](TACTICS.md) 支持 Steam Build 27415229 和 27531346。普通启动加载入口和设置菜单，默认不创建职业属性节点。进入「本地 → 标准 → 二传设置」后可预览数值，选择「启用 · 固定二传」并确认才启用战术。保留已有的本地测试参数 `--jv-fixed-setter`。

在 [bootstrap.gd](../src/bootstrap.gd) 中，`offline`、`_eligible` 和 `_attach` 依次检查网络状态、场景及阵容。仅接管离线本地满员 6v6，每队至少一名电脑。检测到网络对局时清除本次启用状态，恢复电脑控制，断开职业属性并隐藏标记。关闭战术开关不会卸载菜单脚本，联机前仍需卸载并重启。

用 `tools/test.ps1 -DefaultLaunch` 验证默认不接管，用 `-MenuLaunch` 验证设置、确认和撤销。菜单测试在本地隔离副本模拟网络标志、房主和客户端角色，不连接服务器，也不能据此判断线上准入或合规性。

## 开发安装与打包

从源码安装或卸载可双击 [Install.cmd](../Install.cmd) 或 [Restore.cmd](../Restore.cmd)，按提示粘贴游戏目录。脚本也接受环境变量 `JV_GAME_DIR`。直接运行 PowerShell 脚本时可传入 `-Game "游戏目录"`，卸载时给 `tools/install.ps1` 加 `-Restore`。

安装前的备份保存在安装器目录的 `local/backups`。安装器只管理自己的运行文件和 `override.cfg` 中的 `JVFixedSetter` 项。游戏更新导致游戏包哈希不匹配时，模组会停用，仍可卸载。需要回退时，请另行安装目标版本。

用 PowerShell 7 从 `VolleyTactics/` 目录运行。首次运行测试时，粘贴 Steam 的「浏览本地文件」打开的目录。第二条命令会自行重新打包，发版时直接运行第二条即可。没有简体汉化就去掉 `-WithChinese`。

```powershell
pwsh -NoProfile -File .\tools\package.ps1
pwsh -NoProfile -File .\tests\package.ps1 -WithChinese
```

版本取自 `src/bootstrap.gd` 的 `VERSION`。构建使用当前工作区，只收录指定源码、安装及诊断脚本、三个按钮、MIT 许可证和玩家说明。新增运行脚本时同步更新打包、安装、测试及旧版迁移逻辑。只分发验证通过的 `dist/VolleyTactics-v<版本>-Windows.zip`。历史源码 ZIP 和整个仓库目录均不作为玩家包。

打包测试解压 ZIP 并调用实际 CMD。在 `local/package-*` 的隔离副本检查安装、重装、卸载、配置保护、菜单和 6v6，另一次启动故意触发测试错误，检查诊断包。测试结束移除复制的游戏与汉化文件，保留本地报告。`injected.log` 中的测试错误是预期结果。

v1.4.1 发布前，无汉化环境通过 32 项检查，简体汉化环境通过 33 项。另用旧名和新名的两个 v1.4.1 玩家包先后安装，确认只有一条加载记录，卸载后配置与原件逐字节一致。兼容性测试覆盖一个模拟的其他自动加载项，未覆盖所有第三方 Mod。

复核下载文件时，用 `Get-FileHash -Algorithm SHA256` 与发布页的 `SHA256SUMS.txt` 对照。自行构建时 ZIP 内文件的时间戳可能不同，复测时请逐项比对文件内容。v1.4.1 有 12 个文件，v1.6.0 新增 `tactics.gd`，共 13 个文件，均含许可证。

## 开发与验证

- [bootstrap.gd](../src/bootstrap.gd) 处理离线检查、安装与还原 AI、快捷键和标记。[selector.gd](../src/selector.gd) 提供中文入口。
- [team.gd](../src/team.gd) 管理两队各自的职责和轮转，协调同一次一传后的接球人选。[brain.gd](../src/brain.gd) 对接原版 TeamBot。
- [tactics.gd](../src/tactics.gd) 每队独立记录一次一传的路线、攻手和掩护。电脑实际出手时由触球回调按球路重新校验，失去球权、轮转或停用时清空计划。
- [attributes.gd](../src/attributes.gd) 定义属性、处理单个球员和触球。用 `pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -Attributes` 做对照。
- 在项目根目录用 PowerShell 7 执行下列命令。测试使用 `lab` 隔离副本和用户目录，需要原版游戏已安装并关闭。无汉化时去掉 `-WithChinese`。

```powershell
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -MenuLaunch
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -DefaultLaunch
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -PlayerRole S -Rotation 3
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -PlayerRole MB1 -Rotation 0
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -PlayerRole OH1 -Rotation 0 -CallForSet
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -BackLane 3 -CallForSet
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -BackLane 2 -Mirror
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -QuickSet
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase wing
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase freewing
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase bailout
pwsh -NoProfile -File .\tools\test.ps1 -Frames 660
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase front
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase back
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase save
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase switch -Rotation 5
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase late
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase opnear
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase opassist -Rotation 1
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase opfar
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase left -Rotation 4
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase switch -FixedFps 60 -Frames 1400 -TestSeed 150
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase block
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase repeat
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase rebound
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase dig
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase tip35
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -ReplayCase tip36
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -DecisionBench
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -Scrimmage -TestSeed 150
pwsh -NoProfile -File .\tools\test.ps1 -WithChinese -Scrimmage -SingleSet -TestSeed 189
```

[选位测试](../tests/roles.gd) 用 `-PlayerRole OH1`、`MB1`、`OP` 或 `S` 指定键盘玩家的职责，`-Rotation` 指定投放一传时本方的轮次。检查六次轮转、对角、标记、手动控制权、选人和让球。用 `-MenuLaunch` 检查从首页进入标准本地比赛、标题栏位置、选位、取消、确认、人数变化和返回后重新打开。

加 `-CallForSet` 检查 X 的输入、提示、边线外助跑、连续要球、时效、关闭战术和真实传球轨迹。单独用 `-ReturnMenu` 从 6v6 返回主菜单一次，再直接切换场景一次，检查 AI、标记、菜单按钮和再次开局。单独用 `-QuickSet` 给电脑二传一记可组织的高球，检查副攻能否在第 88 个物理帧之前完成第三拍扣球。`-DecisionBench` 还检查两边各六种轮转下的职业参数、发球选点、空网中路和边路选择。

在常规自动分配测试里，可加 `-Rotation 0` 到 `-Rotation 5` 指定全电脑一方的起始轮次，默认序号 3。这一组在首发过网后送一记深球给主攻，检查后排 S 能否提前插上。全场模拟保留随机发球。加 `-Installed` 会校验并加载游戏目录中的六个模组脚本，仍由独立的测试进程运行。`front`、`back` 和 `save` 检查让位、插上和救球。`switch` 检查主攻从 2 号位到 4 号位完成扣球、己方保护及对手三名后排的实际位置。`late` 检查低短球改走中路。`opnear` 与 `opfar` 检查 S 一传后接应能否正确接手或让球。`opassist` 让接应带着二次进攻的倾向接一记高球，检查他是否仍把球传给队友完成第三拍。这项检查对出手动作要求严格。原版 AI 有时会改用垫球，日志里会单独记录触球人和动作类型。`left` 切到另一边的电脑队，检查左偏一传后的右侧进攻与对面真人守 5 号位时的补位。可用 `-TestSeed` 设定测试随机种子，`-FixedFps` 设定无窗口逻辑测试的运行帧率。调高后需相应增加 `-Frames`。

[防守专项测试](../tests/defense.gd) 只在隔离副本中运行。`block` 检查真人向中路移动时，副攻能否在扣球附近举手拦网。`repeat` 另给副攻保留上一次已起跳的状态。`rebound` 检查球向对面反弹时两翼能否保持间距。`dig` 检查直接打到左后场时 5 号位能否接起。

`-DecisionBench` 另做 84 次网前间距检查，并在双方共十二种轮次和视角下调用实际战术代码，每种检查一千次。它统计战术判断和断言的时间，不模拟整场比赛。`-Scrimmage` 运行完整的离线对局，默认 7 分制、三局两胜，双方都是电脑。加 `-SingleSet` 可跑一局 10 分制的比赛。测试场景会临时释放本机的键盘席位，确认十二人都有 AI 在思考，并记录轮换、触球、拦网、反弹时两翼的间距及换边后的比分。安装到游戏中的模组不会接管真人。两项测试都会另报含启动和退出在内的总耗时，详细结果在 `lab/report.txt`，下次运行会覆盖。

### v1.6.1 副攻快球

#### 玩家副攻

先跑 `& .\tools\test.ps1 -MiddleCase near`。测试从隔离副本进入离线 6v6，让一个键盘玩家和 11 个电脑打球。只给定开局站位和一传，之后从界面读黄字、绿线和箭头。X 经视口送出，跳跃和击球走原版输入，统计真实触球。游戏逻辑不会替玩家按键。

```powershell
foreach ($case in 'near','shoot','back','approach','drift','extend','through','low','edge','wait','idle','poor','high') {
    & .\tools\test.ps1 -MiddleCase $case
}
& .\tools\test.ps1 -MiddleCase shoot -Elite -WithoutStats
& .\tools\test.ps1 -MiddleCase back -ReactionTicks 12 -SwingTicks 27
& .\tools\test.ps1 -ReplayCase saveblock
```

- `near / shoot / back` 对应近体快、短平快、背快。60 Hz 下默认在绿线出现 10 帧后松开跳跃键，27 帧后松开扣球键。两个参数只用于这三项，测的是同一组按键能否命中。更早或更晚的输入可能导致测试失败。
- `approach` 从三米线后跑入网前。`drift` 和 `extend` 在起跳前收住横移，分别检查背快的落点和近体快转短平快。横向跑动会影响实际扣球力度，因此单独验收有效扣球。`through` 一直往外跑，二传不能强行追传。
- `low` 和 `edge` 检查电脑放弃跳传时的提示。后者在修复前提前了 23 帧，按提示容易挥空。`wait` 按住跳跃等球再跳，`idle` 不起跳，`poor` 一传离网，`high` 手选高球。不能把这四种情况统计为抢快成功。
- 观察持续到本方扣球过网和二传落地，拦回、对方触球或死球时结束。核对二传没有追扑自己的传球或本队第三拍。`saveblock` 从被拦后的来球开始，要求后排二传真正飞扑、垫起第一球。

个人快球只有在按 X、偏好快球、前排副攻且一传到位时才会触发。绿色下划线以二传的实际动作预测出手时机。出手时再读副攻离地时间、位置和速度，争取让球在起跳后约 0.45 秒到手，飞行时间限于 0.30–0.42 秒，短平快至少 0.32 秒。没有离地就保留普通弧线。球离手后不再调整。

用 `preview cue_ticks` 看绿线到出手隔了几帧。`player_quick` 的 `lead` 和 `flight` 是实际离地到出手的帧数和计划飞行帧数。前者为 0 时，跳跃和二传出手落在同一物理帧，还要检查触球时人已离地。仅凭这两条日志不能判断扣球是否命中。

#### 电脑副攻

默认用大师跳传，`-Elite` 改测精英站传。固定一传后，直接用球员的 `jumped` 和 `touched` 信号比对起跳、二传触球和副攻扣球。三种快球都要求副攻在二传出手时已经离地且仍在上升，第三拍由本人重扣。另测起点过深的 `late`，要求先等二传出手，能扣到原来的较高弧线。

```powershell
foreach ($case in 'near','shoot','back','late') {
    foreach ($mirror in $false,$true) {
        foreach ($noStats in $false,$true) {
            & .\tools\test.ps1 -TacticCase $case -Mirror:$mirror -WithoutStats:$noStats
            if ($case -ne 'late') {
                & .\tools\test.ps1 -TacticCase $case -Elite -Mirror:$mirror -WithoutStats:$noStats
            }
        }
    }
}
```

在下方的对局报告里，`QUICK` 记录副攻在二传出手时的状态，`SHOT` 记录实际扣球。用 `$result = & .\tools\summarize-tactics.ps1 -Reports <报告目录>` 读取。查看 `$result.Middle` 的 `LeadTicks`（出手前已经起跳多少帧）、`PlannedTicks`（提前起跳配合的目标飞行时间，普通弧线为 0）、`SpikeTicks`（从出手到目标扣球的实测帧数）、`FullSwing`（本人非轻拍、球朝对方飞）。60 帧为一秒。旧报告没有 `QUICK`，只汇总原有的对局和线路。

### v1.6.0 二传战术

[二传战术](TACTICS.md)列出难度、要球优先级、实验条件和测量结果。测试场景只在隔离副本运行，不读玩家录像。

```powershell
# 两翼、三种快攻、梯次、后三、后二、二次球、不到位一传。每种都测正反两侧。
foreach ($case in 'left','right','near','shoot','back','tandem','pipe','d','tip','broken') {
    & .\tools\test.ps1 -TacticCase $case
    & .\tools\test.ps1 -TacticCase $case -Mirror
}
foreach ($tempo in 'high','half','flat','auto') {
    & .\tools\test.ps1 -ReplayCase call -PlayerTempo $tempo
}
& .\tools\test.ps1 -ReplayCase wing -PlayerTempo flat
& .\tools\test.ps1 -ReplayCase wing -PlayerTempo flat -PlayerSwing
& .\tools\test.ps1 -ReplayCase call -PlayerTempo half -PlayerSwing
& .\tools\test.ps1 -PlayerRole MB1 -Rotation 0 -CallForSet -PlayerTempo flat -WithoutStats
& .\tools\test.ps1 -MenuLaunch -WithPractice -WithChinese
& .\tools\test.ps1 -ReturnMenu -WithPractice -WithChinese -Frames 1800
```

- `tests/tactics.gd` 指定一传和初始站位，二传按下传球键后双方自由移动。断言真实触球类型、攻手、掩护起跳顺序和进攻线。快攻还检查攻手在扣球时距预定触球点的距离和传扣间隔，避免副攻追过头。二次球会用独立战术对象检查低档、后排、时机、真人要球、冷却和球权变化。
- `-PlayerTempo` 用于要球脚本。`flat` 对前排主攻和接应表示平拉开，对副攻表示快球。`-WithoutStats` 关闭职业属性。`-ReplayCase wing` 复现主攻深撤，核对实际弧线和副攻让位。
- `-PlayerSwing` 仅用于 `call` 和 `wing`。以 60 Hz 发送移动、跳跃和击球动作。初始一传后不再直接修改球员或球的位置，要求真人席位本人在第三拍扣球。脚本根据球到达参考高度的预计时间安排起跳，不能据此推断真人反应时间。
- `tests/simulation.gd` 把 S 的实际分球记为 `ROUTE`，下次触球或死球记为 `ENDPLAY`。`SECOND` 和 `CROSSED` 分别记录第二拍进攻和球过网。内部时间为 60 Hz。每局先到目标分且净胜两分，追平后最多多打五分，10 分制允许 15 比 14，7 分制允许 12 比 11。

### 对比双方难度

在 PowerShell 7 里运行。0 到 3 依次为跟随游戏、进阶、精英、大师，`-Base` 指游戏自身的难度。不同档组合会交换双方再跑一次，同档组合只跑一次。默认跑两组种子、六种组合，共 24 局。每个并行进程临时复制约 280 MiB 的游戏文件，退出后只留本地报告和测试脚本。

```powershell
& .\tools\compare.ps1 -Seeds 137,189 -Base 2 -Jobs 4
$run = (Get-ChildItem .\local\compare-* -Directory | Sort-Object Name | Select-Object -Last 1).FullName
& .\tools\summarize.ps1 -Run $run | Format-Table
& .\tools\summarize.ps1 -Run $run -ByOpponent | Format-Table
& .\tools\compare.ps1 -Pairs '03' -Seeds 150 -Base 1 -Match
```

每个测试目录的 `results.jsonl` 保留比分和事件计数。汇总中的胜负按局统计。判断频率按活球期间每名电脑每秒有判断的物理帧数计算。防守触球比例按对方第三拍扣球后下一次可归属的触球是否为本方计算，无法区分有效防守与失控触球。测试不会录制真人回放。

以下命令复测四档同级对局。把显示的报告目录传给汇总脚本。它会拒绝缺失报告、未打完的比赛和没有后续结果的传球，便于发现统计遗漏。

```powershell
& .\tools\compare.ps1 -Pairs '00','11','22','33' -Seeds 137,189,563,821 -AttackLine -Jobs 4
$run = (Get-ChildItem .\local\compare-* -Directory | Sort-Object Name | Select-Object -Last 1).FullName
$summary = & .\tools\summarize-tactics.ps1 -Reports $run
$summary.Matches | Format-Table
$summary.Routes | Format-Table
```

混合难度按对阵组合合并双方数据。`Third` 包含补救，`Spikes` 为实际扣球，`SpikesByTarget` 仅计预定队员的扣球。`SpikeTicks` 是预定攻手成功扣球的传扣总帧数。`NearbyJump` 仅说明掩护后对面副攻在邻近区域离地，不能据此认定骗过拦网。`-Match` 可检查局间换边，`-NoBackAttacks` 可核对关闭后排进攻后两条后排路线都消失。

参见 [难度对照和快攻验证](DIFFICULTY.md) 与 [历史验证笔记](research.md)。使用 `git log --oneline --decorate` 查看里程碑。测试副本、私人回放、游戏资源和备份均不提交。


## 战术和练习分包

从 v1.4.3 起，战术和练习分别打包。战术版从 `VolleyTactics/src/` 加载六个脚本，练习版从 `VolleyPractice/src/` 加载四个脚本。两个包共用仓库根目录的 `build.ps1`，各自保留安装和诊断脚本。运行目录、卸载清单和日志相互独立。

在仓库根目录用 PowerShell 7 设置好 `JV_GAME_DIR`，依次运行以下命令。成品分别进入各个 Mod 目录里的 `dist/`。

```powershell
./VolleyTactics/tools/package.ps1
./VolleyPractice/tools/package.ps1
./VolleyPractice/tests/package.ps1 -WithTactics
./VolleyPractice/tools/test.ps1 -WithChinese -WithTactics -Render
./VolleyTactics/tools/test.ps1 -WithPractice -WithChinese -MenuLaunch
./VolleyTactics/tools/test.ps1 -WithPractice -WithChinese -ReturnMenu
```

前往[练习说明](../../VolleyPractice/README.md)查看扣球和接发球用法。单人练习从 v1.0.1 起统一使用游戏原版能力。职业属性仅供战术版使用。不要沿用 v1.4.2 的 `-SpikePractice` 参数。
