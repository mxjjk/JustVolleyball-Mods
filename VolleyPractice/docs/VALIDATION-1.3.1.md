# VolleyPractice v1.3.1 场上二传验证

在 Build 27531346 的离线单人自由练习副本里测量。以每秒 60 个物理帧为准。测试代码只在本机隔离目录运行，ZIP 不含探针、游戏素材或个人存档。

## 球从哪里来

手动练习从按键到出手仍为 90 帧。第 12 帧起，一传从后场向网前飞行 78 帧。电脑二传使用原版 Player、PlayerInput 和 Ball，蓄跳时面向四号位，出手前 6 帧松开跳跃并按下传球键。沿用原有出手高度 2.50 时，试验中站立松键没能在指定帧触球，小跳能稳定完成上手传球。

一传使用二传专属的球，玩家不能提前把它打掉。二传必须在预定位置取得原版 SET 判定，练习球才从同一位置进入玩家回合。出手速度按所选球路和离网距离预先计算，之后由原版物理推进。出手后的方向、飞行时间和黄环都能复练。这是固定到位一传和指定战术的练习，尚未模拟自由追球、战术选择或联机延迟。背飞需要玩家自己移动。

二传和发球员共用练习版的原版角色创建逻辑。角色保留地面碰撞，与玩家之间不发生身体碰撞，也不加入原版回合名单。停止练习、切换项目、离开离线单人场时清理角色和专属球。黄环可单独关闭。

## 原版动作与准确性

- tests/attack.gd 通过 142 项。16 个位置与球路组合均检查到一传下降、二传真实触球、交接位置、黄环坐标、原版起跳扣球和满蓄力判定。电脑二传出手时高度约 0.843，背快与近体快出手时都面向四号位。采样时实测扣球前的球心与预定点最大距离约 0.000008 个场地单位。
- 模拟输入使用可复现的起点、速度和挥臂时间，包含四号位边线外斜冲。16 球原版 last_perfect 均为真。快球的起跳可能早于二传出手，黄环对应预定触球处的地面投影。普通跑、冲刺和空中移动需要不同的起跳距离。
- 另将测试球员放在二传的位置，使用 3 秒间隔和实战变化，分别连练两球背快、两球近体快和两球四号位高球。六次均完成二传，玩家位置偏差小于 0.05 个场地单位。这是压力测试，正式脚本没有移动玩家的逻辑。
- tests/practice.gd 在简中 D3D12 隔离副本中单独运行和搭配本机战术版 v1.6.1 分别通过 99 项。核对鼠标、暂停、F4、F5、F8、换位、网前角色、一传、交接、接发球和离开场地。检查实际画面时使用游戏原版视角。
- tests/serve.gd 复测通过 262 项，包括 120 个落点样本、两次重练及八次由模拟输入完成的原版垫球。大力跳发和跳飘均在原版发球员触球后发出。
- tests/package.ps1 -WithTactics 通过 25 项，包括独立安装、双向卸载和诊断。另从 v1.3.0 ZIP 升至 v1.3.1，恢复 6 个备份文件后再升级成功。
- tests/panel-compat.ps1 用真实 ZIP 安装到测试副本，读取 VolleyMods v1.0.0 快照和现装战术版副本。三次冷启动检查配置和启停，另用原版主菜单打开加载面板，确认练习显示 v1.3.1，关闭面板后进入球场。合计通过 136 项。加载面板由独立项目提供，没有随练习版安装。

## 复测命令

PowerShell 7 在练习版目录执行，JV_GAME_DIR 指向游戏目录，JV_PANEL_DIR 指向单独的 VolleyMods 项目。

```powershell
./tools/test.ps1 -Probe ./tests/attack.gd -Frames 6500
./tools/test.ps1 -Probe ./tests/serve.gd -Frames 12000
./tools/test.ps1 -WithChinese -Render -Sweep -Frames 14500
./tools/test.ps1 -WithChinese -InstalledTactics -Render -Sweep -Frames 14500
./tests/package.ps1 -WithTactics
./tests/panel-compat.ps1 -Game $env:JV_GAME_DIR -Tactics "$env:JV_GAME_DIR/FixedSetter" -Panel $env:JV_PANEL_DIR -Archive ./dist/VolleyPractice-v1.3.1-Windows.zip -Render -WithChinese
```
