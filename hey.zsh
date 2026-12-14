# hey / qq: 터미널에서 Claude 에게 바로 묻기. 도움말: hey help
# https://github.com/terebyte/hey-qq
#
# zshrc 맨 위(p10k instant prompt 보다 먼저)에서 불러온다:
#   [[ -r <설치 폴더>/hey.zsh ]] && source <설치 폴더>/hey.zsh && _hey_rec_start
#
# 구성
#   기록    rec.py 가 셸을 감싸 화면 출력을 ~/.cache/hey/rec-<pid>.log 에 쓴다 (창을 닫으면 지움)
#   경계    preexec/precmd 가 명령어마다 로그 파일 크기를 기억해 직전 명령어의 출력만 잘라 낸다
#   질문    claude -p --output-format json. 창마다 세션 하나를 이어 가고, 오래 쉬면 새로 시작한다
#   설정    ~/.config/hey/config (zsh 문법, 호출마다 다시 읽음)

zmodload -F zsh/stat b:zstat 2>/dev/null
zmodload zsh/datetime 2>/dev/null
zmodload zsh/zselect 2>/dev/null
autoload -Uz add-zsh-hook

typeset -g _HEY_HOME=${${(%):-%x}:A:h}
typeset -g _HEY_CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/hey

# 창 상태 (이 셸에만 있음)
typeset -g _hey_sid= _hey_cmd=
typeset -gi _hey_last=0 _hey_turns=0 _hey_ctx=0 _hey_win=0
typeset -gF _hey_cost=0
typeset -gi _hey_beg=-1 _hey_end=-1 _hey_pend=0 _hey_sent=1
typeset -ga _hey_tmp

# 이 셸이 rec.py 바로 아래에서 떴을 때만 기록을 쓴다 (tmux·zellij·하위 셸은 제외)
typeset -gi _hey_rec=0
[[ -n $HEY_REC_FILE && $PPID == $HEY_REC_PID ]] && _hey_rec=1

# 기본값 + 설정 파일. 호출하는 쪽이 HEY_* 를 local 로 선언해 두고 부른다.
_hey_defaults() {
  HEY_MODEL=haiku HEY_LIGHT=1 HEY_RECORD=1 HEY_IDLE_MIN=30 HEY_MAX_LINES=200
  HEY_NAMES=(hey qq)
  HEY_IGNORE=('*.env*' '*secret*' '*token*' '*password*' '*credential*' 'aws configure*' 'op *' 'pass *' 'gpg *')
  HEY_ENV=()
  HEY_AUTH=login HEY_API_KEY_CMD=
  HEY_PROMPT="${OSTYPE%%[0-9.-]*} zsh 터미널에서 받은 질문에 한국어로 짧게 답한다. \
실행할 명령어가 있으면 첫 줄에 명령어만 쓰고, 설명은 그 아래 1~3줄로 쓴다. 마크다운과 코드블록을 쓰지 않는다. \
메시지에 [직전 명령어]와 [출력]이 있으면 그 출력을 근거로 답한다. \
메시지 끝에 [형식: 명령어만]이 있으면 바로 실행할 명령어만 출력하고 설명은 쓰지 않는다."
  local f=${XDG_CONFIG_HOME:-$HOME/.config}/hey/config
  [[ -r $f ]] && source $f
  return 0
}
_hey_locals='local HEY_MODEL HEY_LIGHT HEY_RECORD HEY_IDLE_MIN HEY_MAX_LINES HEY_PROMPT HEY_AUTH HEY_API_KEY_CMD; local -a HEY_IGNORE HEY_ENV HEY_NAMES'

# ── 기록 시작 (zshrc 맨 위에서 호출) ─────────────────────────────
_hey_rec_start() {
  [[ -o interactive && -t 0 && -t 1 && -z $HEY_REC_FILE && $TERM != dumb ]] || return 0
  [[ ${HEY_RECORD-} == 0 ]] && return 0          # 환경 변수로 이 창만 끄기
  eval $_hey_locals; _hey_defaults
  (( HEY_RECORD )) || return 0
  (( $+commands[python3] )) && [[ -r $_HEY_HOME/rec.py ]] || return 0
  [[ -d $_HEY_CACHE ]] || mkdir -p -m 700 $_HEY_CACHE 2>/dev/null || return 0
  local f; for f in $_HEY_CACHE/rec-*(N); do          # 닫힌 창이 남긴 기록 정리
    kill -0 ${${f:t:r}#rec-} 2>/dev/null || rm -f -- $f
  done
  local st=$_HEY_CACHE/rec-$$.exit rc tty_saved=$(stty -g 2>/dev/null)
  rm -f -- $st
  HEY_REC_FILE=$_HEY_CACHE/rec-$$.log HEY_REC_STATUS=$st python3 -I $_HEY_HOME/rec.py zsh
  rc=$?
  # 안쪽 셸이 스스로 끝났으면 rec.py 가 종료 코드를 남긴다 → 이 창도 끝낸다
  if [[ -r $st ]]; then
    rc=$(<$st); rm -f -- $st
    exit $rc
  fi
  # 그 밖에는 기록기가 시작하지 못했거나(97) 도중에 멈춘 것 → 창을 닫지 않고 기록 없이 계속.
  # kill 로 멈췄으면 터미널이 raw 모드로 남으므로(Ctrl-C 안 먹음) 원래 설정으로 되돌린다.
  [[ -n $tty_saved ]] && stty $tty_saved 2>/dev/null
  (( rc == 97 )) || print -u2 "hey: 출력 기록기가 멈춰서 기록 없이 셸을 다시 띄웁니다."
  return 0
}

# Ghostty 셸 연동은 바깥 셸에만 들어가므로 안쪽 셸에서 다시 불러온다
if (( _hey_rec )) && [[ -r ${GHOSTTY_RESOURCES_DIR-}/shell-integration/zsh/ghostty-integration ]]; then
  source $GHOSTTY_RESOURCES_DIR/shell-integration/zsh/ghostty-integration
fi

# ── 명령어 경계 ──────────────────────────────────────────────
_hey_preexec() {
  (( _hey_rec )) || return
  (( ${_hey_names[(Ie)${${(z)1}[1]}]} )) && return  # 질문 자체는 직전 명령어로 치지 않는다
  _hey_cmd=$1 _hey_pend=1 _hey_beg=-1
  zstat -A _hey_tmp +size -- $HEY_REC_FILE 2>/dev/null && _hey_beg=$_hey_tmp[1]
}
_hey_precmd() {
  (( _hey_pend )) || return
  _hey_pend=0 _hey_end=-1 _hey_sent=0
  zstat -A _hey_tmp +size -- $HEY_REC_FILE 2>/dev/null && _hey_end=$_hey_tmp[1]
}
add-zsh-hook preexec _hey_preexec
add-zsh-hook precmd _hey_precmd

# 직전 명령어의 출력 (아직 안 보냈고, 제외 대상이 아닐 때만). 제어 문자를 걷어 낸다.
_hey_last_output() {
  (( _hey_rec && !_hey_sent && _hey_beg >= 0 && _hey_end > _hey_beg && $+commands[perl] )) || return 1
  [[ $_hey_cmd == ' '* ]] && return 1
  local p; for p in $HEY_IGNORE; do [[ $_hey_cmd == ${~p} ]] && return 1; done
  zstat -A _hey_tmp +size -- $HEY_REC_FILE 2>/dev/null && (( _hey_tmp[1] >= _hey_end )) || return 1
  tail -c +$((_hey_beg + 1)) -- $HEY_REC_FILE | head -c $((_hey_end - _hey_beg)) | perl -0777 -pe '
    if (/\e\[\?(?:1049|1047|47)h/) { $_ = "(전체 화면 앱이라 출력을 넣지 않음)\n"; next }
    s/\e\][^\a\e]*(?:\a|\e\\)//g;
    s/\e\[[0-9;?<>=]*[ -\/]*[@-~]//g;
    s/\e[()][0-9A-Za-z]//g; s/\e[=>78DEHMc]//g;
    s/\r+\n/\n/g; s/^.*\r//mg;
    s/[\x00-\x08\x0b-\x1f\x7f]//g;
  ' | tail -n $HEY_MAX_LINES
}

# ── 질문 ────────────────────────────────────────────────────
_hey_reset() { _hey_sid= _hey_turns=0 _hey_ctx=0 _hey_win=0 _hey_cost=0 _hey_last=0; }

# 명령을 백그라운드로 돌리며 스피너를 보여 준다. Ctrl-C 면 130.
_hey_spin() {
  setopt local_options local_traps no_monitor no_notify
  local -i cancel=0 i=0 t0=$EPOCHSECONDS pid
  local frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  trap 'cancel=1' INT
  "$@" &
  pid=$!
  while kill -0 $pid 2>/dev/null && (( !cancel )); do
    [[ -t 2 ]] && printf '\r\e[2m%s 생각 중… %ds\e[0m\e[K' ${frames[i++ % 10 + 1]} $((EPOCHSECONDS - t0)) >&2
    if (( $+builtins[zselect] )); then zselect -t 10 2>/dev/null; else sleep 0.1; fi
  done
  [[ -t 2 ]] && printf '\r\e[K' >&2
  if (( cancel )); then
    pkill -P $pid 2>/dev/null; kill $pid 2>/dev/null; wait $pid 2>/dev/null
    print -u2 "취소"
    return 130
  fi
  wait $pid
}

# 서브셸: 캐시 폴더에서(프로젝트 세션 목록을 어지르지 않게) 인증을 정하고 HEY_ENV 를 얹어 실행.
# claude 는 ANTHROPIC_API_KEY 가 있으면 구독 로그인보다 그걸 먼저 쓰므로, login 이면 지운다.
_hey_call() {
  ( cd $_HEY_CACHE || exit 1
    if [[ $HEY_AUTH == apikey ]]; then export ANTHROPIC_API_KEY=$_hey_key; else unset ANTHROPIC_API_KEY; fi
    (( $#HEY_ENV )) && export "${HEY_ENV[@]}"
    claude "$@" </dev/null >$_hey_out 2>$_hey_err )
}

# HEY_AUTH=apikey 일 때 쓸 키: HEY_API_KEY_CMD 의 출력, 없으면 환경 변수 ANTHROPIC_API_KEY
_hey_api_key() {
  if [[ -n $HEY_API_KEY_CMD ]]; then eval "$HEY_API_KEY_CMD" 2>/dev/null
  else print -rn -- ${ANTHROPIC_API_KEY-}; fi
}

_hey_ask() {  # $1 = answer | cmd
  setopt local_options extended_glob
  local kind=$1; shift
  eval $_hey_locals; _hey_defaults
  if [[ $1 == -m ]]; then
    [[ -n $2 ]] || { print -u2 "hey: -m 뒤에 모델 이름이 필요합니다"; return 2; }
    HEY_MODEL=$2; shift 2
  fi
  (( $# )) || { _hey_help; return 0; }
  (( $+commands[claude] )) || { print -u2 "hey: claude 가 없습니다. Claude Code 를 설치하세요: https://claude.com/claude-code"; return 127; }
  (( $+commands[jq] )) || { print -u2 "hey: jq 가 없습니다. 설치: brew install jq (Linux: apt install jq)"; return 127; }
  [[ -d $_HEY_CACHE ]] || mkdir -p -m 700 $_HEY_CACHE 2>/dev/null \
    || { print -u2 "hey: 캐시 폴더를 만들 수 없습니다: $_HEY_CACHE"; return 1; }

  # 보낼 메시지
  local input= out= msg="[현재 폴더] $PWD"
  [[ -t 0 ]] || input=$(cat)
  out=$(_hey_last_output)
  [[ -n $out ]] && msg+=$'\n\n[직전 명령어] '$_hey_cmd$'\n[출력]\n'$out
  [[ -n $input ]] && msg+=$'\n\n[표준 입력]\n'$input
  msg+=$'\n\n[질문] '"$*"
  [[ $kind == cmd ]] && msg+=$'\n[형식: 명령어만]'

  # 오래 쉬었으면 새 맥락
  if [[ -n $_hey_sid ]] && (( EPOCHSECONDS - _hey_last > HEY_IDLE_MIN * 60 )); then
    _hey_reset
    print -u2 "(${HEY_IDLE_MIN}분 넘게 쉬어서 새 맥락으로 시작합니다)"
  fi

  # 도구와 MCP 서버는 늘 뺀다. 질문과 함께 가는 명령어 출력에 지시문이 섞여 있어도
  # 그걸 따라 명령 실행·메일 전송 같은 일을 하지 못하게 한다.
  local -a opts=(-p --model $HEY_MODEL --output-format json --tools "" --strict-mcp-config)
  if (( HEY_LIGHT )); then
    opts+=(--disable-slash-commands --system-prompt "$HEY_PROMPT")
  else
    opts+=(--append-system-prompt "$HEY_PROMPT")
  fi

  local _hey_key=
  case $HEY_AUTH in
    login) ;;
    apikey)
      _hey_key=$(_hey_api_key)
      [[ -n $_hey_key ]] || {
        print -u2 "hey: API 키를 찾지 못했습니다. ANTHROPIC_API_KEY 를 export 하거나(~/.zshrc.local 등) hey config 의 HEY_API_KEY_CMD 를 채우세요."
        return 1; } ;;
    *) print -u2 "hey: HEY_AUTH 는 login 이나 apikey 여야 합니다 (지금: $HEY_AUTH)"; return 1 ;;
  esac

  local _hey_out=$_HEY_CACHE/.out.$$ _hey_err=$_HEY_CACHE/.err.$$
  local js err rc try
  for try in 1 2; do
    if [[ -n $_hey_sid ]]; then _hey_spin _hey_call "${opts[@]}" --resume $_hey_sid $msg
    else _hey_spin _hey_call "${opts[@]}" $msg; fi
    rc=$?
    js=$(<$_hey_out 2>/dev/null) err=$(<$_hey_err 2>/dev/null)
    rm -f -- $_hey_out $_hey_err
    (( rc == 130 )) && return 130
    # 이어 가던 세션이 없어졌으면 새 맥락으로 한 번 더
    if [[ -n $_hey_sid && -z $js && $err == *"No conversation found"* ]]; then
      _hey_reset; print -u2 "(이전 맥락을 찾지 못해 새로 시작합니다)"; continue
    fi
    break
  done

  if [[ -z $js ]] || ! jq -e . >/dev/null 2>&1 <<<$js; then
    print -u2 "hey: 응답을 읽지 못했습니다 (종료 코드 $rc)"
    [[ -n $err ]] && print -ru2 -- $err
    return 1
  fi

  local is_error api_error sid result cost ctx win
  eval "$(jq -r '@sh "is_error=\(.is_error) api_error=\(.api_error // "") sid=\(.session_id // "") result=\(.result // "") cost=\(.total_cost_usd // 0) ctx=\([.usage | .input_tokens, .cache_creation_input_tokens, .cache_read_input_tokens, .output_tokens | . // 0] | add) win=\([.modelUsage[]?.contextWindow // 0] | max // 0)"' <<<$js)"

  if [[ $is_error == true ]]; then
    if [[ $api_error == no_credential ]]; then
      print -u2 "hey: 로그인이 안 되어 있습니다. 터미널에서 claude 를 실행한 뒤 /login 하세요. API 키로 쓰려면 hey config 에서 HEY_AUTH=apikey"
    elif [[ $result == *"Invalid API key"* ]]; then
      if [[ $HEY_AUTH == apikey ]]; then print -u2 "hey: API 키가 올바르지 않습니다. ANTHROPIC_API_KEY 나 HEY_API_KEY_CMD 를 확인하세요."
      else print -u2 "hey: API 키 오류입니다. HEY_ENV 에 키를 넣었다면 빼거나 HEY_AUTH=apikey 로 바꾸세요."; fi
    elif [[ $err == *unrecognized_model* || $result == *"issue with the selected model"* ]]; then
      print -u2 "hey: 모델 '$HEY_MODEL' 을 쓸 수 없습니다. hey config 에서 HEY_MODEL 을 확인하세요."
    else
      print -ru2 -- "hey: ${result:-알 수 없는 오류}${api_error:+ ($api_error)}"
    fi
    return 1
  fi

  _hey_sid=$sid _hey_last=$EPOCHSECONDS _hey_ctx=$ctx
  (( win )) && _hey_win=$win
  (( _hey_turns++, _hey_cost += cost ))
  [[ -n $out ]] && _hey_sent=1

  if [[ $kind == cmd ]]; then
    result=${(F)${(@f)result:#'```'*}}             # 혹시 붙은 코드블록 줄 제거
    result=${result##[[:space:]]#}; result=${result%%[[:space:]]#}
    [[ -n $result ]] || { print -u2 "qq: 받은 명령어가 없습니다"; return 1; }
    print -z -- $result
  else
    print -r -- $result
  fi
}

# ── 보조 명령 ────────────────────────────────────────────────
_hey_num() { local n=$1 r=; while (( ${#n} > 3 )); do r=,${n[-3,-1]}$r; n=${n[1,-4]}; done; print -rn -- $n$r; }

_hey_ctx_show() {
  local envrec=${HEY_RECORD-}
  eval $_hey_locals; _hey_defaults
  local rec
  if (( _hey_rec )); then rec="켜짐"
  elif [[ -n $HEY_REC_FILE ]]; then rec="꺼짐 (tmux·zellij·하위 셸 안)"
  elif (( ! HEY_RECORD )) || [[ $envrec == 0 ]]; then rec="꺼짐 (설정)"
  else rec="꺼짐 (새 창부터 켜짐)"; fi
  print "출력 기록: $rec · 모델: $HEY_MODEL · 인증: ${${HEY_AUTH:/apikey/API 키 (사용량만큼 과금)}:/login/구독 로그인}"
  if [[ -z $_hey_sid ]]; then
    print "맥락: 없음 (다음 질문부터 시작)"
    return
  fi
  local ago=$(( (EPOCHSECONDS - _hey_last) / 60 ))
  printf '맥락: 질문 %d번 · %s / %s 토큰 (%.1f%%) · 누적 $%.4f · 마지막 질문 %s\n' \
    $_hey_turns "$(_hey_num $_hey_ctx)" "$(_hey_num $_hey_win)" \
    $(( _hey_win ? 100.0 * _hey_ctx / _hey_win : 0 )) $_hey_cost \
    "$( (( ago )) && print "${ago}분 전" || print "방금")"
  (( EPOCHSECONDS - _hey_last > HEY_IDLE_MIN * 60 )) && print "  (${HEY_IDLE_MIN}분이 지나서 다음 질문은 새 맥락으로 시작합니다)"
  return 0
}

_hey_config() {
  local f=${XDG_CONFIG_HOME:-$HOME/.config}/hey/config
  if (( $+commands[chezmoi] )) && chezmoi source-path $f >/dev/null 2>&1; then
    chezmoi edit --apply $f
    return
  fi
  if [[ ! -e $f && -r $_HEY_HOME/config.example ]]; then
    mkdir -p ${f:h} && cp $_HEY_HOME/config.example $f
  fi
  ${EDITOR:-vi} $f
}

_hey_help() {
  eval $_hey_locals; _hey_defaults
  local h=${_hey_names[1]:-hey} q=${_hey_names[2]:-qq}
  print -r -- "$h / $q: 터미널에서 Claude 에게 바로 묻기

  $h <질문>             답을 출력하고 프롬프트로 돌아옴
  $q <질문>              명령어만 받아 다음 입력 줄에 넣어 둠 (확인·수정 후 Enter)
  $h -m sonnet <질문>   이번만 다른 모델 ($q 도 같음)
  <명령> | $h <질문>    표준 입력을 함께 보냄

  직전 명령어와 그 출력은 자동으로 같이 갑니다.
    빼려면 명령어 앞에 공백을 붙여 실행하거나( cat .env), 설정의 HEY_IGNORE 에 패턴을 넣으세요.
  같은 창에서는 앞 대화를 기억합니다. ${HEY_IDLE_MIN}분 동안 묻지 않으면 새로 시작합니다.

  $h ctx       맥락 크기·비용·기록 상태
  $h new       맥락 초기화
  $h config    설정 편집 (모델, 인증 방식, 명령 이름, 기록 끄기, 제외 패턴, 프롬프트, 환경 변수)
  $h uninstall 제거 (설정은 남김. 설정까지: ~/.local/share/hey-qq/uninstall.sh --purge)
  $h help      이 도움말 ($h, $q 만 쳐도 나옴)"
}

_hey() {
  if (( $# <= 1 )); then
    case $1 in
      ''|help|-h|--help) _hey_help; return ;;
      ctx)    _hey_ctx_show; return ;;
      new)    _hey_reset; print "새 맥락으로 시작합니다."; return ;;
      config) _hey_config; return ;;
      uninstall)
        if [[ -r $_HEY_HOME/uninstall.sh ]]; then sh $_HEY_HOME/uninstall.sh
        else print -u2 "hey: 설치 스크립트로 설치한 것이 아닙니다. zshrc 에서 hey 를 불러오는 줄을 지우세요."; return 1; fi
        return ;;
    esac
  fi
  _hey_ask answer "$@"
}
_qq() {
  if (( $# <= 1 )) && [[ $1 == (|help|-h|--help) ]]; then _hey_help; return; fi
  _hey_ask cmd "$@"
}

# 명령 이름: 설정의 HEY_NAMES (기본 hey qq). 같은 이름의 프로그램은 `command hey` 로 부른다.
# noglob: 질문에 ? * 를 써도 'no matches found' 가 안 난다
typeset -ga _hey_names
_hey_alias() {
  eval $_hey_locals; _hey_defaults
  local n; for n in ${HEY_NAMES[1]:-hey} ${HEY_NAMES[2]:-qq}; do
    [[ $n =~ '^[A-Za-z0-9_][A-Za-z0-9_.-]*$' ]] || { print -u2 "hey: HEY_NAMES 의 '$n' 은 명령 이름으로 쓸 수 없어 기본값을 씁니다"; HEY_NAMES=(hey qq); break; }
  done
  _hey_names=(${HEY_NAMES[1]:-hey} ${HEY_NAMES[2]:-qq})
  alias $_hey_names[1]='noglob _hey' $_hey_names[2]='noglob _qq'
}
_hey_alias
