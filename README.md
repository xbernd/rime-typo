# 鼠须管中文输入法 · 完整方案

macOS 上的中文输入法，包含：雾凇拼音词库、相邻交换纠错、原生配置面板。

## 这个项目是怎么来的

一句话：**要一个能纠错的输入法，macOS 自带的没有，于是自己做了一个。**

起点是一个很具体的缺失——**macOS 自带的拼音输入法没有纠错功能**。

打错字的时候，手指抢跑会让相邻两个字符颠倒：

    想打 我在  →  打出 wozia  →  候选里是「我子啊」
    想打 如果  →  打出 rugou  →  候选里是「乳沟」
    想打 一下  →  打出 yixai  →  候选里是「胰腺癌」

这不是候选排序错，是**编码本身错了**：`wozia` 被切成 `wo|zi|a`，候选池里根本没有正确的词。调词频救不回来，自带输入法也没有任何机制处理这种情况。

于是有了第二个念头：**DeepSeek 已经能写代码了，不如自己写一个输入法。**

真正动手之后才发现，门槛比想象中低得多——**引擎和词库都是成熟的开源项目**：librime / Squirrel 提供引擎和 macOS 前端，雾凇拼音提供 54 万词条的词库。

需要自己写的，只剩「补上那个缺失的功能」这一小块。开发量从「造一个输入法」降到「一个 Lua 过滤器 + 一个配置面板」。

动手前先把自带输入法测了一遍作为基准线——新方案不能比它差。38 条案例，覆盖整句、专名、术语、新词、成语、人名、地名、中英混排，用真实按键事件打进去，再用辅助功能接口把候选读回来，结果 **175/190，92.1%**。

这个数字说明自带输入法本身并不弱，所以目标从来不是「全面超过它」，而是「补上它没有的那一项」。它只有三处失分：

- 同音歧义整句（`shishishishishi` 想要「事实是事实」）
- 口语表达（`zhebushigaonide` 想要「这不是搞你的」）
- 数字混排（`3yue15ri` 输出「3月5日」，15 被吞成 5）

这三处都属于「罕见组合」，不是本项目要解决的问题。本项目只做一件事：**那一类打错顺序的输入**。

解法用的是编辑距离里最标准的一个操作：**交换相邻两字符**，得到变体去词表里查。这是一个与语言无关的数学操作，不是针对某个人打字习惯的规则清单——不需要反复枚举错误类型。

在 54 万词条的词库上实测：打错一次后能找回 **95.9%**，而正常输入时被误插候选只有 **0.30%**。

之后又补了两件事：一个原生配置面板（因为官方没有图形界面，而反复改 YAML 再重部署太慢），和一键安装脚本（因为在第二台机器上重装一遍时，发现原脚本有四处会在陌生环境失败——App 是纯 arm64、引擎版本写死、架构不匹配没有退路、纠错索引无法重建）。

现在这个仓库就是这三部分：**纠错模块、配置面板、安装脚本**，跑在鼠须管（Squirrel）和雾凇拼音之上。

上游的功劳是主要的：librime 提供引擎，雾凇拼音提供 54 万词条的词库。这里补上的是「打错一个顺序」这一类错误——它在本项目实测里占纠错需求的绝大部分，而对自带输入法来说是完全空白的一块。

## 换一台电脑怎么装

把整个 `imc-bench` 文件夹拷过去，执行：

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
- 雾凇词库：优先南大镜像，失败自动回退 GitHub

### 如果 App 架构不匹配

脚本会检测并尝试用本机 `swiftc` 重编译（需要 Command Line Tools）。
没有编译环境时会提示，可以手动执行：

```bash
cd RimePanelBar && ./build.sh
```

### 装完之后

手动加输入法：**系统设置 → 键盘 → 输入法 → 编辑 → + → 简体中文 → 鼠须管**。

首次安装输入法可能需要注销重登才会出现在列表里。

### 已装的部分会跳过

重复执行不会覆盖已有配置。想强制重装加 `--force`，词库会先备份到 `~/Library/Rime.bak.<时间戳>`。

## 项目结构

```
imc-bench/
├── README.md              本文件
├── 技术记录.md              实测数据、根因分析、踩坑总结
├── install-rime.sh        一键安装
└── RimePanelBar/          配置 App 源码
    ├── build.sh           编译打包（通用二进制）
    ├── main.swift         菜单栏与窗口管理
    ├── RimeColor.swift    颜色解析（BGR/ABGR）
    ├── RimeConfig.swift   配置读写、YAML 校验
    ├── CandidatePreviewView.swift  候选窗预览
    ├── NumberStepper.swift         数字输入 + - 按钮
    ├── UpdateChecker.swift         更新检查
    ├── ConfigWindowController.swift 配置窗口
    ├── TryCatch.m/h       ObjC 异常桥
    ├── Resources/         图标源文件
    ├── lua/
    │   ├── imex_filter.lua    纠错模块
    │   ├── imex_data.txt      查表索引（1MB）
    │   └── gen_index.py       索引生成脚本
    ├── test_*.swift       离线自检源码
    └── dist/              构建产物
```

## 开发

```bash
cd RimePanelBar
./build.sh                                  # 编译 arm64 + x86_64，合成通用包
cp -R dist/"Rime 配置面板.app" ~/Applications/
```

词库更新后要重建纠错索引：

```bash
python3 RimePanelBar/lua/gen_index.py       # 从 cn_dicts/base.dict.yaml 重新生成
```

离线自检（不需要图形界面）：

```bash
cd RimePanelBar
swiftc -target arm64-apple-macos13.0 RimeColor.swift RimeConfig.swift \
  CandidatePreviewView.swift NumberStepper.swift ConfigWindowController.swift \
  test_color.swift test_config.swift test_ui.swift test_main.swift -o /tmp/test_all
/tmp/test_all
```

## 踩过的坑

完整清单见 [技术记录.md](技术记录.md)。最容易重复踩的几个：

1. **Rime 颜色是 BGR 顺序**，不是 RGB。`0xcb5d00` 是蓝色不是橙色。
2. **`0x00000000` 是全透明**，判断位数要看字符串长度，不能看数值。
3. **YAML 里 `[label]` 不加引号会失效**，整份 patch 被静默丢弃。
4. **`color_scheme` 和 `color_scheme_dark` 必须同时写**，深色模式只用后者。
5. **`.accessory` 应用窗口不可见**，要 `setActivationPolicy(.regular)` + `orderFrontRegardless()`。
6. **Swift 抓不住 NSException**，必须走 ObjC `@try/@catch`。
7. **Process 必须 waitUntilExit 再读 pipe**。
