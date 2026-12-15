#!/usr/bin/env bash
#
# build.sh — Nasser X Sari
# يبني الدايلب + حزمة .deb باستخدام Theos.
#
set -e

echo "=============================================="
echo "  Nasser X Sari — بناء الحزمة"
echo "=============================================="

# 1) Theos
if [ -z "${THEOS:-}" ]; then
    if [ -d "$HOME/theos" ]; then
        export THEOS="$HOME/theos"
    elif [ -d "/opt/theos" ]; then
        export THEOS="/opt/theos"
    else
        echo ""
        echo "  [!] لم أجد Theos."
        echo "      نصّبه أولاً:"
        echo "        bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)\""
        echo ""
        exit 1
    fi
fi
echo "  THEOS = $THEOS"

# 2) SDK
if [ ! -d "$THEOS/sdks" ] || [ -z "$(ls -A "$THEOS/sdks" 2>/dev/null)" ]; then
    echo ""
    echo "  [!] لا يوجد iOS SDK داخل \$THEOS/sdks"
    echo "      نزّل iPhoneOS SDK (14.5 أو أحدث) وضعه في:"
    echo "        $THEOS/sdks/"
    echo ""
    exit 1
fi

# 3) بناء
echo ""
echo "  [1/3] تنظيف..."
make clean >/dev/null 2>&1 || true

echo "  [2/3] بناء الدايلب..."
make

echo "  [3/3] تجميع الحزمة..."
make package

echo ""
echo "=============================================="
echo "  تم البناء بنجاح"
echo "=============================================="
ls -1 .theos/obj/*/*.dylib 2>/dev/null || true
ls -1 packages/*.deb 2>/dev/null || true
echo ""
echo "  التثبيت:"
echo "    dpkg -i packages/*.deb   (على الجهاز)"
echo "    أو انسخ الدايلب إلى:"
echo "    /Library/MobileSubstrate/DynamicLibraries/"
echo ""
echo "  لا تنسَ:  ldid -S NasserAssist.dylib"
echo ""
