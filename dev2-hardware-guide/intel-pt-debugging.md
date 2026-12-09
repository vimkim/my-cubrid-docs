# Intel PT (`intel_pt`) — 재현 어려운 크래시 · 레이스 직전 코드 경로 역추적

> **서버 전용 여부**: **공통 (베어메탈·권한 개방 이점)** | **필요 권한**: **바로 가능** (`dev2`는 `perf_event_paranoid = -1`)

---

## 1. 언제 쓰면 좋은가

- `printf`/로그만 넣으면 타이밍이 바뀌어서 사라지는 **하이젠버그(Heisenbug)나 레이스 컨디션**을 추적할 때
- 코어 덤프의 콜스택만으로는 "직전에 어떤 `if` 분기를 타고 여기까지 왔는지" 알 수 없을 때
- 특정 시점 직전의 **실제 실행 명령어·함수 호출 흐름**을 낮은 오버헤드로 사후 복원하고 싶을 때

---

## 2. 왜 `dev2`에서 특히 쓰기 좋은가 (일반 데스크톱/리눅스와의 차이)

- Intel Processor Trace(PT) 하드웨어 자체는 최신 Intel 데스크톱 CPU에도 있는 **공통 기능**입니다.
- 하지만 실제 현업에서 쓰려 하면 두 가지에 자주 막힙니다.
  1. **클라우드 VM/컨테이너**: 가상화 환경에서 `intel_pt` PMU를 게스트 OS에 넘겨주지 않는 경우가 많습니다.
  2. **일반 리눅스 권한**: 기본 `perf_event_paranoid = 2` 환경에서는 일반 사용자가 PT 링 버퍼를 열지 못합니다.
- `dev2`는 **베어메탈**이고 `/proc/sys/kernel/perf_event_paranoid = -1`로 개방되어 있어, **`sudo` 없이 일반 계정으로도 `perf`와 `gdb`의 `intel_pt`를 바로 쓸 수 있습니다.**

---

## 3. dev2에서 확인된 실제 상태

- `/sys/bus/event_source/devices/intel_pt` 활성 확인.
- `perf 5.14`에서 `perf record -e intel_pt//u`가 비루트 계정으로 바로 동작함을 확인했습니다.
  - 참고: 커널 심볼 노출 제한(`/proc/sys/kernel/kptr_restrict = 1`) 때문에 커널 영역까지 함께 잡으면(`/e intel_pt//`) 심볼 경고가 뜹니다. DBMS 유저 공간 코드만 추적할 때는 **`intel_pt//u`**를 붙이면 깔끔하게 기록됩니다.
- `gdb 14.2`에서 `record btrace pt` 명령 지원 확인.

---

## 4. 바로 복붙해 쓰는 명령어

```bash
# 1) 유저 공간 바이너리의 분기 이력 전체 기록 (가장 깔끔한 기본형)
perf record -e intel_pt//u -- ./your_binary

# 2) 함수 호출(call/return) 흐름이나 분기 내역 복원해서 보기
perf script --itrace=cr | head -n 50
perf script --itrace=be | head -n 50

# 3) 오래 도는 서버 프로세스에 붙여서 직전 N MB 링 버퍼만 스냅샷으로 남기기
perf record -e intel_pt//u --snapshot -m,4M -p <PID>
# 원하는 순간에 다른 터미널에서 SIGUSR2 전송 시 직전 링 버퍼만 저장
kill -USR2 $(pgrep -n perf)

# 4) GDB 안에서 하드웨어 분기 추적 켜기
gdb ./your_binary
# (gdb) break target_function
# (gdb) run
# (gdb) record btrace pt
# (gdb) continue
# (gdb) record function-call-history 10
# (gdb) record instruction-history 20
```

---

## 5. 공용 서버 주의사항

- `--snapshot` 없이 장시간 프로세스에 `perf record -e intel_pt//u`를 걸어두면 트레이스 데이터가 초당 수십~수백 MB씩 디스크에 쌓일 수 있습니다. 긴 재현에는 반드시 `--snapshot -m,4M`(또는 `8M`) 같은 링 버퍼 모드를 쓰세요.
- 디코딩(`perf script --itrace=...`)은 트레이스 용량이 클수록 CPU를 많이 씁니다. 문제 구간 직전에만 `--snapshot`으로 잘라내면 수 초 안에 디코딩됩니다.

---

[← 목차로 돌아가기](./README.md)
