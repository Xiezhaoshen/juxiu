#!/usr/bin/env python3
"""
客户端接口参数名 vs 后端签名 —— 自动比对。

上一轮的 `check_api_paths.py` 能验路径是否存在,但**参数名对不对**验不了。
这个脚本补上那一格。

原理:
  1. 解析 `Endpoints.swift` 的花括号嵌套,得到 `分组.常量名 → 路径`
  2. 从后端 Controller 提取 `路径 → 参数名集合`
  3. 扫描 Swift 里所有 `Endpoint(...)` 调用,取出:
       - 路径(常量引用或字面量)
       - 该调用内出现的参数键名(`("key", ...)` 或 `"key": ...`)
  4. 报告「客户端传了但后端没声明」的键

## 为什么只报单向

后端有很多参数客户端可以不传(可选项),所以「后端有、客户端没传」不算错。
只有「客户端传了后端不认」才是真问题 —— 那个名字会被静默忽略,表现为功能不生效。

## 已知局限

- 条件构造的参数字典(`var params = [...]; params["x"] = ...`)只能捕到字面量部分
- 参数名如果来自变量拼接,扫不到
- 所以这是**兜底检查**,不是完备证明

用法:
  python Scripts/check_api_params.py
  python Scripts/check_api_params.py --self-test
"""

from __future__ import annotations

import importlib.util
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent

# 这些键由 APIClient 统一注入或属于通用分页,后端签名里常常不出现
UNIVERSAL_KEYS = {
    "pageNum", "pageSize", "TOKEN", "type", "version", "versionNum",
    "client", "cid", "isCancel", "keyword", "keywords", "unionId",
}

# 条件构造的参数字典在调用点之外赋值,这里登记已知的「允许不匹配」
ALLOWED_EXTRA: dict[str, set[str]] = {
    # 路径: 允许的额外键
    "user/login": {"cid", "isCancel"},
    "user/loginForCaptcha": {"cid", "isCancel"},
    # RestUserController.userRegister 的 @RequestParam 没写 name,提取器只抓到 mobile;
    # 线上 Swagger 明确有 captcha / event / password / inviteCode / client / cid。
    "user/register": {"captcha", "event", "inviteCode", "password", "cid", "client"},
    # 为后端升级到 App Store Server API v2 预留的字段。
    # 现有后端读不到会忽略,升级后可读到(见 backend-patch/PATCHES.md 2.1)。
    "recharge/applePay": {"receiptType"},
}


def load_extractor():
    spec = importlib.util.spec_from_file_location(
        "extract_api_params", HERE / "extract_api_params.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# --------------------------------------------------------------------------
# 解析 Endpoints.swift:分组.常量 → 路径
# --------------------------------------------------------------------------

def parse_endpoint_constants() -> dict[str, str]:
    """返回 {'Live.roomDetail': 'direct/directSeeding/directDetail', ...}"""
    path = ROOT / "Core" / "Network" / "Endpoints.swift"
    if not path.exists():
        return {}

    text = path.read_text(encoding="utf-8")
    lines = text.split("\n")

    scope: list[str] = []
    result: dict[str, str] = {}
    const_re = re.compile(r'static\s+let\s+(\w+)\s*=\s*"([^"]+)"')
    enum_re = re.compile(r"^\s*enum\s+(\w+)")

    depth_stack: list[int] = []
    depth = 0

    for line in lines:
        enum_match = enum_re.match(line)
        if enum_match and "{" in line:
            scope.append(enum_match.group(1))
            depth_stack.append(depth + 1)

        const_match = const_re.search(line)
        if const_match and scope:
            name, value = const_match.group(1), const_match.group(2)
            result[f"{scope[-1]}.{name}"] = value.strip("/")

        depth += line.count("{") - line.count("}")
        while depth_stack and depth < depth_stack[-1]:
            depth_stack.pop()
            if scope:
                scope.pop()

    return result


# --------------------------------------------------------------------------
# 扫描 Endpoint(...) 调用
# --------------------------------------------------------------------------

CALL_START_RE = re.compile(r"Endpoint\(")
PATH_CONST_RE = re.compile(r'path:\s*API\.(\w+)\.(\w+)')
PATH_LITERAL_RE = re.compile(r'path:\s*"([^"]+)"')
KEY_TUPLE_RE = re.compile(r'\(\s*"(\w+)"\s*,')
KEY_DICT_RE = re.compile(r'"(\w+)"\s*:')

# `parameters: params` —— 参数由变量承载,需要回溯它的声明与赋值。
# 注意块尾会带一个 `)`,所以不能用 `$` 锚点;用 `[),]` 收尾,
# 这样 `parameters: Endpoint.params(...)` 不会误匹配(下一个字符是 `.`)。
PARAM_VAR_RE = re.compile(r"parameters:\s*(\w+)\s*[),]")
# `var params: [String: String] = ["a": x, "b": y]`
VAR_DECL_RE = re.compile(r"var\s+(\w+)\s*(?::\s*\[[^\]]*\])?\s*=\s*\[([^\]]*)\]")
# `params["a"] = ...`
VAR_ASSIGN_RE = re.compile(r"(\w+)\[\s*\"(\w+)\"\s*\]")


def var_keys_before(lines: list[str], var_name: str, upto: int) -> set[str]:
    """
    收集某个变量在被引用之前累积的键。

    只扫调用点之前的内容 —— 函数通常按书写顺序执行,
    所以这比「扫整个文件」更贴近实际。(跨函数同名的误判风险接受。)
    """
    keys: set[str] = set()
    for line in lines[:upto]:
        decl = VAR_DECL_RE.search(line)
        if decl and decl.group(1) == var_name:
            keys |= set(KEY_DICT_RE.findall(decl.group(2)))
            continue
        for name, key in VAR_ASSIGN_RE.findall(line):
            if name == var_name:
                keys.add(key)
    return keys


def scan_calls() -> list[tuple[Path, int, str, set[str]]]:
    """返回 (文件, 行号, 路径, 参数键集合)"""
    constants = parse_endpoint_constants()
    calls: list[tuple[Path, int, str, set[str]]] = []

    for swift in sorted(ROOT.rglob("*.swift")):
        if "build/" in str(swift) or "/Tests/" in str(swift).replace("\\", "/"):
            continue
        if swift.name == "Endpoints.swift":
            continue

        text = swift.read_text(encoding="utf-8", errors="replace")
        lines = text.split("\n")

        for match in CALL_START_RE.finditer(text):
            start = match.end()
            depth = 1
            i = start
            while i < len(text) and depth > 0:
                if text[i] == "(":
                    depth += 1
                elif text[i] == ")":
                    depth -= 1
                i += 1
            block = text[start: i]

            path: str | None = None
            const_match = PATH_CONST_RE.search(block)
            if const_match:
                path = constants.get(f"{const_match.group(1)}.{const_match.group(2)}")
            if path is None:
                literal_match = PATH_LITERAL_RE.search(block)
                if literal_match:
                    path = literal_match.group(1).strip("/")
            if not path:
                continue

            keys = set(KEY_TUPLE_RE.findall(block)) | set(KEY_DICT_RE.findall(block))

            # 参数由变量承载时,回溯该变量的键
            lineno = text.count("\n", 0, match.start()) + 1
            for var_name in PARAM_VAR_RE.findall(block):
                if var_name in ("Endpoint", "nil", "true", "false"):
                    continue
                keys |= var_keys_before(lines, var_name, lineno - 1)

            if not keys:
                continue

            calls.append((swift, lineno, path, keys))

    return calls


# --------------------------------------------------------------------------
# 比对
# --------------------------------------------------------------------------

def check(calls, backend: dict[str, set[str]]) -> list[str]:
    problems: list[str] = []
    for swift, lineno, path, keys in calls:
        declared = backend.get(path)
        if declared is None:
            continue          # 路径不存在由 check_api_paths.py 负责
        extra = keys - declared - UNIVERSAL_KEYS
        extra -= ALLOWED_EXTRA.get(path, set())
        if extra:
            try:
                rel = swift.relative_to(ROOT)
            except ValueError:
                # 自检用的合成路径不在工程目录下
                rel = swift
            problems.append(f"{rel}:{lineno}  {path} → 后端不认: {', '.join(sorted(extra))}")
    return problems


def self_test() -> int:
    backend = {
        "union/union/detail": {"unionId"},
        "goods/goods/wearGoods": {"knapsackId", "nameplateName"},
    }
    constants = {
        "Guild.detail": "union/union/detail",
        "Goods.wear": "goods/goods/wearGoods",
    }

    calls = [
        (Path("Good.swift"), 1, constants["Guild.detail"], {"unionId"}),
        (Path("Bad.swift"), 2, constants["Guild.detail"], {"id"}),             # 应报
        (Path("Good2.swift"), 3, constants["Goods.wear"], {"knapsackId"}),
        (Path("Bad2.swift"), 4, constants["Goods.wear"], {"goodsId"}),        # 应报
        (Path("Paged.swift"), 5, constants["Guild.detail"], {"unionId", "pageNum"}),  # 通用键不报
    ]

    problems = check(calls, backend)

    caught_id = any("Bad.swift" in p and "id" in p for p in problems)
    caught_goods = any("Bad2.swift" in p and "goodsId" in p for p in problems)
    good_ok = not any("Good.swift" in p for p in problems)
    universal_ok = not any("Paged.swift" in p for p in problems)

    checks = [
        ("应报出 unionId 写成 id", caught_id),
        ("应报出 knapsackId 写成 goodsId", caught_goods),
        ("不应误报正确的参数", good_ok),
        ("不应把 pageNum 等通用键当成错误", universal_ok),
    ]

    ok = True
    for desc, passed in checks:
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        ok = ok and passed

    print()
    print("参数比对自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    extractor = load_extractor()
    if not extractor.BACKEND_APP.exists():
        print("⚠️ 未读取到后端源码,跳过参数比对")
        return 0

    backend: dict[str, set[str]] = {}
    for controller in sorted(extractor.BACKEND_APP.rglob("*Controller.java")):
        for full_path, _method, params in extractor.extract(controller):
            trimmed = re.sub(r"^/api/v1/", "", full_path).strip("/")
            backend.setdefault(trimmed, set()).update(params)

    calls = scan_calls()
    problems = check(calls, backend)

    for problem in problems:
        print("ERROR  " + problem)

    print()
    print(f"扫描 {len(calls)} 个调用点 / 后端 {len(backend)} 条接口:"
          f"参数名不匹配 {len(problems)} 条")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
