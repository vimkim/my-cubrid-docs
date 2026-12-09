# Uncore PMU (`uncore_imc`, `uncore_upi`) & `perf c2c` 병목 계측

> **서버 전용 여부**: **서버 전용 (Xeon Uncore)** | **필요 권한**: **바로 가능** (`dev2`는 `perf_event_paranoid = -1`)

---

## 1. 언제 쓰면 좋은가

- CPU 사용률은 100%가 아닌데 DBMS 처리량이 더 오르지 않아 **실제 DRAM 메모리 대역폭(GB/s) 한계**에 걸렸는지 보고 싶을 때
- 2소켓 환경에서 **소켓 간(UPI) 데이터 이동**이 얼마나 발생하는지 확인하고 싶을 때
- 멀티스레드 엔진(락, 페이지 버퍼, 해시 테이블 등)에서 **캐시 라인 핑퐁(False Sharing / HITM)**이 어디서 터지는지 찾고 싶을 때

---

## 2. 왜 서버 전용 기능인가 (일반 데스크톱/리눅스와의 차이)

- 일반 데스크톱이나 클라우드 VM에서는 CPU 코어 내부 카운터(`cycles`, `instructions`) 정도만 볼 수 있고, 코어 바깥쪽(Uncore)의 **다채널 메모리 컨트롤러(`uncore_imc`)**나 **소켓 간 인터커넥트(`uncore_upi`)** PMU는 아예 없거나 하이퍼바이저가 가립니다.
- 게다가 일반 리눅스 배포판은 보안 설정(`perf_event_paranoid >= 2`) 때문에 시스템 전역(`-a`) Uncore 계측에 `sudo`를 요구하지만, `dev2`는 `-1`로 열려 있어 일반 개발 계정도 바로 실행할 수 있습니다.

---

## 3. dev2에서 확인된 실제 상태

- `/sys/bus/event_source/devices/`에 `uncore_imc_0..5`, `uncore_upi_0..2`, `uncore_cha_0..19`, `uncore_iio_0..5`, `uncore_pcu` 등 Uncore PMU 전체가 노출되어 있습니다.
- `/proc/sys/kernel/perf_event_paranoid` 값이 `-1`이라 비루트 계정에서도 `--per-socket -a` 계측이 정상 동작함을 확인했습니다.

---

## 4. 바로 복붙해 쓰는 명령어

```bash
# 1) 소켓별 실시간 메모리 읽기/쓰기 대역폭 측정 (1초 샘플링)
perf stat --per-socket -a \
  -e uncore_imc/cas_count_read/,uncore_imc/cas_count_write/ \
  -- sleep 1

# 2) 소켓 간 UPI 트래픽 측정 (NUMA 원격 접근이 많은지 확인)
perf stat --per-socket -a \
  -e unc_upi_txl_flits.all_data \
  -- sleep 1

# 3) 멀티스레드 False Sharing / 캐시 라인 경합(HITM) 추적
perf c2c record -F 60000 -a -- sleep 10
perf c2c report --stdio
```

---

## 5. 공용 서버 주의사항

- `-a`(system-wide) 옵션은 내 프로세스뿐 아니라 **서버에서 동시에 돌고 있는 다른 팀원의 작업까지 합산**해서 보여줍니다. 정확한 비교 측정이 필요하면 서버가 조용한 시간대에 재거나, [NUMA 고정](./numa-and-storage.md)으로 내 작업을 한 소켓에 몰아둔 뒤 소켓별 수치를 비교하세요.
- `perf c2c record`는 샘플링 빈도가 높으면 `perf.data` 파일 크기가 금방 커지므로 `sleep 5~10` 정도로 짧게 끊어 측정하는 편이 안전합니다.

---

[← 목차로 돌아가기](./README.md)
