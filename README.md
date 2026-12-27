# headscale-lxc

Proxmox VE에서 headscale, [Headplane](https://github.com/tale/headplane)(웹 UI), Caddy(HTTPS)를 LXC 하나에 설치하고 업그레이드하는 스크립트입니다. Docker를 쓰지 않습니다.

## 실행

Proxmox 호스트의 셸에서 root로 실행합니다.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)"
```

메뉴에서 설치, 업그레이드, 상태 확인을 고릅니다. 명령을 바로 지정할 수도 있습니다.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)" -- upgrade 105
```

## 설정 항목

| 항목 | 변수 | 기본값 |
|---|---|---|
| headscale 버전 | `HS_VERSION` | 목록에서 선택 (0.30.0-beta.1 이상) |
| 공개 도메인 | `DOMAIN` | 필수 |
| MagicDNS 도메인 | `BASE_DOMAIN` | `ts.<상위 도메인>` |
| Cloudflare 사용, 토큰, 존 | `USE_CF` `CF_TOKEN` `CF_ZONE` | 사용 안 함 |
| 컨테이너 ID | `CTID` | 다음 빈 번호 |
| 스토리지, 브리지 | `STORAGE` `BRIDGE` | 목록에서 선택 |
| 고정 IP, 게이트웨이 | `IP` `GW` | IP는 필수 |

고급 모드에서만 묻는 항목입니다.

| 항목 | 변수 | 기본값 |
|---|---|---|
| DNS, VLAN | `DNS` `VLAN` | 게이트웨이, 없음 |
| 호스트 이름 | `CT_HOSTNAME` | `headscale` |
| CPU, 메모리(MB), 디스크(GB) | `CORES` `MEMORY` `DISK` | 1, 1024, 8 |
| Headplane 버전 | `HP_VERSION` | `lib/common.sh` 참고 |
| Let's Encrypt 이메일 | `ACME_EMAIL` | 없음 |
| 자체 DERP, 공용 DERP | `DERP` `PUBLIC_DERP` | `yes`, `yes` |
| `/admin` 허용 대역 | `ADMIN_ALLOW` | 사설 대역과 Tailscale |

`YES=1`과 변수를 함께 주면 묻지 않고 설치합니다.

### Cloudflare 토큰

`tailscale cert`와 `tailscale serve`로 `<기기>.<MagicDNS 도메인>` 인증서를 발급할 때만 필요합니다. headscale이 직접 사용하며, 컨테이너의 `/etc/headscale/headscale.env`(root 전용)에만 저장됩니다. 권한은 해당 존의 `DNS:Edit`이고, `Zone:Read`가 있으면 설치 중에 토큰을 확인할 수 있습니다.

## 설치 후

1. 공유기에서 외부 TCP 443을 컨테이너 IP의 443으로 포워딩합니다.
2. 내부 DNS에서 공개 도메인을 컨테이너 IP로 지정합니다.
3. 컨테이너에서 `systemctl restart caddy`를 실행해 인증서를 발급받습니다.
4. `headscale api keys create -e 90d`로 만든 키로 `https://<도메인>/admin`에 로그인합니다.

## 컨테이너 안에서

```text
hs-manage status | versions | upgrade [버전] | upgrade-ui <버전> | backup | apply
```

- `upgrade`는 새 버전을 DB 사본으로 시험하고 백업한 뒤 올립니다. 실패하면 DB까지 되돌립니다.
- `apply`는 다른 서버의 파일을 직접 복사한 뒤 실행합니다. 0.30 이전 설정 키를 바꾸고 권한을 정리한 뒤 검사하고 시작합니다.
- 백업에는 서버 키와 토큰이 들어 있습니다.

## 구조

```text
install.sh     한 줄 명령의 진입점 (저장소를 내려받아 host/main.sh 실행)
lib/           공통: 버전, 경로, 릴리스 목록
host/          Proxmox 호스트: TUI, 입력 검사, 컨테이너 생성
ct/            컨테이너: 설치, 설정, 업그레이드 (hs-manage)
templates/     headscale, Headplane, Caddy 설정 원본
tests/         lint.sh, integration.sh
```

## 테스트

```bash
bash tests/lint.sh
DOCKER_CONTEXT=<컨텍스트> bash tests/integration.sh
```

통합 테스트는 Proxmox 명령을 모의로 대체하므로 실제 LXC 동작까지 확인하지는 않습니다.
