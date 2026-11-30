# <img src="docs/assets/kote.png" width="38" alt=""> Kote

一款像纸本一样翻页的 macOS 本地记事本。点击底部箭头前后翻页，按 `+` 新增一页。标题和正文用簪花小楷显示，编辑后自动保存。右上角的文件夹按钮可打开笔记目录。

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
