# Intel RDT (`resctrl`) — L3 캐시 분할 및 메모리 대역폭 격리

> **서버 전용 여부**: **서버 전용 (Xeon)** | **필요 권한**: **`sudo` 필요** (마운트 및 그룹 제어)

---

## 1. 언제 쓰면 좋은가

- 공용 서버인 `dev2`에서 다른 팀원이 대규모 C++ 빌드나 CI를 돌릴 때, 내 DBMS 벤치마크의 L3 캐시가 밀려나지 않게 보호하고 싶을 때
- 백그라운드 배치나 부하 생성기가 메모리 대역폭을 독식하지 못하게 상한을 걸고 싶을 때
- 프로세스별로 실제로 L3 캐시를 몇 MiB 점유하는지, 로컬/총 메모리 대역폭을 얼마나 쓰는지 하드웨어 단에서 모니터링하고 싶을 때

---

## 2. 왜 서버 전용 기능인가 (일반 데스크톱/리눅스와의 차이)

- Intel RDT(Resource Director Technology)는 **데이터센터용 Intel Xeon 라인업에만 들어가는 하드웨어 QoS 기능**입니다. 일반 Intel Core 데스크톱 CPU에는 L3 캐시 할당(CAT)이나 메모리 대역폭 제한(MBA) 기능이 없고, 클라우드 VM에서도 대부분 하이퍼바이저가 노출하지 않습니다.
- 리눅스 커널의 `cgroups`는 주로 CPU 시간·메모리 용량을 제어하지만, `resctrl`은 **CPU 하드웨어가 L3 캐시 웨이(way)와 메모리 컨트롤러 대역폭 자체를 물리적으로 분할**합니다.

---

## 3. dev2에서 확인된 실제 상태

- **CPU 지원 플래그 확인됨**:
  - `cat_l3` / `cdp_l3`: L3 캐시(총 55 MiB, 소켓당 27.5 MiB) 분할 및 코드/데이터 분리 할당
  - `mba`: 메모리 대역폭 스로틀링
  - `cqm_llc` / `cqm_occup_llc`: L3 캐시 점유량 모니터링
  - `cqm_mbm_total` / `cqm_mbm_local`: 전체·로컬 메모리 대역폭 실시간 측정
- **커널 상태**: `/proc/filesystems`에 `nodev resctrl`이 포함되어 있어 커널은 이미 지원합니다. 다만 현재 `/sys/fs/resctrl`에는 **마운트되어 있지 않아** 사용 시 1회 마운트가 필요합니다.

---

## 4. 바로 복붙해 쓰는 명령어

```bash
# 1) resctrl 파일시스템 마운트 (재부팅 전까지 유지)
sudo mount -t resctrl resctrl /sys/fs/resctrl

# 2) 현재 기본 스키마(L3 마스크 비트와 MB% 대역폭) 확인
cat /sys/fs/resctrl/schemata
cat /sys/fs/resctrl/info/L3/cbm_mask

# 3) 전용 격리 그룹 만들기 (예: my_db)
sudo mkdir /sys/fs/resctrl/my_db

# 4) L3 캐시 일부 웨이만 할당 / 백그라운드 그룹은 메모리 대역폭 30%로 제한하는 예시
# (아래 L3 마스크 비트는 cbm_mask 확인 값에 맞춰 연속 비트로 지정)
# echo "L3:0=0ff;1=0ff" | sudo tee /sys/fs/resctrl/my_db/schemata
# echo "MB:0=30;1=30"   | sudo tee /sys/fs/resctrl/bg_build/schemata

# 5) 실행 중인 프로세스(PID)를 그룹에 편입
echo <PID> | sudo tee /sys/fs/resctrl/my_db/tasks

# 6) 해당 그룹의 실시간 L3 점유량·메모리 대역폭 읽기
cat /sys/fs/resctrl/my_db/mon_data/mon_L3_00/llc_occupancy
cat /sys/fs/resctrl/my_db/mon_data/mon_L3_00/mbm_total_bytes

# 7) 실험 종료 후 그룹 정리 (프로세스 종료 후 rmdir)
sudo rmdir /sys/fs/resctrl/my_db
```

---

## 5. 공용 서버 주의사항

- `/sys/fs/resctrl/schemata`(기본 그룹)의 L3 마스크나 메모리 대역폭을 줄이면 **다른 모든 팀원의 프로세스 성능이 떨어집니다**. 공용 작업에 영향을 주지 않으려면 기본 그룹(`root`)은 건드리지 말고, 필요한 경우에도 실험이 끝나면 즉시 `rmdir`로 그룹을 제거하세요.
- `tasks`에 PID 하나를 넣으면 그 시점의 해당 스레드만 들어가고, 멀티스레드 서버는 각 TID를 넣거나 프로세스 시작 시 부모 셸 PID를 먼저 넣은 뒤 자식을 실행해야 하위 스레드에 상속됩니다.

---

[← 목차로 돌아가기](./README.md)
