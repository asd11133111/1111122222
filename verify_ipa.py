#!/usr/bin/env python3
"""打包后校验：防止 CFBundleExecutable 对不上导致 TrollStore 装不上(303)。

检查项：
  1. Info.plist 里 CFBundleExecutable == SUPAgent（与 Makefile APPLICATION_NAME 一致）
  2. Payload/*.app/<executable> 存在且是 Mach-O (arm64)
  3. 二进制里有 CodeDirectory（ldid 伪签的签名结构）
Info.plist 在包里是二进制 plist，必须用 plistlib 读，不能用 grep。
"""
import os
import plistlib
import struct
import sys
import zipfile

EXPECT_EXEC = "SUPAgent"
MH_MAGIC_64 = 0xfeedfacf
LC_CODE_SIGNATURE = 0x1d


def fail(msg):
    print("VERIFY FAIL:", msg)
    sys.exit(1)


def verify(ipa):
    if not os.path.exists(ipa):
        fail("找不到 IPA: " + ipa)
    with zipfile.ZipFile(ipa) as z:
        names = z.namelist()
        apps = [n for n in names if n.endswith(".app/Info.plist")]
        if not apps:
            fail("包里没有 .app/Info.plist")
        info_path = apps[0]
        app_dir = info_path[: -len("Info.plist")]
        try:
            info = plistlib.loads(z.read(info_path))
        except Exception as e:
            fail("Info.plist 解析失败: %s" % e)

        exec_name = info.get("CFBundleExecutable")
        print("Info.plist CFBundleExecutable =", exec_name)
        if exec_name != EXPECT_EXEC:
            fail("可执行名应为 %s，实际 %s（会造成 303 安装失败）" % (EXPECT_EXEC, exec_name))

        bin_path = app_dir + exec_name
        if bin_path not in names:
            fail("包里找不到二进制: " + bin_path)
        data = z.read(bin_path)
        if len(data) < 32:
            fail("二进制太小，不是有效 Mach-O")
        magic = struct.unpack("<I", data[:4])[0]
        if magic != MH_MAGIC_64:
            fail("不是 64 位 Mach-O (magic=0x%x)" % magic)
        cputype = struct.unpack("<i", data[4:8])[0]
        if cputype != 0x0100000c:  # CPU_TYPE_ARM64
            fail("CPU 类型不是 arm64 (cputype=0x%x)" % (cputype & 0xffffffff))

        # 扫 load commands 找 LC_CODE_SIGNATURE（ldid 伪签会写）
        ncmds = struct.unpack("<I", data[16:20])[0]
        off = 32
        found_sig = False
        for _ in range(ncmds):
            if off + 8 > len(data):
                break
            cmd, cmdsize = struct.unpack("<II", data[off:off + 8])
            if cmd == LC_CODE_SIGNATURE:
                found_sig = True
                break
            if cmdsize < 8:
                break
            off += cmdsize
        if not found_sig:
            fail("二进制里没有代码签名(CodeDirectory)，TrollStore 会装不上")

        print("OK %s: %s (%d bytes, arm64, 已签名)" % (ipa, exec_name, len(data)))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a.endswith(".ipa")]
    if not args:
        fail("用法: verify_ipa.py <xxx.ipa>")
    for a in args:
        verify(a)
    print("VERIFY OK")
