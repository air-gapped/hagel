#!/bin/sh
# films.sh make FOLDER     makes the films and sounds that the tests decode and that are not in git
# films.sh record FOLDER   makes the films in embeddinggemma-2/tests/films anew: their pictures depend on the encoder and the machine
# films.sh sums FILM N...  prints the SHA-256 of each named picture as packed RGB, by the machine's own FFmpeg
set -eu
cd "$(dirname "$0")/.."
recorded=$PWD/embeddinggemma-2/tests/films
threads=${FILM_THREADS:-1}
x264_options=${FILM_X264_OPTIONS:-}
x265_options=${FILM_X265_OPTIONS:-}
cpu_options=${FILM_CPU_OPTIONS:-}

film() { ffmpeg $cpu_options -nostdin -v error -y -threads "$threads" "$@"; }
pattern() { echo "testsrc2=size=$1:rate=$2:duration=$3"; }
repeatable='-bitexact -map_metadata -1'
h264="-c:v libx264 -preset veryfast -threads $threads -x264-params keyint=60:bframes=3${x264_options:+:$x264_options} $repeatable"
hevc="-c:v libx265 -preset veryfast -tag:v hvc1 $repeatable -x265-params log-level=error:keyint=60:bframes=3:pools=$threads:frame-threads=$threads${x265_options:+:$x265_options}"
native="-threads $threads -flags +bitexact -idct simple $repeatable"
copy="-c copy $repeatable"

record() {
    film -f lavfi -i "$(pattern 128x72 30000/1001 4.004)" $h264 -crf 32 -pix_fmt yuv420p h264-2997.mp4
    film -f lavfi -i "$(pattern 128x72 60 3)" -f lavfi -i sine=duration=3 $h264 -crf 32 -pix_fmt yuv420p -c:a aac -b:a 32k h264-60-sound.mp4
    film -f lavfi -i "$(pattern 128x72 30 7),select='lt(mod(n,10),6)+eq(mod(n,10),8)'" -fps_mode passthrough $h264 -crf 32 -pix_fmt yuv420p h264-uneven.mp4
    film -f lavfi -i "$(pattern 128x72 24 3)" $hevc -crf 32 -pix_fmt yuv420p hevc.mp4
    film -f lavfi -i "$(pattern 128x72 25 4)" $hevc -crf 32 -pix_fmt yuv420p10le hevc-10bit.mp4
    film -f lavfi -i "$(pattern 128x96 50 4),interlace=scan=tff" -f lavfi -i sine=duration=4 $h264 -crf 32 -pix_fmt yuv420p -x264-params "keyint=25:interlaced=1:tff=1${x264_options:+:$x264_options}" -c:a ac3 -b:a 32k -ac 1 -f mpegts -mpegts_m2ts_mode 1 avchd-ac3.mts
    film -f lavfi -i "$(pattern 96x64 25 3)" -f lavfi -i sine=sample_rate=8000:duration=3 -c:v mjpeg -q:v 24 -pix_fmt yuvj422p $native -c:a pcm_u8 mjpeg-pcm.avi
    film -f lavfi -i "$(pattern 96x64 25 2)" -c:v mjpeg -q:v 24 -pix_fmt yuvj420p $native mjpeg.mov
    film -f lavfi -i "$(pattern 128x96 25 2)" -c:v mpeg4 -bf 2 -q:v 16 $native mpeg4.mp4
    film -f lavfi -i "$(pattern 128x96 25 2)" -c:v h263 -q:v 16 $native h263.3gp
    film -f lavfi -i "$(pattern 128x96 25 2)" -c:v mpeg2video -bf 2 -q:v 16 $native mpeg2.mkv
    film -f lavfi -i "$(pattern 128x96 25 2.2)" -c:v libxvid -bf 2 -q:v 16 $repeatable mpeg4-packed.avi
    film -f lavfi -i "$(pattern 720x576 50 0.04),interlace=scan=bff" -frames:v 1 -c:v dvvideo -pix_fmt yuv420p $native dv-pal.mov
    film -f lavfi -i "$(pattern 720x480 60000/1001 0.034),interlace=scan=bff" -frames:v 1 -c:v dvvideo -pix_fmt yuv411p $native dv-ntsc.mov
}

make_films() {
    film -f lavfi -i "$(pattern 160x90 25 60)" $h264 -qp 0 -pix_fmt yuv420p long.mp4
    film -f lavfi -i "$(pattern 1920x1080 5 2)" $h264 -qp 0 -pix_fmt yuv420p large.mp4
    film -display_rotation 90 -i large.mp4 $copy large-turned.mp4
    rm large.mp4
    film -f lavfi -i "$(pattern 3840x2160 5 2)" $hevc:lossless=1 -pix_fmt yuv420p10le largest-10bit.mp4
    film -f lavfi -i "$(pattern 176x144 25 2)" $h264 -qp 0 -bf 0 -pix_fmt yuv420p -muxdelay 0 -muxpreload 0 -f mpegts no-b-frames.mts

    film -i "$recorded/h264.mp4" $copy -movflags +faststart h264-index-first.mp4
    film -i "$recorded/hevc.mp4" $copy -movflags +faststart hevc-index-first.mp4
    film -display_rotation 90 -i "$recorded/h264.mp4" $copy turned-90.mp4
    film -display_rotation 180 -i "$recorded/h264.mp4" $copy turned-180.mp4
    film -display_rotation 270 -i "$recorded/h264.mp4" $copy turned-270.mp4
    film -itsoffset 1.25 -i "$recorded/h264.mp4" $copy starts-late.mp4
    film -i "$recorded/h264.mp4" $copy -movflags +frag_keyframe+empty_moov fragments.mp4
    film -i "$recorded/h264.mp4" $copy plain.mov
    film -i "$recorded/h264.mp4" $copy -timecode 00:00:00:00 timecode.mov
    film -i turned-90.mp4 $copy turned.mov
    film -i "$recorded/h264-60-sound.mp4" -c:v copy -c:a pcm_s16le $repeatable pcm.mov
    film -i "$recorded/hevc-10bit.mp4" $copy -tag:v hvc1 hevc.mov
    film -i "$recorded/h264.mp4" $copy h264.mkv
    film -i "$recorded/mpeg4.mp4" $copy mpeg4.mov
    film -i "$recorded/mpeg4.mp4" $copy mpeg4.3gp
    film -i "$recorded/mpeg4.mp4" $copy -r 25 mpeg4.avi
    film -i "$recorded/h263.3gp" $copy h263.mov
    film -i "$recorded/h263.3gp" $copy -f 3gp -brand isom h263.mp4
    film -i "$recorded/mpeg2.mkv" $copy -f vob mpeg2.vob
    head -c $(($(wc -c < "$recorded/mjpeg-pcm.avi") / 2)) "$recorded/mjpeg-pcm.avi" > mjpeg-cut.avi
    head -c $(($(wc -c < "$recorded/avchd-ac3.mts") / 2)) "$recorded/avchd-ac3.mts" > avchd-cut.mts
}

make_sounds() {
    tone='sine=frequency=440:sample_rate=48000:duration=3'
    film -f lavfi -i "$tone" -c:a libmp3lame $repeatable mp3.mp3
    film -f lavfi -i "$tone" -c:a aac $repeatable m4a.m4a
    film -f lavfi -i "$tone" -c:a aac $repeatable mp4.mp4
    film -f lavfi -i "$tone" -c:a libopus $repeatable opus.ogg
    film -f lavfi -i "$tone" -c:a libvorbis $repeatable vorbis.ogg
    film -f lavfi -i "$tone" -c:a libopus $repeatable opus.webm
    film -f lavfi -i "$tone" -c:a libvorbis $repeatable vorbis.webm
}

print_sums() {
    film_file=$1
    shift
    for number; do
        ffmpeg -nostdin -v error -i "$film_file" -map 0:V:0 -vf "select=eq(n\,$number)" -frames:v 1 -fps_mode passthrough -pix_fmt rgb24 -f rawvideo - | sha256sum | cut -d ' ' -f 1
    done
}

command -v ffmpeg > /dev/null || { echo "films.sh: ffmpeg is missing; the test films are made with it, with libx264, libx265, libmp3lame, libopus and libvorbis" >&2; exit 1; }
[ $# -ge 2 ] || { sed -n '2,4s/^# //p' "$0" >&2; exit 2; }
task=$1
shift
case $task in
    sums) print_sums "$@" ;;
    make | record)
        mkdir -p "$1"
        cd "$1"
        if [ "$task" = record ]; then record; else make_films; make_sounds; fi ;;
    *) sed -n '2,4s/^# //p' "$0" >&2; exit 2 ;;
esac
