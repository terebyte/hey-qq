# hey-qq 설치 안내 (AI 에이전트용)

이 문서는 Claude Code 같은 AI 코딩 에이전트가 사용자의 컴퓨터에 hey-qq 를 설치할 때 따르는 순서입니다. 사람이 직접 설치하려면 [README.md](README.md) 의 "직접 설치" 를 보세요.

hey-qq 는 zsh 에서 `hey <질문>`, `qq <질문>` 으로 Claude 에게 바로 묻는 도구입니다. 저장소: https://github.com/terebyte/hey-qq

## 지킬 것

- 사용자의 dotfiles 관리 방식을 먼저 확인하고 거기에 맞춥니다. 관리되는 파일을 홈 디렉터리에서 직접 고치면 다음 동기화 때 덮어써집니다.
- 패키지 설치, `chezmoi apply`, `home-manager switch`, git commit·push 는 사용자에게 무엇을 할지 보여 주고 동의를 받은 뒤에만 합니다.
- zshrc 에 넣는 줄은 파일 **맨 위**, 특히 Powerlevel10k instant prompt 블록보다 위에 둡니다. 이 줄이 셸을 출력 기록기 안에서 다시 띄우기 때문입니다.
- 비밀값(API 키 등)을 `~/.config/hey/config` 에 넣지 않습니다.
- 끝나면 무엇을 어디에 바꿨는지 사용자에게 알립니다.

## 1. 환경 확인

```sh
uname -s; echo "$SHELL"; zsh --version
for c in claude jq python3 perl git curl chezmoi yadm stow home-manager; do printf '%s: ' $c; command -v $c || echo 없음; done
ls -l "${ZDOTDIR:-$HOME}/.zshrc"
```

- zsh 가 없거나 기본 셸이 zsh 가 아니면 사용자에게 알리고, 계속할지 묻습니다. hey-qq 는 zsh 에서만 동작합니다.
- `jq` 가 없으면 설치 명령(macOS `brew install jq`, Debian/Ubuntu `sudo apt install jq`, Fedora `sudo dnf install jq`)을 보여 주고 동의를 받아 설치합니다.
- `python3`, `perl` 이 없으면 직전 명령어 출력을 보내는 기능이 꺼진다고 알리고, 설치할지 묻습니다.
- `claude` 가 없으면 https://claude.com/claude-code 에서 설치하도록 안내합니다. 구독 로그인이든 API 키든 `claude` 는 있어야 합니다.
- `hey`, `qq` 라는 프로그램이 이미 있으면(`command -v hey`, 예: HTTP 부하 테스트 도구 rakyll/hey) 알리고, 명령 이름을 바꿀지 묻습니다. 바꾸면 설정의 `HEY_NAMES=(새이름1 새이름2)` 에 적습니다.

### 인증 방식 고르기

사용자에게 묻습니다: **Claude 구독 로그인**(기본) 또는 **Anthropic API 키**(쓴 만큼 과금).

- 구독 로그인: `env -u ANTHROPIC_API_KEY claude -p --output-format json "ok" </dev/null | jq -r '.api_error // "ok"'` 가 `no_credential` 이면 사용자에게 `claude` 를 실행해 `/login` 하라고 안내합니다. 설정은 `HEY_AUTH=login`(기본값).
- API 키: 설정에 `HEY_AUTH=apikey` 를 적습니다. 키는 설정 파일에 적지 않습니다. 사용자가 이미 `ANTHROPIC_API_KEY` 를 셸 설정(예: `~/.zshrc.local`)에서 export 하고 있으면 그대로 쓰고, 아니면 키체인·1Password 같은 곳에서 꺼내는 명령을 `HEY_API_KEY_CMD` 에 적자고 제안합니다. 사용자에게 키 값을 대화에 붙여 넣으라고 하지 않습니다.
- 설치 스크립트를 쓰면 `--auth=login` 또는 `--auth=apikey` 로 넘깁니다.

## 2. dotfiles 관리 방식 판별

위에서부터 처음 맞는 것을 고릅니다.

| 방식 | 확인 | 판정 |
|---|---|---|
| 이미 설치됨 | `grep -n 'hey-qq\|_hey_rec_start' ~/.zshrc` 에 결과가 있음 | 3-A 의 업데이트만 하고, 중복으로 넣지 않습니다 |
| chezmoi | `chezmoi source-path ~/.zshrc` 가 성공 | 3-B |
| home-manager | `~/.zshrc` 가 `/nix/store/` 를 가리키는 링크 | 3-C |
| yadm | `yadm ls-files 2>/dev/null` 에 `.zshrc` 가 있음 | 3-A 후, yadm 으로 커밋할지 묻습니다 |
| stow 등 심볼릭 링크 | `~/.zshrc` 가 다른 파일을 가리키는 링크 | 3-A (설치 스크립트가 원본 파일을 고칩니다). 끝나고 그 dotfiles 저장소에 커밋할지 묻습니다 |
| bare git 저장소 | `alias` 나 셸 설정에 `--git-dir=` 이 보이고 그 저장소가 `.zshrc` 를 추적 | 3-A 후, 그 저장소로 커밋할지 묻습니다 |
| 없음 | 위 어디에도 맞지 않음 | 3-A |

판별 결과와 앞으로 바꿀 파일을 사용자에게 한 번 보여 주고 진행합니다.

## 3. 설치

### 3-A. 설치 스크립트

```sh
curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/install.sh | sh -s -- --yes --auth=login   # 또는 --auth=apikey
```

스크립트는 `~/.local/share/hey-qq` 에 파일을 복사하고, `~/.config/hey/config` 가 없으면 만들고, zshrc 맨 위에 아래 블록을 넣습니다. 원본 zshrc 는 `~/.local/share/hey-qq/backup/` 에 남깁니다.

```zsh
# >>> hey-qq >>>
# 터미널에서 Claude 에게 묻기 (hey help). p10k instant prompt 보다 위에 있어야 합니다.
[[ -r "$HOME/.local/share/hey-qq/hey.zsh" ]] && source "$HOME/.local/share/hey-qq/hey.zsh" && _hey_rec_start
# <<< hey-qq <<<
```

### 3-B. chezmoi

chezmoi 를 쓰는 사용자는 다른 컴퓨터에서도 `chezmoi apply` 한 번으로 같은 환경을 받기를 기대합니다. 그래서 hey-qq 도 chezmoi 로 받게 합니다.

1. chezmoi 소스 폴더(`chezmoi source-path`)의 `.chezmoiexternal.toml` 에 다음을 더합니다. 파일이 `.chezmoiexternal.toml.tmpl` 이거나 YAML·JSON 형식이면 그 형식에 맞춰 씁니다.

   ```toml
   [".local/share/hey-qq"]
       type = "archive"
       url = "https://github.com/terebyte/hey-qq/archive/refs/heads/main.tar.gz"
       stripComponents = 1
       refreshPeriod = "168h"
   ```

2. `chezmoi source-path ~/.zshrc` 가 가리키는 소스 파일 맨 위에 3-A 의 블록을 넣습니다. 소스 파일이 템플릿(`.tmpl`)이어도 블록에 템플릿 문법이 없으므로 그대로 넣어도 됩니다.
3. 설정 파일도 chezmoi 로 관리할지 사용자에게 묻습니다. 관리한다면 저장소의 `config.example` 을 소스 폴더의 `dot_config/hey/config` 로 복사합니다. 관리하지 않으면 3-A 의 스크립트처럼 `~/.config/hey/config` 만 만듭니다. `hey config` 는 chezmoi 가 관리하는 설정이면 `chezmoi edit --apply` 로 엽니다.
4. 사용자의 chezmoi 저장소에 규칙 문서(CLAUDE.md, README 등)가 있으면 읽고 따릅니다. 예를 들어 관리 파일 목록이나 치트시트를 함께 고치라는 규칙이 있을 수 있습니다.
5. `chezmoi diff` 결과를 보여 주고, 사용자가 동의하면 `chezmoi apply` 합니다. 동의하지 않으면 사용자가 직접 실행하도록 명령어를 알려 줍니다.
6. 소스 저장소에 커밋할지는 사용자에게 묻습니다.

### 3-C. home-manager

`~/.zshrc` 를 직접 고치지 않습니다. 사용자의 home-manager 설정을 찾아 다음을 제안하고, 동의를 받아 고친 뒤 `home-manager switch` 는 사용자에게 맡깁니다.

```nix
{ pkgs, lib, ... }:
let
  hey-qq = pkgs.fetchFromGitHub {
    owner = "terebyte"; repo = "hey-qq"; rev = "main";
    hash = lib.fakeHash;  # 첫 빌드 오류 메시지의 hash 로 바꿉니다
  };
in {
  home.packages = [ pkgs.jq pkgs.python3 pkgs.perl ];
  xdg.configFile."hey/config".source = "${hey-qq}/config.example";
  programs.zsh.initContent = lib.mkBefore ''
    [[ -r ${hey-qq}/hey.zsh ]] && source ${hey-qq}/hey.zsh && _hey_rec_start
  '';
}
```

home-manager 가 오래된 버전이라 `initContent` 가 없으면 `programs.zsh.initExtraFirst` 를 씁니다. `xdg.configFile` 로 둔 설정은 읽기 전용이라 `hey config` 로 고칠 수 없다는 점도 알립니다.

## 4. 확인

```sh
zsh -ic 'whence -w _hey _qq && hey | head -3' </dev/null
```

`_hey: function`, `_qq: function` 과 도움말 첫 줄이 나오면 됩니다. 이 명령은 터미널이 없는 상태로 실행되므로 출력 기록은 켜지지 않는 것이 정상입니다.

로그인이 되어 있으면 실제 질문도 해 봅니다.

```sh
zsh -ic 'hey 1+1 은?' </dev/null
```

## 5. 사용자에게 알릴 것

- 새 터미널 창을 열어야 합니다. 직전 명령어 출력을 같이 보내는 기능은 새 창부터 켜집니다.
- 쓰는 법: `hey <질문>`, `qq <질문>`, `hey ctx`, `hey new`, `hey config`, `hey help` (이름을 바꿨으면 그 이름으로).
- 인증 방식과 바꾸는 법(`hey config` 의 `HEY_AUTH`). API 키면 쓴 만큼 과금되고 `hey ctx` 에 누적 금액이 나옵니다.
- 질문과 함께 직전 명령어의 출력이 Anthropic 으로 갑니다. 빼려면 명령어 앞에 공백을 붙여 실행하거나 `HEY_IGNORE` 에 패턴을 넣습니다.
- 새 창의 프롬프트나 터미널 연동이 이상하면 설정에 `HEY_RECORD=0` 을 넣으면 기록 없이 씁니다.
- 바꾼 파일 목록과, 사용자가 직접 해야 할 일(`chezmoi apply`, 커밋 등).

## 제거

1. 2 의 표로 dotfiles 관리 방식을 다시 판별합니다.
2. 방식에 따라 지웁니다.
   - 설치 스크립트로 설치한 경우(3-A): `~/.local/share/hey-qq/uninstall.sh --yes` 를 실행합니다. 그 파일이 없으면 `curl -fsSL https://raw.githubusercontent.com/terebyte/hey-qq/main/uninstall.sh | sh -s -- --yes` 를 씁니다. 스크립트가 zshrc(또는 그 원본 파일)에서 `# >>> hey-qq >>>` 블록을 빼고, 설치 폴더와 `~/.cache/hey` 를 지웁니다.
   - chezmoi(3-B): 소스 폴더의 `.chezmoiexternal` 에서 `.local/share/hey-qq` 항목을, zshrc 소스 파일에서 hey-qq 블록을 지웁니다. 설정을 chezmoi 로 관리했다면 지울지 묻습니다. `chezmoi diff` 를 보여 주고 동의를 받아 `chezmoi apply` 한 뒤 `~/.local/share/hey-qq` 와 `~/.cache/hey` 를 지웁니다.
   - home-manager(3-C): 설정에서 hey-qq 부분을 지우고 `home-manager switch` 는 사용자에게 맡깁니다.
3. 설정 폴더 `~/.config/hey` 까지 지울지 사용자에게 묻습니다. 지운다면 `uninstall.sh --purge --yes` 또는 직접 지웁니다.
4. dotfiles 저장소에 커밋할지 묻습니다.
5. 열려 있는 창에는 hey 가 남아 있고, 새 창부터 없어진다고 알립니다.
