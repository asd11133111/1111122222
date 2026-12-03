TARGET := iphone:clang:latest:12.0
ARCHS = arm64

# 直接产出 IPA（TrollStore 用）
PACKAGE_FORMAT = ipa

include $(THEOS)/makefiles/common.mk

# 内部编译名 SUPAgent：与主程序 OTAAgent 区分，两个 App 可同时装
APPLICATION_NAME = SUPAgent

SUPAgent_FILES = $(wildcard Sources/*.m)
SUPAgent_FRAMEWORKS = UIKit Foundation
SUPAgent_ARC = yes
# ldid 伪签 + entitlements，TrollStore 安装后才有 root / 免沙盒
SUPAgent_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
