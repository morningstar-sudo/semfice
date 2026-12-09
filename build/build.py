#!/usr/bin/env python3
"""Assemble and link. Both targets can be built from either OS.

    python build/build.py [win64] [linux] [--release]
"""
import glob
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "out")

# directories whose .asm files form the shared library
LIB_DIRS = ["core", "gfx", "doc", "ui"]


def find_nasm():
    env = os.environ.get("NASM")
    if env:
        return env
    local = glob.glob(os.path.join(ROOT, ".tools", "nasm-*", "nasm.exe"))
    if local and os.name == "nt":
        return local[0]
    found = shutil.which("nasm")
    if not found:
        sys.exit("nasm not found (set NASM=...)")
    return found


def find_tool(name):
    """lld-link / ld.lld from PATH, else from the ziglang wheel."""
    found = shutil.which(name)
    if found:
        return [found]
    try:
        import ziglang  # noqa: F401
    except ImportError:
        sys.exit(f"{name} not found (install lld, or: pip install ziglang)")
    return [sys.executable, "-m", "ziglang", name]


def find_cc():
    """clang from PATH, else the one inside the ziglang wheel (`zig cc`)."""
    found = shutil.which("clang")
    if found:
        return [found]
    try:
        import ziglang  # noqa: F401
    except ImportError:
        sys.exit("clang not found (install clang, or: pip install ziglang)")
    return [sys.executable, "-m", "ziglang", "cc"]


def find_ar():
    for name in ("llvm-ar", "ar"):
        found = shutil.which(name)
        if found:
            return [found]
    return [sys.executable, "-m", "ziglang", "ar"]


def static_library(target, objects):
    """The core as one archive; apps pull in only the members they use."""
    path = "out/win64/semfice.lib" if target == "win64" else "out/linux/libsemfice.a"
    if os.path.exists(os.path.join(ROOT, path)):
        os.remove(os.path.join(ROOT, path))      # no stale members
    if target == "win64":
        run(find_tool("lld-link") + ["/lib", "/machine:x64", f"/out:{path}"] + objects)
    else:
        run(find_ar() + ["rcs", path] + objects)
    return path


def run(cmd):
    result = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if result.returncode:
        sys.stderr.write(" ".join(cmd) + "\n" + result.stdout + result.stderr)
        sys.exit(1)
    if result.stderr.strip():
        sys.stderr.write(result.stderr)


def sources(*dirs):
    files = []
    for d in dirs:
        files += sorted(glob.glob(os.path.join(ROOT, d, "*.asm")))
    return [os.path.relpath(f, ROOT).replace(os.sep, "/") for f in files]


def exports(files):
    names = []
    for f in files:
        with open(os.path.join(ROOT, f), encoding="utf-8") as fh:
            names += re.findall(r"^\s*EXPORT\s+(of_\w+)\s*,", fh.read(), re.M)
    return names


def assemble(target, files, release):
    nasm = find_nasm()
    objects = []
    for src in files:
        ext = "obj" if target == "win64" else "o"
        obj = f"out/{target}/obj/{src.replace('/', '_')[:-4]}.{ext}"
        os.makedirs(os.path.dirname(os.path.join(ROOT, obj)), exist_ok=True)
        cmd = [nasm, "-I", "./", "-w+error"]
        if target == "win64":
            cmd += ["-f", "win64", "-DWIN64"]
            debug = ["-g", "-F", "cv8"]
        else:
            cmd += ["-f", "elf64", "-DLINUX"]
            debug = ["-g", "-F", "dwarf"]
        if not release:
            cmd += debug + ["-DDEBUG"]
        run(cmd + [src, "-o", obj])
        objects.append(obj)
    return objects


# C sources: only third-party code, with no libc behind it (see PLAN.md, 3.9)
C_DIRS = ["third_party/stb"]


def compile_c(target, release):
    """third_party/*/*.c -> objects. -nostdlibinc keeps the compiler's own
    headers (stddef.h...) and drops every libc one; the shims stand in."""
    objects = []
    triple = "x86_64-windows-gnu" if target == "win64" else "x86_64-linux-gnu"
    ext = "obj" if target == "win64" else "o"
    for d in C_DIRS:
        for src in sorted(glob.glob(os.path.join(ROOT, d, "*.c"))):
            rel = os.path.relpath(src, ROOT).replace(os.sep, "/")
            obj = f"out/{target}/obj/{rel.replace('/', '_')[:-2]}.{ext}"
            cmd = find_cc() + ["-target", triple, "-c", rel, "-o", obj, "-O2", "-std=c11",
                               "-ffreestanding", "-fno-builtin", "-nostdlibinc",
                               "-isystem", f"{d}/shim", "-I", d,
                               "-fno-stack-protector", "-fno-asynchronous-unwind-tables",
                               "-Wall", "-Wextra", "-Werror", "-Wno-unused-function",
                               "-Wno-unused-parameter", "-Wno-sign-compare",
                               "-Wframe-larger-than=12000"]
            if target == "win64":
                cmd += ["-D_WIN32"]
            else:
                cmd += ["-fPIC", "-fvisibility=hidden"]
            if not release and target == "linux":
                cmd += ["-g"]
            run(cmd)
            objects.append(obj)
    return objects


def import_libs():
    libs = []
    for path in sorted(glob.glob(os.path.join(ROOT, "build", "defs", "*.def"))):
        name = os.path.splitext(os.path.basename(path))[0]
        out = f"out/win64/{name}.lib"
        run(find_tool("lld-link") + ["/lib", f"/def:build/defs/{name}.def",
                                     "/machine:x64", f"/out:{out}"])
        libs.append(out)
    return libs


def apps():
    base = os.path.join(ROOT, "apps")
    return sorted(os.path.basename(os.path.dirname(f))
                  for f in glob.glob(os.path.join(base, "*", "main.asm")))


def copy_assets(target):
    """Assets are loaded from next to the executables at run time."""
    shutil.copytree(os.path.join(ROOT, "assets"), os.path.join(OUT, target, "assets"),
                    dirs_exist_ok=True)


def build_plugins(target, core_lib, libs, release):
    base = os.path.join(ROOT, "plugins")
    if not os.path.isdir(base):
        return
    os.makedirs(os.path.join(OUT, target, "plugins"), exist_ok=True)
    for name in sorted(os.listdir(base)):
        files = sources(f"plugins/{name}")
        if not files:
            continue
        objs = assemble(target, files, release)
        if target == "win64":
            run(find_tool("lld-link") + ["/dll", "/noentry", "/machine:x64", "/opt:ref",
                                         f"/out:out/win64/plugins/{name}.dll"]
                + ([] if release else ["/debug"])
                + ["/export:office_plugin_init"]
                + objs + [core_lib] + libs)
        else:
            # our loader needs a SysV hash table and no imports
            run(find_tool("ld.lld") + ["-shared", "-Bsymbolic", "--hash-style=sysv", "--no-undefined",
                                       "--gc-sections", "-z", "noexecstack",
                                       "-o", f"out/linux/plugins/{name}.so"]
                + (["-s"] if release else []) + objs + [core_lib])


def build(target, release=False):
    os.makedirs(os.path.join(OUT, target), exist_ok=True)
    pal = "pal/win64" if target == "win64" else "pal/linux"
    lib_files = sources(pal, *[d for d in LIB_DIRS])
    lib_objs = assemble(target, lib_files, release) + compile_c(target, release)
    entry_objs = assemble(target, sources(pal + "/entry"), release)
    core_lib = static_library(target, lib_objs)

    if target == "win64":
        libs = import_libs()
        link = find_tool("lld-link")
        debug = [] if release else ["/debug"]
        run(link + ["/dll", "/noentry", "/machine:x64", "/out:out/win64/core.dll"]
            + debug + [f"/export:{n}" for n in exports(lib_files)] + lib_objs + libs)
        for app in apps():
            objs = assemble(target, sources(f"apps/{app}"), release)
            subsystem = "console" if app == "crashtest" else "windows"
            run(link + [f"/subsystem:{subsystem}", "/entry:start", "/machine:x64",
                        "/nodefaultlib", "/opt:ref", f"/out:out/win64/{app}.exe"]
                + debug + entry_objs + objs
                + [core_lib] + libs)
    else:
        link = find_tool("ld.lld")
        run(link + ["-shared", "-z", "noexecstack", "-o", "out/linux/libcore.so"] + lib_objs)
        strip = ["-s"] if release else []
        for app in apps():
            objs = assemble(target, sources(f"apps/{app}"), release)
            run(link + ["-static", "-z", "noexecstack", "-e", "_start",
                        "--gc-sections", "-o", f"out/linux/{app}"] + strip + entry_objs + objs
                + [core_lib])
    build_plugins(target, core_lib, libs if target == "win64" else [], release)
    copy_assets(target)
    print(f"built {target}")


def main():
    args = sys.argv[1:]
    release = "--release" in args
    targets = [a for a in args if not a.startswith("-")]
    if not targets:
        targets = ["win64" if os.name == "nt" else "linux"]
    for t in targets:
        if t not in ("win64", "linux"):
            sys.exit(f"unknown target {t}")
        build(t, release)


if __name__ == "__main__":
    main()
