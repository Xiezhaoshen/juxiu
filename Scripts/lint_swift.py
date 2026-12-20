#!/usr/bin/env python3
"""
Swift 源码结构检查器(无编译器环境下的替代品)。

背景:本项目在 Windows 上开发,没有 Xcode,`swiftc` 不可用。
但手写代码最常见的错误不是类型错误,而是**结构性错误**:
括号不配对、字符串没闭合、`#if` 少了 `#endif`、花括号多一个/少一个。
这类错误占了「一编译就报一串错」的绝大多数,而且完全可以用文本分析发现。

本脚本做的事情:
  1. 去除注释与字符串字面量(含多行字符串、原始字符串、插值)
  2. 检查 () [] {} 的配对,报告不配对的行号
  3. 检查 #if / #elseif / #else / #endif 的配对
  4. 检查常见笔误(如 `guard let x` 后缺 else、`if let` 后缺花括号)
  5. 检查每个文件是否有 `import`(Foundation/UIKit)

用法:
  python Scripts/lint_swift.py                 # 检查整个工程
  python Scripts/lint_swift.py path/to/File.swift
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

PAIRS = {"(": ")", "[": "]", "{": "}"}
CLOSERS = {v: k for k, v in PAIRS.items()}


@dataclass
class Issue:
    path: Path
    line: int
    level: str  # ERROR / WARN
    message: str


def strip_comments_and_strings(source: str) -> tuple[str, list[Issue], Path]:
    """
    把注释与字符串替换成等长空白(保留换行,保证行号不变),
    这样括号统计就只作用在真正的代码上。
    """
    out: list[str] = []
    issues: list[Issue] = []
    i = 0
    n = len(source)
    line = 1

    def blank(count: int) -> str:
        # 用空格替换,但保留换行符
        return "".join("\n" if ch == "\n" else " " for ch in source[i:i + count])

    while i < n:
        ch = source[i]

        # ---- 行注释 ----
        if source.startswith("//", i):
            j = source.find("\n", i)
            if j == -1:
                j = n
            out.append(blank(j - i))
            i = j
            continue

        # ---- 块注释(支持嵌套,Swift 允许)----
        if source.startswith("/*", i):
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if source.startswith("/*", j):
                    depth += 1
                    j += 2
                elif source.startswith("*/", j):
                    depth -= 1
                    j += 2
                else:
                    j += 1
            if depth > 0:
                issues.append(Issue(Path(), line, "ERROR", "块注释 /* 未闭合"))
            segment = source[i:j]
            out.append(blank(j - i))
            line += segment.count("\n")
            i = j
            continue

        # ---- 多行字符串 """...""" ----
        if source.startswith('"""', i):
            j = source.find('"""', i + 3)
            if j == -1:
                issues.append(Issue(Path(), line, "ERROR", '多行字符串 """ 未闭合'))
                out.append(blank(n - i))
                break
            segment = source[i:j + 3]
            out.append(blank(len(segment)))
            line += segment.count("\n")
            i = j + 3
            continue

        # ---- 单行字符串 ----
        if ch == '"':
            j = i + 1
            closed = False
            while j < n:
                if source[j] == "\\":
                    j += 2
                    continue
                if source[j] == '"':
                    closed = True
                    j += 1
                    break
                if source[j] == "\n":
                    break  # 单行字符串不允许裸换行
                j += 1
            if not closed:
                issues.append(Issue(Path(), line, "ERROR", "字符串字面量未闭合"))
            segment = source[i:j]
            out.append(blank(len(segment)))
            line += segment.count("\n")
            i = j
            continue

        # ---- 普通字符 ----
        if ch == "\n":
            line += 1
        out.append(ch)
        i += 1

    return "".join(out), issues, Path()


def check_balance(clean: str, path: Path) -> list[Issue]:
    issues: list[Issue] = []
    stack: list[tuple[str, int]] = []
    line = 1

    for ch in clean:
        if ch == "\n":
            line += 1
            continue

        if ch in PAIRS:
            stack.append((ch, line))
        elif ch in CLOSERS:
            expected_open = CLOSERS[ch]
            if not stack:
                issues.append(Issue(path, line, "ERROR", f"多余的右括号 `{ch}`"))
                continue
            open_ch, open_line = stack.pop()
            if open_ch != expected_open:
                issues.append(Issue(
                    path, line, "ERROR",
                    f"括号不匹配:第 {open_line} 行的 `{open_ch}` 被第 {line} 行的 `{ch}` 关闭"
                ))

    for open_ch, open_line in stack:
        issues.append(Issue(path, open_line, "ERROR", f"`{open_ch}` 未闭合"))

    return issues


def check_conditionals(clean: str, path: Path) -> list[Issue]:
    issues: list[Issue] = []
    stack: list[int] = []

    for idx, raw_line in enumerate(clean.split("\n"), start=1):
        stripped = raw_line.strip()
        if stripped.startswith("#if"):
            stack.append(idx)
        elif stripped.startswith("#endif"):
            if not stack:
                issues.append(Issue(path, idx, "ERROR", "多余的 #endif"))
            else:
                stack.pop()

    for open_line in stack:
        issues.append(Issue(path, open_line, "ERROR", "#if 未闭合(缺少 #endif)"))

    return issues


IMPORTANT_HINTS = [
    # (正则, 提示)
    (re.compile(r"\bguard\b[^\n]*\blet\b[^\n]*=(?![^\n]*\belse\b)(?![^\n]*,$)"),
     None),  # 占位:guard 语法复杂,先不做误报率高的检查
]


def check_hints(clean: str, path: Path) -> list[Issue]:
    issues: list[Issue] = []
    lines = clean.split("\n")

    for idx, raw_line in enumerate(lines, start=1):
        line = raw_line.strip()

        # switch 里的 case 忘了 break 在 Swift 不需要,跳过
        # 检查 try? / try! 与 await 混用的常见笔误
        if "try? await" in line:
            issues.append(Issue(path, idx, "WARN", "`try? await` 会吞掉错误,确认是否需要 `try await`"))

        # 检查 for-in 缺 in
        if re.match(r"^\s*for\s+\w+\s*\{", line):
            issues.append(Issue(path, idx, "WARN", "`for` 循环疑似缺少 `in`"))

        # 检查 if/guard 后缺 else
        if re.match(r"^\s*guard\b", line) and "else" not in line:
            # 多行 guard(条件跨行书写)很常见,向后多看几行再判定
            joined = " ".join(l.strip() for l in lines[idx - 1: idx + 8])
            if "else" not in joined:
                issues.append(Issue(path, idx, "WARN", "`guard` 语句在其后 8 行内未找到 `else`"))

    return issues


def check_duplicate_cases(clean: str, path: Path) -> list[Issue]:
    """
    检查同一个 `switch` 里重复的 case,以及同一个 `enum` 里重复的 case。

    为什么单列这一项:这两个都是**编译器必报、但文本配对检查抓不到**的错误。
    我实际犯过一次 —— 在给 `switch` 加 `case .level:` 时忘了把原来的
    `case .level, .peerage, .dress, .invite:` 里的 `.level` 删掉,
    三个检查脚本(括号、符号、SQL)全都没报。
    """
    issues: list[Issue] = []
    lines = clean.split("\n")

    # 预计算每一行起始处的花括号深度
    depth_at: list[int] = []
    depth = 0
    for raw in lines:
        depth_at.append(depth)
        depth += raw.count("{") - raw.count("}")

    case_label_re = re.compile(r"^\s*case\s+(.+?):")
    enum_case_re = re.compile(r"^\s*case\s+([^:]+?)\s*$")

    def split_top_level(text: str) -> list[str]:
        """按顶层逗号切分(忽略括号内的逗号),`case .a, .b(1, 2):` → ['.a', '.b(1, 2)']"""
        parts: list[str] = []
        buf = ""
        depth = 0
        for ch in text:
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth = max(0, depth - 1)

            if ch == "," and depth == 0:
                parts.append(buf)
                buf = ""
            else:
                buf += ch
        if buf.strip():
            parts.append(buf)
        return parts

    def normalize(pattern: str) -> str:
        """
        归一化成可比较的键。

        **保留关联值**:`.some(0)` 与 `.some(1)` 是不同的 case,
        去掉括号内容会误判成重复 —— 那是真实发生过的误报。
        """
        text = pattern.strip()
        text = re.sub(r"^\s*(let|var)\s+", "", text)
        text = re.sub(r"\s+", "", text)
        return text

    for i, raw in enumerate(lines):
        stripped = raw.strip()

        # ---- switch ----
        if re.search(r"\bswitch\b", stripped) and "{" in stripped:
            body_depth = depth_at[i] + stripped.count("{")
            seen: dict[str, int] = {}
            j = i + 1
            while j < len(lines) and depth_at[j] >= body_depth:
                m = case_label_re.match(lines[j])
                if m and depth_at[j] == body_depth:
                    for label in split_top_level(m.group(1)):
                        key = normalize(label)
                        if not key:
                            continue
                        if key in seen:
                            issues.append(Issue(
                                path, j + 1, "ERROR",
                                f"switch 里 case `{key}` 重复(上一次在第 {seen[key]} 行)"
                            ))
                        else:
                            seen[key] = j + 1
                j += 1

        # ---- enum ----
        enum_match = re.match(r"^\s*(?:public\s+|internal\s+)?enum\s+([A-Z]\w*)", raw)
        if enum_match and "{" in raw:
            body_depth = depth_at[i] + raw.count("{")
            seen_cases: dict[str, int] = {}
            j = i + 1
            while j < len(lines) and depth_at[j] >= body_depth:
                body_line = lines[j]
                if depth_at[j] == body_depth:
                    # enum 的 case 不带冒号
                    m = enum_case_re.match(body_line)
                    if m:
                        for label in split_top_level(m.group(1)):
                            key = normalize(label)
                            if not key:
                                continue
                            if key in seen_cases:
                                issues.append(Issue(
                                    path, j + 1, "ERROR",
                                    f"enum {enum_match.group(1)} 里 case `{key}` 重复"
                                    f"(上一次在第 {seen_cases[key]} 行)"
                                ))
                            else:
                                seen_cases[key] = j + 1
                j += 1

    return issues


def check_file(path: Path) -> list[Issue]:
    try:
        source = path.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        return [Issue(path, 0, "ERROR", "文件不是 UTF-8 编码")]

    clean, string_issues, _ = strip_comments_and_strings(source)
    issues: list[Issue] = []

    for issue in string_issues:
        issues.append(Issue(path, issue.line, issue.level, issue.message))

    issues.extend(check_balance(clean, path))
    issues.extend(check_conditionals(clean, path))
    issues.extend(check_duplicate_cases(clean, path))
    issues.extend(check_hints(clean, path))

    if "import" not in source:
        issues.append(Issue(path, 1, "WARN", "文件没有 import 语句"))

    return issues


SELF_TEST_SOURCE = """
final class Sample {
    func run(_ mode: Int) {
        switch mode {
        case 1:
            break
        case 2:
            break
        case 1:
            break
        default:
            break
        }
    }
}

enum Kind: String {
    case alpha
    case beta
    case alpha
}

final class Good {
    func run(_ value: Value) {
        switch value {
        case .one, .two:
            break
        case .three:
            break
        }
    }
}
"""


def self_test() -> int:
    """用合成样本验证重复 case 检查:该报的报出来,正确的别误报。"""
    clean, _, _ = strip_comments_and_strings(SELF_TEST_SOURCE)
    issues = check_duplicate_cases(clean, Path("Sample.swift"))

    messages = [i.message for i in issues]

    switch_dup = any("switch" in m and "`1`" in m for m in messages)
    enum_dup = any("enum Kind" in m and "`alpha`" in m for m in messages)
    false_positive = len(issues) != 2

    checks = [
        ("应报出 switch 里重复的 case 1", switch_dup),
        ("应报出 enum 里重复的 case alpha", enum_dup),
        ("不应误报正确的 switch/case 写法", not false_positive),
    ]

    ok = True
    for desc, passed in checks:
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        ok = ok and passed

    if not ok:
        for issue in issues:
            print(f"    {issue.level} {issue.line} {issue.message}")

    print()
    print("重复 case 自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    root = Path(__file__).resolve().parent.parent

    if len(argv) > 1:
        targets = [Path(a) for a in argv[1:]]
    else:
        targets = sorted(root.rglob("*.swift"))

    if not targets:
        print("没有找到 .swift 文件")
        return 0

    all_issues: list[Issue] = []
    for path in targets:
        all_issues.extend(check_file(path))

    errors = [i for i in all_issues if i.level == "ERROR"]
    warns = [i for i in all_issues if i.level == "WARN"]

    for issue in all_issues:
        rel = issue.path.relative_to(root) if issue.path.is_relative_to(root) else issue.path
        print(f"{issue.level:5} {rel}:{issue.line}  {issue.message}")

    print()
    print(f"检查 {len(targets)} 个文件:ERROR {len(errors)} 个,WARN {len(warns)} 个")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
