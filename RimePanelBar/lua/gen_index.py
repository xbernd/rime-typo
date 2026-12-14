#!/usr/bin/env python3
"""
生成纠错模块的查表索引 imex_data.txt。

数据来源：雾凇词库的 cn_dicts/base.dict.yaml。
只有当词库更新、或想调整收录阈值时才需要重跑。

用法：
    python3 gen_index.py [权重阈值]
默认阈值 20000。收录约 4 万编码、文件约 1MB。

索引格式：每行 "编码<TAB>词<TAB>权重"
纠错模块运行时按行加载，交换相邻字符后查表取权重最高的词。
"""

import os
import sys
from collections import defaultdict

THRESHOLD = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
RIME_DIR = os.path.expanduser("~/Library/Rime")
DICT = os.path.join(RIME_DIR, "cn_dicts", "base.dict.yaml")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "imex_data.txt")

def main():
    if not os.path.exists(DICT):
        print(f"找不到词库: {DICT}")
        print("请先安装雾凇拼音（install-rime.sh 会做这件事）")
        return 1

    words = {}
    with open(DICT, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#"):
                continue
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            try:
                words[parts[0]] = (parts[1].replace(" ", ""), int(parts[2]))
            except ValueError:
                continue

    by_code = defaultdict(list)
    for w, (code, weight) in words.items():
        by_code[code].append((w, weight))
    for c in by_code:
        by_code[c].sort(key=lambda x: -x[1])

    rows = []
    for code, lst in by_code.items():
        w, weight = lst[0]
        if weight >= THRESHOLD:
            rows.append((code, w, weight))
    rows.sort()

    with open(OUT, "w", encoding="utf-8") as f:
        for code, w, weight in rows:
            f.write(f"{code}\t{w}\t{weight}\n")

    size_kb = os.path.getsize(OUT) / 1024
    print(f"词库总词条: {len(words)}")
    print(f"收录编码:   {len(rows)}（权重 >= {THRESHOLD}）")
    print(f"输出:       {OUT}  ({size_kb:.0f} KB)")

    # 简单自检
    with open(OUT, encoding="utf-8") as f:
        first = f.readline().strip()
    print(f"首行示例:   {first}")
    return 0

if __name__ == "__main__":
    sys.exit(main())
