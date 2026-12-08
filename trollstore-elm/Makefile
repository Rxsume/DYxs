#
#  ElmTroll —— 饿了么巨魔插件（裸 dylib 目标，注入 IPA 用，非 deb）
#
#  构建：make            -> .theos/obj/.../ElmTroll.dylib
#        make dylib      -> 构建并复制到 packages/ElmTroll.dylib（ldid 伪签）
#  需要 THEOS 环境（本地 macOS 或 GitHub Actions macos runner，见 .github/）
#

TARGET = iphone:clang:latest:14.0
ARCHS = arm64 arm64e

ELMTROLL_VERSION := $(shell awk -F': *' '$$1 == "Version" { print $$2; exit }' control)

ifeq ($(strip $(ELMTROLL_VERSION)),)
$(error Missing Version in control)
endif

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ElmTroll
ElmTroll_FILES = $(shell find src -type f \( -name '*.m' -o -name '*.mm' -o -name '*.x' -o -name '*.xm' -o -name '*.c' \) | sort)
ElmTroll_CFLAGS = -fobjc-arc -w -DELMTROLL_VERSION=@\"$(ELMTROLL_VERSION)\"
ElmTroll_FRAMEWORKS = UIKit Foundation WebKit
ElmTroll_LOGOS_DEFAULT_GENERATOR = internal

export THEOS_STRICT_LOGOS = 0
export ERROR_ON_WARNINGS = 0
export LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS_MAKE_PATH)/tweak.mk

# 裸 dylib 产物：复制到 packages/ 并 ldid 伪签（巨魔安装时由 CoreTrust 处理签名，
# 伪签只为让 dylib 自带签名结构，避免注入工具报错）
dylib:: all
	@mkdir -p packages
	@DYLIB=$$(find .theos/obj -name 'ElmTroll.dylib' -type f | head -1); \
	 if [ -z "$$DYLIB" ]; then echo "error: ElmTroll.dylib not found under .theos/obj"; exit 1; fi; \
	 cp -f "$$DYLIB" packages/ElmTroll.dylib; \
	 if command -v ldid >/dev/null 2>&1; then ldid -S packages/ElmTroll.dylib; echo "==> ldid signed"; \
	 else echo "warning: ldid not found, dylib left unsigned"; fi; \
	 echo "==> 成品: packages/ElmTroll.dylib ($$(stat -f%z packages/ElmTroll.dylib 2>/dev/null || stat -c%s packages/ElmTroll.dylib) bytes)"

clean::
	@rm -rf .theos packages
