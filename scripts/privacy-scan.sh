#!/bin/bash
# 隐私扫描：提交/推送前检查即将公开的文本里有没有真实身份与凭据。
#
# 用法：
#   scripts/privacy-scan.sh --staged              # 暂存区（commit 前）
#   scripts/privacy-scan.sh --unpushed [ref]      # 尚未推上去的提交（默认 origin/main）
#   scripts/privacy-scan.sh <from> <to>           # 指定区间
#   scripts/privacy-scan.sh --tree                # 只读审计：扫 HEAD 里所有已入库文件
#
# 退出码：0 = 干净；1 = 命中（附文件:行号）
#
# 误报时在那一行加注释 `privacy-ok: 理由`，扫描会跳过该行。加之前先想清楚：
# 这行真的可以公开吗？
#
# 只扫「新增的行」，所以历史里已有的内容不会挡住日常提交。要审计存量用 --tree。

set -u

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || {
  echo "[隐私扫描] 不在 git 仓库里，跳过" >&2
  exit 0
}
cd "$ROOT" || exit 0

CLASSIFY='
BEGIN { FS = "\t"; hits = 0 }
{
  file = $1; line = $2; text = $3
  if (text == "") next
  if (text ~ /privacy-ok/) next

  # 去掉明确无害的占位与示例，剩下的才可疑
  t = text
  gsub(/abcd-efgh-ijkl-mnop|xxxx-xxxx-xxxx-xxxx|aaaa-bbbb-cccc-dddd/, "", t)
  gsub(/\/Users\/(you|yourname|example|Shared|user|runner|USER)\//, "", t)
  gsub(/\/Users\/\$\{?[A-Z_]+/, "", t)
  # 引号本身不影响判断，去掉后可避开引号转义的坑（SQ 由 -v 传入）
  gsub(SQ, "", t)
  gsub("\"", "", t)

  # 邮箱与口令形态统一在小写副本上判断（对大小写不敏感），示例地址也都在小写里
  tl = tolower(t)
  gsub(/[a-z0-9._%+-]+@(example\.(com|org|net)|test\.(com|local)|localhost|w3\.org|x\.com|b\.com|users\.noreply\.github\.com|noreply\.github\.com)/, "", tl)
  # 测试夹具里的假 UID（apple-uid-1@icloud.com 之类）
  gsub(/[a-z0-9._%+-]*-uid[a-z0-9._%+-]*@[a-z0-9.-]+/, "", tl)
  # @2x.png / @3x.png 这类图片倍率写法不是邮箱
  gsub(/@[0-9]x?\.(png|jpg|jpeg|gif|pdf|svg)/, "", tl)

  rule = ""

  if (match(tl, /(^|[^a-z0-9-])[a-z][a-z][a-z][a-z]-[a-z][a-z][a-z][a-z]-[a-z][a-z][a-z][a-z]-[a-z][a-z][a-z][a-z]([^a-z0-9-]|$)/))
    rule = "Apple 专用密码形态（四段四字符）"

  # 已知的密码类环境变量被赋了像凭据的值（文档里写「DSH_CAL_PASSWORD=…」不会命中，
  # 因为等号后面是省略号或反引号，不是 8 位以上的凭据字符）
  if (rule == "" && match(t, /(DSH_CAL_PASSWORD|CALDAV_PASSWORD|APP_PASSWORD|DSH_PASSWORD)[ \t]*=[ \t]*[A-Za-z0-9._%+@\/:-]{8,}/))
    rule = "密码被写进环境变量赋值"

  # 源码里硬编码：关键词 + 赋值 + 16 位以上、且含数字的像凭据的值。
  # 要求含数字是为了避开 NSSecureTextField 这类纯字母的代码标识符。
  if (rule == "") {
    s2 = tolower(t)
    if (match(s2, /(password|passwd|secret|api[_-]?key|token)[ \t]*[:=][ \t]*[a-z0-9._%+@\/:-]{16,}/)) {
      v = substr(s2, RSTART, RLENGTH)
      if (v ~ /[0-9]/) rule = "源码里硬编码的密码/密钥字符串"
    }
  }

  if (rule == "" && match(t, /-----BEGIN [A-Z ]*PRIVATE KEY-----/))
    rule = "私钥内容"

  if (rule == "" && match(tl, /[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z][a-z]+/))
    rule = "真实邮箱地址"

  if (rule == "" && match(t, /(^|[^A-Za-z0-9._-])\/Users\/[A-Za-z0-9._]/))
    rule = "本机绝对路径（含用户名）"

  if (rule != "") {
    hits++
    printf "  %s:%s\n      [%s]\n      %s\n", file, line, rule, substr(text, 1, 160)
  }
}
END { exit (hits > 0 ? 1 : 0) }
'

# 从 unified diff 的「新增行」里抽 file/line/text
NEW_LINES='
/^\+\+\+ / { f = substr($0, 7); sub(/^b\//, "", f); next }
/^@@ / {
  if (match($0, /\+[0-9]+/)) n = substr($0, RSTART + 1, RLENGTH - 1) + 0
  next
}
/^\+/ {
  if (f == "" || f == "/dev/null") next
  print f "\t" n "\t" substr($0, 2)
  n++
  next
}
'

MODE="--unpushed"
BASE="HEAD"
case "${1:-}" in
  --staged)   MODE="--staged" ;;
  --tree)     MODE="--tree" ;;
  ""|--unpushed) MODE="--unpushed"; BASE="${2:-HEAD}" ;;
  --*)        echo "用法: $0 [--staged|--unpushed [起点提交]|--tree|<from> <to>]" >&2; exit 2 ;;
  *)          MODE="--range"; FROM="$1"; TO="${2:-HEAD}" ;;
esac

# 文件名层面的拦截（新增文件本身就危险）
NAME_RULES='
BEGIN { FS = "\t"; hits = 0 }
{
  f = $1
  rule = ""
  if (f ~ /\.(p12|pfx|mobileprovision|ipa|key|pem|cer)$/)     rule = "签名/证书文件"
  else if (f ~ /(^|\/)id_(rsa|dsa|ecdsa|ed25519)(\.pub)?$/)   rule = "SSH 私钥"
  else if (f ~ /(^|\/)\.env(\..+)?$/)                          rule = "环境变量文件"
  else if (f ~ /(^|\/)(config|pending|calendars)\.json$/)      rule = "真实运行配置"
  else if (f ~ /xcuserdata|\.xcuserstate$/)                     rule = "Xcode 个人状态"
  if (rule != "") { hits++; printf "  %s\n      [%s]\n", f, rule }
}
END { exit (hits > 0 ? 1 : 0) }
'

collect() {
  case "$MODE" in
    --staged)   git diff --cached -U0 --no-color ;;
    --range)    git diff -U0 --no-color "$FROM" "$TO" ;;
    # 「还没推到任何远端」的提交。新建分支、换远端都适用，不依赖 origin/main 是否最新。
    --unpushed) git log -p -U0 --no-color "$BASE" --not --remotes 2>/dev/null ;;
  esac
}

names() {
  case "$MODE" in
    --staged)   git diff --cached --name-only --diff-filter=A ;;
    --range)    git diff --name-only --diff-filter=A "$FROM" "$TO" ;;
    --unpushed) git log --name-only --diff-filter=A --pretty=format: "$BASE" --not --remotes 2>/dev/null | sed '/^$/d' ;;
  esac
}

if [ "$MODE" = "--tree" ]; then
  echo "[隐私扫描] 审计 HEAD 全部已入库文件（只读，不会拦任何东西）" >&2
  git -c core.quotepath=false ls-files -z \
    | while IFS= read -r -d '' f; do
        [ -f "$f" ] || continue
        case "$(file -b --mime-encoding "$f" 2>/dev/null)" in
          binary) continue ;;
        esac
        awk -v F="$f" '{ print F "\t" FNR "\t" $0 }' "$f" 2>/dev/null
      done \
    | awk -v SQ="'" "$CLASSIFY"
  rc=$?
  echo >&2
  [ $rc -eq 0 ] && echo "[隐私扫描] 存量干净" >&2 || echo "[隐私扫描] 存量有命中，见上。历史已公开的不要 rewrite，按 docs/privacy.md 处置" >&2
  exit 0
fi

echo "[隐私扫描] 检查范围：$MODE ${BASE:-} ${FROM:-} ${TO:-}" >&2

name_out="$(names | awk -F'\t' '{print $1 "\t"}' | sort -u | awk "$NAME_RULES")"
name_rc=$?

text_out="$(collect | awk "$NEW_LINES" | awk -v SQ="'" "$CLASSIFY")"
text_rc=$?

if [ $name_rc -ne 0 ] || [ $text_rc -ne 0 ]; then
  cat >&2 <<EOF

  [隐私扫描未通过] 下面这些内容会被公开，先在本地处理掉：

EOF
  [ -n "$name_out" ] && printf '%s\n' "$name_out" >&2
  [ -n "$text_out" ] && printf '%s\n' "$text_out" >&2
  cat >&2 <<'EOF'

  怎么改：把真实值换成占位（you@example.com、<你的账号>、$HOME），
  或改成运行时从钥匙串/环境变量读取。详见 docs/privacy.md。
  确属误报，在该行加 `privacy-ok: 理由`。

EOF
  exit 1
fi

echo "[隐私扫描] 通过：没有真实身份、凭据、本机路径" >&2
exit 0
