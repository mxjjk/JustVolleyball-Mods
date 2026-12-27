# Just Volleyball Mods

《Just Volleyball》Windows Steam 版的三个非官方 Mod。打人机比赛装 VolleyTactics，自己练球装 VolleyPractice。两个都能单独用。

| Mod | 在哪里用 | Windows 下载 |
| --- | --- | --- |
| [VolleyTactics · 6v6 战术增强](VolleyTactics/) | 本地 6v6。固定二传、快攻、梯次和后排进攻 | [v1.6.1 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyTactics-v1.6.1-Windows.zip) |
| [VolleyPractice · 单人专项训练](VolleyPractice/) | 单人自由练习。按位置练扣球、接发球，重练上一球 | [v1.3.1 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyPractice-v1.3.1-Windows.zip) |
| [VolleyMods · Mod 设置](VolleyMods/) | 主菜单。查看版本，选择下次启动加载哪些 Mod | [v1.0.0 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyMods-v1.0.0-Windows.zip) |

支持 Steam Build `27415229` 和 `27531346`，汉化可选。

[大师模式](#大师模式的固定二传) · [单人练习](#前排三个位置各练一球) · [安装和更新](#安装和更新) · [游戏里的入口](#进游戏后)

**仅供离线使用。** 联机前请卸载已安装的这些 Mod，再重启游戏。关掉战术或取消勾选后，菜单脚本仍可能加载。

## 大师模式的固定二传

看右下角那个红头发、头顶有 **S** 的球员。这一轮他在后排。队友把球防起来，他从一号位插到网前，跳传给已经起跳的副攻，打了个近体快。

![后排二传从右侧插上，跳传近体快，副攻在网前扣球](VolleyTactics/docs/media/master-quick-in.gif)

开本地 6v6，在「二传设置」里启用固定二传。场上照常轮转，负责组织进攻的还是同一个人。二传自己接了第一球，队友就会补上来传。

### 同一分里的三次进攻

这几球来自同一分，双方电脑都开了「大师」。每段都从进攻方身后看。

前排二传看到网前有空当，跳起来直接吊了个**二次球**。

![前排二传在第二次触球时把球轻吊过网](VolleyTactics/docs/media/master-second.gif)

对面把这球救了起来。网前的副攻先跳，二传却把球留在了进攻线后面，后排主攻从中路跟上打**后三**。

![副攻先跳掩护，后排主攻在进攻线后起跳，扣后三](VolleyTactics/docs/media/master-pipe.gif)

后三也被防了起来。还是刚才吊球的二传，这次往身后送了个**背快**。副攻在他出手前就离地了。

![二传向身后传球，副攻在二传右侧打背快](VolleyTactics/docs/media/master-back-fast.gif)

### 梯次和后二

**梯次**这球看左边。副攻在网前先跳，主攻晚一步跟进，在副攻身后扣球。为了拍清楚跑位，这一球在测试场固定了开局站位和一传，传给谁、何时起跳由电脑决定。

![梯次进攻，副攻先跳，四号位主攻跟进扣半高球](VolleyTactics/docs/media/master-tandem.gif)

**后二**也有副攻掩护。看右下角的接应，他从后排往前冲，在线后起跳。

![二传跳传，接应从右后方助跑，在线后起跳打后二](VolleyTactics/docs/media/master-jump-d.gif)

[跳传短平快](VolleyTactics/docs/media/master-short-quick.gif) · [四号位平拉开](VolleyTactics/docs/media/master-left-fast.gif) · [自己上场怎么要球](VolleyTactics/README.md#四号位要球) · [二传怎么选球](VolleyTactics/docs/TACTICS.md)

## 前排三个位置各练一球

进入单人自由练习，按 **F6** 选位置和球路，站好后按 **F5**。想重来就退回原来的位置按 **F4**，二传会再传一遍刚才那球。

**四号位 · 主攻平拉开**　从左边线外斜着跑进来。黄环标的是击球点，起跳后还会往前冲，记得提前一点跳。

![四号位主攻从左边线外助跑，扣平拉开](VolleyPractice/docs/flat.gif)

**三号位 · 副攻近体快**　站在二传左边，给他留一个身位。留意起跳的那一刻，球还没离开二传的手。

![三号位副攻提前起跳，迎着网前二传的近体快扣球](VolleyPractice/docs/near-quick.gif)

**二号位 · 接应背半高**　二传仍然面向四号位，球从他头顶往身后走。接应从右边线外切进来。

![二号位接应从右侧助跑，扣二传送到身后的背半高](VolleyPractice/docs/back-half.gif)

想练一传，可以让对面的电脑发[大力跳发和短跳飘](VolleyPractice/README.md#接发球)。选「实战随机」，发球站位、出手节奏和落点都会变。

## 安装和更新

1. 退出游戏和汉化切换器。在 Steam 库里右键 Just Volleyball，选「管理 → 浏览本地文件」。
2. 把上表里选好的 ZIP 完整解压到这里。解压出来的 `*-Setup-v*` 文件夹应该和 `volleyball.exe` 放在一起。
3. 打开这个文件夹，双击 `1-安装或更新.cmd`。装好后从 Steam 启动游戏。更新时用新版 ZIP 重复这三步。

卸载前退出游戏，打开对应版本的安装文件夹，双击 `2-卸载.cmd`。用过「Mod 设置」的话，更新或卸载前先把对应项勾上，保存后再退出游戏。

[全部版本](https://github.com/mxjjk/JustVolleyball-Mods/releases) · [本次下载的 SHA-256 校验值](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/SHA256SUMS.txt)

## 进游戏后

- **6v6**　在「本地 → 标准 → 本地比赛」点「二传设置」，选择「启用 · 固定二传」。想打快攻可以看[副攻要球和起跳时机](VolleyTactics/README.md#三号位近体快)。
- **单人练习**　进入离线单人自由练习，按 **F6** 选球路，站好后按 **F5**。想再来一遍就按 **F4**。[四号位助跑](VolleyPractice/README.md#扣球) · [接发球](VolleyPractice/README.md#接发球)
- **Mod 设置**　在主菜单右上角点「Mod 设置」。[勾选并保存](VolleyMods/)，下次启动时生效。

![主菜单里查看战术版和练习版的加载状态，勾选下次启动的 Mod](VolleyMods/docs/settings.png)

## 源码

每个目录里都有各自的源码、说明和测试。要自己打包，在仓库根目录用 PowerShell 7 运行以下命令，生成的 ZIP 在对应目录的 `dist/` 下。

```powershell
./build.ps1 -Product VolleyTactics
./build.ps1 -Product VolleyPractice
./build.ps1 -Product VolleyMods
```

本仓库不含游戏本体和汉化文件。代码采用 [MIT 许可证](LICENSE)。
