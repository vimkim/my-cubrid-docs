# BMC(IPMI) 고급 활용 — SOL 콘솔 · 원격 NMI + `kdump` · 하드웨어 워치독

> **서버 전용 여부**: **서버 전용 (BMC)** | **필요 권한**: **`sudo` 또는 BMC 계정**

---

## 1. 언제 쓰면 좋은가

- `dev2` SSH가 완전히 끊기고 응답이 없을 때, 브라우저 웹 KVM이 느리거나 안 열릴 때 터미널에서 바로 콘솔을 보고 싶을 때 (**SOL**)
- 커널 데드락으로 서버가 굳었을 때, 그냥 전원 리셋해서 원인을 날려버리지 않고 **커널 크래시 덤프(`kdump`)까지 남긴 뒤 재부팅**하고 싶을 때 (**원격 NMI**)
- 사람이 밤새 보지 않아도 커널이 완전히 멈추면 하드웨어가 알아서 자동 리셋하게 만들고 싶을 때 (**IPMI 워치독**)

---

## 2. 왜 서버 전용 기능인가 (일반 데스크톱/리눅스와의 차이)

- 일반 데스크톱 PC에는 메인보드 전원만 꽂혀 있어도 OS와 무관하게 살아 있는 독립 관리 컴퓨터(**BMC**)가 없습니다. (Wake-on-LAN은 꺼진 PC를 켜는 수준에 그칩니다.)
- `dev2`의 Supermicro `X11DPL-i` 보드에는 **ASPEED AST2500 BMC**가 탑재되어 있어, 커널 패닉·BIOS 화면·OS 정지 상태에서도 네트워크로 전원 제어·시리얼 콘솔·하드웨어 인터럽트(NMI) 주입이 가능합니다.

---

## 3. dev2에서 확인된 실제 상태

- **BMC 하드웨어**: IPMI 2.0, Firmware `1.76`, 커널 드라이버(`ipmi_si`, `ipmi_devintf`) 로드 완료 (`/dev/ipmi0` 존재).
- **기본 접속 / 웹 KVM / 비밀번호 설정**: 팀 내 JIRA 문서([RND-2931](http://jira.cubrid.com/browse/RND-2931))에 이미 정리되어 있습니다. (이 문서에는 보안상 BMC IP·계정·비밀번호를 적지 않습니다.)
- **`kdump` 준비 완료**: `kdump.service`가 이미 활성화(`enabled`, `active`)되어 있고 부트 커맨드라인에 `crashkernel=1G-4G:192M,4G-64G:256M,64G-:512M`이 예약되어 있습니다.
- **하드웨어 워치독 모듈 보유**: `ipmi_watchdog.ko.xz` 커널 모듈이 설치되어 있으나, 현재는 아직 로드되지 않은 상태(`/dev/watchdog*` 비어 있음)입니다.

---

## 4. 바로 복붙해 쓰는 명령어

### 4-1. SOL (Serial-over-LAN) — 브라우저 없이 터미널 콘솔 접속

다른 PC(같은 사내망)에서 `ipmitool`로 텍스트 콘솔에 바로 붙을 수 있습니다. (BIOS·GRUB·커널 시리얼 콘솔 설정이 맞춰져 있을 때 출력이 표시됩니다.)

```bash
# 사내망 다른 PC에서 실행 (종료할 때는 ~. 입력)
ipmitool -I lanplus -H <BMC_IP> -U <BMC_USER> sol activate
```

### 4-2. 원격 NMI + `kdump` — 멈춘 원인 남기고 살리기

단순 `power reset`은 원인이 영영 사라집니다. `dev2`는 `kdump`가 이미 켜져 있으므로, 커널이 완전히 얼었을 때는 먼저 **NMI(Non-Maskable Interrupt)**를 보내면 덤프 수집 후 재부팅을 시도합니다.

```bash
# 사내망 다른 PC에서 BMC로 NMI 주입 (또는 웹 BMC UI의 NMI 버튼 사용)
ipmitool -I lanplus -H <BMC_IP> -U <BMC_USER> chassis power diag
```

### 4-3. 로컬에서 IPMI 센서/장애 기록(SEL) 및 워치독 확인 (`dev2` 내부)

```bash
# 최근 하드웨어 이벤트 로그(전원 차단, 메모리/온도 경고 등) 확인
sudo ipmitool sel list | tail -n 20

# 하드웨어 워치독 모듈 확인 (필요 시 서비스 연동 가능)
modinfo ipmi_watchdog
```

> **하드웨어 워치독 참고**: 과거 `dev2`에 SSH 기반 소프트웨어 워치독(`dev2-custom-ssh-watchdog.service`, 현재 disabled)을 두려던 흔적이 남아 있습니다. 커널 행(hang)까지 확실히 잡으려면 `ipmi_watchdog` 모듈과 `systemd` `RuntimeWatchdogSec`을 연동하는 것이 정석입니다. (단, 팀 공용 서버이므로 자동 리셋 활성화 여부는 팀 합의 후 적용하세요.)

---

## 5. 공용 서버 주의사항

- `chassis power reset` / `cycle` / `off` / `diag`(NMI)는 **현재 `dev2`에 접속한 모든 팀원의 세션과 실행 중인 테스트를 즉시 종료**시킵니다.
- 전원 제어나 NMI를 실행하기 전에는 반드시 **팀 채널에 사전 공유**하고, 진짜 OS가 응답 불능인지 확인한 뒤 진행하세요.
- `BMC` 계정 및 비밀번호 재설정 권한은 `dev2` `sudoer`에게 열려 있으며, 자세한 규칙은 [RND-2931](http://jira.cubrid.com/browse/RND-2931)을 따릅니다.

---

[← 목차로 돌아가기](./README.md)
