#!/bin/bash
# start.sh
# 2025.09.10

# Usage: bun main.js [options]
# Options:
#   -v, --videoBitrate  Video bitrate in bits per second  [number] [default: 6000000]
#   -a, --audioBitrate  Audio bitrate in bits per second  [number] [default: 256000]
#   -f, --frameRate     Minimum frame rate  [number] [default: 30]
#   -p, --port          Port number for the server  [number] [default: 5589]
#   -w, --width         Video width in pixels (e.g., 1920 for 1080p)  [number] [default: 1920]
#   -h, --height        Video height in pixels (e.g., 1080 for 1080p)  [number] [default: 1080]
#   -?, --help          Show help  [boolean]
# Examples:
#   bun main.js -v 6000000 -a 192000 -f 30 -w 1920 -h 1080
#   bun main.js --videoBitrate 8000000 --frameRate 60 --width 1920 --height 1080

[[ -c /dev/dri/renderD128 ]] && chgrp render /dev/dri/renderD128
[[ -f /tmp/.X99-lock ]] && rm /tmp/.X99-lock
# The Chrome profile is on a volume that outlives the container. If the last
# container was removed while Chrome was running, its lock is still there and
# Chrome refuses to start. No Chrome is running yet, so any lock is stale.
rm -f /home/chrome/chromedata/Singleton{Lock,Cookie,Socket}

trap 'echo "Cleaning up..."; pkill -f "Xvfb :99"; pkill -f "x11vnc"; exit' SIGINT SIGTERM EXIT

google-chrome --version
Xvfb :99 -screen 0 1920x1080x24 &
x11vnc -quiet -nopw -display :99 -forever >x11vnc.log 2>&1 &
sleep 1
grep "The VNC desktop is:" x11vnc.log
echo "The VNC port is:         $HOST_VNC_PORT"
sleep 1

# Start PulseAudio with a virtual null sink so ffmpeg can capture Chrome's audio output
# Kill any stale daemon (from a previous container lifecycle) before starting fresh
pulseaudio -k 2>/dev/null || true
sleep 0.5
# Remove stale runtime files that prevent PulseAudio from starting after an abrupt container kill
# (docker restart keeps the container's writable layer, so PulseAudio sockets/PID files persist)
rm -rf /run/user/0/pulse /run/pulse /tmp/pulse-* 2>/dev/null || true
pulseaudio -D --exit-idle-time=-1
sleep 1
pactl load-module module-null-sink sink_name=virt_out sink_properties=device.description=ChromeAudio
export PULSE_SINK=virt_out
sleep 0.5

# Warm up NVENC encoder before accepting stream requests.
# Without this, the first NVENC init takes ~2s (cold GPU context); subsequent
# inits after the process exits are faster (~0.2s, warm driver). The variable
# warmup caused A/V sync drift when streams were restarted: the fixed atrim
# that worked for a 2s cold start overcorrected for a 0.2s warm start, making
# video lead audio by ~1.8s. Keeping a permanent keepalive ensures every stream
# sees a consistently warm NVENC with <0.1s startup, eliminating the gap.
# sleep 10: cold GPU (fresh boot) needs up to 5-6s for cuInit; 2s was not enough
# and caused the first post-reboot stream to have ~2s audio-leads-video sync drift.
# framerate 30, preset p4: must match the main stream's encoding parameters so the
# keepalive warms exactly the NVENC configuration that streams will use. Using 1fps
# or p1 left the p4/30fps session cold, causing a ~2s NVENC init gap at stream start.
ffmpeg -loglevel quiet \
  -f x11grab -framerate 30 -video_size "${VIDEO_WIDTH:-1920}x${VIDEO_HEIGHT:-1080}" -i :99 \
  -c:v h264_nvenc -preset p4 -b:v 50k -f null - &
sleep 10

bun main.js -v $VIDEO_BITRATE -a $AUDIO_BITRATE -f $FRAMERATE -p $CC4C_PORT -w $VIDEO_WIDTH -h $VIDEO_HEIGHT
