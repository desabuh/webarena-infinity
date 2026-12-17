#!/bin/bash
# The full LFM3-1.7B baseline: one job per app, every task, 15 steps (it us the script's defaults).
# Run it on giano from the repo root:
#   source ~/wai-env.sh
#   cd $SCRATCH_DIR/webarena-infinity
#   bash slurm/submit_baseline.sh
#
# Time limit = about 5 minutes per task + 30 minutes of margin.
# To submit only some apps, put a # in front of the others.

APP=apps/gmail                         TASKS=all sbatch --job-name=wai-gmail     --time=05:30:00 slurm/eval.sbatch
APP=apps/gmail-accounts-and-contacts   TASKS=all sbatch --job-name=wai-gmailacc  --time=10:30:00 slurm/eval.sbatch
APP=apps/elation-clinical-records      TASKS=all sbatch --job-name=wai-elclin    --time=10:30:00 slurm/eval.sbatch
APP=apps/elation-patient-communication TASKS=all sbatch --job-name=wai-elpat     --time=10:30:00 slurm/eval.sbatch
APP=apps/elation-prescriptions         TASKS=all sbatch --job-name=wai-elpresc   --time=10:30:00 slurm/eval.sbatch
APP=apps/figma-slides                  TASKS=all sbatch --job-name=wai-figslides --time=10:30:00 slurm/eval.sbatch
APP=apps/figma-text-and-typography     TASKS=all sbatch --job-name=wai-figtext   --time=10:30:00 slurm/eval.sbatch
APP=apps/linear-account-settings       TASKS=all sbatch --job-name=wai-linear    --time=10:30:00 slurm/eval.sbatch
APP=apps/superhuman-general            TASKS=all sbatch --job-name=wai-superhum  --time=10:30:00 slurm/eval.sbatch
APP=apps/xero-invoicing                TASKS=all sbatch --job-name=wai-xero      --time=10:30:00 slurm/eval.sbatch
APP=apps/gitlab-plan-and-track         TASKS=all sbatch --job-name=wai-gitlab    --time=12:10:00 slurm/eval.sbatch
APP=apps/paypal-my-wallet              TASKS=all sbatch --job-name=wai-paypal    --time=12:10:00 slurm/eval.sbatch
APP=apps/handshake-career-exploration  TASKS=all sbatch --job-name=wai-handshake --time=17:10:00 slurm/eval.sbatch
