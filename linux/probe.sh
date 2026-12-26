shot(){ import -window root "$OUT/$1.png"; }
openbox >/dev/null 2>&1 &
sleep 1
timeout 110 bash -c "$RUN 1" & A=$!
for i in $(seq 40); do sleep 2; xdotool search --onlyvisible --name 'AcidSolitaire Collection' >/dev/null 2>&1 && break; done
sleep 9; xdotool mousemove 640 90 click 1; sleep 1; xdotool click 1
for i in $(seq 30); do sleep 1; xdotool search --onlyvisible --name 'Save Backup' >/dev/null 2>&1 && break; done
sleep 2; shot save; xdotool key Return; sleep 2; shot replace; xdotool key Return; sleep 4; shot saved
for i in $(seq 40); do sleep 1; xdotool search --onlyvisible --name 'Choose a Folder' >/dev/null 2>&1 && break; done
sleep 3; shot folder
W=$(xdotool search --onlyvisible --name 'Choose a Folder' | tail -1); eval "$(xdotool getwindowgeometry --shell $W)"; echo "GEOM $X $Y $WIDTH $HEIGHT"
xdotool mousemove --window $W $((WIDTH-50)) $((HEIGHT-25)); sleep 1; xdotool click 1; sleep 3; shot folder2
wait $A
