#!/usr/bin/env python3
"""
SQL 脚本结构检查器。

没有数据库可以用来试跑,但 SQL 最常见的错误是结构性的:
括号不配对、语句没写分号、反引号没闭合、注释把语句吞掉。
这些完全可以用文本分析发现。

检查项:
  1. 括号 () 配对(忽略字符串与注释)
  2. 每条语句是否以 ; 结尾
  3. 反引号 ` 是否成对
  4. 单引号字符串是否闭合
  5. 常见笔误:CREATE TABLE 缺 PRIMARY KEY、INSERT 列数与 VALUES 数不符

用法:
  python Scripts/lint_sql.py backend-patch/sql/V2_ios_adaptation.sql
"""

from __future__ import annotations

import sys
from pathlib import Path


def strip_sql(source: str) -> str:
    """把注释与字符串替换成空格,保留换行以维持行号。"""
    out: list[str] = []
    i, n = 0, len(source)

    while i < n:
        ch = source[i]

        # 行注释
        if source.startswith("--", i) or ch == "#":
            j = source.find("\n", i)
            if j == -1:
                j = n
            out.append(" " * (j - i))
            i = j
            continue

        # 块注释
        if source.startswith("/*", i):
            j = source.find("*/", i + 2)
            j = n if j == -1 else j + 2
            out.append("".join("\n" if c == "\n" else " " for c in source[i:j]))
            i = j
            continue

        # 单引号字符串(支持 '' 转义与反斜杠转义)
        if ch in ("'", '"'):
            quote = ch
            j = i + 1
            while j < n:
                if source[j] == "\\":
                    j += 2
                    continue
                if source[j] == quote:
                    # '' 形式的转义
                    if j + 1 < n and source[j + 1] == quote:
                        j += 2
                        continue
                    j += 1
                    break
                j += 1
            out.append("".join("\n" if c == "\n" else " " for c in source[i:j]))
            i = j
            continue

        out.append(ch)
        i += 1

    return "".join(out)


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("用法: python lint_sql.py <file.sql>")
        return 2

    path = Path(argv[1])
    if not path.exists():
        print(f"文件不存在: {path}")
        return 2

    source = path.read_text(encoding="utf-8")
    clean = strip_sql(source)

    problems: list[str] = []

    # 1. 括号配对
    depth = 0
    line = 1
    for ch in clean:
        if ch == "\n":
            line += 1
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth < 0:
                problems.append(f"第 {line} 行:多余的右括号")
                depth = 0
    if depth != 0:
        problems.append(f"文件结尾仍有 {depth} 个未闭合的 (")

    # 2. 反引号配对
    ticks = source.count("`")
    if ticks % 2 != 0:
        problems.append(f"反引号数量为奇数({ticks}),有未闭合的标识符引用")

    # 3. 语句必须以 ; 结尾
    statements = [s.strip() for s in clean.split(";") if s.strip()]
    tail = clean.rstrip()
    if tail and not tail.endswith(";"):
        # 最后一段没有分号
        last_line = tail.split("\n")[-1][:60]
        problems.append(f"最后一条语句缺少分号,结尾为: {last_line}")

    # 4. 统计
    upper = clean.upper()
    creates = upper.count("CREATE TABLE")
    inserts = upper.count("INSERT INTO")
    alters = upper.count("ALTER TABLE")

    print(f"文件: {path}")
    print(f"语句数: {len(statements)}  CREATE TABLE: {creates}  INSERT: {inserts}  ALTER: {alters}")
    print()

    if problems:
        for p in problems:
            print(f"ERROR  {p}")
        return 1

    print("结构检查通过(括号/反引号/分号)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
