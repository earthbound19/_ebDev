#!/usr/bin/env bash
# DESCRIPTION
# Takes an input sound file $1 and a numbered still-image sequence
# in format $2 (default png), creates a video matching the audio
# duration, and muxes the original audio stream without re-encoding.
#
# Output: <input_sound_filename>_animation.mp4
#
# USAGE
# From a directory containing the files that will be passed as parameters or used to construct an animation, run with these parameters:
# - $1 input sound file name
# - $2 OPTIONAL. Input image series file type, e.g. tga. Defaults to png if omitted. The file names must be zero-padded numbers, and the files must be images, for example 0.png, 1.png, 2.png .. 9.png, or 01.png, 02.png, 03.png, .. 12.png, etc.
# For example, to only specify the input sound file $1 and use the default png format for $2:
#    stillIMGAndSoundToVid.sh neoplastic_montage_layered_noise_waves.aac
# Or to specify the input sound file $1 and override the default png with tga, run:
#    stillIMGAndSoundToVid.sh neoplastic_montage_layered_noise_waves tga
# The output video file name is based on the input sound file name. The examples given would result in neoplastic_montage_layered_noise_waves.mp4.


# CODE
# ARGUMENT PARSING
if [[ -z "${1:-}" ]]; then
    printf "\nERROR: No parameter \$1 (input sound file name) passed to script.\n"
    exit 1
fi

inputSoundFile=$1

if [[ ! -f "$inputSoundFile" ]]; then
    printf "\nERROR: Input sound file not found: %s\n" "$inputSoundFile"
    exit 1
fi

if [[ -z "${2:-}" ]]; then
    printf "\nNo parameter \$2 (input still image animation series format) passed to script. Using default png.\n"
    inFileType=png
else
    inFileType=${2#.}
fi

if [[ ! "$inFileType" =~ ^[[:alnum:]]+$ ]]; then
    printf "\nERROR: Invalid image extension: %s\n" "$inFileType"
    exit 1
fi


# ---------------------------------------------------------------------
# CHECK DEPENDENCIES
# ---------------------------------------------------------------------

for program in ffmpeg ffprobe awk sort; do
    if ! command -v "$program" >/dev/null 2>&1; then
        printf "\nERROR: Required program not found: %s\n" "$program"
        exit 1
    fi
done


# ---------------------------------------------------------------------
# FIND AND SORT INPUT FRAMES
# ---------------------------------------------------------------------

# Find numbered image files in the current directory.
# Use nullglob to avoid literal wildcard results when no files exist.

shopt -s nullglob

candidates=( *."$inFileType" )
array=()

for file in "${candidates[@]}"; do
    filename=${file%.*}

    if [[ "$filename" =~ ^[0-9]+$ ]]; then
        array+=("$file")
    fi
done

if [[ ${#array[@]} -eq 0 ]]; then
    printf "\nERROR: No numbered *.%s files found in the current directory.\n" "$inFileType"
    exit 1
fi

# Sort naturally, preserving filenames containing spaces.

mapfile -d '' -t array < <(
    printf '%s\0' "${array[@]}" | sort -zV
)

total_frames=${#array[@]}

# Extract the first frame's numeric filename component.

first_frame_from_filename=${array[0]%.*}

# Determine the zero-padding width.

digitsPadCount=${#first_frame_from_filename}

# Validate consistent numbering width and consecutive frame numbers.

previous_frame=-1

for file in "${array[@]}"; do

    frame_number=${file%.*}

    if [[ ! "$frame_number" =~ ^[0-9]+$ ]]; then
        printf "\nERROR: Invalid frame filename: %s\n" "$file"
        exit 1
    fi

    if [[ ${#frame_number} -ne $digitsPadCount ]]; then
        printf "\nERROR: Inconsistent frame-number padding: %s\n" "$file"
        exit 1
    fi

    current_frame=$((10#$frame_number))

    if [[ $previous_frame -ge 0 ]] && (( current_frame != previous_frame + 1 )); then
        printf "\nERROR: Non-consecutive image sequence detected at %s\n" "$file"
        exit 1
    fi

    previous_frame=$current_frame

done

first_frame_number=$((10#$first_frame_from_filename))


# ---------------------------------------------------------------------
# AUDIO DURATION
# ---------------------------------------------------------------------

soundClipDuration=$(
    ffprobe -v error \
        -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 \
        "$inputSoundFile"
)

if [[ -z "$soundClipDuration" ]] || ! awk -v d="$soundClipDuration" 'BEGIN { exit !(d > 0) }'; then
    printf "\nERROR: Could not determine a valid audio duration.\n"
    exit 1
fi


# ---------------------------------------------------------------------
# OUTPUT AND FRAME RATE
# ---------------------------------------------------------------------

targetVideoClipName=${inputSoundFile%.*}_animation.mp4

framerate=$(awk -v frames="$total_frames" -v duration="$soundClipDuration" \
    'BEGIN { printf "%.12f", frames / duration }')

# FFmpeg image-sequence pattern.
# Example: %02d.png or %01d.tga

imageSequencePattern="%0${digitsPadCount}d.${inFileType}"


# ---------------------------------------------------------------------
# CREATE VIDEO AND MUX AUDIO
# ---------------------------------------------------------------------

printf "\nInput audio:       %s\n" "$inputSoundFile"
printf "Image format:     %s\n" "$inFileType"
printf "First frame:      %s\n" "$first_frame_number"
printf "Total frames:     %s\n" "$total_frames"
printf "Audio duration:   %s seconds\n" "$soundClipDuration"
printf "Frame rate:       %s\n" "$framerate"
printf "Image pattern:    %s\n" "$imageSequencePattern"
printf "Output video:     %s\n\n" "$targetVideoClipName"

ffmpeg -y \
    -framerate "$framerate" \
    -start_number "$first_frame_number" \
    -i "$imageSequencePattern" \
    -i "$inputSoundFile" \
    -c:v libx264 \
    -crf 18 \
    -preset veryslow \
    -pix_fmt yuv420p \
    -shortest \
    -c:a copy \
    "$targetVideoClipName"

exit_status=$?

if [[ $exit_status -ne 0 ]]; then
    printf "\nERROR: FFmpeg conversion failed (exit status %s).\n" "$exit_status"
    exit "$exit_status"
fi

printf "\nSuccessfully created: %s\n" "$targetVideoClipName"
