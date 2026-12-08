#!/bin/sh

VIDEO_CODEC="$1"
VIDEO_PATH="$2"

# h264_metadata rejects VP9, AV1, and every other non-H.264 codec. yt-dlp
# normally identifies H.264 as avc1/avc3, while other extractors may use h264.
case "$VIDEO_CODEC" in
	avc1*|avc3*|h264*)
		;;
	*)
		exit 0
		;;
esac

if [ ! -f "$VIDEO_PATH" ]; then
	echo "Cannot fix H.264 metadata; file does not exist: $VIDEO_PATH" >&2
	exit 1
fi

case "$VIDEO_PATH" in
	*.*)
		VIDEO_EXTENSION="${VIDEO_PATH##*.}"
		;;
	*)
		echo "Cannot fix H.264 metadata; file has no extension: $VIDEO_PATH" >&2
		exit 1
		;;
esac

RESOURCES_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
FFMPEG="$RESOURCES_DIR/ffmpeg"
TEMP_PATH="${VIDEO_PATH%.*}.temp.h264-metadata-$$.$VIDEO_EXTENSION"

trap 'rm -f "$TEMP_PATH"' 0 1 2 15

# Target only the primary video stream. Embedded cover art is also represented
# as a video stream, but is usually JPEG or PNG and cannot use this filter.
# -nostdin stops ffmpeg from reading stdin as keyboard commands.
if ! "$FFMPEG" -nostdin -v warning -y \
	-i "$VIDEO_PATH" \
	-map 0 \
	-map_metadata 0 \
	-map_chapters 0 \
	-c copy \
	-bsf:v:0 h264_metadata=level=auto \
	"$TEMP_PATH"; then
	echo "Failed to fix H.264 metadata: $VIDEO_PATH" >&2
	exit 1
fi

# yt-dlp writes source metadata to extended attributes. Preserve those and the
# original modification time when replacing the remuxed file.
if command -v xattr >/dev/null 2>&1; then
	xattr "$VIDEO_PATH" 2>/dev/null | while IFS= read -r attribute; do
		attribute_value=$(xattr -px "$attribute" "$VIDEO_PATH") || continue
		xattr -wx "$attribute" "$attribute_value" "$TEMP_PATH" || \
			echo "Could not preserve extended attribute: $attribute" >&2
	done
fi

touch -r "$VIDEO_PATH" "$TEMP_PATH"
mv -f "$TEMP_PATH" "$VIDEO_PATH"
TEMP_PATH=

exit 0
