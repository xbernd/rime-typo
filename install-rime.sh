#!/bin/bash
set -euo pipefail

# 鼠须管中文输入法一键安装
# 用法：bash install-rime.sh [--force]
#
# 做四件事：
#   1. 装鼠须管引擎（Squirrel）
#   2. 灌雾凇拼音词库
#   3. 部署相邻交换纠错模块
#   4. 装配置面板 App

RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; BLUE='\033[34m'; NC='\033[0m'
info()  { printf "${BLUE}==>${NC} %s\n" "$1"; }
ok()    { printf "${GREEN}  ✓${NC} %s\n" "$1"; }
warn()  { printf "${YELLOW}  !${NC} %s\n" "$1"; }
die()   { printf "${RED}  ✗${NC} %s\n" "$1"; exit 1; }

FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RIME_DIR="$HOME/Library/Rime"
IME_DIR="$HOME/Library/Input Methods"
APP_DIR="$HOME/Applications"
# 动态获取最新版本（跟随 releases/latest 的 302 跳转）
SQUIRREL_VER=$(curl -sI --max-time 15 https://github.com/rime/squirrel/releases/latest 2>/dev/null     | grep -i "^location:" | sed 's|.*/tag/||' | sed 's/[^0-9.]//g')
[ -z "$SQUIRREL_VER" ] && SQUIRREL_VER="1.1.2"   # 网络失败时回退

echo
echo "  鼠须管中文输入法一键安装"
echo "  ────────────────────────────"
echo

# ── 前置检查 ──
info "检查环境"
command -v curl >/dev/null || die "需要 curl"
[ -d "$HOME" ] || die "HOME 异常"
mkdir -p "$IME_DIR" "$APP_DIR" "$RIME_DIR"
ok "环境就绪"

# ── 1. 鼠须管引擎 ──
info "安装鼠须管引擎"
SQUIRREL_APP="$IME_DIR/Squirrel.app"
if [ -d "$SQUIRREL_APP" ] && [ "$FORCE" -eq 0 ]; then
    CUR=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$SQUIRREL_APP/Contents/Info.plist" 2>/dev/null || echo "?")
    ok "已安装（版本 $CUR），跳过。加 --force 可重装"
else
    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT
    info "  下载 Squirrel $SQUIRREL_VER …"
    curl -fsSL -o "$TMP/Squirrel.pkg" \
        "https://github.com/rime/squirrel/releases/download/$SQUIRREL_VER/Squirrel-$SQUIRREL_VER.pkg" \
        || die "下载失败，检查网络"
    pkgutil --expand-full "$TMP/Squirrel.pkg" "$TMP/out" >/dev/null 2>&1 || die "解包失败"
    rm -rf "$SQUIRREL_APP"
    cp -R "$TMP/out/Payload/Squirrel.app" "$IME_DIR/"
    codesign -v "$SQUIRREL_APP" 2>/dev/null && ok "引擎已安装，签名有效" || warn "引擎已安装（签名校验未通过）"
fi

# ── 2. 词库 ──
info "安装雾凇拼音词库"
if [ -f "$RIME_DIR/rime_ice.schema.yaml" ] && [ "$FORCE" -eq 0 ]; then
    VER=$(grep -m1 '^  version:' "$RIME_DIR/rime_ice.schema.yaml" 2>/dev/null | sed 's/.*version: *//;s/"//g' || echo "?")
    ok "已存在（$VER），跳过。加 --force 可覆盖"
    warn "覆盖前会备份到 ~/Library/Rime.bak.<时间戳>"
else
    TMP2=$(mktemp -d)
    # 先 GitHub 后镜像。实测镜像有滞后（2026-12-17 时南大还是 6 月的包），
    # 先取镜像会把旧词库当新版本装上。
    info "  下载 rime-ice full.zip（约 15MB）…"
    if ! curl -fsSL --max-time 300 -o "$TMP2/full.zip" \
        "https://github.com/iDvel/rime-ice/releases/latest/download/full.zip"; then
        info "  GitHub 失败，改用国内镜像（可能稍旧）…"
        curl -fsSL --max-time 300 -o "$TMP2/full.zip" \
            "https://mirror.nju.edu.cn/github-release/iDvel/rime-ice/LatestRelease/full.zip" || die "词库下载失败"
    fi
    if [ -d "$RIME_DIR" ] && [ "$(ls -A "$RIME_DIR" 2>/dev/null)" ]; then
        BAK="$HOME/Library/Rime.bak.$(date +%Y%m%d%H%M%S)"
        info "  备份现有配置到 $BAK"
        mv "$RIME_DIR" "$BAK"
        mkdir -p "$RIME_DIR"
    fi
    unzip -q "$TMP2/full.zip" -d "$RIME_DIR" || die "解压失败"
    ok "词库已安装"
    rm -rf "$TMP2"
fi

# ── 3. 纠错模块 ──
info "部署相邻交换纠错模块"
mkdir -p "$RIME_DIR/lua"
if [ -f "$SRC_DIR/correction/imex_filter.lua" ]; then
    cp "$SRC_DIR/correction/imex_filter.lua" "$RIME_DIR/lua/"
    cp "$SRC_DIR/correction/imex_data.txt" "$RIME_DIR/lua/" 2>/dev/null || true
else
    # 从安装包同级找
    [ -f "$SRC_DIR/imex_filter.lua" ] && cp "$SRC_DIR/imex_filter.lua" "$RIME_DIR/lua/"
fi
# 索引文件缺失时，从词库现生成（避免仓库里的大文件丢失时功能失效）
if [ ! -f "$RIME_DIR/lua/imex_data.txt" ] && [ -f "$SRC_DIR/correction/gen_index.py" ]; then
    if command -v python3 >/dev/null 2>&1; then
        info "  生成纠错索引（约需 10 秒）…"
        python3 "$SRC_DIR/correction/gen_index.py" >/dev/null 2>&1             && cp "$SRC_DIR/correction/imex_data.txt" "$RIME_DIR/lua/"             && ok "  索引已生成"             || warn "  索引生成失败，纠错功能将不可用"
    else
        warn "  没有 python3，无法生成纠错索引"
    fi
fi

if [ -f "$RIME_DIR/lua/imex_filter.lua" ]; then
    # 挂进方案
    PATCH_FILE="$RIME_DIR/rime_ice.custom.yaml"
    if ! grep -q 'imex_filter' "$PATCH_FILE" 2>/dev/null; then
        cat > "$PATCH_FILE" <<'YAML'
patch:
  engine/filters/@before 0: lua_filter@*imex_filter
  imex_filter/enabled: true
YAML
    fi
    ok "纠错模块已挂载"
else
    warn "未找到 imex_filter.lua，跳过纠错模块"
fi

# ── 4. 配置 App ──
info "安装配置面板 App"
DIST_APP="$SRC_DIR/panel/dist/Rime 配置面板.app"
NEED_BUILD=0
if [ -d "$DIST_APP" ]; then
    # 检查架构是否覆盖本机
    ARCHS=$(lipo -archs "$DIST_APP/Contents/MacOS/RimePanelBar" 2>/dev/null || echo "")
    case "$(uname -m)" in
        arm64) echo "$ARCHS" | grep -q arm64 || NEED_BUILD=1 ;;
        x86_64) echo "$ARCHS" | grep -q x86_64 || NEED_BUILD=1 ;;
    esac
fi

if [ ! -d "$DIST_APP" ] || [ "$NEED_BUILD" -eq 1 ]; then
    if [ -x "$SRC_DIR/panel/build.sh" ] && command -v swiftc >/dev/null 2>&1; then
        info "  预编译包与本机架构不匹配，尝试重新编译…"
        ( cd "$SRC_DIR/panel" && ./build.sh >/dev/null 2>&1 ) || warn "  重编译失败"
    fi
fi

if [ -d "$DIST_APP" ]; then
    rm -rf "$APP_DIR/Rime 配置面板.app"
    cp -R "$DIST_APP" "$APP_DIR/"
    codesign --force --deep --sign - "$APP_DIR/Rime 配置面板.app" >/dev/null 2>&1 || true
    ok "配置 App 已安装"
else
    warn "未找到配置 App，可单独编译：cd panel && ./build.sh"
fi

# ── 5. 首次部署 ──
info "触发首次部署"
if [ -d "$SQUIRREL_APP" ]; then
    open -a "$SQUIRREL_APP" 2>/dev/null || true
    sleep 3
    ok "鼠须管已启动"
fi

# ── 完成 ──
echo
echo "  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
printf "  ${GREEN}安装完成${NC}\n"
echo
echo "  最后一步需要你手动操作："
echo "    系统设置 → 键盘 → 输入法 → 编辑 → + → 简体中文 → 鼠须管"
echo
echo "  如果是第一次安装输入法，可能需要注销重登才会出现在列表里。"
echo
if [ -d "$APP_DIR/Rime 配置面板.app" ]; then
    echo "  配置面板：打开「Rime 配置面板」App，点菜单栏的「字」→ 打开配置窗口"
    echo
fi
