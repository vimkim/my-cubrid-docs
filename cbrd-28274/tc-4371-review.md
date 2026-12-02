# Code review: CUBRID/cubrid-testcases#4371 (CBRD-28274, develop SQL TC)

**Goal:** review the develop SQL testcase `cbrd_28274` at its current head. Its release/11.4 copy [#4397](https://github.com/CUBRID/cubrid-testcases/pull/4397) was reviewed and approved at `d44208d080` ([tc-4397-review.md](tc-4397-review.md)). That review compared #4371 at `f286f3aa78`. This review checks the delta since `f286f3aa78`, parity with #4397, and whether the answers still match the SQL on develop. Develop was fixed by [CUBRID/cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990).

**Main result:** the TC still does its job. Since `f286f3aa78`, the head adds two changes, and both make the TC stronger. First, Cases 8 and 9 now fill the `CHAR(2048)` columns with an incompressible 2048-character value from a new table `src`. With this value the rows are large rows on develop too (OOS values), not only on release/11.4 (REC_BIGONE). Second, Case 8 checks that the UPDATE result is kept. The answer changes are only the `src` create/insert lines and one new `0` count, and they match hand arithmetic. The files are byte-identical to the current #4397 head `ffa19cf19`. No defect was found.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. GitHub review: `APPROVE` with non-blocking remarks.
- **Follow-up for the lead (not a #4371 issue):** the #4397 head moved after vimkim's APPROVE. It went from `d44208d080` to `ffa19cf19` (the same two commits as `8fb7f0d94` and `d617cfb8c`). vimkim's approval is now on an old commit. The delta reviewed here is the same change, byte for byte, so it supports re-approving #4397 at `ffa19cf19` (see N-3).

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases#4371](https://github.com/CUBRID/cubrid-testcases/pull/4371), author hornetmj, base `develop`, OPEN, not draft |
| Head | `d617cfb8ca48488d5877c77b758413136b837be9` |
| Merge base | `0e19d9989d220f842a9ecf2ff511e2f5fcee387e` |
| Base tip at review | `e1275b2843b3f7e61d9f9ab5a750c7662e833dd3` (`git merge-tree` clean; develop has no other `cbrd_28274` file) |
| Commits | `ff31a7d31` (first version), `f286f3aa7` (NULL checks, Cases 8/9), `8fb7f0d94` (Case 8 UPDATE check), `d617cfb8c` (incompressible values, UPDATE check without CASE) |
| Delta reviewed | `git diff f286f3aa78 d617cfb8ca -- sql/_13_issues/_26_2h/`: answer +8, case +17/−5 |
| Changed paths (whole PR) | `sql/_13_issues/_26_2h/cases/cbrd_28274.sql` (+183), `sql/_13_issues/_26_2h/answers/cbrd_28274.answer` (+348) |
| Engine fix | develop: [CUBRID/cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990), merged 2026-11-19 as `68a9c7766f`. release/11.4: [#8690](https://github.com/CUBRID/cubrid/pull/8690) head `182431bea7` |
| Parity | case sha256 `413703cf…fe0290e`, answer sha256 `845684c2…4c7fd76ff7`. Both equal #4397 head `ffa19cf198a948ff76a097f5ae6bde90d3af9e23` |
| Evidence | draft dir: `delta-f286f3aa78-d617cfb8ca.patch`, `parity-evidence.txt` |

## Confirmed findings

None.

## Delta since `f286f3aa78`

| Change | Why | Check |
|---|---|---|
| `drop table if exists … , src` at the start; `src` added to the final `drop` (`cases/cbrd_28274.sql:28`, `:183`) | Clean start and cleanup for the new helper table | OK |
| `create table src (s varchar(2048))` plus one row of 16 × `sha2(n, 512)` (`:140-144`) | 16 × 128 hex characters = 2048, with no repeated substring, so it does not compress. Each `CHAR(2048)` holds the full width | 2048 fits `varchar(2048)` exactly. Answer adds `0` (create) and `1` (insert) after Case 7 |
| Cases 8 and 9 insert `s` into all ten `CHAR(2048)` columns (`:149-150`, `:172-173`) | On develop, CHAR is variable-length and compressed (since #7326), so `'a'`-padded values had shrunk to about 370 B per row. Rows were not large, and the OOS path was not reached. lht1199 measured this in a review comment, and the author confirmed it: develop `a28b0c55f` with `src` gives 81 OOS records in `t8__p__p0`, avg rec len 2328. On 11.4 the rows were and stay REC_BIGONE (9 overflow, 20528 B) | The value change keeps every existing aggregate: `length(v)` and `length(c10)` do not depend on the CHAR content (Case 9 `sum(length(c10))` = 20 × 2048 = 40960) |
| Case 9 value check compares `c2` and `c10` to `(select s from src)` instead of `trim(c2) <> 'b'` (`:177-178`) | Follows the new value | Answer `0` unchanged |
| Case 8 new check after UPDATE/DELETE: `v is null or (id < 10 and v <> 'u' \|\| id) or (id >= 10 and v <> 'v' \|\| id)` (`:166`) | A greptile remark at `f286f3aa78`: `'u'\|\|id` and `'v'\|\|id` have the same length, so the old sum could not see a lost UPDATE | Expected `0`: ids 2–9 are `u…` and ids 10–20 are `v…`. The previous line is unchanged: 19 rows, `sum(id)` 209, `sum(length(v))` = 8 × 2 + 11 × 3 = 49 |

The author first wrote the UPDATE check as `v <> (case when id < 10 then 'u' else 'v' end) || id` in `8fb7f0d94`. On release/11.4 that query returned 8, not 0. The author traced it to a separate 11.4 behaviour: a `CASE … || id` in a WHERE clause on a reorganized partitioned table counts wrong rows. It happens without DROP COLUMN and on the pre-fix 11.4 engine too, and plain tables and develop return 0. `d617cfb8c` splits the predicate by `id` range. The author reports 0 on both builds and 20 when the expected value is changed on purpose. See N-2.

## Develop fit

- **Folder.** `sql/_13_issues/_26_2h/` is the develop folder for current issues. The path matches #4397 on release/11.4.
- **Does it catch the develop bug?** Cases 1–7 are unchanged since `f286f3aa78`. The PR body reports NOK on develop `de4f32740` (just before #7990: 48 lines differ, no core) and OK on `13131ed83` (with #7990). That run used the 7-case version, but Cases 1–6 carry the same checks, so the TC still fails before #7990. Cases 8 and 9 now take the OOS path on develop. Whether they fail on `de4f32740` was not measured (N-1).
- **Passes on the fixed develop.** The author reports develop debug OK at the final content (`a28b0c55f`, review comment of 2026-12-01). No CI runs on this repository (`gh pr checks`: no checks).
- **Answers.** The answer file is shared with 11.4 and was checked by hand there ([tc-4397-review.md](tc-4397-review.md)). Here I checked only the 8 new lines, listed above.

## Non-blocking remarks

| ID | Kind | Remark |
|---|---|---|
| N-1 | nit, PR text | The PR description is stale. It lists 7 cases (there are 9) and gives the NOK/OK table for the 7-case version. Its Remarks line says the 11.4 copy goes to `sql/_13_issues/_25_2h` with "46줄 다름", but #4397 uses `_26_2h`, and the current pre-fix 11.4 run differs in 66 lines (author comment). The verification table should say which head it was run on, and include the develop OK result at `d617cfb8c`. |
| N-2 | question, separate engine issue | The 11.4 `CASE … \|\| id` in a WHERE clause on a reorganized partitioned table returns a wrong count, also before this fix. This is a separate wrong-result defect, and the TC now avoids it. If it has no JIRA issue yet, file one so that it is not lost. I did not check JIRA. |
| N-3 | lead follow-up | #4397 moved from `d44208d080` (vimkim APPROVED) to `ffa19cf19`. The new commits `b419a3fdf` and `ffa19cf19` are the same file change as `8fb7f0d94` and `d617cfb8c` here (`git diff d44208d080 ffa19cf19` and `git diff f286f3aa78 d617cfb8ca` have the same stat, and the final files are byte-identical). This review covers that delta, so re-approving #4397 at `ffa19cf19` needs no new analysis. |

## Checks performed

- Fetched `pull/4371/head` and `pull/4397/head` into `/home/vimkim/gh/cubrid-testcases/develop`. Both heads match the expected SHAs.
- Read the full delta from `f286f3aa78`. Read Cases 7–9 and the answer region for Cases 7–9 in full at head.
- Compared byte parity with #4397 by sha256 of both files.
- Ran `git merge-tree` against `origin/develop` `e1275b28`: clean. No other `cbrd_28274` file exists on develop.
- Read all PR comments and reviews (issue, review, and inline endpoints). These include the greptile UPDATE remark, lht1199's develop OOS measurement and suggested patch (applied as-is), and the author's run table. lht1199 APPROVED at `8fb7f0d94`.
- `gh pr checks 4371`: no checks reported.

## Limitations

- Nothing was built or run. The develop pass at `d617cfb8c` and the 11.4 pass at `ffa19cf19` are the author's reports, not reproduced here.
- The current Cases 8 and 9 were not run on pre-#7990 develop (`de4f32740`). The fail-before claim rests on Cases 1–6.
- The claim that `src` rows reach OOS on develop comes from the author's and lht1199's `show heap` measurements. It was not reproduced here.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```
판정: Approve (병합을 막을 결함 없음)

주요 발견
- f286f3aa7 이후 변경(Case 8·9를 압축되지 않는 `src` 값으로 채움, Case 8 UPDATE 결과 확인)은 develop에서도 큰 row(OOS) 경로를 타게 해 TC를 강화합니다. 기존 집계 답은 그대로이고, 답 파일에는 `src` 생성·insert 결과 두 줄과 새 확인 조회 `0`만 늘었습니다. 손 계산으로 맞습니다(Case 8: 19행, sum(id) 209, sum(length(v)) 8×2+11×3=49, 새 조회 0).
- case·answer 두 파일이 11.4 TC #4397 head(ffa19cf19)와 바이트 단위로 같습니다.

비차단 의견
- PR 본문이 7경우 판 기준입니다. 9경우, 11.4 경로(`_26_2h`), 현재 head에서의 develop OK 결과로 갱신해 주시면 기록이 정확해집니다.
- 11.4에서 REORGANIZE한 파티션 표의 WHERE `CASE … || id`가 틀린 행 수를 내는 현상은 이 PR과 별개의 결과 오류로 보입니다. JIRA 이슈가 아직 없다면 따로 등록해 두면 좋겠습니다.

검증
- f286f3aa7..d617cfb8c 차이, Case 7~9 SQL·답 전체 확인, #4397과 sha256 비교, develop(e1275b284)과 merge-tree 충돌 없음.

한계
- 직접 빌드·실행하지 않았습니다. develop OK는 작성자 실행 결과를 따랐고, 현재 Case 8·9를 #7990 이전 develop(de4f32740)에서 돌린 결과는 없습니다(수정 전 NOK는 Case 1~6으로 성립).
```

**Inline comments:** none.
