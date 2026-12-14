# hey-qq

Warp 같은 모던 터미널에 들어 있는 AI 기능을 어떤 터미널에서든 쓸 수 있게 합니다. Ghostty, iTerm2, macOS 기본 터미널, Linux 터미널 어디서든 프롬프트에 바로 질문하고, 답을 본 뒤 그대로 다음 명령어를 입력합니다.

- 터미널 앱을 바꾸지 않습니다. zsh 설정에 한 줄을 넣으면 지금 쓰는 터미널에 붙습니다.
- 대화로 이어 갑니다. 같은 창에서는 앞 질문을 기억하고, 직전 명령어의 출력도 같이 봅니다.
- 답은 Claude 가 합니다. 이미 설치해 둔 Claude Code 의 로그인을 그대로 쓰고, 따로 API 키를 넣지 않습니다.

```
$ docker ps
CONTAINER ID   IMAGE     ...
...
$ hey 이중에서 네번째 컨테이너 로그 보는 법     ← 직전 명령어와 그 출력이 같이 갑니다
docker logs -f 3f2a9c
-f 를 빼면 지금까지 쌓인 로그만 출력합니다.
$ hey 최근 100줄만                             ← 같은 창에서는 앞 대화를 기억합니다
docker logs --tail 100 3f2a9c
$ qq 그 컨테이너 재시작
$ docker restart 3f2a9c█                       ← 다음 입력 줄에 들어가 있습니다. 확인하고 Enter
```

- `hey <질문>`: 답을 출력하고 프롬프트로 돌아옵니다.
- `qq <질문>`: 명령어만 받아 다음 입력 줄에 넣어 둡니다.
- zsh 전용입니다. macOS 와 Linux 에서 동작합니다.

## 필요한 것

- zsh
- [Claude Code](https://claude.com/claude-code) (`claude`)
- 둘 중 하나: Claude 구독(Pro, Max 등)으로 `claude` 에 로그인, 또는 Anthropic API 키
- jq
- python3, perl: 직전 명령어의 출력을 같이 보낼 때 씁니다. 없으면 이 기능만 꺼집니다.

## 설치

### Claude Code 같은 AI 에이전트로 설치

에이전트에게 아래 문장을 그대로 붙여 넣으세요. 에이전트가 [AI_INSTALL.md](AI_INSTALL.md) 를 읽고 dotfiles 관리 방식(chezmoi, yadm, stow, home-manager 등)을 확인한 뒤 거기에 맞게 설치합니다. 인증 방식(구독 로그인, API 키)은 에이전트가 물어봅니다.

```
https://raw.githubusercontent.com/terebyte/hey-qq/main/AI_INSTALL.md 를 읽고 그대로 이 컴퓨터에 hey-qq 를 설치해 줘.
```

### 직접 설치

```sh
curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/install.sh | sh
```

설치 스크립트는 다음을 합니다.

1. `hey.zsh` 와 `rec.py` 를 `~/.local/share/hey-qq` 에 복사합니다.
2. `~/.config/hey/config` 가 없으면 기본 설정을 만들고, 인증 방식을 묻습니다: Claude 구독 로그인(기본) 또는 API 키.
3. `~/.zshrc` 맨 위에 불러오는 줄 3줄을 넣습니다. 원본은 `~/.local/share/hey-qq/backup/` 에 남깁니다.
   - `~/.zshrc` 를 chezmoi 가 관리하면 chezmoi 소스 파일에 넣을지 묻습니다. `chezmoi apply` 는 직접 하세요.
   - `~/.zshrc` 가 심볼릭 링크(stow 등)면 링크가 가리키는 원본 파일에 넣습니다.
   - home-manager 가 만든 파일이면 고치지 않고 넣을 줄만 보여 줍니다.
4. 필요한 프로그램이 빠졌거나, `hey`·`qq` 라는 프로그램이 이미 있으면 알려 줍니다. 이름이 겹치면 설정의 `HEY_NAMES` 로 바꿀 수 있습니다.

설치한 뒤 **새 터미널 창**을 열어야 합니다. 직전 출력을 기록하는 기능은 새 창부터 켜집니다.

옵션

| 옵션 | 뜻 |
|---|---|
| `--auth=login`, `--auth=apikey` | 인증 방식을 묻지 않고 정함 (새 설정을 만들 때만) |
| `--no-rc` | zshrc 를 고치지 않고 넣을 줄만 보여 줌 |
| `--yes` | 묻지 않고 기본값으로 진행 |

설치 폴더는 `HEY_QQ_DIR` 로 바꿀 수 있습니다.

```sh
curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/install.sh | sh -s -- --auth=apikey
```

zshrc 에 들어가는 줄은 이렇습니다. 직접 넣을 때도 **p10k instant prompt 보다 위**에 두세요.

```zsh
# >>> hey-qq >>>
[[ -r "$HOME/.local/share/hey-qq/hey.zsh" ]] && source "$HOME/.local/share/hey-qq/hey.zsh" && _hey_rec_start
# <<< hey-qq <<<
```

업데이트는 설치 명령을 다시 실행하면 됩니다. 설정 파일은 덮어쓰지 않습니다.

## 제거

```sh
hey uninstall                                # 설정은 남김 (HEY_NAMES 로 이름을 바꿨으면 그 이름)
~/.local/share/hey-qq/uninstall.sh --purge   # 설정까지 지움
curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/uninstall.sh | sh   # hey 가 망가졌을 때
```

zshrc 에서 hey-qq 블록을 빼고(dotfiles 관리 도구가 있으면 그 원본 파일에서), 설치 폴더와 `~/.cache/hey` 를 지웁니다. chezmoi 소스를 고쳤으면 `chezmoi apply` 는 직접 하세요. 열려 있는 창에는 hey 가 남아 있고, 새 창부터 없어집니다.

AI 에이전트로 지우려면:

```
https://raw.githubusercontent.com/terebyte/hey-qq/main/AI_INSTALL.md 의 "제거" 를 읽고 그대로 hey-qq 를 지워 줘.
```

## 쓰는 법

```
hey <질문>             답을 출력
qq <질문>              명령어를 다음 입력 줄에 넣음
hey -m sonnet <질문>   이번만 다른 모델 (qq 도 같음)
<명령> | hey <질문>    표준 입력을 같이 보냄

hey ctx                맥락 크기·비용·기록 상태
hey new                맥락 초기화
hey config             설정 편집
hey uninstall          제거
hey, hey help          도움말 (qq 만 쳐도 나옴)
```

질문에 `?` 나 `*` 를 그대로 써도 됩니다.

## 설정

`hey config` 로 `~/.config/hey/config` 를 엽니다. 질문할 때마다 다시 읽으므로 저장하면 바로 적용됩니다.

| 항목 | 기본값 | 뜻 |
|---|---|---|
| `HEY_AUTH` | `login` | `login`: 구독 로그인, `apikey`: API 키 (쓴 만큼 과금) |
| `HEY_API_KEY_CMD` | 없음 | `apikey` 일 때 키를 꺼내는 명령 (키체인, 1Password 등). 비우면 `ANTHROPIC_API_KEY` |
| `HEY_MODEL` | `haiku` | 모델. `sonnet`, `opus` 또는 전체 모델 ID |
| `HEY_LIGHT` | `1` | 1 이면 hey 전용 프롬프트만 쓰고 가볍게 실행 (약 3초). 0 이면 평소 Claude Code 설정(CLAUDE.md 등)을 불러온 뒤 덧붙임 (더 느림) |
| `HEY_NAMES` | `(hey qq)` | 명령 이름. 같은 이름의 프로그램이 있을 때 바꿉니다 (새 창부터) |
| `HEY_RECORD` | `1` | 직전 명령어 출력 기록. 0 이면 끔 (새 창부터) |
| `HEY_MAX_LINES` | `200` | 직전 출력에서 보낼 마지막 줄 수 |
| `HEY_IDLE_MIN` | `30` | 이 시간(분) 동안 묻지 않으면 새 맥락으로 시작 |
| `HEY_IGNORE` | `*.env*` `*secret*` `*token*` 등 | 출력을 보내지 않을 명령어 패턴 (zsh glob) |
| `HEY_ENV` | 없음 | claude 를 부를 때만 얹을 환경 변수 |
| `HEY_PROMPT` | 한국어로 짧게 답하는 프롬프트 | 시스템 프롬프트 |

## 동작 방식

- **직전 출력**: 셸을 `rec.py` 안에서 한 번 더 띄우고, 화면에 나가는 출력을 `~/.cache/hey/rec-<pid>.log` 에 씁니다. 명령어마다 로그 파일 크기를 기억해 두었다가 직전 명령어의 출력만 잘라 보냅니다. 로그는 창을 닫으면 지워지고, 50MB 를 넘으면 비웁니다.
- **맥락**: 창마다 Claude 세션 하나를 이어 갑니다. 다른 창과는 섞이지 않습니다.
- **호출**: `claude -p --output-format json` 을 부릅니다. 기다리는 동안 스피너가 돌고, Ctrl-C 로 취소할 수 있습니다.

## 인증: 구독 로그인 또는 API 키

설정의 `HEY_AUTH` 로 고릅니다.

- `login` (기본): `claude` 에 로그인한 Claude 구독으로 답합니다. 환경에 `ANTHROPIC_API_KEY` 가 있어도 쓰지 않습니다. `claude` 는 키가 보이면 구독보다 키를 먼저 쓰기 때문에 hey 가 부를 때만 뺍니다.
- `apikey`: Anthropic API 키로 답합니다. 쓴 만큼 API 요금이 나가고, `hey ctx` 에 누적 금액이 나옵니다. 키는 `ANTHROPIC_API_KEY` 환경 변수에서 읽거나, `HEY_API_KEY_CMD` 로 키체인·1Password 에서 꺼냅니다. 키를 설정 파일에 직접 적지 마세요.

```zsh
HEY_AUTH=apikey
HEY_API_KEY_CMD='security find-generic-password -w -s anthropic-api-key'   # macOS 키체인
```

구독 로그인으로 쓸 때: hey-qq 는 로그인 정보를 읽거나 저장하지 않습니다. 사용자가 직접 설치하고 로그인한 공식 `claude` 를 `claude -p` 로 부르기만 합니다. 쓴 만큼 그 계정의 사용 한도에서 빠지고, Claude Code 를 쓸 때와 같은 [약관](https://code.claude.com/docs/en/legal-and-compliance)을 따릅니다. 자기 계정으로 자기 터미널에서 쓰는 용도입니다. 다른 사람의 질문을 내 구독으로 대신 처리하는 서비스로 만들면 약관에 어긋납니다.

## 보내는 내용과 빼는 법

질문과 함께 현재 폴더, 직전 명령어, 그 출력(마지막 200줄)이 Anthropic 으로 갑니다. 한 번 보낸 출력은 다시 보내지 않습니다.

- 명령어 앞에 공백을 붙여 실행하면 그 출력은 보내지 않습니다: ` cat .env`
- `HEY_IGNORE` 에 맞는 명령어도 보내지 않습니다.
- vim, less 같은 전체 화면 앱의 출력은 보내지 않습니다.
- tmux, zellij 안이나 하위 셸에서는 기록하지 않습니다. 질문만 갑니다.
- 기록을 아예 끄려면 설정에 `HEY_RECORD=0`, 이 창만 끄려면 `HEY_RECORD=0 zsh`.

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 로그인이 안 되어 있다고 나옴 | 터미널에서 `claude` 를 실행하고 `/login`. API 키로 쓰려면 `HEY_AUTH=apikey` |
| API 키가 올바르지 않다고 나옴 | `ANTHROPIC_API_KEY` 나 `HEY_API_KEY_CMD` 가 내놓는 키 |
| 직전 출력이 안 감 | `hey ctx` 의 "출력 기록" 상태. 설치 후 새 창을 열었는지, tmux 안이 아닌지 |
| 새 창의 프롬프트나 터미널 연동이 이상함 | 설정에 `HEY_RECORD=0` 을 넣고 새 창을 열어 기록 없이 쓰기 |
| 모델을 쓸 수 없다고 나옴 | `hey config` 에서 `HEY_MODEL` |
| 원래 쓰던 `hey` 프로그램(HTTP 부하 테스트 도구 등)이 가려짐 | `command hey` 로 부르거나, 설정의 `HEY_NAMES` 로 이름을 바꾸기 |

Ghostty 의 셸 연동은 안쪽 셸에서 다시 불러옵니다. 다른 터미널의 셸 연동이 안쪽 셸에서 빠지면 이슈로 알려 주세요.

## 파일 구성

| 파일 | 하는 일 |
|---|---|
| `hey.zsh` | 본체. `hey`·`qq` 명령, 명령어 경계 기록, claude 호출, 스피너, 오류 안내 |
| `rec.py` | 출력 기록기. 셸을 새 pty 안에서 띄우고 화면 출력을 로그 파일에도 씀 |
| `config.example` | 기본 설정. 설치할 때 `~/.config/hey/config` 로 복사 |
| `install.sh`, `uninstall.sh` | 설치·제거. POSIX sh 라 `curl \| sh` 로 돌아감 |
| `AI_INSTALL.md` | AI 에이전트가 따르는 설치 순서 |

## 설계에서 정한 것

- **백그라운드 프로세스 없음**: zshrc 에서 불러오는 함수와 설정 파일만 씁니다. 질문할 때만 `claude -p` 를 부릅니다.
- **직전 출력은 pty 기록기로**: tmux 없이 직전 명령어 출력을 얻으려고 셸을 기록기 안에서 띄웁니다. macOS 의 `script(1)` 은 창 크기 변경(SIGWINCH)을 안쪽 셸에 전하지 않아 vim 같은 화면이 깨져서, 전달하는 기록기를 python 으로 따로 만들었습니다.
- **zshrc 맨 위**: 기록기가 셸을 다시 띄우므로 p10k instant prompt 같은 초기화보다 먼저 실행해야 합니다. 바깥 셸은 기록기만 띄우고, 실제 초기화는 안쪽 셸에서 한 번만 합니다.
- **기록기가 실패해도 창은 뜸**: 기록기를 시작하지 못하면 기록 없이 평소처럼 셸을 띄웁니다.
- **도구 없이 부름**: 늘 `--tools "" --strict-mcp-config` 로 도구와 MCP 서버를 모두 빼고 부릅니다. 질문과 함께 가는 명령어 출력(웹페이지, 파일 내용 등)에 지시문이 숨어 있어도 명령 실행이나 메일 전송 같은 일로 이어지지 않습니다. `HEY_LIGHT=0` 이어도 같습니다.
- **가벼운 호출이 기본**: 슬래시 명령과 평소 시스템 프롬프트까지 빼면 답이 약 3초에 옵니다.
- **기록기가 멈춰도 창은 남음**: 안쪽 셸이 스스로 끝났을 때만 창을 닫습니다. 기록기가 오류나 kill 로 멈추면 창을 닫지 않고 기록 없이 셸을 다시 띄웁니다.
- **창마다 세션 하나**: 첫 질문의 세션 ID 를 그 셸 변수에 두고 `--resume` 으로 이어 갑니다. 오래 쉬면 새로 시작해서 맥락이 끝없이 커지지 않게 합니다.
- **qq 형식 지시는 메시지에**: 세션의 시스템 프롬프트는 첫 질문 때 정해지므로, hey 와 qq 를 섞어 써도 되도록 "명령어만" 지시는 메시지 끝에 붙입니다.
- **zshrc 는 표시한 블록만 고침**: 설치는 `# >>> hey-qq >>>` 블록을 맨 위에 넣고, 제거는 그 블록만 뺍니다. dotfiles 관리 도구가 있으면 그 원본 파일을 고치고, 원본 백업은 dotfiles 폴더가 아닌 설치 폴더에 둡니다.
