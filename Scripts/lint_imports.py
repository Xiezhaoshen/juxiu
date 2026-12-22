#!/usr/bin/env python3
"""
Swift 模块导入检查器。

没有编译器时最容易成片出现的错误是 `cannot find type 'X' in scope` ——
原因通常只有两个:
  1. 用了某个框架的符号但忘了 `import`
  2. `import` 的模块名拼错了(如 `import UIKIt`)

这两类都可以用「符号 → 所属模块」的映射静态发现。

设计取舍:只检查**含义明确**的符号。
像 `Product`、`Transaction` 这种在业务代码里随处可见的词不纳入,
否则会产生大量误报 —— 而误报会让检查器失去价值。

用法:
  python Scripts/lint_imports.py
  python Scripts/lint_imports.py --self-test
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

# 符号 → 必需模块
MODULE_SYMBOLS: dict[str, list[str]] = {
    "UIKit": [
        "UIView", "UIViewController", "UILabel", "UIButton", "UIImageView",
        "UIImage", "UIColor", "UIFont", "UIScrollView", "UITableView",
        "UICollectionView", "UICollectionViewFlowLayout", "UITableViewCell",
        "UICollectionViewCell", "UIStackView", "UITextField", "UISearchBar",
        "UISegmentedControl", "UIProgressView", "UIAlertController",
        "UIAlertAction", "UITabBarController", "UINavigationController",
        "UIActivityIndicatorView", "UIPanGestureRecognizer",
        "UILongPressGestureRecognizer", "UITapGestureRecognizer",
        "UIApplication", "UIWindow", "UIWindowScene", "UIScene",
        "UISceneSession", "UISceneConfiguration", "UIResponder",
        "UIWindowSceneDelegate", "UIPasteboard", "UIDevice", "UIScreen",
        "UISwitch", "UISlider", "UIStepper", "UIWebView", "UIRefreshControl",
        "UIKeyboardType", "UIStatusBarStyle", "UIUserInterfaceStyle",
        "UIBackgroundModes",
    ],
    "UserNotifications": [
        "UNUserNotificationCenter", "UNUserNotificationCenterDelegate",
        "UNNotification", "UNNotificationResponse",
        "UNNotificationPresentationOptions",
    ],
    "AuthenticationServices": [
        "ASAuthorizationController", "ASAuthorizationControllerDelegate",
        "ASAuthorizationControllerPresentationContextProviding",
        "ASAuthorizationAppleIDProvider", "ASAuthorizationAppleIDButton",
        "ASAuthorizationAppleIDCredential", "ASAuthorization", "ASPresentationAnchor",
        "ASAuthorizationError",
    ],
    "CryptoKit": ["SHA256"],
    "Security": [
        "SecRandomCopyBytes", "SecItemCopyMatching", "SecItemAdd",
        "SecItemUpdate", "SecItemDelete", "kSecClass", "kSecAttrService",
        "kSecAttrAccount", "kSecReturnData", "kSecMatchLimit", "kSecValueData",
        "kSecAttrAccessible", "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly",
        "errSecSuccess", "errSecItemNotFound",
    ],
    "AVFoundation": ["AVAudioSession", "AVPlayer", "AVURLAsset", "AVCaptureSession"],
    "AVKit": ["AVPlayerViewController"],
    "CoreLocation": [
        "CLLocationManager", "CLLocation", "CLGeocoder", "CLPlacemark",
        "CLAuthorizationStatus",
    ],
    "PhotosUI": ["PHPickerViewController", "PHPickerConfiguration", "PHPickerResult"],
    "WebKit": ["WKWebView", "WKScriptMessageHandler", "WKWebViewConfiguration"],
}

# 传递依赖:`import UIKit` 同时带来 Foundation
TRANSITIVE: dict[str, set[str]] = {
    "UIKit": {"Foundation"},
    "UserNotifications": {"Foundation"},
    "AuthenticationServices": {"Foundation", "UIKit"},
    "AVFoundation": {"Foundation"},
    "AVKit": {"Foundation", "UIKit", "AVFoundation"},
    "CoreLocation": {"Foundation"},
    "WebKit": {"Foundation", "UIKit"},
    "CoreImage": {"Foundation"},
    "Security": {"Foundation"},
    "CryptoKit": {"Foundation"},
    "StoreKit": {"Foundation"},
    "Combine": {"Foundation"},
    "PhotosUI": {"Foundation", "UIKit"},
}

KNOWN_MODULES = set(MODULE_SYMBOLS) | {
    "Foundation", "UIKit", "StoreKit", "Combine", "CoreGraphics", "CoreImage",
    "CoreLocation", "AVKit", "os", "os.log", "PhotosUI",
    # 测试相关
    "XCTest",
    # 本项目自身的模块(测试里 `@testable import`)
    "JuxiuLive",
    # 第三方(带 canImport 保护)
    "TXLiteAVSDK_TRTC", "ImSDK_Plus", "TXIMSDK_Plus_iOS", "SVGAPlayer",
    "QGVAPLayer",
}


@dataclass
class Problem:
    level: str
    file: Path
    line: int
    message: str


def strip_code(source: str) -> str:
    """去掉注释与字符串内容,保留换行。"""
    out: list[str] = []
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j == -1 else j
            out.append(" " * (j - i))
            i = j
            continue
        if source.startswith("/*", i):
            depth, j = 1, i + 2
            while j < n and depth > 0:
                if source.startswith("/*", j):
                    depth += 1
                    j += 2
                elif source.startswith("*/", j):
                    depth -= 1
                    j += 2
                else:
                    j += 1
            out.append("".join("\n" if c == "\n" else " " for c in source[i:j]))
            i = j
            continue
        if source.startswith('"""', i):
            j = source.find('"""', i + 3)
            j = n if j == -1 else j + 3
            out.append("".join("\n" if c == "\n" else " " for c in source[i:j]))
            i = j
            continue
        ch = source[i]
        if ch == '"':
            j = i + 1
            while j < n:
                if source[j] == "\\":
                    j += 2
                    continue
                if source[j] == '"':
                    j += 1
                    break
                if source[j] == "\n":
                    break
                j += 1
            out.append("".join("\n" if c == "\n" else " " for c in source[i:j]))
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


IMPORT_RE = re.compile(r"^\s*(?:@\w+\s+)?import\s+([A-Za-z_][\w.]*)", re.MULTILINE)


def check_source(path: Path, source: str) -> list[Problem]:
    clean = strip_code(source)
    problems: list[Problem] = []

    imports = set(IMPORT_RE.findall(clean))

    # 1. 拼错的模块名
    for module in imports:
        base = module.split(".")[0]
        if base not in KNOWN_MODULES:
            problems.append(Problem("ERROR", path, 1,
                                    f"import 了未知模块 `{module}`(拼写错误?)"))

    # 2. 展开传递依赖
    available = set(imports)
    for module in list(imports):
        available |= TRANSITIVE.get(module, set())

    # 3. 使用了但没导入
    for module, symbols in MODULE_SYMBOLS.items():
        if module in available:
            continue
        for symbol in symbols:
            pattern = re.compile(rf"(?<![\w.]){re.escape(symbol)}(?![\w])")
            match = pattern.search(clean)
            if not match:
                continue
            line = clean.count("\n", 0, match.start()) + 1
            problems.append(Problem("ERROR", path, line,
                                    f"使用了 `{symbol}`,但缺少 `import {module}`"))
            break  # 每个模块每个文件只报一次,避免刷屏

    return problems


# --------------------------------------------------------------------------
# 自检
# --------------------------------------------------------------------------

SELF_TEST: dict[str, str] = {
    # 正确:UIKit 已导入
    "GoodUIKit.swift": """
import UIKit

final class GoodView: UIView {
    let label = UILabel()
    let color = UIColor.white
}
""",
    # 错误:用了 UIView 但没导入 UIKit
    "MissingUIKit.swift": """
import Foundation

final class BadView {
    func make() -> UIView { UIView() }
}
""",
    # 错误:模块名拼错
    "TypoImport.swift": """
import UIKIt

final class Whatever {}
""",
    # 正确:UserNotifications 已导入
    "GoodNotify.swift": """
import UserNotifications

final class Notifier {
    func request() {
        UNUserNotificationCenter.current()
    }
}
""",
    # 错误:用了 Security 的符号但没导入
    "MissingSecurity.swift": """
import Foundation

enum Keychain {
    static func random() {
        var byte: UInt8 = 0
        _ = SecRandomCopyBytes(kSecRandomDefault, 1, &byte)
    }
}
""",
    # 正确:Foundation 不需要额外导入任何东西
    "PlainFoundation.swift": """
import Foundation

enum Plain {
    static let name = "x"
}
""",
}


def self_test() -> int:
    problems: list[Problem] = []
    for name, source in SELF_TEST.items():
        problems.extend(check_source(Path(name), source))

    messages = [(p.file.name, p.message) for p in problems]

    def has(filename: str, keyword: str) -> bool:
        return any(f == filename and keyword in m for f, m in messages)

    checks = [
        ("不应误报已正确导入 UIKit 的文件",
         not any(f == "GoodUIKit.swift" for f, _ in messages)),
        ("应报出缺少 import UIKit", has("MissingUIKit.swift", "import UIKit")),
        ("应报出模块名拼写错误", has("TypoImport.swift", "未知模块")),
        ("不应误报已正确导入 UserNotifications 的文件",
         not any(f == "GoodNotify.swift" for f, _ in messages)),
        ("应报出缺少 import Security", has("MissingSecurity.swift", "import Security")),
        ("不应误报只用 Foundation 的文件",
         not any(f == "PlainFoundation.swift" for f, _ in messages)),
    ]

    ok = True
    for desc, passed in checks:
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        ok = ok and passed

    if not ok:
        print("\n检出明细:")
        for f, m in messages:
            print(f"  {f}: {m}")

    print()
    print("导入检查自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    root = Path(__file__).resolve().parent.parent
    files = [f for f in sorted(root.rglob("*.swift")) if "build/" not in str(f)]

    problems: list[Problem] = []
    for path in files:
        problems.extend(check_source(path, path.read_text(encoding="utf-8", errors="replace")))

    for p in problems:
        rel = p.file.relative_to(root) if p.file.is_relative_to(root) else p.file
        print(f"{p.level:5} {rel}:{p.line}  {p.message}")

    errors = sum(1 for p in problems if p.level == "ERROR")
    print()
    print(f"检查 {len(files)} 个文件:ERROR {errors}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
