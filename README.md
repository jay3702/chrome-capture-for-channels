## chrome-capture-for-channels

Capture video and audio from a Chrome tab using the [`chrome.tabCapture`](https://developer.chrome.com/docs/extensions/reference/tabCapture/) API. Built on [Puppeteer](https://pptr.dev/) and [puppeteer-stream](https://github.com/SamuelScheit/puppeteer-stream)

### about this fork

This fork of [fancybits/chrome-capture-for-channels](https://github.com/fancybits/chrome-capture-for-channels) is tuned for **Spectrum TV on an NVIDIA GPU**, with a focus on reliable tuning from Channels DVR.

**Spectrum**

- Releases each stream when you leave a channel. Closing the tab used to skip this, so channel surfing quickly hit Spectrum's "Maximum Video Streams" error (WVS-1005).
- Detects that error and fails the tune with a 503, instead of recording the error message.
- Waits for the video to be playing before capture starts, and keeps Chrome's fullscreen banner out of the picture.

**Reliability**

- One failed capture no longer blocks every later tune until a restart.
- Runs up to `MAX_STREAMS` streams at once (default 2). Another tune is refused with a 503, so it can't cut off a recording.
- Abandoned tunes are cleaned up.
- Chrome launches when the container starts, so the first tune is faster.
- Fixes a startup race that could crash cc4c while the capture extension was loading.
- Clears stale Chrome profile locks, so recreating the container doesn't stop Chrome from starting.

**Video and audio**

- Outputs Matroska with AAC audio. Video is passed through without re-encoding.
- Runs Chrome in kiosk mode, so tabs and the address bar never appear.

**Docker**

- Uses the NVIDIA video driver instead of Intel's.
- Adds a `docker-compose.yml` that keeps the whole Chrome profile, including logins, in one volume.

**Limitations**

- Each extra stream needs more CPU and GPU. Raise `MAX_STREAMS` only if yours can keep up.
- Spectrum has its own limit on streams per account, separate from `MAX_STREAMS`.
- The Docker image is set up for NVIDIA, not Intel graphics.
- Only Spectrum has been tested with the recent changes.

To run this fork, you need Docker with the NVIDIA Container Toolkit:

```
git clone https://github.com/jay3702/chrome-capture-for-channels
cd chrome-capture-for-channels
docker build -t cc4c:local .
docker compose up -d
```

Then connect a VNC client to port 5901 and sign in to Spectrum. VNC has no password, so don't expose that port outside your network.

### setup (original version)

download the latest [release](https://github.com/fancybits/chrome-capture-for-channels/releases) for macOS or Windows

or run in docker:

```
docker run -d \
  --name cc4c \
  --shm-size=1g \
  -p 5589:5589 \
  -p 5900:5900 \
  -e HOST_VNC_PORT=5900 \
  -e VIDEO_BITRATE=9500000 \
  -e AUDIO_BITRATE=256000 \
  -e FRAMERATE=30 \
  -e CC4C_PORT=5589 \
  -e VIDEO_WIDTH=1920 \
  -e VIDEO_HEIGHT=1080 \
  -e TZ=US/Mountain \
  -v cookies:/home/chrome/chromedata/Default/Cookies \
  -v logins:/home/chrome/chromedata/Default/Login\ Data \
  -v localstorage:/home/chrome/chromedata/Default/Local\ Storage \
  -v prefs:/home/chrome/chromedata/Default/Preferences \
  -v secure:/home/chrome/chromedata/Default/Secure\ Preferences \
  --restart unless-stopped \
  fancybits/chrome-capture-for-channels:latest
```

### usage

a http server is listening on port 5589 and responds to these routes. the response is a matroska stream with h264 video and aac audio.

- `/stream/<name>` for stream names registered in the code
- `/stream?url=<url>` for other arbitrary URLs

setup a new Custom Channel using:

```
#EXTM3U
#EXTINF:-1 channel-id="weatherscan",Weatherscan
chrome://x.x.x.x:5589/stream?url=https://weatherscan.net
```

### development

to setup a development environment where you can edit and run `main.js`:

#### windows

```
winget install -e --id Git.Git
winget install -e --id Oven-sh.Bun

git clone https://github.com/fancybits/chrome-capture-for-channels
cd chrome-capture-for-channels
bun install
bun main.js
```

#### mac

```
brew install git
brew install oven-sh/bun/bun

git clone https://github.com/fancybits/chrome-capture-for-channels
cd chrome-capture-for-channels
bun install
bun main.js
```
