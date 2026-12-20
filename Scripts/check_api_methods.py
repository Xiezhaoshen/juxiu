#!/usr/bin/env python3
"""
HTTP 方法检查:客户端调用的 method 是否与后端一致。

**为什么需要它**:后端有相当一部分接口**只接受 GET 或只接受 POST**,
方法用错时返回的是 `code:0` + 「不支持POST请求方法」——不是错误码,
很容易被当成"接口没数据"而不被察觉。

基准来自两个可靠来源:
  1. Android 端实际调用(`getAsync` / `postAsync`)—— 那是跑通过的生产代码
  2. 直接打线上后端实测(见 `Docs/api-param-audit.md` 第 6 节)

数据表在 `Scripts/api-methods.json`,由 `Scripts/extract_api_methods.py` 生成。

用法:
  python3 Scripts/check_api_methods.py
  python3 Scripts/check_api_methods.py --self-test
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
METHODS_FILE = ROOT / "Scripts" / "api-methods.json"
ENDPOINTS_FILE = ROOT / "Core" / "Network" / "Endpoints.swift"

# Endpoint 的默认方法(`init(path:method: = .post)`)。
# 调用点没写 method: 时按 POST 计。
DEFAULT_METHOD = "POST"


@dataclass
class Call:
    file: str
    line: int
    path: str
    method: str
    explicit: bool


def load_methods(data: dict) -> dict[str, str]:
    table = data.get("methods", {})
    return {k.strip("/"): v.upper() for k, v in table.items()}


def parse_endpoint_constants(source: str) -> dict[str, str]:
    """`enum X { static let y = "path" }` → {"X.y": "path"}"""
    consts: dict[str, str] = {}
    scope: list[str] = []
    stack: list[int] = []
    depth = 0

    for line in source.split("\n"):
        enum_match = re.match(r"^\s*enum\s+(\w+)", line)
        if enum_match and "{" in line:
            scope.append(enum_match.group(1))
            stack.append(depth + 1)

        let_match = re.search(r'static\s+let\s+(\w+)\s*=\s*"([^"]+)"', line)
        if let_match and scope:
            consts[f"{scope[-1]}.{let_match.group(1)}"] = let_match.group(2).strip("/")

        depth += line.count("{") - line.count("}")
        while stack and depth < stack[-1]:
            stack.pop()
            if scope:
                scope.pop()

    return consts


def iter_endpoint_calls(source: str):
    """逐个产出 (起始位置, 括号内文本)。"""
    for match in re.finditer(r"Endpoint\(", source):
        start = match.end()
        depth = 1
        i = start
        while i < len(source) and depth > 0:
            if source[i] == "(":
                depth += 1
            elif source[i] == ")":
                depth -= 1
            i += 1
        yield start, source[start:i - 1]


def collect_calls(sources: dict[Path, str],
                  consts: dict[str, str]) -> list[Call]:
    calls: list[Call] = []

    for path, source in sources.items():
        if path.name == "Endpoints.swift":
            continue

        line_starts = [0]
        for idx, ch in enumerate(source):
            if ch == "\n":
                line_starts.append(idx + 1)

        for offset, block in iter_endpoint_calls(source):
            named = re.search(r'path:\s*API\.(\w+)\.(\w+)', block)
            if named:
                resolved = consts.get(f"{named.group(1)}.{named.group(2)}")
            else:
                literal = re.search(r'path:\s*"([^"]+)"', block)
                resolved = literal.group(1).strip("/") if literal else None

            if not resolved:
                continue

            method_match = re.search(r"method:\s*\.(get|post)", block, re.I)
            explicit = method_match is not None
            method = method_match.group(1).upper() if method_match else DEFAULT_METHOD

            # 二分定位行号
            lo, hi = 0, len(line_starts) - 1
            while lo < hi:
                mid = (lo + hi + 1) // 2
                if line_starts[mid] <= offset:
                    lo = mid
                else:
                    hi = mid - 1

            calls.append(Call(path.name, lo + 1, resolved, method, explicit))

    return calls


def check(calls: list[Call], methods: dict[str, str]) -> tuple[list[str], int]:
    problems: list[str] = []
    checked = 0

    for call in calls:
        expected = methods.get(call.path)
        if not expected:
            continue
        checked += 1
        if call.method != expected:
            problems.append(
                f"{call.file}:{call.line}  {call.path}  "
                f"客户端用 {call.method},应为 {expected}"
            )

    return problems, checked


# ─────────────────────────────────────────────────────────────
# 自检
# ─────────────────────────────────────────────────────────────

SAMPLE_CONSTS = '''
enum API {
    enum Demo {
        static let list = "demo/list"
        static let create = "demo/create"
    }
}
'''

GOOD_SOURCE = '''
func a() async throws {
    _ = Endpoint(path: API.Demo.list, method: .get)
    _ = Endpoint(path: API.Demo.create, parameters: p)
}
'''

BAD_SOURCE = '''
func b() async throws {
    _ = Endpoint(path: API.Demo.list)
}
'''

LITERAL_SOURCE = '''
func c() async throws {
    _ = Endpoint(path: "demo/list", method: .post)
}
'''


def self_test() -> int:
    cases = [
        ("方法正确时不报错", GOOD_SOURCE, 0),
        ("缺省 method 视为 POST,与 GET 冲突应报错", BAD_SOURCE, 1),
        ("字面量路径也参与检查", LITERAL_SOURCE, 1),
    ]

    consts = parse_endpoint_constants(SAMPLE_CONSTS)
    expected_consts = {"Demo.list": "demo/list", "Demo.create": "demo/create"}
    ok = consts == expected_consts
    print(("  PASS  " if ok else "  FAIL  ") + "常量解析")
    if not ok:
        print(f"        得到 {consts}")

    methods = {"demo/list": "GET", "demo/create": "POST"}

    for desc, src, want in cases:
        fake = Path("Sample.swift")
        calls = collect_calls({fake: src}, consts)
        problems, _ = check(calls, methods)
        passed = len(problems) == want
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        if not passed:
            print(f"        期望 {want} 条,得到 {len(problems)}: {problems}")
        ok = ok and passed

    print()
    print("接口方法检查自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    if not METHODS_FILE.exists():
        print("缺少 Scripts/api-methods.json,跳过方法检查")
        return 0

    data = json.loads(METHODS_FILE.read_text(encoding="utf-8"))
    methods = load_methods(data)

    consts = parse_endpoint_constants(ENDPOINTS_FILE.read_text(encoding="utf-8"))

    sources = {
        p: p.read_text(encoding="utf-8", errors="replace")
        for p in sorted(ROOT.rglob("*.swift"))
        if "build/" not in str(p)
    }

    calls = collect_calls(sources, consts)
    problems, checked = check(calls, methods)

    for problem in problems:
        print(f"ERROR {problem}")

    print()
    print(f"检查 {len(calls)} 个调用点 / 基准 {len(methods)} 条路径:"
          f"可比对 {checked} 个,方法不一致 {len(problems)} 个")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
