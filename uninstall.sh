#!/bin/sh
# hey-qq 제거: zshrc 에서 hey-qq 줄을 빼고 설치 폴더와 캐시를 지운다.
#   hey uninstall
#   ~/.local/share/hey-qq/uninstall.sh
#   curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/uninstall.sh | sh
# 옵션
#   --purge   설정(~/.config/hey)까지 지운다
#   --yes     묻지 않고 진행한다
set -eu

DIR=${HEY_QQ_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/hey-qq}
CONF_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/hey
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/hey
ZRC=${ZDOTDIR:-$HOME}/.zshrc
BEGIN='# >>> hey-qq >>>'
END='# <<< hey-qq <<<'

say() { printf '%s\n' "$*"; }

PURGE=0 YES=0
for a in "$@"; do
  case $a in
    --purge) PURGE=1 ;;
    --yes|-y) YES=1 ;;
    *) printf '모르는 옵션: %s\n' "$a" >&2; exit 1 ;;
  esac
done

ask() {
  [ "$YES" = 1 ] && return 0
  ( : </dev/tty ) 2>/dev/null || return 1
  printf '%s [Y/n] ' "$1" >/dev/tty
  read -r ans </dev/tty || return 1
  case $ans in ''|y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# 블록과 그 바로 뒤 빈 줄 하나를 뺀다
strip_block() {
  t=$1
  [ -f "$t" ] && grep -qF "$BEGIN" "$t" || return 1
  bak=$(mktemp "${TMPDIR:-/tmp}/zshrc.hey-qq.XXXXXX")
  cp "$t" "$bak"
  awk -v b="$BEGIN" -v e="$END" '
    $0 == b { skip = 1; next }
    skip && $0 == e { skip = 0; eat = 1; next }
    skip { next }
    eat && $0 == "" { eat = 0; next }
    { eat = 0; print }
  ' "$bak" >"$t"
  say "zshrc: $t 에서 뺌 (원본: $bak)"
}

target=$ZRC chez=0
if command -v chezmoi >/dev/null 2>&1 && chezmoi source-path "$ZRC" >/dev/null 2>&1; then
  target=$(chezmoi source-path "$ZRC") chez=1
elif [ -L "$ZRC" ]; then
  target=$(readlink -f -- "$ZRC" 2>/dev/null || python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$ZRC")
fi
case $target in
  /nix/store/*) say "zshrc 가 home-manager 로 만든 파일입니다. 설정에서 hey-qq 줄을 직접 지우세요." ;;
  *) strip_block "$target" || say "zshrc: $target 에 hey-qq 줄이 없음" ;;
esac
[ "$chez" = 1 ] && say "       chezmoi apply 해야 홈 디렉터리에 반영됩니다."

if [ -f "$DIR/hey.zsh" ]; then
  rm -rf -- "$DIR"; say "지움: $DIR"
fi
# chezmoi external 로 받았으면 다음 apply 때 다시 생긴다
if command -v chezmoi >/dev/null 2>&1 \
   && chezmoi managed --include=externals --path-style=absolute 2>/dev/null | grep -qxF "$DIR"; then
  say "  ! $DIR 는 chezmoi external 로 받습니다. .chezmoiexternal 에서 그 항목을 지우지 않으면 다음 chezmoi apply 때 다시 생깁니다."
fi
rm -rf -- "$CACHE"
if [ "$PURGE" = 1 ] && [ -d "$CONF_DIR" ] && ask "설정 폴더 $CONF_DIR 까지 지울까요?"; then
  rm -rf -- "$CONF_DIR"; say "지움: $CONF_DIR"
else
  [ -d "$CONF_DIR" ] && say "설정은 남겨 둠: $CONF_DIR (지우려면 --purge)"
fi
say "열려 있는 창에는 hey 가 남아 있습니다. 새 창부터 없어집니다."
