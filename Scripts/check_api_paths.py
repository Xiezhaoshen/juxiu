#!/usr/bin/env python3
"""
客户端接口路径 vs 后端真实路径 —— 全量比对。

背景:上一轮人工核对时发现 `live/directSeeding/*` 整组不存在(6 个核心房间操作全 404)。
人工核对不可持续,而且每加一个接口就要重做一遍。这个脚本把那次核对自动化。

原理:
  1. 从后端 Controller 提取所有 `@RequestMapping` / `@PostMapping` 路径(448 个)
  2. 从客户端 Swift 源码提取所有接口路径字符串
  3. 求差集 —— 客户端调用了但后端不存在的路径

允许清单(ALLOWED_MISSING)用于登记「有意新增、后端尚未实现」的路径,
每一条都必须写清原因。

用法:
  python Scripts/check_api_paths.py
  python Scripts/check_api_paths.py --self-test
"""

from __future__ import annotations

import importlib.util
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent

# 有意新增、后端尚未实现的路径。每条都必须说明原因。
ALLOWED_MISSING: dict[str, str] = {
    "user/device/register": "推送设备绑定,后端待新增(见 backend-patch/PATCHES.md 3.2)",
    "config/clientConfig": "客户端能力开关,后端待新增(替代 isIosRacking)",
}

# 客户端路径所在的文件(接口常量集中在这里)
ENDPOINT_FILES = [
    ROOT / "Core" / "Network" / "Endpoints.swift",
]

# 这些字符串明显不是接口路径,跳过
SKIP_PREFIXES = ("http://", "https://", "hzyy://", "juxiulive://", "#", "juxiu.")


def load_extractor():
    spec = importlib.util.spec_from_file_location("extract_api_params", HERE / "extract_api_params.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def backend_paths(extractor) -> set[str]:
    backend_root = extractor.BACKEND_APP
    if not backend_root.exists():
        return set()

    paths: set[str] = set()
    for controller in sorted(backend_root.rglob("*Controller.java")):
        for full_path, _method, _params in extractor.extract(controller):
            # 去掉 /api/v1/ 前缀,与客户端常量对齐
            trimmed = re.sub(r"^/api/v1/", "", full_path)
            paths.add(trimmed.strip("/"))
    return paths


CONST_RE = re.compile(r'static\s+let\s+(\w+)\s*=\s*"([^"]+)"')
# 散落在服务里的硬编码路径:`Endpoint(path: "xxx"` 或 `path: "xxx"`
LITERAL_PATH_RE = re.compile(r'path:\s*"([^"/]+/[^"]*)"')


def client_paths() -> list[tuple[str, str, int]]:
    """返回 (常量名或 <literal>, 路径, 行号)"""
    results: list[tuple[str, str, int]] = []

    # 1. Endpoints.swift 里的常量
    for path in ENDPOINT_FILES:
        if not path.exists():
            continue
        for lineno, line in enumerate(path.read_text(encoding="utf-8").split("\n"), start=1):
            match = CONST_RE.search(line)
            if not match:
                continue
            name, value = match.group(1), match.group(2)
            if value.startswith(SKIP_PREFIXES) or "/" not in value:
                continue
            results.append((name, value.strip("/"), lineno))

    # 2. 其它文件里的硬编码路径
    #
    # 之前只扫 Endpoints.swift,于是 `SeatService` 里那批硬编码路径
    # 完全没被校验 —— 那正是最危险的地方(它们本来就是手写的)。
    for swift in sorted(ROOT.rglob("*.swift")):
        if "build/" in str(swift):
            continue
        if swift in ENDPOINT_FILES:
            continue
        text = swift.read_text(encoding="utf-8", errors="replace")
        for lineno, line in enumerate(text.split("\n"), start=1):
            for match in LITERAL_PATH_RE.finditer(line):
                value = match.group(1).strip("/")
                if value.startswith(SKIP_PREFIXES):
                    continue
                rel = swift.relative_to(ROOT)
                results.append((f"<{rel}>", value, lineno))

    return results


def check(client: list[tuple[str, str, int]], backend: set[str]) -> list[str]:
    problems: list[str] = []
    for name, value, lineno in client:
        if value in backend:
            continue
        if value in ALLOWED_MISSING:
            continue
        problems.append(f"Endpoints.swift:{lineno}  {name} = \"{value}\" —— 后端不存在此路径")
    return problems


# --------------------------------------------------------------------------
# 自检
# --------------------------------------------------------------------------

def self_test() -> int:
    backend = {
        "user/login",
        "direct/directSeeding/barleyList",
        "union/unionUser/unionUserList",
    }
    client = [
        ("login", "user/login", 10),
        ("seatList", "direct/directSeeding/barleyList", 20),
        ("badPath", "live/directSeeding/userSeat", 30),      # 应被抓到
        ("allowed", "user/device/register", 40),             # 允许清单
        ("badUnion", "union/union/unionUserList", 50),       # 应被抓到
    ]

    problems = check(client, backend)

    caught_bad_path = any("live/directSeeding/userSeat" in p for p in problems)
    caught_bad_union = any("union/union/unionUserList" in p for p in problems)
    allowed_ok = not any("user/device/register" in p for p in problems)
    good_ok = not any("user/login" in p for p in problems)

    checks = [
        ("应报出不存在的 live/ 路径", caught_bad_path),
        ("应报出错误的 union 成员路径", caught_bad_union),
        ("不应报允许清单里的路径", allowed_ok),
        ("不应误报正确的路径", good_ok),
    ]

    ok = True
    for desc, passed in checks:
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        ok = ok and passed

    print()
    print("路径比对自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    extractor = load_extractor()
    backend = backend_paths(extractor)

    if not backend:
        print("⚠️ 未读取到后端源码,跳过比对")
        return 0

    client = client_paths()
    problems = check(client, backend)

    for problem in problems:
        print("ERROR  " + problem)

    print()
    print(f"后端 {len(backend)} 条路径 / 客户端 {len(client)} 条路径:"
          f"不匹配 {len(problems)} 条(允许清单 {len(ALLOWED_MISSING)} 条)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
