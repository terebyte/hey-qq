#!/bin/sh
# hey-qq 설치: 터미널에서 Claude 에게 바로 묻는 hey / qq
#
#   curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/install.sh | sh
#   저장소를 받았으면: ./install.sh
#
# 하는 일
#   1. hey.zsh · rec.py 를 설치 폴더(기본 ~/.local/share/hey-qq)에 복사한다
#   2. ~/.config/hey/config 가 없으면 기본 설정을 만든다 (있으면 그대로 둔다)
#      이때 인증 방식을 묻는다: Claude 구독 로그인(기본) 또는 API 키
#   3. zshrc 맨 위에 불러오는 줄을 넣는다
#      - 일반 파일이면 바로 넣는다
#      - chezmoi 로 관리하면 chezmoi 소스 파일에 넣을지 묻는다 (chezmoi apply 는 하지 않음)
#      - 심볼릭 링크(stow 등)면 링크가 가리키는 원본 파일에 넣는다
#      - home-manager(/nix/store)면 넣지 않고 넣을 줄만 보여 준다
#
# 옵션
#   --no-rc   zshrc 를 고치지 않고 넣을 줄만 보여 준다
#   --yes     묻지 않고 진행한다
#   --auth=login|apikey   인증 방식 (새 설정을 만들 때만 적용)
# 환경 변수
#   HEY_QQ_DIR   설치 폴더          HEY_QQ_REPO  GitHub 저장소 (기본 terebyte/hey-qq)
#   HEY_QQ_REF   브랜치나 태그 (기본 main)
set -eu

REPO=${HEY_QQ_REPO:-terebyte/hey-qq}
REF=${HEY_QQ_REF:-main}
DIR=${HEY_QQ_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/hey-qq}
CONF=${XDG_CONFIG_HOME:-$HOME/.config}/hey/config
ZRC=${ZDOTDIR:-$HOME}/.zshrc
BEGIN='# >>> hey-qq >>>'
END='# <<< hey-qq <<<'
FILES='hey.zsh rec.py config.example install.sh uninstall.sh'

say()  { printf '%s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }
die()  { printf 'hey-qq 설치 실패: %s\n' "$*" >&2; exit 1; }

EDIT_RC=1 YES=0 AUTH=
for a in "$@"; do
  case $a in
    --no-rc) EDIT_RC=0 ;;
    --auth=login|--auth=apikey) AUTH=${a#--auth=} ;;
    --yes|-y) YES=1 ;;
    -h|--help) sed -n '2,24p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "모르는 옵션: $a" ;;
  esac
done

# 묻기: curl | sh 로 실행해도 터미널에서 답을 받는다. 물을 수 없으면 '아니오'.
ask() {
  [ "$YES" = 1 ] && return 0
  ( : </dev/tty ) 2>/dev/null || return 1
  printf '%s [Y/n] ' "$1" >/dev/tty
  read -r ans </dev/tty || return 1
  case $ans in ''|y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

realpath_of() {
  readlink -f -- "$1" 2>/dev/null && return 0
  python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

# ── 1. 파일 받기 ─────────────────────────────────────────────
SRC=
case $0 in
  */install.sh|install.sh)
    d=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd -P) || d=
    [ -n "$d" ] && [ -f "$d/hey.zsh" ] && [ -f "$d/rec.py" ] && SRC=$d ;;
esac
if [ -z "$SRC" ]; then
  TMP=$(mktemp -d "${TMPDIR:-/tmp}/hey-qq.XXXXXX")
  trap 'rm -rf "$TMP"' EXIT INT TERM
  url=https://github.com/$REPO/archive/$REF.tar.gz
  say "받는 중: $url"
  if command -v curl >/dev/null 2>&1; then curl -fsSL "$url"
  elif command -v wget >/dev/null 2>&1; then wget -qO- "$url"
  else die "curl 이나 wget 이 필요합니다"
  fi | tar -xzf - -C "$TMP" --strip-components=1 || die "내려받지 못했습니다: $url"
  SRC=$TMP
fi

if [ "$SRC" != "$(cd "$DIR" 2>/dev/null && pwd -P)" ]; then
  mkdir -p "$DIR"
  for f in $FILES; do
    [ -f "$SRC/$f" ] && cp "$SRC/$f" "$DIR/$f"
  done
fi
chmod +x "$DIR/install.sh" "$DIR/uninstall.sh" 2>/dev/null || true
say "설치: $DIR"

# ── 2. 설정 ──────────────────────────────────────────────────
if [ -e "$CONF" ]; then
  say "설정: $CONF (있는 파일을 그대로 씀)"
else
  mkdir -p "$(dirname "$CONF")" && cp "$DIR/config.example" "$CONF"
  say "설정: $CONF (새로 만듦)"
  if [ -z "$AUTH" ] && [ "$YES" = 0 ] && ( : </dev/tty ) 2>/dev/null; then
    printf '인증 방식: 1) Claude 구독 로그인 (기본)  2) Anthropic API 키 (쓴 만큼 과금) [1/2] ' >/dev/tty
    read -r ans </dev/tty || ans=
    case $ans in 2) AUTH=apikey ;; *) AUTH=login ;; esac
  fi
  if [ "$AUTH" = apikey ]; then
    sed 's/^HEY_AUTH=login$/HEY_AUTH=apikey/' "$CONF" >"$CONF.tmp" && mv "$CONF.tmp" "$CONF"
  fi
fi
if grep -q '^HEY_AUTH=apikey' "$CONF" 2>/dev/null; then
  say "인증: API 키. ANTHROPIC_API_KEY 를 export 하거나 설정의 HEY_API_KEY_CMD 를 채우세요 (키를 설정 파일에 직접 적지 마세요)."
else
  say "인증: Claude 구독 로그인 (바꾸려면 hey config 의 HEY_AUTH)"
fi

# ── 3. 필요한 프로그램 ───────────────────────────────────────
missing=
command -v zsh >/dev/null 2>&1 || { warn "zsh 가 없습니다. hey/qq 는 zsh 에서만 동작합니다."; missing=1; }
command -v claude >/dev/null 2>&1 || { warn "claude 가 없습니다: https://claude.com/claude-code 에서 설치하세요. 구독 로그인으로 쓰려면 claude 를 한 번 실행해 로그인하세요."; missing=1; }
command -v jq >/dev/null 2>&1 || { warn "jq 가 없습니다: brew install jq (Linux: sudo apt install jq)"; missing=1; }
command -v python3 >/dev/null 2>&1 || { warn "python3 가 없습니다: 직전 명령어 출력을 같이 보내는 기능이 꺼집니다."; missing=1; }
command -v perl >/dev/null 2>&1 || { warn "perl 이 없습니다: 직전 명령어 출력을 같이 보내는 기능이 꺼집니다."; missing=1; }
for n in hey qq; do
  p=$(command -v "$n" 2>/dev/null) || continue
  case $p in /*) warn "이미 $n 프로그램이 있습니다 ($p). hey-qq 가 이 이름을 가립니다. 설정의 HEY_NAMES 로 이름을 바꾸거나, 원래 프로그램은 command $n 으로 부르세요." ;; esac
done
case ${SHELL:-} in */zsh) ;; *) warn "기본 셸이 zsh 가 아닙니다 (${SHELL:-?}). chsh -s \"\$(command -v zsh)\" 로 바꿀 수 있습니다." ;; esac

# ── 4. zshrc ─────────────────────────────────────────────────
case $DIR in "$HOME"/*) DIR_IN_RC="\$HOME/${DIR#"$HOME"/}" ;; *) DIR_IN_RC=$DIR ;; esac
block() {
  say "$BEGIN"
  say "# 터미널에서 Claude 에게 묻기 (hey help). p10k instant prompt 보다 위에 있어야 합니다."
  say "[[ -r \"$DIR_IN_RC/hey.zsh\" ]] && source \"$DIR_IN_RC/hey.zsh\" && _hey_rec_start"
  say "$END"
}
show_block() {
  done_msg="위 줄을 넣은 뒤 새 터미널 창을 열고 hey 를 입력해 보세요."
  say ""
  say "$1 맨 위에 아래 줄을 넣으세요:"
  say ""
  block
  say ""
}

# 파일 맨 위에 넣는다. 파일 자체(권한·링크)는 그대로 두고 내용만 바꾼다.
# 원본은 설치 폴더에 둔다 (chezmoi 소스나 stow 폴더에 두면 관리 대상 파일이 되어 버림)
prepend() {
  t=$1
  if [ -f "$t" ]; then
    mkdir -p "$DIR/backup"
    bak=$DIR/backup/$(basename "$t").$(date +%Y%m%d-%H%M%S)
    cp "$t" "$bak"
    { block; say ""; cat "$bak"; } >"$t"
    say "zshrc: $t 맨 위에 넣음 (원본: $bak)"
  else
    mkdir -p "$(dirname "$t")"; block >"$t"
    say "zshrc: $t 를 새로 만듦"
  fi
}

target=$ZRC kind=plain
if command -v chezmoi >/dev/null 2>&1 && chezmoi source-path "$ZRC" >/dev/null 2>&1; then
  target=$(chezmoi source-path "$ZRC") kind=chezmoi
elif [ -L "$ZRC" ]; then
  real=$(realpath_of "$ZRC")
  case $real in /nix/store/*) kind=nix ;; *) target=$real kind=link ;; esac
fi

done_msg="새 터미널 창을 열고 hey 를 입력해 보세요."
if [ -f "$target" ] && grep -qF "$BEGIN" "$target"; then
  say "zshrc: $target 에 이미 들어 있음"
elif [ -f "$target" ] && grep -q '_hey_rec_start' "$target"; then
  say "zshrc: $target 이 이미 다른 경로에서 hey 를 불러옵니다. 그대로 둡니다."
  say "       이 설치본을 쓰려면 그 줄을 지우고 ./install.sh 를 다시 실행하세요."
elif [ "$EDIT_RC" = 0 ]; then
  show_block "$ZRC"
elif [ "$kind" = nix ]; then
  say "zshrc 가 home-manager 로 만든 파일이라 직접 고치지 않습니다."
  say "programs.zsh 의 initContent 에 lib.mkBefore 로(옛 버전은 initExtraFirst) 아래 줄을 넣으세요."
  show_block "home-manager 설정의"
elif [ "$kind" = chezmoi ]; then
  say "zshrc 를 chezmoi 가 관리합니다: $target"
  if ask "chezmoi 소스 파일 맨 위에 hey-qq 줄을 넣을까요?"; then
    prepend "$target"
    done_msg="chezmoi diff 로 확인하고 chezmoi apply 한 뒤 새 터미널 창을 열어 hey 를 입력해 보세요."
  else
    show_block "$target"
  fi
else
  [ "$kind" = link ] && say "zshrc 가 링크라 원본 파일을 고칩니다: $target"
  prepend "$target"
  [ "$kind" = link ] && say "       dotfiles 저장소에서 바뀐 내용을 커밋하세요."
fi

say ""
[ -n "$missing" ] && say "위 '!' 항목을 먼저 해결하세요."
say "$done_msg"
