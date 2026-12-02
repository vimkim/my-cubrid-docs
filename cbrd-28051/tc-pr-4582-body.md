http://jira.cubrid.org/browse/CBRD-28051

Engine PR: CUBRID/cubrid#8844

엔진 PR은 행을 하나도 저장할 수 없는 스키마(고정 길이 부분만으로 최대 레코드 크기 16236 바이트를 넘는 테이블)를 DDL 시점에 -1428(`ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE`)로 거부하고, 기존 STORAGE FORCE_INLINE 행이 더 이상 한 페이지에 들어가지 않게 만드는 ADD COLUMN과 상속 DDL을 -1397(`ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`)로 거부합니다. 이 PR은 그 TC를 추가하고, 이 변경으로 결과가 바뀐 기존 TC 2개를 고칩니다.

## 새 TC: `sql/_36_guava/cbrd_28051/`

| 파일 | Case |
|---|---|
| `cbrd_28051_fixed_part_ddl.sql` | 1-14: 한도 경계(16236 허용, 16237 거부), 가변 컬럼의 offset table, ADD/MODIFY/CHANGE COLUMN, CREATE ... UNDER, 상위 클래스 ADD COLUMN으로 하위 클래스만 넘는 경우, CREATE ... LIKE, CREATE ... AS SELECT, CREATE INDEX/DROP COLUMN 허용, VIEW 허용 |
| `cbrd_28051_self_ref_drop_super.sql` | 1-4: 자기 참조 컬럼의 CREATE/ALTER 거부와 한도 내 허용, 더 큰 동명 속성을 물려받게 하는 상위 클래스 DROP 거부 |
| `cbrd_28051_force_inline_add_column.sql` | 1-9: 큰 FORCE_INLINE 행이 담을 수 없는 ADD COLUMN 거부, 담을 수 있으면 허용, FORCE_INLINE이 아닌 대조군, 9000 바이트 DEFAULT, 파티션 테이블, 하위 클래스의 행 |
| `cbrd_28051_force_inline_inheritance.sql` | 1-14: ADD SUPERCLASS, INHERIT, DROP SUPERCLASS, 상위 클래스 DROP TABLE, 상위 클래스 컬럼의 DROP/RENAME, `ADD COLUMN ... INHERIT`(11, 12), `ADD CLASS ATTRIBUTE ... INHERIT`(13, 14). 거부되면 카탈로그와 행이 그대로이고 UPDATE가 되는지, 큰 행이 없으면 허용되는지 확인 |

## 변경된 기존 TC

- `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_bigone.sql`: `BIT(140000)` 테이블의 CREATE를 Case 1로 만들어 -1428과 `db_class`에 테이블이 없음을 확인합니다. 없는 테이블에 INSERT 하여 -493만 출력하던 옛 Case 1, 2는 지웠습니다. 고정 길이 부분은 들어가지만 행이 넘는 -1397은 `cbrd_28051_fixed_part_ddl` Case 3이 확인합니다. 옛 Case 3-7은 문장을 바꾸지 않고 Case 2-6으로 번호만 바꿨습니다.
- `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql`: `BIT(1073741823)` CREATE를 Case 1(-1428)로 두고, 같은 정의에 `BIT(100000)` col1을 쓰는 CREATE를 Case 2로 추가해 기존 결과를 유지합니다.

## 답지 변경

- `cbrd_26659_oos_bigone.answer` (+8 -26, develop 대비): 준비 단계의 `0` 한 줄이 빠집니다(CREATE가 Case 1로 이동). Case 1은 `Error:-1428`과 `over_tables 0`을 출력합니다. 옛 Case 1, 2의 블록(`Error:-1397`, 빈 결과, `row_count 0`)이 빠집니다. Case 2-6은 라벨 번호만 바뀌고 데이터 줄은 같습니다. 이유: 엔진 PR 이후 이 테이블은 CREATE에서 거부되므로, 옛 답지의 쓰기 거부는 더 이상 생길 수 없습니다.
- `1003.answer` (+10 -0): 맨 앞에 Case 1 라벨과 `Error:-1428`, Case 2 라벨이 추가됩니다. 기존 줄은 그대로입니다. 이유: 엔진 PR 이후 `BIT(1073741823)` 테이블은 CREATE에서 거부되고, Case 2가 기존 CREATE 결과(`0`)를 이어서 출력합니다.

## 빌드별 결과

**수정 전, develop `fc874e82ad` (엔진 변경 없음)**: 이 빌드를 따로 돌리지 않았고, 다음 근거를 인용합니다.

- 한도를 넘는 CREATE가 성공하고 쓰기가 실패: develop의 [`cbrd_26659_oos_bigone.answer`](https://github.com/CUBRID/cubrid-testcases/blob/develop/sql/_36_guava/cbrd_26659/answers/cbrd_26659_oos_bigone.answer)(CREATE `0`, INSERT `Error:-1397`)와 [`1003.answer`](https://github.com/CUBRID/cubrid-testcases/blob/develop/sql/_01_object/_01_type/_002_bit_varbit/answers/1003.answer)(CREATE `0`). 자기 참조 컬럼과 상위 클래스 DROP도 받아들인 뒤 쓰기가 실패합니다: [c1_c2_v2.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-42671ec/replay/c1_c2_v2.out).
- 상속 DDL이 받아들여지고 다음 UPDATE가 -1397로 실패: [addsuper.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-0b5698b/replay/addsuper.out)(ADD SUPERCLASS), [inherit_resolution.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-0b5698b/replay/inherit_resolution.out)(INHERIT, DROP SUPERCLASS), [dropsuper_resolution.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-0b5698b/replay/dropsuper_resolution.out)(상위 클래스 DROP TABLE), [fe1_recheck.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-171a499-a6/replay/fe1_recheck.out)(`ADD ATTRIBUTE ... INHERIT`). 이 리플레이의 빌드는 해당 절을 검사하지 않으므로 develop과 같은 경로를 탑니다. 즉 수정 전에는 inheritance Case 2-5, 11의 DDL이 성공하고 그 뒤 UPDATE가 `Error:-1397`을 출력해 답지와 다릅니다. develop에는 FORCE_INLINE 행에 대한 ADD COLUMN 검사도 없습니다([42671ec 리뷰](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-42671ec/report.md)). Case 6, 7(상위 클래스 컬럼의 DROP/RENAME)과 Case 13(`ADD CLASS ATTRIBUTE ... INHERIT`)은 수정 전 리플레이가 없고, 같은 이유로 develop에서는 검사되지 않습니다.

**수정 후, `492c574637` (debug 빌드)**: 거부는 [a7_addinherit.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-492c574/replay/a7_addinherit.out)와 [fe1_recheck.out](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28051/code-review-pr8844-492c574/replay/fe1_recheck.out)에서 확인했습니다. CTP(native testkit) 실행: `sql/_36_guava/cbrd_28051` 디렉터리 **4/4**, `sql/_36_guava/cbrd_26659` 디렉터리 **28/28**, `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql` **1/1** 통과. CCI 실행(`run_cci`)은 로컬에서 돌리지 못했습니다. 바뀐 파일에는 `.answer_cci`가 없고, CCI 출력이 달라지는 요소(`.queryPlan`, `?`, CR, `server-message`, 비 ASCII)도 없습니다.
