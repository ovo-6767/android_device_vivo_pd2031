#!/bin/bash
# apply_theme.sh — 把本仓库自带的 Fox 主题/字体装进 OrangeFox 源码树。
#
# 用法（在 OrangeFox 源码根目录，比如 ~/OrangeFox/fox_12.1）：
#   bash device/vivo/k6853v1_64_6360/fox-theme/apply_theme.sh
#
# 它会做：
#  1. 解压 portrait_1080x2400.tar.xz 到 bootable/recovery/gui/theme/
#  2. 把 HarmonyOS Sans SC 字体 + LICENSE 拷到
#     bootable/recovery/gui/theme/extra-languages/fonts/
#  3. 把 zh_CN.xml / zh_TW.xml（已改成鸿蒙字体）拷到
#     bootable/recovery/gui/theme/extra-languages/languages/
#  4. 删掉旧的 wqy-microhei 字体（v10 起已不用）
#  5. 应用 patches/bootable_recovery/0011（persist 路径 + Mount_Failed 声明）
#
# 跑完再 lunch + mka recoveryimage 即可编出 v15。
set -e
DT="$(cd "$(dirname "$0")/.." && pwd)"
FOX="$DT/fox-theme"
BR="$DT/../../../bootable/recovery"
THEME_DIR="$BR/gui/theme"

if [ ! -d "$THEME_DIR" ]; then
  echo "找不到 $THEME_DIR，请在 OrangeFox 源码根目录运行本脚本。"
  exit 1
fi

echo "== 解压 portrait_1080x2400 主题 =="
tar -xJf "$FOX/portrait_1080x2400.tar.xz" -C "$THEME_DIR"

echo "== 安装 HarmonyOS Sans SC 字体 + Noto Sans Mono CJK SC（终端等宽字体） =="
cp "$FOX/fonts/HarmonyOS_Sans_SC_Regular.ttf" "$FOX/fonts/HarmonyOS_Sans_SC_Medium.ttf" "$FOX/fonts/LICENSE.txt" \
  "$THEME_DIR/extra-languages/fonts/"
cp "$FOX/fonts/NotoSansMonoCJKsc-Regular.ttf" \
  "$THEME_DIR/extra-languages/fonts/"

echo "== 安装 zh_CN / zh_TW（鸿蒙字体版） =="
cp "$FOX/languages/zh_CN.xml" "$FOX/languages/zh_TW.xml" \
  "$THEME_DIR/extra-languages/languages/"

echo "== 删除旧 wqy-microhei 字体 =="
rm -f "$THEME_DIR/extra-languages/fonts/wqy-microhei.ttf" \
      "$THEME_DIR/extra-languages/fonts/wqy-microhei_README.txt"

echo "== 应用补丁 0011（persist 路径 + Mount_Failed 声明） =="
cd "$BR" && git apply --check "$DT/patches/bootable_recovery/0011-v9-persist-path-and-mount-failed-decls.patch" \
  && git apply "$DT/patches/bootable_recovery/0011-v9-persist-path-and-mount-failed-decls.patch" \
  || echo "（0011 已应用或不适用，跳过）"

echo "完成。现在可以 lunch omni_k6853v1_64_6360-eng && mka recoveryimage。"
