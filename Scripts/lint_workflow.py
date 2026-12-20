#!/usr/bin/env python3
"""
GitHub Actions 工作流检查器。

为什么单独写这个:CI 配置的错误**只有推上去才会暴露**,而当前环境推不了代码,
等于完全盲写。常见错误又恰好都是结构性的:

  · 用了 Tab(YAML 直接解析失败)
  · 同一层出现重复 key(后面的静默覆盖前面的)
  · job 缺 `runs-on` / `steps`
  · step 既没有 `run` 也没有 `uses`
  · `${{ }}` 表达式括号不配对

做法:先用「最小缩进栈」把 YAML 建成树,再在树上做检查。
关键点 —— `- name: xxx` 这种列表项本身是个容器,
它自己的 `name` 和后续缩进的 `run` 属于**同一个映射**。
不把这一点归一化,就会把每个 step 的 `name` 误判成重复 key(第一版就错在这)。

用法:
  python3 Scripts/lint_workflow.py
  python3 Scripts/lint_workflow.py --self-test
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOW_DIR = ROOT / ".github" / "workflows"


@dataclass
class Issue:
    level: str
    file: Path
    line: int
    message: str


@dataclass
class Node:
    key: str | None
    indent: int
    line: int
    is_item: bool = False
    children: list["Node"] = field(default_factory=list)

    def child_keys(self) -> set[str]:
        return {c.key for c in self.children if c.key and not c.is_item}


@dataclass
class RawLine:
    indent: int
    is_item: bool
    key: str | None
    line: int


def strip_comment(line: str) -> str:
    in_single = in_double = False
    for i, ch in enumerate(line):
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "#" and not in_single and not in_double:
            if i == 0 or line[i - 1] in " \t":
                return line[:i]
    return line


KEY_RE = re.compile(r"^([A-Za-z_][\w\-]*|'[^']*'|\"[^\"]*\")\s*:(.*)$")


def read_lines(text: str, path: Path) -> tuple[list[RawLine], list[Issue]]:
    out: list[RawLine] = []
    issues: list[Issue] = []

    for lineno, raw in enumerate(text.split("\n"), start=1):
        if "\t" in raw:
            issues.append(Issue("ERROR", path, lineno, "含 Tab 字符(YAML 解析会失败)"))
            raw = raw.replace("\t", "  ")

        line = strip_comment(raw).rstrip()
        if not line.strip():
            continue

        indent = len(line) - len(line.lstrip(" "))
        if indent % 2 != 0:
            issues.append(Issue("WARN", path, lineno, f"缩进 {indent} 不是 2 的倍数"))

        body = line.strip()
        is_item = body.startswith("- ")
        if is_item:
            body = body[2:].strip()

        match = KEY_RE.match(body)
        key = match.group(1).strip("'\"") if match else None
        out.append(RawLine(indent=indent, is_item=is_item, key=key, line=lineno))

    return out, issues


def build_tree(lines: list[RawLine]) -> Node:
    """
    用「父节点 = 前面最近一个缩进更小的行」建树。

    列表项归一化:`- name: x` 变成一个 item 容器,
    它的 `name` 作为该容器的**子条目**,于是后续同缩进的 `run` 也是它的子条目 ——
    这样 item 内部的键才能正确聚在一起。
    """
    root = Node(key=None, indent=-1, line=0)
    stack: list[Node] = [root]

    for ln in lines:
        while len(stack) > 1 and stack[-1].indent >= ln.indent:
            stack.pop()

        parent = stack[-1]

        if ln.is_item:
            item = Node(key=None, indent=ln.indent, line=ln.line, is_item=True)
            parent.children.append(item)
            if ln.key:
                item.children.append(Node(key=ln.key, indent=ln.indent + 2, line=ln.line))
            stack.append(item)
        else:
            node = Node(key=ln.key, indent=ln.indent, line=ln.line)
            parent.children.append(node)
            stack.append(node)

    return root


def check_duplicates(root: Node, path: Path) -> list[Issue]:
    issues: list[Issue] = []

    def walk(node: Node) -> None:
        seen: dict[str, int] = {}
        for child in node.children:
            if child.is_item or not child.key:
                continue
            if child.key in seen:
                issues.append(Issue(
                    "ERROR", path, child.line,
                    f"同一层重复 key `{child.key}`(上次在第 {seen[child.key]} 行,后者会覆盖前者)"))
            else:
                seen[child.key] = child.line
        for child in node.children:
            walk(child)

    walk(root)
    return issues


def find_child(node: Node, key: str) -> Node | None:
    for child in node.children:
        if child.key == key and not child.is_item:
            return child
    return None


def check_jobs(root: Node, path: Path) -> list[Issue]:
    issues: list[Issue] = []
    jobs = find_child(root, "jobs")
    if jobs is None:
        return [Issue("ERROR", path, 1, "缺少顶层 `jobs`")]

    job_nodes = [c for c in jobs.children if c.key and not c.is_item]
    if not job_nodes:
        issues.append(Issue("ERROR", path, jobs.line, "`jobs` 下没有任何 job"))

    for job in job_nodes:
        keys = job.child_keys()
        if "runs-on" not in keys:
            issues.append(Issue("ERROR", path, job.line, f"job `{job.key}` 缺少 runs-on"))
        if "steps" not in keys and "uses" not in keys:
            issues.append(Issue("ERROR", path, job.line, f"job `{job.key}` 缺少 steps"))

        steps = find_child(job, "steps")
        if steps is None:
            continue

        items = [c for c in steps.children if c.is_item]
        if not items:
            issues.append(Issue("ERROR", path, steps.line, f"job `{job.key}` 的 steps 为空"))

        for item in items:
            keys = item.child_keys()
            if "run" not in keys and "uses" not in keys:
                issues.append(Issue(
                    "ERROR", path, item.line,
                    f"job `{job.key}` 里有一个 step 既没有 run 也没有 uses"))

    return issues


def check_expressions(text: str, path: Path) -> list[Issue]:
    issues: list[Issue] = []
    for lineno, line in enumerate(text.split("\n"), start=1):
        if "${{" in line or "}}" in line:
            opens = line.count("${{")
            closes = line.count("}}")
            if opens != closes:
                issues.append(Issue(
                    "ERROR", path, lineno, f"`${{{{ }}}}` 不配对(开 {opens} / 闭 {closes})"))
    return issues


def check_file(path: Path) -> list[Issue]:
    text = path.read_text(encoding="utf-8", errors="replace")
    lines, issues = read_lines(text, path)
    root = build_tree(lines)
    issues.extend(check_duplicates(root, path))
    issues.extend(check_jobs(root, path))
    issues.extend(check_expressions(text, path))

    top = root.child_keys()
    if "on" not in top:
        issues.append(Issue("ERROR", path, 1, "缺少顶层 `on`(触发条件)"))
    return issues


# ─────────────────────────────────────────────────────────────
# 自检
# ─────────────────────────────────────────────────────────────

GOOD = """name: CI
on:
  push:
    branches: [ main ]
jobs:
  build:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: 设置
        run: echo hi
      - name: 多行
        run: |
          echo "a"
          echo "${{ github.ref }}"
"""

BAD_TAB = "name: CI\non: [push]\njobs:\n\tbuild:\n    runs-on: macos-14\n"

BAD_DUP = """name: CI
on: [push]
jobs:
  build:
    runs-on: macos-14
    runs-on: windows-latest
    steps:
      - run: echo hi
"""

BAD_STEP = """name: CI
on: [push]
jobs:
  build:
    runs-on: macos-14
    steps:
      - name: 什么都没写
"""

BAD_JOB = """name: CI
on: [push]
jobs:
  build:
    steps:
      - run: echo hi
"""

BAD_EXPR = """name: CI
on: [push]
jobs:
  build:
    runs-on: macos-14
    steps:
      - run: echo "${{ github.sha"
"""


def analyse(text: str) -> list[Issue]:
    fake = Path("self-test.yml")
    lines, issues = read_lines(text, fake)
    root = build_tree(lines)
    issues.extend(check_duplicates(root, fake))
    issues.extend(check_jobs(root, fake))
    issues.extend(check_expressions(text, fake))
    if "on" not in root.child_keys():
        issues.append(Issue("ERROR", fake, 1, "缺少 on"))
    return [i for i in issues if i.level == "ERROR"]


def self_test() -> int:
    cases = [
        ("正确的 workflow 不应报错", GOOD, False),
        ("含 Tab 应报错", BAD_TAB, True),
        ("重复 key 应报错", BAD_DUP, True),
        ("step 缺 run/uses 应报错", BAD_STEP, True),
        ("job 缺 runs-on 应报错", BAD_JOB, True),
        ("表达式不配对应报错", BAD_EXPR, True),
    ]

    ok = True
    for desc, text, should_error in cases:
        errors = analyse(text)
        passed = (len(errors) > 0) if should_error else (len(errors) == 0)
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        if not passed:
            for e in errors:
                print(f"        {e.line}: {e.message}")
        ok = ok and passed

    print()
    print("workflow 检查自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    if not WORKFLOW_DIR.exists():
        print("没有 .github/workflows 目录")
        return 0

    files = sorted(WORKFLOW_DIR.rglob("*.yml")) + sorted(WORKFLOW_DIR.rglob("*.yaml"))
    if not files:
        print("没有 workflow 文件")
        return 0

    all_issues: list[Issue] = []
    for path in files:
        all_issues.extend(check_file(path))

    for issue in all_issues:
        rel = issue.file.relative_to(ROOT) if issue.file.is_relative_to(ROOT) else issue.file
        print(f"{issue.level:5} {rel}:{issue.line}  {issue.message}")

    errors = sum(1 for i in all_issues if i.level == "ERROR")
    warns = sum(1 for i in all_issues if i.level == "WARN")
    print()
    print(f"检查 {len(files)} 个 workflow:ERROR {errors} 个,WARN {warns} 个")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
