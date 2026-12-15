# CBRD-28850 PoC 빌드 시간 측정: 데스크톱 PC(24코어)와 CI 빌드 이미지

- 작성일: 2026-12-15 (Asia/Seoul). 같은 날 [6절](#6-추가-측정-80코어-개발-서버에서-같은-ci-이미지로-측정-2026-12-15)에 개발 서버 측정을 더했다.
- 관련 이슈: [CBRD-28850](https://jira.cubrid.org/browse/CBRD-28850). 관련 이슈 [CBRD-27712](https://jira.cubrid.org/browse/CBRD-27712), [CBRD-27711](https://jira.cubrid.org/browse/CBRD-27711)
- 대상 코드
  - 변경 전(base): `CUBRID/cubrid` `develop` [`6ec6ac955c`](https://github.com/CUBRID/cubrid/commit/6ec6ac955c)
  - PoC: [`vimkim/cubrid` `CBRD-28850`](https://github.com/vimkim/cubrid/tree/CBRD-28850) [`7324d3a7aa`](https://github.com/vimkim/cubrid/commit/7324d3a7aa). base 위에 커밋 2개를 더한 브랜치다. 두 번째 커밋은 검사 스크립트만 더하므로 빌드 결과에 영향이 없다.
  - `cubrid-cci` 서브모듈: `979c91f` (두 변형 동일)
- 독자: CBRD-28850 ANALYSIS 단계에서 PoC 효과를 판단하는 개발자와 리뷰어

## 요약

CBRD-28850 PoC의 클린 빌드 단축 효과가 80코어 개발 서버가 아닌 다른 하드웨어에서도 나오는지 확인했다. 최신 데스크톱 PC(Intel Core Ultra 7 270K Plus, 24코어)에서 GHA CI 빌드 job이 쓰는 이미지 `cubridci/cubridci:develop` 안에서 측정했다. 조건마다 변경 전과 PoC를 번갈아 각 3회 빌드했다.

| 조건 | 변경 전 (초, 3회) | PoC (초, 3회) | 평균 | 단축 |
|---|---|---|---|---|
| 24코어, ccache 적중 | 22.5, 22.4, 22.5 | 10.8, 10.8, 10.7 | 22.5 → 10.8 | **52.1% (11.7초)** |
| 24코어, ccache 없음 | 90.1, 90.2, 90.1 | 72.3, 72.2, 72.4 | 90.1 → 72.3 | **19.8% (17.8초)** |
| CPU 8개, ccache 적중 | 21.9, 22.0, 22.1 | 11.9, 11.7, 11.8 | 22.0 → 11.8 | **46.4% (10.2초)** |
| CPU 8개, ccache 없음 | 129.0, 129.3, 129.1 | 116.7, 116.8, 116.6 | 129.1 → 116.7 | **9.6% (12.4초)** |

- 모든 조건에서 PoC가 빨랐다. 회차 간 표준편차는 0.12초 이하다. 다른 작업 없이 측정했으므로 차이는 잡음보다 훨씬 크다.
- 단축 비율은 80코어 개발 서버의 측정과 같은 경향이다. ccache가 적중하면 40~50%, ccache가 없으면 CPU 수에 따라 10~30%다. CPU 8개, ccache 없음 조건은 두 머신 모두 약 10%였다.
- 이 PC는 CI 러너보다 코어당 속도가 훨씬 빠르다. 같은 CPU 8개, ccache 없음 변경 전 빌드가 80코어 개발 서버에서는 396.9초, 이 PC에서는 129.1초였다. 같은 CI 이미지로 개발 서버에서 다시 재 보니 차이는 대부분 코어당 속도(한 파일 컴파일 2.9배)와 다른 사용자의 부하에서 왔다. 개발 서버 설정의 문제는 아니었다([6절](#6-추가-측정-80코어-개발-서버에서-같은-ci-이미지로-측정-2026-12-15)). 따라서 이 결과는 CI에서의 단축 "비율"을 가늠하는 참고값이다. 줄어드는 "초"는 CI에서 더 클 것으로 본다(추정). CI 러너 자체에서의 측정은 여전히 필요하다.

## 1. 실험 내용

### 환경

| 항목 | 값 |
|---|---|
| 머신 | 개인 데스크톱 PC(iusefedorabtw), Intel Core Ultra 7 270K Plus. P코어 8개(CPU 0-7, 최대 5.4~5.5GHz), E코어 16개(CPU 8-23, 최대 4.7GHz), SMT 없음 |
| 메모리, 디스크 | 14 GiB, NVMe |
| 호스트 OS | Fedora 44 |
| 빌드 환경 | Podman 컨테이너, 이미지 `docker.io/cubridci/cubridci:develop`(image ID `ffb24bb015a8`, 2026-12-10 생성). GHA CI의 `build` job이 쓰는 이미지다([`gha-ci.yml`](https://github.com/CUBRID/cubrid/blob/6ec6ac955c/.github/workflows/gha-ci.yml#L513)). |
| 도구 | devtoolset-8 GCC 8.3.1, CMake 3.26.3, Ninja 1.11.1, ccache 3.7.7, GNU Make 4.2.1 |
| 3rdparty 소스 | 이미지에 들어 있는 `CUBRID_DOWNLOAD_CACHE=/opt/download-cache`. CI와 같아서 측정 중 네트워크 다운로드가 없다 |

호스트에서 직접 빌드하지 않은 이유는 두 가지다. Fedora 호스트에 `ncurses-devel` 이 없어 `src/base/porting.c` 가 `curses.h` 를 찾지 못했고, CI 빌드 이미지를 쓰면 CI의 컴파일러와 도구 버전에 맞출 수 있다.

### 측정 방법

- **구성.** `build.sh` 와 같은 옵션으로 구성했다: `cmake -DSUPPORT_XA=true -DWITH_CCI=true -DCMAKE_BUILD_TYPE=Debug <src> -G Ninja`. 빌드 모드는 기존 PoC 측정(CBRD-28850 본문 표)과 맞추어 Debug를 썼다. CI의 debug job은 `optdebug`, release job은 `RelWithDebInfo` 다. `cubrid-jdbc` 서브모듈은 초기화하지 않았다. 기존 개발 서버 측정과 같은 조건이다.
- **클린 빌드.** 매 빌드 전에 빌드 디렉터리를 지우고 configure부터 다시 했다. 시간은 configure를 뺀 `ninja` 실행 시간(wall clock)이다. `MAKEFLAGS` 는 지웠다.
- **ccache 적중(warm).** CI처럼 `CC="ccache gcc"`, `CXX="ccache g++"`, `CCACHE_COMPILERCHECK=content` 를 썼다. 따라서 3rdparty의 `configure`/`make` 도 ccache를 거친다. 측정 전용 `CCACHE_DIR` 을 쓰고, 측정 전에 변경 전과 PoC를 한 번씩 빌드해 캐시를 채웠다(시간에서 제외).
- **ccache 없음(cold).** `CC=gcc`, `CXX=g++` 로 ccache를 거치지 않았다.
- **24코어.** 모든 CPU를 쓰고 ninja 기본 `-j`(26)로 빌드했다.
- **CPU 8개.** CI 러너(CPU 8개)를 흉내 냈다. `taskset -c 0-7`(P코어 8개), `ninja -j10`, `CMAKE_BUILD_PARALLEL_LEVEL=8` 을 썼다. 기존 개발 서버의 CPU 8개 측정과 같은 설정이다. 변경 전 빌드에서 3rdparty가 끝난 뒤 엔진 컴파일 구간(약 100초)의 오브젝트 컴파일 시간 합은 969초로, 평균 약 9.7개가 동시에 돌았다. 24코어 조건에서는 같은 계산이 약 24개다. CPU 제한이 적용된 것을 이것으로 확인했다.
- **순서.** 한 회차마다 24코어 warm → 24코어 cold → CPU 8개 warm → CPU 8개 cold 순으로 돌았다. 각 조건에서 변경 전과 PoC를 연달아 빌드해 둘을 번갈아 측정했고, 이 회차를 3번 반복했다. 측정 시간은 2026-12-15 15:12~15:37이다.

측정 스크립트(컨테이너 안에서 실행):

```bash
#!/usr/bin/env bash
set -uo pipefail   # bash 4.2 in the image: empty arrays use the ${a[@]+...} form
B=${BENCH_DIR:?}   # mounted at its host path: poc is a worktree whose .git names that path
OUT=$B/ci.tsv; LOGS=$B/ci-logs; mkdir -p "$LOGS"
export CCACHE_DIR=$B/ccache-ci CCACHE_MAXSIZE=30G CCACHE_COMPILERCHECK=content CCACHE_COMMENTS=1
unset MAKEFLAGS MAKELEVEL MFLAGS

run() {  # variant mode temp rep timed
  local v=$1 mode=$2 temp=$3 rep=$4 timed=$5
  local src=$B/$v d=$B/$v/build_ci
  rm -rf "${src:?}/build_ci"; mkdir -p "$d"
  local env=(CC=gcc CXX=g++) pre=() jobs=()
  [ "$temp" = warm ] && env=("CC=ccache gcc" "CXX=ccache g++")
  if [ "$mode" = cpu8 ]; then pre=(taskset -c 0-7); jobs=(-j10); env+=(CMAKE_BUILD_PARALLEL_LEVEL=8); fi
  local id=$v-$mode-$temp-$rep
  ( cd "$d" && env "${env[@]}" ${pre[@]+"${pre[@]}"} cmake -DSUPPORT_XA=true -DWITH_CCI=true -DCMAKE_BUILD_TYPE=Debug "$src" -G Ninja ) \
    > "$LOGS/$id.configure.log" 2>&1 || { printf "%s\t%s\t%s\t%s\tconfigure-failed\n" "$v" "$mode" "$temp" "$rep" >> "$OUT"; return; }
  sync; local load; load=$(cut -d' ' -f1 /proc/loadavg)
  local t0; t0=$(date +%s%N)
  env "${env[@]}" ${pre[@]+"${pre[@]}"} ninja -C "$d" ${jobs[@]+"${jobs[@]}"} > "$LOGS/$id.build.log" 2>&1; local rc=$?
  local wall; wall=$(awk -v a="$t0" -v b="$(date +%s%N)" 'BEGIN{printf "%.1f", (b-a)/1e9}')
  cp "$d/.ninja_log" "$LOGS/$id.ninja_log" 2>/dev/null
  local kind=timed; [ "$timed" = 1 ] || kind=prime
  printf "%s\t%s\t%s\t%s\t%s\t%s\trc=%s\t%s\t%s\n" "$v" "$mode" "$temp" "$rep" "$wall" "$load" "$rc" "$kind" "$(date +%T)" >> "$OUT"
}

printf "variant\tmode\ttemp\trep\twall_s\tload_before\trc\tkind\tend\n" >> "$OUT"
for v in base poc; do run $v full warm 0 0; done          # prime ccache, untimed
for r in 1 2 3; do
  for mode in full cpu8; do
    for temp in warm cold; do
      for v in base poc; do run $v $mode $temp $r 1; done
    done
  done
done
```

실행:

```bash
podman run -d --name cbrd28850-bench -e BENCH_DIR=$B -v $B:$B:Z \
  --entrypoint bash docker.io/cubridci/cubridci:develop -l $B/bench_ci.sh
```

`$B` 아래에 변경 전 체크아웃(`base`)과 PoC worktree(`poc`)가 있다. PoC worktree의 `.git` 파일이 호스트 절대 경로를 가리키므로 컨테이너에서도 같은 경로로 마운트했다.

## 2. 실험 의의

- 기존 PoC 측정은 모두 80코어 개발 서버 한 대에서 했다. 그 서버는 다른 사용자의 빌드와 함께 쓰여 load average가 30~100이었다. 이번 측정은 다른 하드웨어(최신 데스크톱 CPU)에서, 다른 부하 없이, CI 빌드 이미지의 컴파일러(GCC 8.3)로 같은 효과가 나오는지 확인한다.
- 팀장 검토 의견(2026-12-15 CBRD-28850 댓글)은 CI 러너(CPU 8개)에서 변경 전후를 각 3회 측정해 달라고 요청했다. 이 측정은 CI 러너 측정이 아니다. 다만 CI 이미지와 CPU 8개 조건으로 같은 방식의 3회 측정을 먼저 해서, CI 측정에서 기대할 값의 방향을 잡는다.

## 3. 결과 예상

측정 전에 기존 개발 서버 결과(CBRD-28850 본문)를 근거로 아래와 같이 예상했다.

- **ccache 적중.** 엔진 컴파일이 몇 초면 끝나므로 3rdparty 빌드가 임계 경로다. PoC의 3rdparty 레시피 축소 효과가 그대로 드러나 40% 이상 줄 것이다(개발 서버 41~44%).
- **ccache 없음, 24코어.** 3rdparty를 기다리며 놀던 코어를 엔진 컴파일이 채우는 효과가 있다. 다만 코어 수가 80개보다 적어 CPU 작업량 상한에 빨리 닿으므로, 개발 서버의 31%보다 작을 것이다.
- **ccache 없음, CPU 8개.** 전체 CPU 작업량이 상한이어서 단축 폭이 가장 작을 것이다(개발 서버 10%).

## 4. 실험 결과

### 빌드 시간

[요약](#요약)의 표와 같다. 26번(캐시 채우기 2번 포함) 모두 성공했다(`rc=0`).

### 빌드 타임라인 (`.ninja_log` 분석)

각 조건 1~3회차의 값이 거의 같아 1회차 값을 적는다. "3rdparty 종료"는 마지막 3rdparty 단계가 끝난 시점이다(빌드 시작 기준, 초). "그 전에 시작한 엔진 오브젝트"는 3rdparty가 아닌 오브젝트 1,547개 중 그 시점 전에 컴파일을 시작한 수다.

| 조건 | 3rdparty 종료 (변경 전 → PoC) | 마지막 3rdparty | 그 전에 시작한 엔진 오브젝트 (변경 전 → PoC) | 3rdparty 단계 시간 합 (초, 변경 전 → PoC) |
|---|---|---|---|---|
| 24코어, ccache 적중 | 16.3 → 7.0 | unixODBC → unixODBC | 4 → 1,537 | 63 → 34 |
| 24코어, ccache 없음 | 28.1 → 23.3 | unixODBC → unixODBC | 4 → 330 | 146 → 114 |
| CPU 8개, ccache 적중 | 15.1 → 7.8 | unixODBC → unixODBC | 4 → 1,537 | 61 → 37 |
| CPU 8개, ccache 없음 | 29.4 → 26.0 | unixODBC → OpenSSL | 4 → 174 | 179 → 146 |

라이브러리별 종료 시점(초, 1회차, 변경 전 → PoC)은 아래와 같다.

| 라이브러리 | 24코어 ccache 적중 | 24코어 ccache 없음 | CPU 8개 ccache 없음 |
|---|---|---|---|
| unixODBC | 16.3 → 7.0 | 28.1 → 23.3 | 29.4 → 23.8 |
| OpenSSL | 6.0 → 5.5 | 10.9 → 17.3 | 18.0 → 26.0 |
| re2 | 0.4 → 0.1 | 15.9 → 1.4 | 16.8 → 2.9 |
| expat | 2.5 → 1.6 | 6.9 → 5.6 | 8.8 → 5.8 |
| libedit | 3.4 → 2.2 | 6.3 → 5.0 | 9.2 → 6.9 |
| lz4 | 2.6 → 0.1 | 2.7 → 2.0 | 3.6 → 3.4 |
| oneTBB | 0.4 → 0.5 | 2.1 → 2.4 | 3.5 → 4.3 |

## 5. 결과 해석

- **ccache 적중 빌드는 기존 측정보다 더 크게(46~52%) 줄었다.** 변경 전 빌드는 unixODBC가 끝나는 16초까지 엔진 오브젝트가 4개만 시작한다. 그 뒤 6초 동안 엔진 컴파일과 링크를 한다. PoC는 unixODBC가 7초 만에 끝나고, 그 전에 엔진 오브젝트 1,537개가 이미 컴파일을 시작한다. 이 조건의 단축은 거의 전부 3rdparty 임계 경로(unixODBC)가 짧아진 데서 온다. 24코어와 CPU 8개의 시간이 거의 같다. 이것도 이 조건이 코어 수가 아니라 3rdparty의 순차 구간에 묶여 있다는 뜻이다.
- **ccache 없음, 24코어는 19.8% 줄었다.** 개발 서버(80코어, 31%)와 CPU 8개(10%) 사이다. 예상과 맞다. 엔진 오브젝트의 컴파일 시간 합이 약 1,500초여서, 24코어에서는 3rdparty 대기 구간을 없애도 남은 엔진 컴파일이 빌드 시간의 대부분을 차지한다.
- **ccache 없음, CPU 8개는 9.6% 줄었다.** 개발 서버의 같은 조건(10%)과 같다. CPU가 처음부터 거의 다 차 있어서 장벽 제거 효과가 작다. 남은 단축은 주로 3rdparty 레시피 축소(3rdparty 단계 시간 합 179 → 146초)로 줄어든 CPU 작업량에서 온다. 장벽이 사라지면 OpenSSL이 엔진 컴파일과 CPU를 나눠 쓰므로 늦게 끝난다(18.0 → 26.0초). 이 조건에서는 OpenSSL이 마지막 3rdparty가 된다. 이것은 CBRD-28850 본문의 관찰(장벽을 없애면 OpenSSL과 unixODBC가 빌드 끝부분의 임계 경로가 된다)과 같다.
- **CI에서의 의미(추정).** CI 러너는 이 PC보다 코어당 속도가 느리다. CPU 8개, ccache 없음 변경 전 빌드가 개발 서버 396.9초, 이 PC 129.1초였다. CBRD-27712의 CI 측정은 ninja 전체 335초(ccache 없음, release)였다. 그러므로:
  - ccache 없음 빌드는 CPU 작업량이 상한이므로 단축 비율이 10% 안팎으로 비슷할 것이다. 빌드 시간이 길어지는 만큼 줄어드는 초는 이 PC의 12초보다 크다.
  - ccache 적중 빌드는 3rdparty 순차 구간의 시간이 코어 속도에 비례해 늘어난다. 따라서 줄어드는 초도 커질 것이다. CBRD-27712 측정에서 CI의 3rdparty 구간은 37.6초였다.
  - 이 측정은 CI 러너 측정을 대신하지 않는다. 이 PC의 결과는 단축 비율의 참고값이고, 단축 초의 하한으로 본다.

## 6. 추가 측정: 80코어 개발 서버에서 같은 CI 이미지로 측정 (2026-12-15)

**질문.** 같은 CPU 8개, ccache 없음 조건에서 변경 전 빌드가 개발 서버에서는 396.9초, 데스크톱 PC에서는 129.1초였다. 개발 서버의 설정에 문제가 있는지, 아니면 하드웨어와 부하 차이인지 확인했다.

**방법.** 개발 서버(Xeon Gold 5218R 2소켓, 물리 코어 40개, SMT 2, Rocky Linux 9)에서 같은 이미지(`ffb24bb015a8`)와 같은 측정 스크립트로 CPU 8개, ccache 없음 빌드를 변경 전과 PoC에 번갈아 각 3회 실행했다. 빌드 디렉터리는 이전 개발 서버 측정과 같은 SATA SSD(`/home`)에 두었다. `taskset -c 0-7` 은 소켓 0의 서로 다른 물리 코어 8개이고, 그 SMT 짝은 CPU 40-47이다. 빌드 중 2초마다 `/proc/stat` 으로 CPU 0-7과 40-47의 사용률을 기록했다. 마지막으로 `src/storage/btree.c`(`cubrid` target) 한 파일을 CPU 0 하나에 고정해 5회 컴파일했다. 데스크톱 PC에서도 같은 측정을 했다.

빌드 시간(CPU 8개, ccache 없음, 개발 서버):

| 회차 | 변경 전 (초) | PoC (초) | 단축 | 빌드 중 SMT 짝(CPU 40-47) 사용률 (변경 전 / PoC) | load average (변경 전 / PoC) |
|---|---|---|---|---|---|
| 1 | 472.8 | 412.1 | 12.8% | 42% / 48% | 62 / 87 |
| 2 | 423.8 | 318.6 | 24.8% | 35% / 7% | 44 / 34 |
| 3 | 369.2 | 325.4 | 11.9% | 13% / 13% | 23 / 22 |
| 평균 | 421.9 | 352.0 | 16.6% | | |

한 파일 컴파일(CPU 1개, 5회 평균):

| 머신 | 컴파일러 | 시간 (초) |
|---|---|---|
| 데스크톱 PC, CPU 0 (P코어) | 이미지 GCC 8.3 | 1.73 |
| 개발 서버, CPU 0 | 이미지 GCC 8.3 | 5.06 |
| 개발 서버, CPU 0 | 호스트 GCC 11.5 | 5.30 |

**해석.**

- **개발 서버의 설정 문제는 아니다.** CPU 주파수 governor는 `performance`, turbo는 켜져 있고, 측정 직후 코어 주파수는 약 2.9GHz였다.
- **차이의 대부분은 코어당 속도다.** 같은 컴파일러로 한 파일을 코어 하나에서 컴파일하는 데 개발 서버가 2.9배 걸렸다. 부하가 가장 낮았던 3회차의 변경 전 빌드(369.2초)도 데스크톱 PC(129.1초)의 2.9배다. 이 비율이 코어당 속도 비율과 같다.
- **컴파일러 차이는 작다.** 같은 코어에서 GCC 11.5가 GCC 8.3보다 약 5% 느렸다.
- **같은 서버 안의 편차는 다른 사용자의 부하에서 온다.** 빌드 코어의 SMT 짝이 35~48% 쓰인 빌드는 412~473초, 7~13%일 때는 319~369초였다. 따라서 이전 개발 서버 측정 396.9초(1회, load average 30 안팎)는 이 범위 안의 값이다.
- **PoC 단축 비율은 개발 서버에서도 약 12% 이상이다.** 부하가 비슷했던 1회차와 3회차의 단축은 12.8%, 11.9%였다. 2회차(24.8%)는 PoC 빌드 동안 부하가 크게 낮아져 과대평가된 값이다. 부하 편차가 커서 이 서버의 단축 비율은 데스크톱 PC의 9.6%보다 정밀하지 않다.
- **CI에 대한 함의(추정).** CI 러너의 실제 시간은 코어 종류에 크게 좌우된다. CBRD-27712에서 CI의 ccache 없음 ninja 시간은 335초(release)였다. 이 값은 데스크톱 PC보다 개발 서버에 가깝다. 따라서 CI 러너의 코어당 속도는 데스크톱 PC보다 개발 서버 쪽에 가까울 것으로 본다.

## 한계

- CI 러너가 아니다. 코어 종류(P코어 고정, SMT 없음), 클럭, 디스크, CI의 공유 ccache 디렉터리(`/home/ci/cache/ccache`)와 overlay 소스 체크아웃이 다르다.
- CPU 8개 조건은 `taskset` 으로 제한했다. CI는 cgroup CPU quota로 제한한다. ninja 1.11은 quota를 읽지 않으므로 `-j10` 을 명시했다.
- 빌드 모드는 Debug다. CI는 `optdebug` 와 `RelWithDebInfo` 로 빌드한다.
- ccache 적중 빌드의 적중률은 따로 기록하지 않았다. 측정 전용 캐시를 같은 소스로 채운 직후라 거의 모두 적중했을 것이다. 엔진 오브젝트의 컴파일 시간 합이 20~37초로 ccache 없는 빌드(약 1,000~1,600초)의 2~3%인 것과도 맞는다.
- 머신 메모리가 14 GiB여서 24코어 빌드에서 메모리 여유가 크지 않았다. 측정이 끝난 뒤 확인한 swap 사용량은 16 KiB(부팅 이후 swap out 4쪽)로, 측정 중 swap이 사실상 쓰이지 않았다.

## 관련 문서

- CBRD-28850 본문: PoC 변경 내용과 80코어 개발 서버 측정
- [CBRD-27712 README](../CBRD-27712/README.md): 3rdparty prefix 재사용 안과 CI 단계별 시간 측정
