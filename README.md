# Just Volleyball Mods

《Just Volleyball》Windows Steam 版的三个非官方 Mod。打本地人机比赛用 VolleyTactics，自己练扣球、接发球用 VolleyPractice。两个都装了，想在主菜单里切换，可以再装 VolleyMods。

| Mod | 在哪里用 | Windows 下载 |
| --- | --- | --- |
| [VolleyTactics · 6v6 战术增强](VolleyTactics/) | 本地比赛。选自己的位置，和固定二传配合 | [v1.6.1 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyTactics-v1.6.1-Windows.zip) |
| [VolleyPractice · 单人专项训练](VolleyPractice/) | 单人自由练习。网前有二传，对面有发球员，可以重练上一球 | [v1.3.1 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyPractice-v1.3.1-Windows.zip) |
| [VolleyMods · Mod 设置](VolleyMods/) | 主菜单。查看版本，选择下次启动加载哪些 Mod | [v1.0.0 ZIP](https://github.com/mxjjk/JustVolleyball-Mods/releases/download/mods-2026-12-27/VolleyMods-v1.0.0-Windows.zip) |

三个包可以分别安装和卸载。支持 Steam Build `27415229` 和 `27531346`，汉化可选。**仅供离线使用。联机前请卸载已安装的这些 Mod，再重启游戏。** 关掉战术或取消勾选后，菜单脚本仍可能加载。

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

## 源码

每个目录里都有各自的源码、说明和测试。要自己打包，在仓库根目录用 PowerShell 7 运行以下命令，生成的 ZIP 在对应目录的 `dist/` 下。

```powershell
./build.ps1 -Product VolleyTactics
./build.ps1 -Product VolleyPractice
./build.ps1 -Product VolleyMods
```

本仓库不含游戏本体和汉化文件。代码采用 [MIT 许可证](LICENSE)。
