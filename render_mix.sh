#!/usr/bin/env bash
# Mix-Render fuer @hansgstr: baut aus einem Quell-Reel bis zu 15 DEUTLICH verschiedene Varianten
# (Spiegelung, Layout, Farbwelt, Tempo, Ausschnitt, Hook-Stil und -Position).
# Wird von render.sh aufgerufen, wenn die Batch-ID "-hgstr-" enthaelt. Gleiche Umgebung wie render.sh.
# Testmodus: TEST_OUT=/pfad setzen, dann wird nur lokal gerendert und nichts veroeffentlicht.
set -euo pipefail

: "${SOURCE_URL:?}" "${BATCH_ID:?}" "${HOOKS:?}"
WORK=$(mktemp -d)
FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
TEST_OUT="${TEST_OUT:-}"
if [ -z "$TEST_OUT" ]; then
  : "${GITHUB_TOKEN:?}"
  OWNER=$(echo "${GITHUB_REPOSITORY_OWNER}" | tr 'A-Z' 'a-z')
  REPO="${GITHUB_REPOSITORY#*/}"
  REMOTE="https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
fi

if [[ "$SOURCE_URL" == http* ]]; then curl -fsSL --retry 3 -o "$WORK/source.mp4" "$SOURCE_URL"; else cp "$SOURCE_URL" "$WORK/source.mp4"; fi
HAS_AUDIO=0
ffprobe -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 "$WORK/source.mp4" | grep -q audio && HAS_AUDIO=1
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/source.mp4" | awk '{printf "%d", $1}')

IFS='|' read -r -a HOOK_LIST <<< "$HOOKS"
OUTDIR="$WORK/out/$BATCH_ID"
mkdir -p "$OUTDIR"
: > "$WORK/items.jsonl"

# Farbwelten: jede klar erkennbar anders (15 Stueck)
grade() {
  case $(( ($1 - 1) % 15 )) in
    0)  echo "colorbalance=rs=.12:gs=.02:bs=-.14:rm=.10:bm=-.10,eq=contrast=1.12:saturation=1.25";;      # warm, golden
    1)  echo "colorbalance=rs=-.12:bs=.16:rm=-.08:bm=.12,eq=contrast=1.08:saturation=1.1";;            # kalt, blau
    2)  echo "hue=s=0,eq=contrast=1.35:brightness=-0.03";;                                             # s/w kontrastreich
    3)  echo "curves=preset=lighter,eq=saturation=0.7:contrast=0.92";;                                 # matt, ausgeblichen
    4)  echo "eq=saturation=1.75:contrast=1.15";;                                                      # sehr kraeftig
    5)  echo "colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131,eq=contrast=1.05";;  # Sepia
    6)  echo "colorbalance=rs=.18:bs=-.12:rh=.06:bh=.10:gs=-.06,eq=saturation=1.3";;                    # Teal/Orange
    7)  echo "hue=h=35:s=1.35,eq=contrast=1.1";;                                                       # Farbverschiebung violett
    8)  echo "curves=preset=darker,eq=saturation=1.2:contrast=1.2,vignette=PI/4";;                     # dunkel, Vignette
    9)  echo "colorbalance=gs=.14:bs=-.1:rm=-.06,eq=saturation=1.15:gamma=1.08";;                      # gruenlich frisch
    10) echo "hue=h=-30:s=1.25,eq=contrast=1.12:brightness=0.03";;                                     # Farbverschiebung rot/orange
    11) echo "hue=s=0.35,colorbalance=bs=.14:rs=-.08,eq=contrast=1.18";;                               # fast entsaettigt, kalt
    12) echo "eq=brightness=0.07:saturation=1.4:gamma=1.15,colorbalance=rs=.08:bs=.06";;               # hell, poppig
    13) echo "curves=preset=strong_contrast,hue=h=12";;                                                # harter Kontrast
    14) echo "colorbalance=rs=.2:gs=-.04:bs=-.2:rm=.12:bm=-.14,eq=saturation=0.85:contrast=1.1";;      # Bernstein
  esac
}

i=0
for RAW in "${HOOK_LIST[@]}"; do
  HOOK=$(echo "$RAW" | sed 's/^ *//;s/ *$//')
  [ -z "$HOOK" ] && continue
  i=$((i+1))
  [ "$i" -gt 15 ] && break
  N=$(printf '%02d' "$i")
  echo "$HOOK" | fold -s -w 22 > "$WORK/hook.txt"

  # Spiegelung: jede zweite Variante (Hook-Text kommt immer NACH der Spiegelung, bleibt also lesbar)
  FLIP=""; if [ $((i % 2)) -eq 0 ]; then FLIP="hflip,"; fi
  # Tempo: sichtbar verschieden
  case $(( i % 5 )) in 0) SP=1.00;; 1) SP=1.06;; 2) SP=0.94;; 3) SP=1.12;; 4) SP=0.97;; esac
  # Startversatz und Laenge
  SS=$(awk -v i="$i" -v d="$DUR" 'BEGIN{m=d>8?d-7:0; printf "%.2f", (((i*3)%6)/6.0)*(m>2.5?2.5:m)}')
  # Ausschnitt: Zoom und Verschiebung
  ZOOM=$(awk -v i="$i" 'BEGIN{printf "%.3f", 1.00+((i*5)%7)*0.035}')
  OX=$(awk -v i="$i" 'BEGIN{printf "%.2f", (((i*7)%5)-2)*0.30}')
  GR=$(grade "$i")
  LAYOUT=$(( (i - 1) % 6 ))
  ANG=$(awk -v i="$i" 'BEGIN{a=((i%3)+2)*3.14159/180; if (i%2==1) a=-a; printf "%.4f", a}')
  if [ -n "$FLIP" ]; then FLIPTXT=ja; else FLIPTXT=nein; fi
  # Hook-Stil und Position
  case $(( i % 4 )) in
    0) HPOS="y=h*0.10";  HSTYLE="fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=18";;
    1) HPOS="y=h*0.72";  HSTYLE="fontcolor=yellow:borderw=4:bordercolor=black";;
    2) HPOS="y=(h-text_h)/2"; HSTYLE="fontcolor=white:borderw=5:bordercolor=black@0.85";;
    3) HPOS="y=h*0.16";  HSTYLE="fontcolor=black:box=1:boxcolor=white@0.9:boxborderw=16";;
  esac
  HT="drawtext=fontfile=$FONT:textfile=$WORK/hook.txt:fontsize=48:line_spacing=10:$HSTYLE:x=(w-text_w)/2:$HPOS:enable='lt(t,3.4)'"
  # Zeitlupe/-raffer
  PTS=$(awk -v s="$SP" 'BEGIN{printf "%.4f", 1/s}')

  CROPW="iw/$ZOOM"; CROPH="ih/$ZOOM"
  CROP="crop=w=trunc($CROPW/2)*2:h=trunc($CROPH/2)*2:x=(iw-ow)/2+(iw-ow)/2*($OX):y=(ih-oh)/2"
  BASE="[0:v]setpts=PTS*$PTS,${FLIP}${CROP},${GR}"

  case $LAYOUT in
    0) # Vollbild
       FC="$BASE,scale=720:1280:flags=lanczos,$HT[o]";;
    1) # Blur-Rahmen, Clip mittig klein
       FC="[0:v]setpts=PTS*$PTS,${FLIP}split[a][b];[a]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,boxblur=32:6,eq=brightness=-0.22:saturation=1.2[bg];[b]${CROP},${GR},scale=560:-2[fg];[bg][fg]overlay=(W-w)/2:(H-h)/2+40,$HT[o]";;
    2) # Clip gross unten, Blur oben (Hook im Blur-Bereich)
       FC="[0:v]setpts=PTS*$PTS,${FLIP}split[a][b];[a]scale=720:1280:force_original_aspect_ratio=increase,crop=720:1280,boxblur=30:6,eq=brightness=-0.15[bg];[b]${CROP},${GR},scale=660:-2[fg];[bg][fg]overlay=(W-w)/2:H-h-70,$HT[o]";;
    3) # leicht gedreht, hineingezoomt
       FC="$BASE,rotate=${ANG}:ow=iw:oh=ih:fillcolor=black,crop=trunc(iw*0.86/2)*2:trunc(ih*0.86/2)*2,scale=720:1280:flags=lanczos,$HT[o]";;
    4) # Doppelbild: oben Original, unten gespiegelt und andere Farbwelt
       FC="[0:v]setpts=PTS*$PTS,${FLIP}${CROP},split[a][b];[a]${GR},scale=720:640:force_original_aspect_ratio=increase,crop=720:640[t];[b]hflip,eq=brightness=-0.05:saturation=0.6,hue=h=40,scale=720:640:force_original_aspect_ratio=increase,crop=720:640[u];[t][u]vstack,$HT[o]";;
    5) # Farbiger Rand mit Rahmen
       COL=$(case $(( i % 3 )) in 0) echo 0xC8A24A;; 1) echo 0x1E3A5F;; 2) echo 0xB03A48;; esac)
       FC="$BASE,scale=640:1136:flags=lanczos,pad=720:1280:40:72:color=$COL,$HT[o]";;
  esac

  OUTF="$OUTDIR/v$N.mp4"
  if [ "$HAS_AUDIO" = 1 ]; then
    ATEMPO="atempo=$SP"
    ffmpeg -y -loglevel error -ss "$SS" -i "$WORK/source.mp4" -filter_complex "$FC" -map '[o]' -map '0:a?' -af "$ATEMPO" \
      -c:v libx264 -preset veryfast -crf 22 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart -t 40 "$OUTF"
  else
    ffmpeg -y -loglevel error -ss "$SS" -i "$WORK/source.mp4" -filter_complex "$FC" -map '[o]' \
      -c:v libx264 -preset veryfast -crf 22 -pix_fmt yuv420p -movflags +faststart -t 40 "$OUTF"
  fi

  if [ -n "$TEST_OUT" ]; then
    jq -n --arg id "v$N" --arg hook "$HOOK" --arg url "$OUTF" '{id:$id,hook:$hook,url:$url}' >> "$WORK/items.jsonl"
  else
    jq -n --arg id "v$N" --arg hook "$HOOK" --arg url "https://$OWNER.github.io/$REPO/out/$BATCH_ID/v$N.mp4" '{id:$id,hook:$hook,url:$url}' >> "$WORK/items.jsonl"
  fi
  echo "Variante $N fertig (Layout $LAYOUT, Spiegel $FLIPTXT, Tempo $SP)"
done

jq -s --arg batch "$BATCH_ID" '{batch:$batch,variants:.}' "$WORK/items.jsonl" > "$OUTDIR/manifest.json"

if [ -n "$TEST_OUT" ]; then
  mkdir -p "$TEST_OUT"; cp -r "$OUTDIR" "$TEST_OUT/"; echo "Testmodus: $TEST_OUT/$BATCH_ID"; exit 0
fi

# Veroeffentlichen wie render.sh (frischer Stand, nur eigener Batch, Retry bei Konflikt)
CUTOFF=$(date -u -d '3 days ago' +%Y%m%d)
PUSHED=0
for TRY in 1 2 3 4 5 6 7 8; do
  rm -rf pages
  if git clone --quiet --depth 1 --branch gh-pages "$REMOTE" pages 2>/dev/null; then :; else
    mkdir pages; git -C pages init -q -b gh-pages; git -C pages remote add origin "$REMOTE"
  fi
  mkdir -p pages/out; touch pages/.nojekyll
  for d in pages/out/*; do
    [ -d "$d" ] || continue
    b=$(basename "$d")
    case "$b" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9]*) [ "${b:0:8}" -lt "$CUTOFF" ] && rm -rf "$d" || true ;; esac
  done
  rm -rf "pages/out/$BATCH_ID"; cp -r "$OUTDIR" "pages/out/$BATCH_ID"
  ( cd pages; git config user.name "reel-lab"; git config user.email "actions@users.noreply.github.com"
    git add -A; git commit -q -m "batch $BATCH_ID"; git push -q origin HEAD:gh-pages ) && { PUSHED=1; break; }
  echo "Push abgelehnt (Versuch $TRY)"; sleep $(( (RANDOM % 8) + 3 ))
done
[ "$PUSHED" = 1 ] || { echo "Push endgueltig fehlgeschlagen"; exit 1; }
echo "Fertig: $i Varianten"
