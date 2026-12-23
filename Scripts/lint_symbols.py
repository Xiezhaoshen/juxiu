#!/usr/bin/env python3
"""
Swift 符号级检查器。

`lint_swift.py` 只能查结构(括号/字符串/#if),查不出「引用了一个不存在的成员」。
但这类错误恰恰是手写代码最容易犯、编译器一抓就中的:
`API.Live.roomList` 写成 `API.Live.roomlist`、枚举 case 改了名没改调用方、
同一个类型在两个文件里各声明了一次……

没有 `swiftc` 的情况下,可以用「声明 vs 引用」的文本比对兜住大部分。

检查项:
  1. ERROR  顶层类型重复声明(编译器会报 invalid redeclaration)
  2. ERROR  `API.<分组>.<成员>` 引用了不存在的分组或成员
  3. WARN   对项目内自定义枚举的 `Enum.case` 引用找不到声明

用法:
  python Scripts/lint_symbols.py               # 检查整个工程
  python Scripts/lint_symbols.py --dump        # 打印索引结果
  python Scripts/lint_symbols.py --self-test   # 用合成样本验证检查器本身有效
"""

from __future__ import annotations

import re
import sys
import tempfile
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

DECL_RE = re.compile(
    r"^\s*(?:@\w+\s+)*"
    r"(?:public\s+|internal\s+|private\s+|fileprivate\s+|open\s+)?"
    r"(?:final\s+)?"
    r"(class|struct|enum|protocol|actor)\s+"
    r"([A-Z]\w*)"
)
EXT_RE = re.compile(r"^\s*extension\s+([A-Z]\w*)")

STATIC_RE = re.compile(r"^\s*(?:public\s+|internal\s+)?static\s+(?:let|var)\s+(\w+)")
CASE_RE = re.compile(r"^\s*case\s+([a-zA-Z_]\w*)")
VAR_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+|private\(set\)\s+|nonisolated\s+)*"
    r"(?:static\s+)?(?:let|var)\s+(\w+)"
)
FUNC_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+|static\s+|class\s+|nonisolated\s+|@objc\s+)*"
    r"func\s+(\w+)"
)

# 计算属性声明:`var name: Type {` —— 用于检查「声明了但没被读取」
VAR_DECL_RE = re.compile(
    r"^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+|private\(set\)\s+)*"
    r"var\s+(\w+)\s*:"
)


# --------------------------------------------------------------------------
# 词法:去掉注释与字符串
# --------------------------------------------------------------------------

def strip_comments(source: str) -> str:
    """
    只去注释,保留字符串(含插值)。

    为什么需要它:SwiftUI/UIKit 里大量属性用法写在字符串插值中
    —— `"\\(guild.memberCount) 成员"`。如果连字符串一起抹掉,
    这些真实用法就看不见了,「是否被引用」的判断会大面积误判。
    """
    out: list[str] = []
    i, n = 0, len(source)

    while i < n:
        # 行注释
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j == -1 else j
            out.append(" " * (j - i))
            i = j
            continue

        # 块注释(支持嵌套)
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

        # 字符串:原样保留(包括引号与插值)
        ch = source[i]
        if ch == '"':
            j = i + 1
            while j < n:
                if source[j] == "\\" and j + 1 < n and source[j + 1] == "(":
                    # 插值开始,跳过到配对的 `)`
                    depth = 1
                    j += 2
                    while j < n and depth > 0:
                        if source[j] == "(":
                            depth += 1
                        elif source[j] == ")":
                            depth -= 1
                        j += 1
                    continue
                if source[j] == "\\":
                    j += 2
                    continue
                if source[j] == '"':
                    j += 1
                    break
                if source[j] == "\n":
                    break
                j += 1
            out.append(source[i:j])
            i = j
            continue

        out.append(ch)
        i += 1

    return "".join(out)


def strip_code(source: str) -> str:
    """
    去注释 + 去字符串(结构检查用,括号统计不能受字符串干扰)。

    注意:它会把字符串插值里的内容一起抹掉 ——
    判断「某符号是否被引用」时**不要用它的输出**,改用 `strip_comments`。
    """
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


# --------------------------------------------------------------------------
# 解析
# --------------------------------------------------------------------------

@dataclass
class TypeInfo:
    name: str
    path: tuple[str, ...]
    file: Path
    line: int
    kind: str
    members: set[str] = field(default_factory=set)
    cases: set[str] = field(default_factory=set)
    # static let / static var 的出现行号。同名多次出现 = 重复声明(编译错误)。
    static_lines: dict[str, list[int]] = field(default_factory=dict)
    # 方法名(单独记,用于「声明了但没人调用」检查)
    funcs: set[str] = field(default_factory=set)
    # 计算属性名(用于「声明了但没被读取」检查)
    properties: set[str] = field(default_factory=set)


def parse_source(source: str, path: Path) -> list[TypeInfo]:
    clean = strip_code(source)
    types: list[TypeInfo] = []
    stack: list[TypeInfo] = []

    for lineno, raw in enumerate(clean.split("\n"), start=1):
        decl = DECL_RE.match(raw)
        ext = None if decl else EXT_RE.match(raw)

        if decl or ext:
            if decl:
                kind, name = decl.group(1), decl.group(2)
            else:
                kind, name = "extension", ext.group(1)

            parent_path = stack[-1].path if stack else ()
            info = TypeInfo(name=name, path=parent_path + (name,),
                            file=path, line=lineno, kind=kind)
            types.append(info)

            # extension 也要压栈 —— 否则里面的成员会被挂到外层作用域而丢失。
            # 这正是此前的 bug:所有 `extension Foo { ... }` 里的方法都没进符号表。
            opens = raw.count("{")
            closes = raw.count("}")
            for _ in range(opens):
                stack.append(info)
            for _ in range(closes):
                if stack:
                    stack.pop()
            continue

        if stack:
            current = stack[-1]
            m = CASE_RE.match(raw)
            if m:
                current.cases.add(m.group(1))
            else:
                m = STATIC_RE.match(raw)
                if m:
                    # 记录行号,用于发现「同一类型里有两个同名 static」——
                    # 那是编译器必报的 invalid redeclaration,
                    # 我在给 API.Guild 加成员时真的写重过一次。
                    current.static_lines.setdefault(m.group(1), []).append(lineno)

                m2 = VAR_RE.match(raw) or FUNC_RE.match(raw)
                if m2:
                    current.members.add(m2.group(1))

                func_match = FUNC_RE.match(raw)
                if func_match:
                    current.funcs.add(func_match.group(1))

                prop_match = VAR_DECL_RE.match(raw)
                if prop_match:
                    current.properties.add(prop_match.group(1))

        for _ in range(raw.count("{")):
            if stack:
                stack.append(stack[-1])
        for _ in range(raw.count("}")):
            if stack:
                stack.pop()

    return types


# --------------------------------------------------------------------------
# 检查
# --------------------------------------------------------------------------

@dataclass
class Problem:
    level: str
    file: Path
    line: int
    message: str


def collect_from_sources(sources: dict[Path, str]) -> tuple[list[Problem], list[TypeInfo]]:
    """纯函数版本:输入 {路径: 源码},输出问题列表。便于自检时喂合成样本。"""
    all_types: list[TypeInfo] = []
    stripped: dict[Path, str] = {}
    # 判断「是否被引用」用的文本:只去注释,**保留字符串插值**。
    # UI 里大量用法写在插值里(`"\(guild.memberCount) 成员"`),
    # 用 strip_code 的输出去判断会把这些真实用法判成未使用。
    usage: dict[Path, str] = {}

    for path, text in sources.items():
        stripped[path] = strip_code(text)
        usage[path] = strip_comments(text)
        all_types.extend(parse_source(text, path))

    problems: list[Problem] = []

    # 1. 顶层类型重复
    top_level: dict[str, list[TypeInfo]] = defaultdict(list)
    for t in all_types:
        if len(t.path) == 1 and t.kind != "extension":
            top_level[t.name].append(t)

    for name, infos in top_level.items():
        if len(infos) > 1:
            where = ", ".join(f"{i.file.name}:{i.line}" for i in infos)
            for info in infos:
                problems.append(Problem("ERROR", info.file, info.line,
                                        f"类型 {name} 重复声明 → {where}"))

    # 1b. 同一类型里重复的 static let / static var
    #
    # 这是编译器必报的 invalid redeclaration。给 `API.Guild` 加成员时
    # 我就把 `exitApply` 和 `handleExit` 各写了两遍 —— 当时没有任何检查发现。
    for t in all_types:
        for member_name, linenos in t.static_lines.items():
            if len(linenos) > 1:
                where = ", ".join(str(x) for x in linenos)
                problems.append(Problem(
                    "ERROR", t.file, linenos[1],
                    f"{t.name} 里 static `{member_name}` 重复声明(出现在第 {where} 行)"))

    # 2. API.<组>.<成员>
    api_groups: dict[str, set[str]] = {}
    for t in all_types:
        if len(t.path) == 2 and t.path[0] == "API":
            api_groups[t.path[1]] = t.members

    if api_groups:
        for path, clean in stripped.items():
            for lineno, line in enumerate(clean.split("\n"), start=1):
                for match in re.finditer(r"\bAPI\.(\w+)\.(\w+)", line):
                    group, member = match.group(1), match.group(2)
                    if group not in api_groups:
                        problems.append(Problem(
                            "ERROR", path, lineno,
                            f"API.{group} 不存在(有效分组:{', '.join(sorted(api_groups))})"))
                    elif member not in api_groups[group]:
                        problems.append(Problem(
                            "ERROR", path, lineno,
                            f"API.{group}.{member} 未声明(该分组有:{', '.join(sorted(api_groups[group]))})"))

    # 3. 自定义枚举 case
    #
    # Swift 会为协议遵循自动合成一批成员,它们没有显式声明,
    # 文本分析看不到。这些必须白名单跳过,否则就是误报 ——
    # 而误报比漏报更有害:人会开始习惯性忽略检查器输出。
    synthesized = {
        "allCases",        # CaseIterable
        "rawValue",        # RawRepresentable
        "init",            # 构造器
        "description",     # CustomStringConvertible
        "debugDescription",
        "hashValue",       # Hashable
        "hash",
        "self",
        "shared",          # 单例约定,通常已显式声明
        "none",            # Optional.none
        "some",
    }

    # 按名字合并:类型的成员来自它自己的声明 + 所有 extension。
    #
    # 只合并**项目里自己定义过**的类型。像 `extension UIColor { init(hex:) }`
    # 这种扩展系统类型的代码不能把 UIColor 拉进符号表 ——
    # 否则 `UIColor.white` 会被判成「成员不存在」,这是纯误报。
    defined_top_level = {
        t.name for t in all_types if len(t.path) == 1 and t.kind != "extension"
    }

    merged: dict[str, set[str]] = {}
    for t in all_types:
        if len(t.path) != 1:
            continue
        if t.kind == "extension" and t.name not in defined_top_level:
            continue
        bucket = merged.setdefault(t.name, set())
        bucket |= t.members
        bucket |= t.cases

    enums = {
        t.name: t
        for t in all_types
        if t.kind == "enum" and len(t.path) == 1 and t.cases
    }

    for path, clean in stripped.items():
        for lineno, line in enumerate(clean.split("\n"), start=1):
            # 3a. 枚举 case
            for name, info in enums.items():
                # 先做廉价的包含判断:绝大多数行不含某个类型名,
                # 避免为每个类型都对整行跑一次 re.finditer(类型数×行数会爆炸)。
                if name not in line:
                    continue
                # `(?<![\w.])` 很关键:否则 `API.Guild.list` 会被当成
                # `Guild.list` 来检查,产生一批误报。
                for match in re.finditer(rf"(?<![\w.]){name}\.(\w+)", line):
                    member = match.group(1)
                    if not member[0].islower() or member in synthesized:
                        continue
                    if member not in info.cases and member not in info.members:
                        problems.append(Problem("WARN", path, lineno,
                                                f"{name}.{member} 未找到声明"))

            # 3b. 项目内类型的静态成员引用(含 extension 合并后的)
            for name, members in merged.items():
                if not members:
                    continue
                if name not in line:
                    continue
                for match in re.finditer(rf"(?<![\w.]){name}\.(\w+)", line):
                    member = match.group(1)
                    if not member[0].islower() or member in synthesized:
                        continue
                    # 嵌套类型引用(`Type.Nested`)首字母大写,上面的 islower 已排除
                    if member not in members:
                        problems.append(Problem("WARN", path, lineno,
                                                f"{name}.{member} 未找到声明(可能是改名残留)"))

    # 4. 声明了但从未被引用的 API 常量
    #
    # 这类常量多半是「预留但还没用」,也偶尔是「改命名后忘了删旧的」。
    # 预留是合理行为,所以只报 WARN,并且对明确预留的项跳过 ——
    # 否则每次跑都是一片噪音,检查器就没人看了。
    all_text = "\n".join(usage.values())
    endpoints_file = next(
        (p for p in stripped if p.name == "Endpoints.swift"),
        None,
    )

    # 有意预留:后端有接口,但对应页面还没做。每条都要能说清「等哪个功能」。
    reserved = {
        "Live.roomChatList",        # 房间公屏历史,等公屏持久化
        "Live.roomDetailJudgment",  # 进房前预判(密码房),等私密房
        "Live.roomGiftList",        # 房间专属礼物,等礼物分类接口
        "Recharge.aliPay",          # iOS 不可用,仅作对照保留
        "Recharge.wxPay",           # 同上
        "Wallet.withdrawList",      # 等提现功能
        "Wallet.applyWithdraw",     # 同上
        "Dynamic.detail",           # 动态详情走列表数据,暂不需要单独请求
        "Dynamic.unlike",           # 等点赞(后端缺 add)
        "Goods.buy",                # 等商城
        "Goods.buyAndSend",         # 同上
        "Goods.home",               # 同上
        "Ranking.hourly",           # 等小时榜页面
        "Ranking.lastHourly",       # 同上
        "Guild.applyCount",         # 等未读数角标
        "Guild.forceExit",          # 等会长踢人 UI
        "Guild.invite",             # 等邀请成员 UI
        "Guild.records",            # 等公会流水页
        "Guild.removeMember",       # 等成员管理
        "Guild.rooms",              # 等公会房间列表
        "Guild.setAvatar",          # 等公会资料修改
        "Guild.setIsJoin",          # 同上
        "Guild.updateIntro",        # 同上
        "Message.unread",           # 等消息角标
        # 开播相关:客户端只做了观众端,主播开播必须真机
        "Live.release",             # 开播
        "Live.releaseJudgment",     # 开播前校验
        "Live.dissolve",            # 关播(主播端)
        "Live.homeTags",            # 首页标签(当前用 directTags/list)
        # 登录方式的备选,等相应对接
        "Account.loginByShowID",    # 靓号登录(后端已关闭该方式)
        "Account.phoneOneLogin",    # 一键登录(需阿里云 SDK)
        "Account.checkSmsCode",     # 客户端用登录接口一次性校验,不单独调
        "Account.verifyTeenager",   # 只用来校验青少年密码,当前流程用不到
        "Account.isFirstLogin",     # 首登引导页未做
    }

    api_constants = [
        (t.path[1], member)
        for t in all_types
        if len(t.path) == 2 and t.path[0] == "API"
        for member in sorted(t.members)
    ]
    if endpoints_file is not None:
        for group, member in api_constants:
            qualified = f"{group}.{member}"
            if qualified in reserved:
                continue
            if f"API.{group}.{member}" not in all_text:
                problems.append(Problem("WARN", endpoints_file, 0,
                                        f"API.{qualified} 声明后从未被引用(预留的话请加进 reserved)"))

    # 5. 服务方法声明了但从未被调用
    #
    # 这一类比「常量未使用」更危险:常量没引用只是浪费,而服务方法没被调用
    # 意味着**功能缺失** —— 心跳、退房通知就是这么漏掉的:
    # 方法写好了、路径核对过了,但页面上忘了调。
    #
    # 只查以 `Service` 结尾的类型(SeatService / GuildService / ...),
    # 它们的静态方法本就应该被页面调用;查其它类型会淹没在协议回调里。
    # 有意预留、暂未被调用的服务方法。每条都写清「等哪个功能」。
    reserved_funcs = {
        "GiftService.fetchBag",          # 背包礼物,等礼物面板的背包 Tab
        "GuildService.fetchDetail",      # 公会详情刷新,等「详情页下拉刷新」
        "RankingService.fetchRoom",      # 房间榜,等房间内榜单页
        "RankingService.fetchGuilds",    # 公会榜,等排行榜加 Tab
        "SeatService.switchSeat",        # 换麦,等麦位拖拽交互
        "LivePublishService.reopen",     # 重开上次房间,等开播流程完善后接
        "RealAuthService.confirm",       # 人脸核身 SDK 回调后调用,待集成慧眼 SDK
    }

    for t in all_types:
        if len(t.path) != 1 or not t.name.endswith("Service"):
            continue
        if t.kind not in ("enum", "struct", "class"):
            continue
        for fn in sorted(t.funcs):
            if fn in {"shared"}:
                continue
            if f"{t.name}.{fn}" in reserved_funcs:
                continue

            # 统计「调用」次数 = 出现次数 - 声明次数。
            # 不能只找 `.fn(` —— 同类型内部调用是裸的 `fn(...)`,没有点号,
            # 只找点号会产生大量误报(我第一版就是,15 条里 5 条是假的)。
            total = all_text.count(f"{fn}(")
            declarations = all_text.count(f"func {fn}(")
            if total - declarations <= 0:
                problems.append(Problem("WARN", t.file, t.line,
                                        f"{t.name}.{fn}() 声明后从未被调用"))

    # 6. 模型属性声明了但从未被读取
    #
    # 只查从 JSON 解析的模型(那些 `init(_ raw: JSONObject)` 的类型)——
    # 它们的字段是照后端猜的,很容易「解析了但页面没显示」。
    #
    # 判定很保守:只有 `.属性名` 在整个工程里**一次都没出现**才报。
    # 短名字(如 `id`、`name`)会被别处同名属性掩盖,所以这是漏报多的检查,
    # 但不会产生噪音 —— 对已有 300+ 测试的项目,安静比灵敏更重要。
    model_types = {
        t.name for t in all_types
        if len(t.path) == 1 and t.kind == "struct" and t.properties
    }
    # 有意预留、暂未在 UI 使用的模型字段。每条都写清「等哪个功能」。
    reserved_props = {
        "RoomSummary.anchorAvatar",   # 列表卡片暂未显示主播头像
        "RoomSummary.pullURL",        # 列表静音预览(需播放器池)
        "RoomDetail.pullURL",         # 房内走 RTC,不用 CDN 地址
        "RoomDetail.pushURL",         # 主播端旁路推流,等开播功能
        "GiftItem.isBigGift",         # 大礼物全屏横幅
        "GuildApplication.recordStatus",  # 审批列表暂不显示记录状态
        "Guild.totalIncome",          # 详情页只显示周/月流水
        "DynamicComment.isAuthor",    # 评论作者角标
        "SeatApplicant.appliedAt",    # 审批列表暂不显示申请时间
        "SeatModel.isCameraOn",       # 视频连麦时的摄像头状态(语音房用不到)
    }

    for t in all_types:
        if len(t.path) != 1 or t.name not in model_types:
            continue
        for prop in sorted(t.properties):
            if len(prop) <= 3:
                continue                      # id / age 之类,必然被别处用到
            if f"{t.name}.{prop}" in reserved_props:
                continue

            # 与函数检查同样的口径:出现次数 - 声明次数。
            # 只看 `.prop` 会把「同类型内部裸调用」和「局部变量」误判成未使用,
            # 第一版报了 42 条,其中一半是这样来的。
            total = all_text.count(prop)
            declarations = all_text.count(f"var {prop}:")
            if total - declarations <= 0:
                problems.append(Problem("WARN", t.file, t.line,
                                        f"{t.name}.{prop} 解析了但从未被读取"))

    return problems, all_types


def collect(paths: list[Path]) -> tuple[list[Problem], list[TypeInfo]]:
    sources = {p: p.read_text(encoding="utf-8", errors="replace") for p in paths}
    return collect_from_sources(sources)


# --------------------------------------------------------------------------
# 自检
# --------------------------------------------------------------------------

SELF_TEST_FILES = {
    "Endpoints.swift": """
enum API {
    enum Live {
        static let roomList = "direct/directSeeding/chatList"
        static let roomDetail = "direct/directSeeding/directDetail"
    }
    enum Account {
        static let login = "user/login"
    }
}
""",
    "GoodCaller.swift": """
enum Good {
    static func use() {
        _ = API.Live.roomList
        _ = API.Account.login
    }
}
""",
    "BadGroup.swift": """
enum BadGroup {
    static func use() {
        _ = API.Livee.roomList
    }
}
""",
    "BadMember.swift": """
enum BadMember {
    static func use() {
        _ = API.Live.roomlist
    }
}
""",
    "Dup1.swift": "struct Duplicated { let a = 1 }",
    "Dup2.swift": "struct Duplicated { let b = 2 }",
    "Synthesized.swift": """
enum SortedKind: Int, CaseIterable {
    case integral
    case diamond
}
enum UsesAllCases {
    static func use() {
        _ = SortedKind.allCases
        _ = SortedKind.integral
    }
}
""",
    # extension 里的成员必须进入符号表,否则下面这次调用会被误报
    "ExtensionBase.swift": """
enum ServiceBase {
    static func declaredInside() {}
}
""",
    "ExtensionBody.swift": """
extension ServiceBase {
    static func addedInExtension() {}
}
extension UIColor {
    convenience init(hex: UInt32) { self.init() }
}
""",
    # 三种情况都不应报警:
    #   1. 调用 extension 里补的成员
    #   2. `API.Guild.list` 不能被当成 `Guild.list`
    #   3. `UIColor.white` 是系统类型的成员,不该被检查
    "ExtensionCaller.swift": """
enum ExtensionCallerExample {
    static func use() {
        ServiceBase.addedInExtension()
        ServiceBase.declaredInside()
        _ = UIColor.white
    }
}

enum API {
    enum Guild {
        static let list = "union/union/unionList"
    }
}

enum APICaller {
    static func use() {
        _ = API.Guild.list
    }
}
""",
    # 真实问题:调用了不存在的成员,必须被抓到
    "MissingMember.swift": """
enum MissingMemberExample {
    static func use() {
        ServiceBase.renamedAndGone()
    }
}
""",
    # 真实问题:同一类型里 static 重复声明(编译错误)
    "DupStatic.swift": """
enum DupStaticExample {
    static let alpha = "a"
    static let beta = "b"
    static let alpha = "c"
}
""",
}


def self_test() -> int:
    # 全部在内存里构造,不落盘 —— 沙箱环境写临时目录会失败
    sources = {Path(name): content for name, content in SELF_TEST_FILES.items()}
    problems, _ = collect_from_sources(sources)

    found_group = any("API.Livee" in p.message for p in problems)
    found_member = any("API.Live.roomlist" in p.message for p in problems)
    found_dup = any("Duplicated" in p.message and p.level == "ERROR" for p in problems)
    false_positive = any(p.file.name == "GoodCaller.swift" for p in problems)
    all_cases_false_positive = any("SortedKind.allCases" in p.message for p in problems)

    # 新增的三类误报 + 一类真问题
    extension_call_false_positive = any(
        "ServiceBase.addedInExtension" in p.message for p in problems)
    api_prefix_false_positive = any(
        p.file.name == "ExtensionCaller.swift" and "Guild.list" in p.message for p in problems)
    system_type_false_positive = any("UIColor.white" in p.message for p in problems)
    missing_member_detected = any(
        "ServiceBase.renamedAndGone" in p.message for p in problems)
    dup_static_detected = any(
        "DupStaticExample" in p.message and "alpha" in p.message and p.level == "ERROR"
        for p in problems)

    checks = [
        ("应报出 API.Livee 分组不存在", found_group),
        ("应报出 API.Live.roomlist 成员不存在", found_member),
        ("应报出 Duplicated 重复声明", found_dup),
        ("不应误报正确的调用", not false_positive),
        ("不应误报 CaseIterable 合成的 allCases", not all_cases_false_positive),
        ("不应误报 extension 里补充的成员", not extension_call_false_positive),
        ("不应把 API.Guild.list 当成 Guild.list", not api_prefix_false_positive),
        ("不应检查系统类型 UIColor 的成员", not system_type_false_positive),
        ("应报出真正不存在的成员 ServiceBase.renamedAndGone", missing_member_detected),
        ("应报出同一类型里重复的 static", dup_static_detected),
    ]

    ok = True
    for desc, passed in checks:
        print(("  PASS  " if passed else "  FAIL  ") + desc)
        ok = ok and passed

    if not ok:
        print("\n检出明细:")
        for p in problems:
            print(f"  {p.level} {p.file.name}:{p.line} {p.message}")

    print()
    print("自检" + ("通过" if ok else "未通过"))
    return 0 if ok else 1


# --------------------------------------------------------------------------

def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()

    root = Path(__file__).resolve().parent.parent
    files = [f for f in sorted(root.rglob("*.swift")) if "build/" not in str(f)]

    if not files:
        print("没有找到 .swift 文件")
        return 0

    problems, all_types = collect(files)

    for p in problems:
        rel = p.file.relative_to(root) if p.file.is_relative_to(root) else p.file
        print(f"{p.level:5} {rel}:{p.line}  {p.message}")

    errors = sum(1 for p in problems if p.level == "ERROR")
    warns = sum(1 for p in problems if p.level == "WARN")

    print()
    print(f"分析 {len(files)} 个文件 / {len(all_types)} 个类型声明:ERROR {errors},WARN {warns}")

    if "--dump" in argv:
        print("\nAPI 分组:")
        for t in all_types:
            if len(t.path) == 2 and t.path[0] == "API":
                print(f"  API.{t.path[1]}: {len(t.members)} 个成员")
        print("\n顶层类型:")
        names = sorted({t.name for t in all_types if len(t.path) == 1})
        print("  " + ", ".join(names))

    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
