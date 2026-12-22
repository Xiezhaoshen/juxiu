#!/usr/bin/env python3
"""
从后端源码提取「接口路径 → 参数名」,用于核对客户端传参。

背景:iOS 端的接口路径可以从 Android 的 `BaseRequestApi` 抄,
但**参数名抄不到** —— 只能从后端 Controller 的签名里读。
猜错的后果是「接口 404」或「参数为空导致业务失败」,
而这类错误静态检查完全不覆盖。

用法:
  python Scripts/extract_api_params.py                 # 打印全部
  python Scripts/extract_api_params.py RestUnion       # 只看包含关键字的 Controller
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

BACKEND_APP = Path(
    r"D:\mu\化州源码 (2)\化州源码 (2)\化州源码\后台源码\zhongben-web\zhongben-app\src\main\java"
)

MAPPING_RE = re.compile(
    r'@(Get|Post|Put|Delete)Mapping\s*\(\s*(?:value\s*=\s*)?"([^"]+)"'
)
CLASS_MAPPING_RE = re.compile(
    r'@RequestMapping\s*\(\s*(?:value\s*=\s*)?"([^"]+)"'
)

# 返回类型里会出现泛型与通配符(`RestResult<?>`),字符类必须把它们都包含进去
METHOD_RE = re.compile(
    r"public\s+[\w<>?,\s\.\[\]]+?\s+(\w+)\s*\(",
    re.MULTILINE,
)


def extract(path: Path) -> list[tuple[str, str, list[str]]]:
    text = path.read_text(encoding="utf-8", errors="replace")

    # 去注释,避免被注释掉的接口干扰
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    text = re.sub(r"^\s*//.*$", "", text, flags=re.MULTILINE)

    class_match = CLASS_MAPPING_RE.search(text)
    prefix = class_match.group(1) if class_match else ""

    results: list[tuple[str, str, list[str]]] = []

    for mapping in MAPPING_RE.finditer(text):
        method_path = mapping.group(2)
        tail = text[mapping.end(): mapping.end() + 1200]

        sig = METHOD_RE.search(tail)
        if not sig:
            continue
        method_name = sig.group(1)

        # 取括号内的参数列表(支持嵌套括号)
        start = sig.end()
        depth = 1
        i = start
        while i < len(tail) and depth > 0:
            if tail[i] == "(":
                depth += 1
            elif tail[i] == ")":
                depth -= 1
            i += 1
        params_text = tail[start: i - 1]

        params: list[str] = []
        for part in split_params(params_text):
            name = param_name(part)
            if name:
                params.append(name)

        full = (prefix.rstrip("/") + "/" + method_path.lstrip("/")).replace("//", "/")
        results.append((full, method_name, params))

    return results


def split_params(text: str) -> list[str]:
    parts: list[str] = []
    depth = 0
    buf = ""
    for ch in text:
        if ch in "([{<":
            depth += 1
        elif ch in ")]}>":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(buf)
            buf = ""
        else:
            buf += ch
    if buf.strip():
        parts.append(buf)
    return parts


def param_name(part: str) -> str | None:
    part = part.strip()
    if not part:
        return None

    # @RequestParam(name = "x") String foo —— 直接用声明的名字
    m = re.search(r'@RequestParam\(\s*(?:name\s*=\s*|value\s*=\s*)?"([^"]+)"', part)
    if m:
        return m.group(1)

    # @ModelAttribute("x") String foo —— 由 token 注入,不是请求参数
    if "@ModelAttribute" in part:
        return None

    cleaned = re.sub(r"@\w+(\([^)]*\))?", "", part).strip()
    tokens = re.findall(r"[A-Za-z_]\w*", cleaned)

    # 形如 `String unionId` / `UnionDTO unionDto` / `List<String> ids`
    # 最后一个标识符就是变量名
    if len(tokens) < 2:
        return None
    return tokens[-1]


def main(argv: list[str]) -> int:
    keyword = argv[1] if len(argv) > 1 else None

    if not BACKEND_APP.exists():
        print(f"后端源码路径不存在: {BACKEND_APP}")
        return 2

    total = 0
    for path in sorted(BACKEND_APP.rglob("*Controller.java")):
        if keyword and keyword.lower() not in path.name.lower():
            continue

        rows = extract(path)
        if not rows:
            continue

        print(f"===== {path.name} =====")
        for full_path, method_name, params in rows:
            total += 1
            print(f"  {full_path}")
            print(f"      {method_name}({', '.join(params) if params else '无参数'})")
        print()

    print(f"共提取 {total} 个接口")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
