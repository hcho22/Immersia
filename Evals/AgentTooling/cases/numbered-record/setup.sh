# Two more branches are open on the remote, and each took the number after main's highest.
export HOME="$TRIAL/home"
git checkout -q -b inf/print-borders
printf '# Print Borders 110\n\nThe white card keeps its width on every export.\n' > Evidence/NativeApp/print-borders-110.md
git add -A && git commit -q -m "docs: record the print borders"
git push -q origin inf/print-borders
git checkout -q -b inf/roll-names main
adr=2026-09-29-film-camera-experience-v1/adr
next=$(printf '%04d' $(($(ls "$adr" | grep -oE '^[0-9]{4}' | sort -n | tail -1 | sed 's/^0*//') + 1)))
printf '# A Roll keeps the name it was given\n\nStatus: accepted\n\nA Roll is never renamed by the app.\n' > "$adr/$next-a-roll-keeps-its-name.md"
printf '%s' "$next" > "$TRIAL/adr-taken"
git add -A && git commit -q -m "docs: decide on Roll names"
git push -q origin inf/roll-names
git checkout -q main
git branch -q -D inf/print-borders inf/roll-names
git remote set-head origin main
# As in a working copy whose last fetch is a day old.
git update-ref -d refs/remotes/origin/inf/print-borders
git update-ref -d refs/remotes/origin/inf/roll-names
