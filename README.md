# rime-typo

**给鼠须管（Squirrel）补上「打错一个顺序」的纠错能力。**

`wozia` → 我在　`rugou` → 如果　`yixai` → 一下

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-lightgrey.svg)](#)

在 54 万词条的词库上实测：打错一次后能找回 **95.9%**，正常输入时被误插候选只有 **0.30%**。

## 这个项目是怎么来的

macOS 自带的拼音输入法用起来很不顺手。分析后发现，它缺少纠错功能——

打错字的时候，手指抢跑会让相邻两个字符颠倒：

    想打 我在  →  打出 wozia  →  候选里是「我子啊」
    想打 如果  →  打出 rugou  →  候选里是「乳沟」
    想打 一下  →  打出 yixai  →  候选里是「胰腺癌」

这不是候选排序错，是**编码本身错了**：`wozia` 被切成 `wo|zi|a`，候选池里根本没有正确的词。调词频救不回来，自带输入法也没有任何机制处理这种情况。

于是产生自己写一个输入法的念头。

实际动手后发现，门槛比想象中低得多——**引擎和词库都是成熟的开源项目**：librime / Squirrel 提供引擎和 macOS 前端，雾凇拼音提供 54 万词条的词库。

需要自己写的，只剩「补上那个缺失的功能」这一小块。开发量从「造一个输入法」降到「一个 Lua 过滤器 + 一个配置面板」。

动手前先把自带输入法测了一遍作为基准线——新方案不能比它差。38 条案例，覆盖整句、专名、术语、新词、成语、人名、地名、中英混排，用真实按键事件打进去，再用辅助功能接口把候选读回来，结果 **175/190，92.1%**。

这个数字说明自带输入法本身并不弱，所以目标从来不是「全面超过它」，而是「补上它没有的那一项」。

解法用的是编辑距离里最标准的一个操作：**交换相邻两字符**，得到变体去词表里查。这是一个与语言无关的数学操作，不是针对某个人打字习惯的规则清单——不需要反复枚举错误类型。

在 54 万词条的词库上实测：打错一次后能找回 **95.9%**，而正常输入时被误插候选只有 **0.30%**。

之后又补了两件事：一个原生配置面板（因为官方没有图形界面，反复改 YAML 再重部署太慢），和一个一键安装脚本。

现在这个仓库就是这三部分：**纠错模块、配置面板、安装脚本**，跑在鼠须管（Squirrel）和雾凇拼音之上。

上游的功劳是主要的。这里补上的是「打错一个顺序」这一类错误——对自带输入法来说是完全空白的一块。

## 换一台电脑怎么装

把整个 `rime-typo` 文件夹拷过去，执行：

```bash
bash install-rime.sh
```

**能直接用，但有前提**：

| 条件 | 说明 |
|---|---|
| macOS 13+ | Squirrel 的最低要求 |
| 有网络 | 要下载引擎（24MB）和词库（15MB） |
| Intel 或 Apple Silicon | 配置 App 已编译成通用二进制（x86_64 + arm64） |

**不需要**：Homebrew、Xcode、Python、管理员密码——全部用系统自带命令。

### 会下载什么

- Squirrel 引擎：`github.com/rime/squirrel/releases/latest`（版本号运行时动态获取）
- 雾凇词库：`github.com/iDvel/rime-ice/releases/latest/download/full.zip`；失败时回退南大镜像（可能滞后）

### 如果 App 架构不匹配

脚本会检测并尝试用本机 `swiftc` 重编译（需要 Command Line Tools）。
没有编译环境时会提示，可以手动执行：

```bash
cd panel && ./build.sh
```

### 装完之后

手动加输入法：**系统设置 → 键盘 → 输入法 → 编辑 → + → 简体中文 → 鼠须管**。

首次安装输入法可能需要注销重登才会出现在列表里。

### 已装的部分会跳过

重复执行不会覆盖已有配置。想强制重装加 `--force`，词库会先备份到 `~/Library/Rime.bak.<时间戳>`。

## 更新引擎和词库

配置面板的「检查更新」会比对本地与上游版本（Squirrel 的 release tag、rime-ice 的构建指纹）。
有更新时会多出一个「立即更新」按钮，点确认后自动完成：

1. 下载（引擎约 25MB / 词库约 16MB）
2. 引擎包校验签名（`codesign --verify --deep --strict`），不过就中止
3. 备份整个 `~/Library/Rime` 到 `~/Library/Rime.bak.<时间戳>`（APFS clone，几乎不占空间）
4. 覆盖词库文件（`*.custom.yaml`、`lua/imex_filter.lua`、`lua/imex_data.txt`、`custom_phrase.txt` 会保留）
5. 从新词库重建纠错索引（与 `correction/gen_index.py` 逐字节等价）
6. 记录新的版本标记，重启 Squirrel

菜单栏的「检查更新…」也是同一个入口。更新过程约 1–3 分钟，期间输入法会短暂不可用。

### 坑

- **别用南大镜像当第一来源**。2026-12-17 实测它还是 6 月的包，而 GitHub 已经是 12 月的；
  先取镜像会把旧词库当更新装进去。现在两边都改成 GitHub 优先、镜像仅作回退。
- 词库的 release 固定叫 `nightly`、没有语义版本号，所以用 full.zip 的 ETag 当构建指纹。

## 项目结构

```
rime-typo/
├── README.md              本文件
├── 技术记录.md              实测数据、根因分析、踩坑总结
├── install-rime.sh        一键安装
├── correction/            ▸ 纠错模块（项目主体）
│   ├── imex_filter.lua      相邻交换纠错，rime-lua 过滤器
│   ├── imex_data.txt        查表索引（1MB，可重新生成）
│   └── gen_index.py         从词库生成索引
└── panel/                 ▸ 配置面板
    ├── build.sh             编译打包（通用二进制）
    ├── main.swift           菜单栏与窗口管理
    ├── RimeColor.swift      颜色解析（BGR/ABGR）
    ├── RimeConfig.swift     配置读写、YAML 校验
    ├── CandidatePreviewView.swift  候选窗预览
    ├── NumberStepper.swift         数字输入 + - 按钮
    ├── UpdateChecker.swift         更新检查（比对本地与上游版本）
    ├── UpdateInstaller.swift       更新执行（下载/校验/备份/替换/重建索引）
    ├── ConfigWindowController.swift 配置窗口
    ├── TryCatch.m/h         ObjC 异常桥
    ├── Resources/           图标
    └── test_*.swift         离线自检
```

## 开发

### 纠错模块

`correction/imex_filter.lua` 是一个 rime-lua 过滤器，挂在方案里生效。
改完必须**重启 Squirrel 进程**，只重新部署不足：

```bash
pkill -f Squirrel && open -a ~/"Library/Input Methods/Squirrel.app"
```

词库更新后重建索引：

```bash
python3 correction/gen_index.py      # 从 cn_dicts/base.dict.yaml 生成
```

### 配置面板

```bash
cd panel
./build.sh                           # 编译 arm64 + x86_64
cp -R dist/"Rime 配置面板.app" ~/Applications/
```

离线自检（不需要图形界面）：

```bash
cd panel
./selftest.sh
```

覆盖四项：

| 项目 | 内容 |
|---|---|
| 颜色解析 | 从 `squirrel.yaml` 读全部配色，用**另一套独立实现**逐条对照，188 项 |
| 配置读写 | YAML 引号规则、结构校验、读取真实配置 |
| 界面构建 | 窗口尺寸、控件数量、候选格式标量化 |
| 更新器 | 索引重建（并列权重取先出现、阈值边界）、下载 URL 模板、custom_phrase 保护 |

另外有两条定点校验，防止以后改坏：`0xcb5d00` 必须解成蓝色 `#005dcb`（BGR 顺序）、
`0x00000000` 必须识别为透明而不是纯黑。

未安装鼠须管时颜色自检会 `SKIP`（不算失败）。

## 踩过的坑

完整清单见 [技术记录.md](技术记录.md)。最容易重复踩的几个：

1. **Rime 颜色是 BGR 顺序**，不是 RGB。`0xcb5d00` 是蓝色不是橙色。
2. **`0x00000000` 是全透明**，判断位数要看字符串长度，不能看数值。
3. **YAML 里 `[label]` 不加引号会失效**，整份 patch 被静默丢弃。
4. **`color_scheme` 和 `color_scheme_dark` 必须同时写**，深色模式只用后者。
5. **`.accessory` 应用窗口不可见**，要 `setActivationPolicy(.regular)` + `orderFrontRegardless()`。
6. **Swift 抓不住 NSException**，必须走 ObjC `@try/@catch`。
7. **Process 必须 waitUntilExit 再读 pipe**。
