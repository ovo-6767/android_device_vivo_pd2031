#!/system/bin/sh
# fox_autopatch.sh — "vivo反su补丁(ovo移植)" 的执行脚本（在 OrangeFox recovery 内以 root 运行）
# 参数：$1 $2 $3 = fox_ap_a / fox_ap_b / fox_ap_c（"1"=选中，"0"=不选）
#
# 流程：备份 boot 到 /sdcard → magiskboot 解包 → 解压内核 →
#       autopatch_helper 打补丁 → 重新打包 → 校验 → 写回 boot。
# 任何一步失败都直接退出，boot 不会被改动。
# 结果通过 twrp xset 写回 fox_ap_result / fox_ap_msg，菜单页据此显示成功/失败。

HELPER=/system/bin/autopatch_helper
BOOT=/dev/block/by-name/boot
WORK=/tmp/autopatch

fail() {
    echo "E: $1"
    twrp xset fox_ap_msg="$1" 2>/dev/null
    exit 1
}

# ---- 由复选框拼选择串（A=su，B=mount 修复，C=do_mount_check）----
SEL=""
[ "$1" = "1" ] && SEL="${SEL}A"
[ "$2" = "1" ] && SEL="${SEL}B"
[ "$3" = "1" ] && SEL="${SEL}C"
[ -n "$SEL" ] || fail "未选择任何补丁"

echo "[*] vivo反su补丁 选择：$SEL"

[ -x "$HELPER" ] || fail "找不到 autopatch_helper"
[ -e "$BOOT" ] || fail "找不到 boot 分区"

# ---- (1) 强制先备份：备份失败就直接退出，绝不动 boot ----
BK="/sdcard/fox_autopatch_boot_backup_$(date +%Y%m%d_%H%M%S).img"
echo "[*] 备份 boot 到 $BK ..."
dd if="$BOOT" of="$BK" bs=4096 conv=fsync 2>/dev/null || fail "备份 boot 失败（/sdcard 不可用？请先解密 data）"
BSZ=$(stat -c %s "$BK" 2>/dev/null)
PSZ=$(blockdev --getsize64 "$BOOT" 2>/dev/null)
[ -n "$BSZ" ] && [ -n "$PSZ" ] && [ "$BSZ" = "$PSZ" ] || fail "备份大小不对，请检查 /sdcard 空间"
echo "[*] 备份完成（$BSZ 字节）"

# ---- (2) 解包 + 拿到解压后的内核 ----
# 注意：magiskboot unpack 会自动解压内核（本机内核是 gzip 格式），
# 解包后的 kernel 文件本身就是解压后的 Image，不用再 gzip -d。
# 为保险起见先嗅探前两个字节：若仍是 gzip（1f 8b）才手动解压。
rm -rf "$WORK"
mkdir -p "$WORK" || fail "创建工作目录失败"
cd "$WORK" || fail "进入工作目录失败"
echo "[*] 解包 boot ..."
magiskboot unpack "$BK" || fail "magiskboot 解包失败"
[ -f kernel ] || fail "解包后找不到 kernel"
if [ "$(head -c 2 kernel | od -A n -t x1 | tr -d ' \n')" = "1f8b" ]; then
    echo "[*] 内核仍是 gzip 压缩，手动解压 ..."
    cp kernel kernel.gz || fail "复制 kernel 失败"
    gzip -dc kernel.gz > Image || fail "解压内核失败"
else
    cp kernel Image || fail "复制内核失败"
fi
[ -f Image ] || fail "解压后找不到内核镜像"
echo "[*] 内核已就绪（$(stat -c %s Image) 字节）"

# ---- (3) 打补丁（先校验全部特征，失败则一个字节都不改）----
echo "[*] 打补丁 $SEL ..."
"$HELPER" Image "$SEL" || fail "打补丁失败：内核不支持或已打过补丁"
echo "[*] 补丁已应用：$SEL"

# ---- (4) 重新打包 + 校验（写回之前）----
# 注意：magiskboot repack 会按原格式（gzip）自动重新压缩内核，
# 这里直接把打好补丁的 Image 放回 kernel 即可，不要再 gzip。
cp Image kernel || fail "写回 kernel 失败"
echo "[*] 重新打包 ..."
magiskboot repack "$BK" new-boot.img || fail "magiskboot 打包失败"
[ -f new-boot.img ] || fail "打包后找不到 new-boot.img"
NSZ=$(stat -c %s new-boot.img)
[ "$NSZ" = "$PSZ" ] || fail "打包后大小不对（$NSZ），未写回 boot"
# AVB footer 必须在（文件末 64 字节以 AVBf 开头）
if [ "$(tail -c 64 new-boot.img | head -c 4)" != "AVBf" ]; then
    fail "打包后 AVB footer 丢失，未写回 boot"
fi
echo "[*] 打包校验通过（$NSZ 字节，AVB footer 在）"

# ---- (5) 写回 boot ----
echo "[*] 写回 boot ..."
dd if=new-boot.img of="$BOOT" bs=4096 conv=fsync 2>/dev/null || fail "写回 boot 失败"
sync
echo "[SUCCESS] 已应用补丁 $SEL"
twrp xset fox_ap_result="$SEL" 2>/dev/null
twrp xset fox_ap_msg="已应用补丁 $SEL，备份在 /sdcard" 2>/dev/null
exit 0
