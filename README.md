# headscale-lxc

Proxmox VE에 [headscale](https://github.com/juanfont/headscale) 서버를 한 줄 명령으로 설치하고 업그레이드하는 스크립트입니다.

LXC 하나에 다음 세 가지를 설치합니다. Docker는 쓰지 않습니다.

| 프로그램 | 역할 |
|---|---|
| headscale | Tailscale 제어 서버, 자체 DERP 중계 |
| [Headplane](https://github.com/tale/headplane) | 웹 관리 화면 (`/admin`) |
| Caddy | HTTPS 접속과 인증서 자동 발급 |

> [!WARNING]
> headscale `0.29.0` 이상을 설치할 수 있습니다. 0.30은 아직 베타입니다. 이 스크립트는 Proxmox 명령을 모의로 바꾼 환경에서 시험했고, 실제 Proxmox에서는 아직 검증하지 않았습니다.

## 빠른 시작

Proxmox 호스트의 셸에서 root로 실행합니다.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)"
```

메뉴에서 **install**을 고르고 화면에 따라 값을 입력합니다. 마지막 요약 화면에서 확인해야 LXC가 만들어집니다.

### 준비물

- 인터넷에 연결된 Proxmox VE 호스트 (amd64 또는 arm64, 시험은 amd64에서만 했습니다)
- 공인 IP를 가리키는 도메인 (예: `hs.example.com`)
- 외부 TCP 443을 포워딩할 수 있는 공유기
- LXC에 줄 비어 있는 고정 IP
- 선택: Cloudflare API 토큰 ([필요한 경우](#cloudflare-토큰))

## 설치 후 할 일

1. 공유기에서 **외부 TCP 443 → LXC IP의 443**을 포워딩합니다.
2. 내부 DNS에서 도메인이 LXC IP를 가리키게 합니다.
3. Proxmox 호스트에서 Caddy를 다시 시작해 인증서를 발급받습니다.
   ```bash
   pct exec <CTID> -- systemctl restart caddy
   ```
4. 웹 화면 로그인용 API 키를 만들고 `https://<도메인>/admin`에 접속합니다.
   ```bash
   pct exec <CTID> -- headscale api keys create -e 90d   # 0.30
   pct exec <CTID> -- headscale apikeys create -e 90d    # 0.29
   ```
5. 기기를 연결합니다.
   ```bash
   tailscale up --login-server https://<도메인>
   ```

`CTID`는 Proxmox가 컨테이너마다 붙이는 번호입니다. `pct list`로 확인할 수 있습니다.

## 명령

메뉴를 거치지 않고 명령을 바로 지정할 수 있습니다. `--` 뒤에 적습니다.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)" -- upgrade 105
```

| 명령 | 설명 |
|---|---|
| `install` | 새 LXC 설치 |
| `upgrade [CTID] [버전]` | headscale 업그레이드 |
| `upgrade-ui [CTID] [버전]` | Headplane 업그레이드 |
| `status [CTID]` | 버전, 서비스 상태, 기기 수 |
| `versions` | 설치할 수 있는 headscale 버전 목록 |

LXC 안에서는 `hs-manage`를 씁니다. `pct enter <CTID>`로 들어갑니다.

| 명령 | 설명 |
|---|---|
| `hs-manage status` | 상태 확인 |
| `hs-manage versions` | 버전 목록 |
| `hs-manage upgrade [버전]` | headscale 업그레이드 |
| `hs-manage upgrade-ui <버전>` | Headplane 업그레이드 |
| `hs-manage backup` | 백업 만들기 |
| `hs-manage apply` | 직접 복사한 파일 적용 ([기존 서버에서 옮기기](#기존-서버에서-옮기기)) |

## 설정 항목

### 항상 묻는 항목

| 항목 | 변수 | 기본값 |
|---|---|---|
| headscale 버전 | `HS_VERSION` | 목록에서 선택 (`0.29.0` 이상) |
| 공개 도메인 | `DOMAIN` | 없음 (필수) |
| MagicDNS 도메인 | `BASE_DOMAIN` | `ts.<상위 도메인>` |
| Cloudflare 사용 (0.30부터) | `USE_CF` | `no` |
| Cloudflare 존, 토큰 | `CF_ZONE` `CF_TOKEN` | 사용할 때만 입력 |
| 컨테이너 번호 | `CTID` | 다음 빈 번호 |
| 스토리지 | `STORAGE` | 목록에서 선택 |
| 네트워크 브리지 | `BRIDGE` | 목록에서 선택 |
| 고정 IP | `IP` | 없음 (필수, 예: `192.168.1.21/24`) |
| 게이트웨이 | `GW` | 브리지에 맞춰 제안 |

- 브리지는 **LAN 쪽**을 고르세요. 통신사 회선에 연결된 WAN 브리지를 고르면 안 됩니다. Proxmox 자신이 쓰는 브리지에는 `Proxmox's own network`라고 표시됩니다. Linux 브리지와 Open vSwitch 브리지를 모두 지원합니다.
- 공개 도메인은 MagicDNS 도메인 안에 있으면 안 됩니다. `hs.example.com`과 `ts.example.com`은 괜찮습니다.

### 고급 모드에서만 묻는 항목

| 항목 | 변수 | 기본값 |
|---|---|---|
| DNS 서버 | `DNS` | 게이트웨이 |
| VLAN 태그 | `VLAN` | Proxmox와 같은 브리지면 같은 태그, 아니면 없음 |
| 호스트 이름 | `CT_HOSTNAME` | `headscale` |
| CPU / 메모리(MB) / 디스크(GB) | `CORES` `MEMORY` `DISK` | `1` / `1024` / `8` |
| Headplane 버전 | `HP_VERSION` | `0.8.4` |
| Let's Encrypt 이메일 | `ACME_EMAIL` | 없음 |
| 자체 DERP 중계 | `DERP` | `yes` |
| Tailscale 공용 DERP | `PUBLIC_DERP` | `yes` |
| `/admin` 허용 대역 | `ADMIN_ALLOW` | 사설 IP 대역, Tailscale 대역 |

### 묻지 않고 설치하기

`YES=1`과 필요한 변수를 함께 줍니다. 나머지는 기본값을 쓰며, headscale 기본 버전은 `0.30.0-beta.1`입니다.

```bash
YES=1 DOMAIN=hs.example.com IP=192.168.1.21/24 \
  bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)" -- install
```

토큰을 명령줄에 적으면 셸 기록에 남으므로 화면에서 입력하는 편이 안전합니다.

### Cloudflare 토큰

`<기기>.<MagicDNS 도메인>` 주소의 HTTPS 인증서를 발급할 때만 필요합니다. `tailscale cert`나 `tailscale serve`를 쓰는 경우입니다. VPN 연결과 공개 도메인의 인증서에는 필요 없습니다. headscale 0.30부터 지원하므로 0.29를 고르면 묻지 않습니다.

- **사용하는 곳:** headscale이 도메인 확인용 DNS 레코드를 등록할 때 직접 씁니다.
- **필요한 권한:** 해당 존의 `DNS:Edit`. `Zone:Read`도 있으면 설치 중에 토큰을 확인할 수 있습니다.
- **저장 위치:** LXC의 `/etc/headscale/headscale.env` (root만 읽기 가능)

## 업그레이드

headscale은 다음 순서로 올립니다.

1. Proxmox 스냅샷을 만듭니다. 스토리지가 지원하지 않으면 건너뜁니다.
2. 새 버전으로 설정을 검사하고, DB 사본으로 시험 실행합니다.
3. 서비스를 멈추고 백업한 뒤 새 버전을 설치합니다.
4. 실패하면 이전 버전과 DB로 자동으로 되돌립니다.

0.29에서 0.30으로 올릴 때는 이름이 바뀐 설정도 자동으로 고칩니다. 0.30으로 올린 뒤에는 0.29로 내려갈 수 없고, 0.30은 Tailscale 클라이언트 `1.86.0` 이상이 필요합니다. 기기 인증서(Cloudflare)는 자동으로 켜지지 않습니다.

하위 버전으로 내리거나 마이너 버전을 건너뛸 수는 없습니다. 올리기 전에 [headscale 변경 내역](https://github.com/juanfont/headscale/releases)을 확인하세요.

Caddy와 Debian은 LXC 안에서 `apt update && apt upgrade`로 업데이트합니다. 스크립트의 업그레이드는 이미 만들어진 Caddy 설정을 바꾸지 않습니다.

## 백업

`hs-manage backup`과 업그레이드는 LXC 안의 `/var/backups/headscale`에 백업을 만듭니다. 백업하는 동안 headscale이 잠시 멈춥니다.

- 백업에는 **서버 키와 토큰이 들어 있으므로** 공개된 곳에 두지 마세요.
- LXC를 지우면 이 백업도 사라집니다. Proxmox의 **Datacenter → Backup**에서 LXC 전체를 다른 저장소로 정기 백업하세요.
- 오래된 백업은 자동으로 지워지지 않습니다.
- 복원 명령은 없습니다. 압축을 직접 풀어 파일을 되돌립니다.

## 기존 서버에서 옮기기

SQLite를 쓰는 headscale 0.29 최신 버전 또는 0.30 개발 버전에서 옮기는 방법입니다. 서버 키와 DB를 함께 옮기고 도메인을 그대로 쓰면 기기를 다시 등록하지 않아도 됩니다.

1. 이 스크립트로 새 LXC를 설치합니다. 도메인, MagicDNS 도메인, Cloudflare 설정은 **기존 서버와 똑같이** 입력합니다. headscale은 기존과 같거나 더 높은 버전을 고릅니다. 0.30 개발 버전의 DB는 0.29에서 쓸 수 없습니다.
2. **기존 headscale을 멈춥니다.** 두 서버를 동시에 켜 두면 안 됩니다.
3. 기존 설정과 데이터 폴더를 LXC의 `/root/old/config`, `/root/old/data`로 복사합니다.
4. LXC 안에서 실행합니다.
   ```bash
   systemctl stop headplane headscale
   rm -f /var/lib/headscale/db.sqlite*
   cp /root/old/config/* /etc/headscale/
   cp /root/old/data/db.sqlite* /root/old/data/*.key /var/lib/headscale/
   hs-manage apply
   ```
5. 표시된 기기 수가 맞는지 확인하고, 공유기 포워딩과 내부 DNS를 새 LXC로 바꿉니다.
6. 정상 동작을 확인한 뒤 `/root/old`를 지웁니다.

`db.sqlite-wal`에 최근 변경 내용이 남아 있을 수 있으니 `db.sqlite*`를 모두 복사해야 합니다. `apply`는 0.30을 설치했다면 이름이 바뀐 설정을 고치고, 권한 정리와 검사를 거쳐 서비스를 시작합니다. 기존 설정 파일의 경로가 `/etc/headscale`, `/var/lib/headscale`과 다르면 먼저 고쳐야 합니다.

문제가 있으면 새 LXC를 끄고 포워딩과 DNS를 되돌린 뒤 기존 서버를 다시 켭니다.

## 포트와 접근 제한

| 포트 | 용도 | 접근 범위 |
|---|---|---|
| TCP 443 | Caddy | LAN, 외부 (공유기 포워딩 필요) |
| UDP 443 | Caddy HTTP/3 | LAN, 외부 포워딩 불필요 |
| UDP 3478 | headscale STUN (자체 DERP 사용 시) | LAN, 외부 포워딩 불필요 |
| TCP 18081 | headscale | LXC 내부 전용 |
| TCP 3000 | Headplane | LXC 내부 전용 |

`/admin`은 허용한 대역에서만 열리고 나머지는 403으로 막힙니다. 설치 후에는 LXC의 `/etc/caddy/Caddyfile`에서 `remote_ip` 줄을 고치고 `systemctl restart caddy`를 실행합니다.

- 외부에서는 Tailscale을 켜도 공개 도메인이 공인 IP로 연결되므로 `/admin`이 막힐 수 있습니다.
- 공유기가 외부 접속의 출발지를 LAN IP로 바꾸면 차단되지 않습니다. 설치 후 휴대폰 LTE로 `/admin`이 403인지 확인하세요.

## 문제 해결

LXC 안에서 상태와 로그를 확인합니다.

```bash
hs-manage status
journalctl -u headscale -n 50 --no-pager
journalctl -u headplane -n 50 --no-pager
journalctl -u caddy -n 50 --no-pager
```

| 증상 | 확인할 것 |
|---|---|
| `no working network or DNS` | 브리지, IP, 게이트웨이, DNS 값 |
| 인증서 오류 | 도메인의 공인 IP와 외부 TCP 443 포워딩, 이후 `systemctl restart caddy` |
| `missing api_token` | `/etc/headscale/headscale.env`의 `HEADSCALE_DNS_CHALLENGE_PROVIDER_API_TOKEN` |
| `/admin`이 403 | 접속한 기기의 IP가 허용 대역인지 |
| 기기가 연결되지 않음 | Tailscale 클라이언트 버전 (0.29는 `1.80.0`, 0.30은 `1.86.0` 이상) |

설치에 실패한 LXC는 원인을 볼 수 있도록 지우지 않고 남겨 둡니다. 아래 명령은 **LXC와 안의 데이터를 모두 삭제**하므로 번호를 꼭 확인하세요.

```bash
pct stop <CTID>
pct destroy <CTID>
```

## 개발

```text
install.sh     한 줄 명령의 시작점. 저장소를 내려받아 host/main.sh를 실행
lib/           공통 값과 함수, 릴리스 목록과 버전 비교
host/          Proxmox 호스트: 설치 화면, 입력 검사, LXC 생성
ct/            LXC 내부: 설치, 설정, 업그레이드 (hs-manage)
templates/     headscale, Headplane, Caddy 설정 원본
tests/         문법 검사와 통합 테스트
tools/         기본 버전 확인과 변경
```

| 바꿀 내용 | 파일 |
|---|---|
| Headplane 기본 버전, headscale 최소 버전과 기본 버전 | `lib/common.sh` |
| 설치 화면의 항목과 기본값 | `host/settings.sh` |
| 새로 설치할 때의 설정 | `templates/` |
| 옛 설정 변환 규칙 | `ct/config.sh` |

```bash
bash tests/lint.sh                                       # bash 4 이상, shellcheck 필요
bash tests/bridges.sh                                    # 브리지 찾기
DOCKER_CONTEXT=<컨텍스트> bash tests/integration.sh      # Docker 필요
```

통합 테스트는 Proxmox 명령을 모의로 바꿔 실행하므로 실제 LXC 동작까지 확인하지는 않습니다. 권한을 모두 가진(`--privileged`) 컨테이너를 쓰므로 시험용 Docker 호스트에서 실행하세요.

다른 브랜치나 포크는 `HSLXC_REF`, `HSLXC_REPO`로 지정합니다.

```bash
HSLXC_REF=dev bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/dev/install.sh)"
```

### 기본 버전 자동 업데이트

GitHub Actions(`.github/workflows/update.yml`)가 매일 오전 6시 17분(한국 시간)에 새 headscale과 Headplane을 확인합니다. 새 버전이 있으면 통합 테스트를 실행하고, 통과하면 기본 버전을 바꿔 `main`에 커밋합니다. 실패하면 커밋하지 않고 이슈를 엽니다. 두 프로그램은 headscale, Headplane 순서로 따로 처리하므로 하나가 실패해도 다른 하나는 업데이트됩니다.

- headscale은 정식 버전을 따라갑니다. 베타 등은 지금 기본 버전과 같은 마이너 버전일 때만 따라갑니다.
- Headplane은 정식 버전만 따라갑니다.
- 이미 설치한 서버는 바뀌지 않습니다. `upgrade`와 `upgrade-ui`로 직접 올립니다.

바로 확인하려면 `gh workflow run update.yml`을 실행합니다. 버전을 바꾸지 않고 통합 테스트만 돌리려면 `gh workflow run integration.yml --ref <브랜치>`를 실행합니다.
