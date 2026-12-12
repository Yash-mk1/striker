#!/bin/bash
# usage: buildt.sh <name> <sculpt> <mvdir> <template> <tag> ; extra env passes through
n=$1; o=$2/../out
HAND_DROP=1 MV_DIR=$3 TEX=1024 REGION=1 BOOST=3 SIGMA=0.2 TAUBIN=8 THIGH_NOCUT=1 DROP_ISLANDS=1 HAND_FIX=1 python3 make_game_agent2.py $2 $4 $3/out/${n}_$5.glb $n 10000 2>&1 | grep -E "arm|cut|saved|widen"
python3 glb_compact.py $3/out/${n}_$5.glb $3/out/${n}_$5_c.glb
python3 rsheet.py $3/out/${n}_$5_c.glb $3/r_$5.png
