# 上游依赖与许可

本项目不包含输入法引擎和词库，只提供纠错模块、配置面板和安装脚本。

| 项目 | 作用 | 许可 |
|---|---|---|
| [Squirrel](https://github.com/rime/squirrel) | macOS 输入法前端 | GPL-3.0 |
| [librime](https://github.com/rime/librime) | 输入法引擎核心 | BSD-3-Clause |
| [rime-ice 雾凇拼音](https://github.com/iDvel/rime-ice) | 54 万词条的拼音词库 | 见上游仓库 |

## 关于本项目的许可

本项目代码以 MIT 发布。

需要注意：`RimePanelBar/lua/imex_data.txt` 是**从雾凇拼音词库派生的数据**
（取每个编码下权重最高的词，阈值 ≥ 20000），共 39546 行。
它由 `lua/gen_index.py` 生成，可以随时从词库重新构建。

如果你要把本项目用于分发，建议二选一：

- 保留本文件，说明数据来源
- 删除 `imex_data.txt`，让用户运行 `gen_index.py` 自行生成
  （`.gitignore` 里已备好开关，取消注释即可）

## 运行时行为

安装脚本会从上游下载：

- `github.com/rime/squirrel/releases/latest` — 引擎安装包
- `github.com/iDvel/rime-ice` 或南大镜像 — 词库

配置面板的「检查更新」会对上述地址发 HEAD 请求，不上传任何数据。
