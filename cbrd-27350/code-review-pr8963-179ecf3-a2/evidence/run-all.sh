#!/usr/bin/env bash
# Attempt 2: run the three changed/affected shell TCs serially at tc/pr-8963 ac00b0c23.
cd /home/vimkim/gh/cb/CBRD-27350-pr-8963
S=/home/vimkim/.local/state/cubrid-code-review/runs/pr-8963-179ecf35a1-a2/evidence/run-shell-case.sh
T=/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27350/shell
direnv exec . bash $S cbrd27350 $T/_40_guava/cbrd_27350
direnv exec . bash $S cbrd20644 $T/_06_issues/_17_1h/cbrd_20644
direnv exec . bash $S issue11161 $T/_29_features_920/issue_11161_volume
