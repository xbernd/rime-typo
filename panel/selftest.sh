#!/bin/bash
# 离线自检：不需要启动图形界面，验证颜色解析、配置读写、窗口渲染
# 用法：./selftest.sh
set -euo pipefail
cd "$(dirname "$0")"

echo "→ 编译自检…"
swiftc -target arm64-apple-macos13.0 \
  RimeColor.swift RimeConfig.swift UpdateChecker.swift UpdateInstaller.swift \
  CandidatePreviewView.swift NumberStepper.swift ConfigWindowController.swift \
  test_color.swift test_config.swift test_ui.swift test_update.swift test_main.swift \
  -o /tmp/rime_typo_selftest 2>&1 | grep -E "error|warning" || true

if [ ! -f /tmp/rime_typo_selftest ]; then
    echo "✗ 编译失败"
    exit 1
fi

echo "→ 运行自检…"
echo
/tmp/rime_typo_selftest
RC=$?

rm -f /tmp/rime_typo_selftest
if [ $RC -eq 0 ]; then
    echo
    echo "✓ 全部通过"
else
    echo
    echo "✗ 有失败项"
fi
exit $RC
