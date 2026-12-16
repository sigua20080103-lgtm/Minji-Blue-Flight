set -e
for testname in snap play motion edge taps glide quiet docktrip; do
  pathdir=work/import-tests/$testname
  zsh work/compile.sh work/Motion.swift work/Play.swift "$pathdir/main.swift" -o "$pathdir/check"
  "$pathdir/check" > "work/${testname}.log" || { tail -20 "work/${testname}.log"; exit 1; }
  tail -1 "work/${testname}.log"
done
cat work/snap.log
zsh work/compile.sh work/Motion.swift work/Play.swift work/Music.swift work/import-tests/music/main.swift -o work/import-tests/music/check
work/import-tests/music/check
