# <img src="docs/assets/kote.png" width="38" alt=""> Kote

一款像纸本一样翻页的 macOS 本地记事本。窗口只显示纸本。标题和正文用簪花小楷显示，编辑后自动保存。

## 键盘操作

打开时处于普通模式，按 `?` 或 `⌘/` 查看快捷键。冒号命令按回车执行。

| 键 | 操作 |
| --- | --- |
| `i` / `a` / `I` / `A` / `o` / `O` | 进入插入模式，`Esc` 或 `Ctrl-[` 返回普通模式 |
| `h j k l` / `w b` / `0 $` / `gg G` | 移动光标、按词移动、定位行首行尾或正文首尾 |
| `x` / `dd` / `yy` / `p` / `u` / `Ctrl-r` | 删字、删行、复制行、粘贴、撤销、重做 |
| `[` / `]` / `:3` | 上一页、下一页、跳到第 3 页 |
| `:new` / `:title` / `:delete` | 新建一页、编辑标题、删除当前页 |
| `:w` / `:q` / `:wq` / `:folder` | 保存、关闭窗口、保存并关闭、打开本机笔记目录 |
| `⌘M` / `⌘W` / `⌘Q` | 最小化、关闭窗口、退出应用 |

标题编辑用回车结束。插入模式支持 macOS 中文输入法，候选词打开时，`Esc` 先由输入法处理。删除当前页需要再按一次回车确认，`Esc` 可取消。

## 本地使用

应用需要 macOS 15 或更新版本。构建已在 Xcode 27.2 上验证，无第三方运行依赖。

```sh
sh scripts/install-font.sh
sh scripts/build-app.sh
open .build/Kote.app
```

笔记保存在本机的 `~/Library/Application Support/HuaJian/pages.json`，沿用首版目录以便直接读取已有笔记。

## 字体

安装脚本从作者官网下载字体到本机。作者提供个人非商业使用下载，商业使用需另行授权。Git 仓库仅提供安装脚本。[汉仪新蒂簪花小楷](https://www.sentyfont.com/floral.htm)

维护人：范显
