# 실시간 전력(Node Manager / RAPL) · ECC 건강 상태 · 웹 콘솔(Cockpit)

> **서버 전용 여부**: **서버 전용 + 리눅스 공통** | **필요 권한**: **바로 가능** (`sudo` 불필요)

---

## 1. 언제 쓰면 좋은가

- 내 벤치마크가 서버 전체 전력을 몇 W까지 끌어올리는지, 소켓·DRAM별로 전력을 얼마나 먹는지 보고 싶을 때
- 알 수 없는 데이터 손상이나 크래시가 났을 때, **하드웨어 메모리 오류(ECC)** 징후가 있었는지 바로 점검하고 싶을 때
- 터미널 명령어 대신 브라우저에서 CPU·메모리·LVM 디스크·시스템 서비스·로그를 한눈에 훑어보고 싶을 때

---

## 2. 서버 전용 기능 vs 리눅스 공통 기능 구분

| 항목 | 구분 | 왜 다른가 |
| --- | --- | --- |
| **서버 전체 PSU 소비전력 (`Intel Node Manager`)** | **서버 전용** | 일반 데스크톱은 스마트 플러그 없이 본체 전체 소비전력을 OS에서 읽을 수 없지만, 서버 PSU/보드(ACPI `power_meter`)는 1초 단위로 실시간 계측합니다. |
| **DRAM 소비전력 (`RAPL power/energy-ram`)** | **서버 전용 (Xeon)** | 데스크톱 CPU의 RAPL은 보통 패키지(CPU)만 제공하지만, Xeon 서버는 소켓별 **DRAM 메모리 소비전력**까지 따로 쪼개 측정합니다. |
| **ECC 메모리 자가 치유 & 오류 카운터 (`EDAC`)** | **서버 전용** | 일반 PC의 non-ECC RAM은 비트 플립을 감지/교정하지 못하지만, `dev2`는 8개 DIMM 모두 1비트 오류를 하드웨어로 자동 교정하고(`SECDED`) `ce_count`/`ue_count`를 기록합니다. |
| **CPU 코어 온도(`coretemp`) · Cockpit(`:9090`)** | **리눅스 공통** | 일반 리눅스에서도 지원하는 기능이지만, `dev2`에는 이미 설치·활성화되어 있어 바로 쓸 수 있습니다. |

---

## 3. dev2에서 확인된 실제 상태

- **전체 소비전력**: `sensors` 실행 시 `power_meter-acpi-0` 항목으로 실시간 표시됩니다 (평상시 약 `386~425 W`, 정확도 `97.5%`).
- **소켓별 CPU/DRAM 전력**: `/sys/class/powercap/intel-rapl:*/energy_uj` 직접 읽기는 보안상 `root`가 필요하지만, `dev2`는 `perf_event_paranoid = -1`이라 **`perf stat`을 통한 RAPL 계측은 일반 계정도 바로 가능**합니다.
- **ECC 메모리 상태**: `mc0`~`mc3` 4개 메모리 컨트롤러 모두 `ce_count=0`, `ue_count=0`으로 깨끗하며 `mcelog.service`가 상시 실행 중입니다. (`rasdaemon`은 설치돼 있으나 비활성)
- **Cockpit 웹 콘솔**: `cockpit.socket`이 이미 `9090` 포트(`[::]:9090`)에서 리스닝 중입니다.

---

## 4. 바로 복붙해 쓰는 명령어

```bash
# 1) CPU 온도 + PSU 전체 소비전력(power_meter-acpi-0) 한 번에 보기
sensors

# 2) 소켓별 CPU 패키지 + DRAM 소비전력(Joule) 실시간 계측 (1초 = Watt)
perf stat --per-socket -a \
  -e power/energy-pkg/,power/energy-ram/ \
  -- sleep 1

# 3) ECC 메모리 교정/미교정 오류 카운터 확인 (0이면 정상)
head -n 1 /sys/devices/system/edac/mc/mc*/ce_count /sys/devices/system/edac/mc/mc*/ue_count
```

- **Cockpit 웹 콘솔 접속**: 사내망 브라우저에서 `https://192.168.4.2:9090`으로 접속해 본인 리눅스 계정으로 로그인하면 CPU·메모리 그래프, LVM 디스크 상태, systemd 서비스, 저널 로그를 바로 확인할 수 있습니다.

---

## 5. 공용 서버 주의사항

- `Cockpit`에서 `sudo` 권한이 필요한 서비스 재시작·LVM 변경·재부팅 버튼을 누르면 공용 서버에 즉시 영향을 줍니다. 단순 모니터링/로그 조회 용도로만 사용하세요.
- `ce_count`(교정 가능 1비트 오류)가 특정 DIMM에서 계속 빠르게 증가하거나 `ue_count`(교정 불가 오류)가 1 이상 뜨면 즉시 팀과 인프라 담당자에게 알리고 테스트 결과 신뢰도를 재점검하세요.

---

[← 목차로 돌아가기](./README.md)
