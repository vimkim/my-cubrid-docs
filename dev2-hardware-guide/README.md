# DBMS 개발자를 위한 dev2 서버 하드웨어 꿀팁

`dev2`는 일반 데스크톱이나 클라우드 VM이 아니라 **2소켓 Intel Xeon + 256 GiB ECC + 엔터프라이즈 SSD + 독립 BMC**를 갖춘 베어메탈 서버입니다.
이 가이드는 DBMS 개발·벤치마크·디버깅·장애 복구에서 실제로 바로 써먹을 수 있는 서버 기능만 골라 정리한 팀 공유 문서입니다. (일상 개발과 거리가 먼 SR-IOV, PTP, I/OAT 같은 기능은 제외했습니다.)

---

## dev2 하드웨어 한눈에 보기

| 항목 | dev2 실측 스펙 |
| --- | --- |
| **메인보드 / BMC** | Supermicro `X11DPL-i` (AMI BIOS 3.4) / ASPEED AST2500 (IPMI 2.0 FW `1.76`) |
| **CPU** | 2 x Intel Xeon Gold 5218R @ 2.10 GHz (최대 4.00 GHz), 20C/40T × 2 = **40C / 80T**, L3 55 MiB (27.5 MiB × 2) |
| **메모리 (ECC)** | **256 GiB ECC DDR4** (32 GiB × 8, 소켓당 128 GiB, SECDED) |
| **NUMA 구성** | 2개 노드 (`Node 0`: CPU 0-19, 40-59 / `Node 1`: CPU 20-39, 60-79, 원격 접근 비용 `10` vs `21`) |
| **스토리지** | `nvme0n1`: Samsung 990 PRO 4TB (`/mnt/nvme/data-1`..`8`, PCIe 3.0 x4) · `sda`/`sdb`: Samsung PM883 1.92TB + PM893 3.84TB (PLP 내장 엔터프라이즈 SATA SSD) |
| **네트워크** | Intel X722 1GbE (`eno1` 활성, `eno2` 미연결) |
| **OS / 계측 환경** | Rocky Linux 9.6 (`5.14.0-570.30.1.el9_6`), `tuned` (`throughput-performance`), `perf_event_paranoid = -1`, `kdump` 활성 |

```mermaid
flowchart TB
    subgraph S0["Socket 0 - NUMA Node 0 (CPU 0-19, 40-59)"]
        M0["128 GiB ECC DDR4"]
        L30["L3 Cache 27.5 MiB (RDT CAT)"]
    end
    subgraph S1["Socket 1 - NUMA Node 1 (CPU 20-39, 60-79)"]
        M1["128 GiB ECC DDR4"]
        L31["L3 Cache 27.5 MiB (RDT CAT)"]
    end
    S0 <-->|"Intel UPI (NUMA distance 21)"| S1
    S0 -->|"PCIe 3.0 x4 (8.0 GT/s)"| NVME["nvme0n1: 990 PRO 4TB (/mnt/nvme/data-1..8)"]
    S0 -->|"PCIe"| NIC["eno1: Intel X722 1GbE"]
    S0 -->|"C620 SATA"| SATA["sda: PM883 / sdb: PM893 (PLP, /home)"]
    BMC["BMC: ASPEED AST2500 (OS와 독립 동작)"] -.->|"IPMI / SOL / NMI / Watchdog"| S0
```

---

## 무엇을 하고 싶을 때 → 이 기능을 쓰세요

| 이런 걸 하고 싶을 때 | 유용한 기능 (요약) | 서버 전용 여부 | 권한 | 상세 가이드 |
| --- | --- | --- | --- | --- |
| 벤치마크 숫자가 매번 출렁이거나, DB 파일을 어느 디스크에 둘지 고민될 때 | **2소켓 NUMA 고정** (`numactl`) + **엔터프라이즈 PLP SSD** vs **NVMe** 구분 | **서버 전용** | 바로 가능 | [numa-and-storage.md](./numa-and-storage.md) |
| 다른 팀원 빌드·CI 때문에 내 DB 실험 성능이 흔들릴 때 | **Intel RDT (`resctrl`)**로 L3 캐시(55 MiB) 분할·메모리 대역폭 제한 | **서버 전용 (Xeon)** | `sudo` 필요 | [rdt-cache-isolation.md](./rdt-cache-isolation.md) |
| CPU는 남는데 DB가 느려서 메모리 대역폭·소켓 간 병목인지 확인하고 싶을 때 | **Uncore PMU** (`uncore_imc`, `uncore_upi`) & `perf c2c`로 GB/s·캐시 경합 계측 | **서버 전용 (Xeon Uncore)** | 바로 가능 | [uncore-profiling.md](./uncore-profiling.md) |
| 로그를 넣으면 사라지는 버그·크래시 직전의 실제 코드 경로를 보고 싶을 때 | **Intel PT (`intel_pt`)**로 하드웨어 분기 이력 역추적 | **공통** (베어메탈·권한 개방 이점) | 바로 가능 | [intel-pt-debugging.md](./intel-pt-debugging.md) |
| 서버가 완전히 멈췄을 때 IDC 안 가고 살리거나 커널 덤프를 남기고 싶을 때 | **BMC(IPMI)** + **SOL 터미널 콘솔** + **원격 NMI·`kdump`** + **하드웨어 워치독** | **서버 전용 (BMC)** | `sudo` / BMC | [bmc-and-recovery.md](./bmc-and-recovery.md) |
| 내 작업이 서버 전력·발열·메모리(ECC)에 무리를 주는지 바로 확인하고 싶을 때 | **`sensors`(실시간 전체 전력)** · **ECC(EDAC)** · **DRAM RAPL** · **Cockpit(`:9090`)** | **서버 전용 + 리눅스 공통** | 바로 가능 | [monitoring-and-health.md](./monitoring-and-health.md) |

### "서버 전용 여부"를 굳이 구분한 이유

- **서버 전용**: 일반 데스크톱 PC(단일 소켓, non-ECC, BMC 없음, Intel Core 계열)나 클라우드 VM(하이퍼바이저가 Uncore·RDT·BMC를 숨김)에서는 아예 하드웨어가 없거나 접근이 막혀 있는 기능입니다.
- **공통 (베어메탈·권한 개방 이점)**: Intel PT처럼 최신 데스크톱 CPU에도 있는 기능이지만, 클라우드 VM에서는 가상화 계층에 막히고 일반 리눅스 기본값(`perf_event_paranoid = 2`)에서는 일반 계정이 못 씁니다. `dev2`는 베어메탈이면서 `perf_event_paranoid = -1`이라 일반 계정도 바로 사용할 수 있습니다.
- **서버 전용 + 리눅스 공통**: `Cockpit`이나 코어 온도 조회는 일반 리눅스에서도 가능하지만, PSU 단 서버 전체 소비전력(`Intel Node Manager`), DRAM 전력(`RAPL`), 하드웨어 ECC 오류 카운터(`EDAC`)는 서버 하드웨어 덕분입니다.

---

## 참고 메모

- **빈 메모리 채널 2개 여유**: Xeon Gold 5218R은 소켓당 6채널 메모리를 지원하지만 현재 소켓당 4개 DIMM(채널 0·1)만 장착돼 있습니다. 향후 채널 2에 32 GiB × 4를 증설하면 용량(+128 GiB)뿐 아니라 메모리 대역폭도 함께 늘릴 수 있습니다.
- **일반 계정 프로파일링 개방**: 현재 `dev2`는 `/proc/sys/kernel/perf_event_paranoid = -1`로 설정돼 있어 `sudo` 없이도 `perf` Uncore/PT/RAPL 계측이 동작합니다.
- **BMC 접속 정보**: IP, 계정, 비밀번호 재설정 방법은 팀 내 JIRA 문서([RND-2931](http://jira.cubrid.com/browse/RND-2931))를 참고하세요. (보안상 이 저장소에는 접속 정보를 적지 않습니다.)

---

## 문서 목록

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [README.md](./README.md) | dev2 서버 하드웨어 요약과 상황별 기능 목차 | 2026-12-09 | 2026-12-09 | 팀원 공유용 허브 문서 |
| [numa-and-storage.md](./numa-and-storage.md) | 2소켓 NUMA 배치와 NVMe·PLP SSD 선택 기준 | 2026-12-09 | 2026-12-09 | 벤치마크 편차 감소 및 스토리지 용도 안내 |
| [rdt-cache-isolation.md](./rdt-cache-isolation.md) | Intel RDT(`resctrl`) 기반 L3 캐시·메모리 대역폭 격리 | 2026-12-09 | 2026-12-09 | 공용 서버 성능 간섭 최소화 가이드 |
| [uncore-profiling.md](./uncore-profiling.md) | Uncore PMU(`imc`, `upi`)와 `perf c2c` 병목 계측 | 2026-12-09 | 2026-12-09 | 메모리 대역폭·소켓 간 트래픽 분석 안내 |
| [intel-pt-debugging.md](./intel-pt-debugging.md) | Intel Processor Trace(`perf`, `gdb`) 실행 경로 역추적 | 2026-12-09 | 2026-12-09 | 재현 어려운 버그 사후 추적 방법 정리 |
| [bmc-and-recovery.md](./bmc-and-recovery.md) | BMC(SOL, 원격 NMI+`kdump`, IPMI 하드웨어 워치독) 활용 | 2026-12-09 | 2026-12-09 | 원격 먹통 복구 및 장애 원인 수집 안내 |
| [monitoring-and-health.md](./monitoring-and-health.md) | 실시간 전력(Node Manager/RAPL), ECC(EDAC), Cockpit | 2026-12-09 | 2026-12-09 | 서버 상태·전력·메모리 이상 확인 안내 |
