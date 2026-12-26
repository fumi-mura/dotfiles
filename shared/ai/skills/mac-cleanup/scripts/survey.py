#!/usr/bin/env python3
"""Mac の CPU・メモリ・ストレージを調べる。読み取り専用で、削除や終了は行わない。

survey.py metrics FILE           いまの数値を FILE に書く
survey.py compare BEFORE AFTER   2つの数値を表で比べる
survey.py memory                 アプリごとのメモリ、AI のセッション、起動中のシミュレーター
survey.py storage                開発用のキャッシュの容量
survey.py projects [DIR]         作り直せるビルドなどの容量と、中にある残すもの
"""
import argparse
import collections
import concurrent.futures
import json
import os
import re
import subprocess
import time

HOME = os.path.expanduser("~")
GB = 1024 ** 3
BUILD_DIRS = {"node_modules", ".build", "build", "DerivedData", ".terraform", ".next", ".venv", "target"}
KEEP = re.compile(r"(\.ipa|\.dmg|\.app|\.xcarchive|\.dSYM|\.dSYM\.zip|\.tfstate|^models|^TestResults)$")
CACHES = [
    "~/.npm/_cacache", "~/.cache/uv", "~/Library/Caches/Homebrew", "~/Library/Caches/org.swift.swiftpm",
    "~/Library/Caches/ms-playwright", "~/.cache/huggingface", "~/.ollama", "~/.gradle/caches", "~/.cargo/registry",
    "~/Library/Developer/Xcode/DerivedData", "~/Library/Developer/Xcode/Archives",
    "~/Library/Developer/Xcode/iOS DeviceSupport", "~/Library/Developer/CoreSimulator/Devices",
    "~/.claude/projects", "~/.claude/jobs", "~/.codex/sessions", "~/.Trash", "~/Downloads",
]


def run(*command, timeout=50):
    try:
        return subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def find(pattern, text):
    match = re.search(pattern, text)
    return float(match.group(1)) if match else None


def metrics():
    cpu = re.findall(r"([\d.]+)% idle", run("top", "-l", "3", "-n", "0", "-s", "2"))
    pages = find(r"occupied by compressor:\s+(\d+)", run("vm_stat"))
    swap = find(r"used = ([\d.]+)M", run("sysctl", "-n", "vm.swapusage"))
    disk = run("df", "-k", "/System/Volumes/Data").splitlines()[-1].split()
    return {
        # top の1回目は起動時からの平均なので使わない
        "cpu_idle": sum(map(float, cpu[1:])) / len(cpu[1:]) if len(cpu) > 1 else None,
        "mem_free": find(r"free percentage: (\d+)", run("memory_pressure", "-Q")),
        "compressed": pages * os.sysconf("SC_PAGE_SIZE") if pages is not None else None,
        "swap": swap * 1024 ** 2 if swap is not None else None,
        "disk_free": int(disk[3]) * 1024,
        "disk_used": int(disk[4].rstrip("%")),
    }


def compare(before, after):
    rows = [
        ("CPU の空き", "cpu_idle", lambda v: f"{v:.1f}%", lambda d: f"{d:+.1f}pt"),
        ("メモリの空き", "mem_free", lambda v: f"{v:.0f}%", lambda d: f"{d:+.0f}pt"),
        ("圧縮メモリ", "compressed", gb, lambda d: f"{d / GB:+.1f}GB"),
        ("スワップ使用量", "swap", gb, lambda d: f"{d / GB:+.1f}GB"),
        ("ストレージの空き", "disk_free", gb, lambda d: f"{d / GB:+.1f}GB"),
        ("ストレージ使用率", "disk_used", lambda v: f"{v:.0f}%", lambda d: f"{d:+.0f}pt"),
    ]
    print("| | 前 | 後 | 差 |\n|---|---|---|---|")
    for label, key, show, delta in rows:
        a, b = before.get(key), after.get(key)
        if a is None or b is None:
            print(f"| {label} | {'不明' if a is None else show(a)} | {'不明' if b is None else show(b)} | - |")
        else:
            print(f"| {label} | {show(a)} | {show(b)} | {delta(b - a)} |")


def gb(size):
    return f"{size / GB:.1f}GB"


def short(path):
    return "~" + path[len(HOME):] if path.startswith(HOME + "/") else path


def sizes(paths):
    def measure(path):
        out = run("du", "-skx", path)
        return path, int(out.split()[0]) * 1024 if out else None
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        found = list(pool.map(measure, paths))
    return sorted(found, key=lambda item: -(item[1] or float("inf")))


def open_files():
    return [line[1:] for line in run("lsof", "-n", "-P", "-Fn").splitlines() if line.startswith("n/")]


def in_use(path, opened):
    return "使用中" if any(name == path or name.startswith(path + "/") for name in opened) else ""


def memory():
    paths = {}
    for line in run("ps", "-Axo", "pid=,comm=").splitlines():
        pid, _, command = line.strip().partition(" ")
        paths[pid] = command.strip()
    if not paths:
        print("ps を実行できない（サンドボックスの外で実行する）")
        return
    total, count = collections.Counter(), collections.Counter()
    units = {"K": 1024, "M": 1024 ** 2, "G": GB, "B": 1}
    for line in run("top", "-l", "1", "-n", "2000", "-stats", "pid,mem").splitlines():
        match = re.match(r"(\d+)\*?\s+([\d.]+)([BKMG])", line.strip())
        if match and match.group(1) in paths:
            command = paths[match.group(1)]
            app = re.search(r"/([^/]+)\.(?:app|simruntime)/", command)
            name = app.group(1) if app else os.path.basename(command)
            total[name] += float(match.group(2)) * units[match.group(3)]
            count[name] += 1
    print("| アプリ | プロセス | メモリ（圧縮と重複を含む目安） |\n|---|---|---|")
    for name, size in total.most_common(12):
        print(f"| {name} | {count[name]} | {gb(size)} |")

    print("\n| AI のセッション | 起動してから | 場所 |\n|---|---|---|")
    for pid, command in paths.items():
        if re.fullmatch(r"claude(\.exe)?|codex|gemini", os.path.basename(command)):
            tty, _, elapsed = run("ps", "-o", "tty=,etime=", "-p", pid).strip().partition(" ")
            if tty not in ("", "??"):
                cwd = re.search(r"^n(.+)$", run("lsof", "-a", "-p", pid, "-d", "cwd", "-Fn"), re.M)
                print(f"| {os.path.basename(command)} {pid} | {elapsed.strip()} | {short(cwd.group(1)) if cwd else '?'} |")

    booted = re.findall(r"^\s+(.+\(Booted\))", run("xcrun", "simctl", "list", "devices"), re.M)
    print("\n起動中のシミュレーター: " + ("、".join(booted) or "なし"))


def storage(min_mb):
    paths = {os.path.expanduser(path) for path in CACHES}
    root = os.path.join(HOME, "Library/Caches")
    for name in os.listdir(root):
        path = os.path.join(root, name)
        if os.path.isdir(path) and not os.path.islink(path):
            paths.add(path)
    opened = open_files()
    print("| 場所 | 容量 | 状態 |\n|---|---|---|")
    unreadable = []
    for path, size in sizes([p for p in sorted(paths) if os.path.isdir(p)]):
        if size is None:
            unreadable.append(short(path))
        elif size >= min_mb * 1024 ** 2:
            print(f"| {short(path)} | {gb(size)} | {in_use(path, opened)} |")
    if unreadable:
        named = [path for path in unreadable if not path.startswith("~/Library/Caches/")]
        print(f"\n権限などで測れなかった場所: {len(unreadable)}件 {'、'.join(named)}")


def kept(path):
    names = []
    for root, dirs, files in os.walk(path):
        depth = root[len(path):].count("/")
        names += [os.path.relpath(os.path.join(root, n), path) for n in dirs + files if KEEP.search(n)]
        dirs[:] = [d for d in dirs if not KEEP.search(d)] if depth < 1 else []
    return names


def projects(root, min_mb):
    root = os.path.abspath(root)
    targets = []
    for path, dirs, _ in os.walk(root):
        targets += [os.path.join(path, d) for d in dirs if d in BUILD_DIRS and not os.path.islink(os.path.join(path, d))]
        shallow = path[len(root):].count("/") < 6
        dirs[:] = [d for d in dirs if d not in BUILD_DIRS and d != ".git"] if shallow else []
    opened = open_files()
    print("| 場所 | 容量 | 最後のコミット | 状態 | 中にある残すもの |\n|---|---|---|---|---|")
    for path, size in sizes(targets):
        if size is not None and size < min_mb * 1024 ** 2:
            continue
        commit = run("git", "-C", os.path.dirname(path), "log", "-1", "--format=%cs").strip() or "-"
        keep = kept(path)
        more = f" ほか{len(keep) - 5}件" if len(keep) > 5 else ""
        print(f"| {short(path)} | {'測れない' if size is None else gb(size)} | {commit} | {in_use(path, opened)} "
              f"| {'、'.join(keep[:5])}{more} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("metrics").add_argument("file")
    comparison = commands.add_parser("compare")
    comparison.add_argument("before")
    comparison.add_argument("after")
    commands.add_parser("memory")
    commands.add_parser("storage").add_argument("--min-mb", type=float, default=200)
    project = commands.add_parser("projects")
    project.add_argument("dir", nargs="?", default=os.path.join(HOME, "Program"))
    project.add_argument("--min-mb", type=float, default=200)
    args = parser.parse_args()

    if args.command == "metrics":
        os.makedirs(os.path.dirname(os.path.abspath(args.file)), exist_ok=True)
        with open(args.file, "w") as file:
            json.dump({"time": time.strftime("%F %T"), **metrics()}, file)
    elif args.command == "compare":
        with open(args.before) as before, open(args.after) as after:
            compare(json.load(before), json.load(after))
    elif args.command == "memory":
        memory()
    elif args.command == "storage":
        storage(args.min_mb)
    else:
        projects(args.dir, args.min_mb)


if __name__ == "__main__":
    main()
