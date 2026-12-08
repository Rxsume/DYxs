#!/usr/bin/env python3
"""把 src/elm_auto_task.js 生成为 src/elm_auto_task_js.h（ObjC 字符串常量）。

为什么需要这一步：巨魔插件是裸 dylib，没有资源包可随包带 JS 文件，
tweak 只能在代码里嵌一份 JS 字符串。src/elm_auto_task.js 是唯一
可读的源文件；本脚本把它逐行转成相邻字符串字面量拼成的 NSString
常量，提交进仓库。改完 .js 后必须重跑本脚本再提交，否则两者会漂移。

用法（仓库根目录）：
    python3 tools/embed_js.py          # 重新生成 src/elm_auto_task_js.h
    python3 tools/embed_js.py --check  # 只校验：头文件解码后与 .js 字节一致

零网络、只读写本仓库文件。
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JS_PATH = ROOT / "src" / "elm_auto_task.js"
H_PATH = ROOT / "src" / "elm_auto_task_js.h"

HEADER = """\
// elm_auto_task_js.h —— 自动生成，勿手改。
// 来源：src/elm_auto_task.js（唯一可读源文件）
// 生成：python3 tools/embed_js.py
// 校验：python3 tools/embed_js.py --check
// 内容与 .js 逐字节一致（每行一个字符串字面量，\\n 保留原换行）。

static NSString * const kElmAutoTaskJS =
"""


def js_to_objc_literal(js_text: str) -> str:
    lines = js_text.split("\n")
    out = [HEADER]
    for line in lines:
        esc = line.replace("\\", "\\\\").replace('"', '\\"')
        out.append('@"' + esc + '\\n"\n')
    out.append(";\n")
    return "".join(out)


def objc_literal_to_js(h_text: str) -> str:
    body = []
    in_block = False
    for line in h_text.split("\n"):
        s = line.strip()
        if s.startswith("static NSString"):
            in_block = True
            continue
        if in_block:
            if s == ";":
                break
            m = re.match(r'^@"(.*)\\n"$', s)
            if not m:
                raise ValueError(f"无法解析的行：{line!r}")
            body.append(m.group(1).replace('\\"', '"').replace("\\\\", "\\"))
    # 每行字面量贡献「行内容 + \n」；js 以换行结尾时 split 出的末尾空串
    # 经 join 正好还原末尾换行，不再补。
    return "\n".join(body)


def main() -> int:
    js_text = JS_PATH.read_text(encoding="utf-8")
    if sys.argv[1:] == ["--check"]:
        h_text = H_PATH.read_text(encoding="utf-8")
        decoded = objc_literal_to_js(h_text)
        if decoded == js_text:
            print(f"OK: {H_PATH.name} 与 {JS_PATH.name} 字节一致（{len(js_text)} 字节）")
            return 0
        print(f"MISMATCH: {H_PATH.name} 与 {JS_PATH.name} 不一致，请重跑 tools/embed_js.py")
        return 1
    H_PATH.write_text(js_to_objc_literal(js_text), encoding="utf-8")
    print(f"已生成 {H_PATH}（{len(js_text)} 字节 JS）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
