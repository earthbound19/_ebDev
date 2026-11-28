#!/usr/bin/env bash
# DESCRIPTION
# Produces list of images in the current directory arranged by next most similar. Compares all images in a directory. For the first image, it lists which image is most similar to it, then does the same for the second, then third image, and so on until the end of the image list. The result is a list of images where every image is followed by an image most similar to it. See NOTES for potential uses. It may end up that sort order is not strict; there may be some randomization in sorting, so that most nearly-identical images are not always clumped together, with least similar images toward the head or tail of the list. I have not re-examined this since coding it, and did not document that other than leaving that note.

# DEPENDENCIES
# `printAllIMGfileNames.sh`, GraphicsMagick, image files in a directory to work on, and bash / GNU utilities (including GNU xargs with -0/-r, GNU sort with --parallel/-S, awk, cut, and getopt)

# USAGE
# Run with these parameters:
# - -f, --format FORMAT   OPTIONAL. File format (e.g. 'png') to run comparisons for. To compare ALL files in current directory, omit this switch. It will throw errors for any files which are not valid images.
# - -m, --multiprocess-percent-cores FLOAT
#                         OPTIONAL. Fraction of available CPU cores to use for parallel work.
#                         Default: 0.6. Job count is floor(nproc × fraction), min 1.
#                         Pass -m0 for sequential.
# - -h, --help            Show this help.
# Environment overrides:
# - SCALED_SUBDIR   Directory for downscaled comparison proxies (default:
#                   _imgsGetSimilarDownscales). Point at tmpfs (e.g.
#                   SCALED_SUBDIR=/dev/shm/imgsGetSimilarDownscales) to speed up
#                   re-runs, since each downscale is read N-1 times during
#                   comparison. The streaming results file ($COLS_FILE, the resume
#                   state) is NOT redirected by this variable; it stays in the
#                   current directory so an interrupted run can resume after reboot.
# For example, to compare all png format images in the current directory, run:
#    imgsGetSimilar.sh -f png
# To compare all (supported) image formats in the current directory, run:
#    imgsGetSimilar.sh
# NOTES
# - This never compares the same image pair more than once.
# - See re_sort_imgsMostSimilar.sh to sort the result other ways.
# - See the echo statement at the end of the script for notes on scripts that can do things with the result lists.
# - In the result list, similarity, or rather difference comparison, is a decimal between 0 and 1. Difference is defined as nearer to 1; a difference threshold of 1 means the images are completely different (an RGB color space definition of "opposite," I think), and 0 means the images are identical.
# Some potential uses:
# - use file list with ffmpeg to create an animation jumping from one image to the next most similar, through the list.
# - render abstract art collections in animation by sort of most similar groups
# - order randomly color-filled (or palette random filled) renders from e.g. colored svg images by similarity
# - jumble up movie frames from a film scene excerpt in a perhaps wrong but similar frame order
# - downscaled images stored in _imgsGetSimilarDownscales/ subfolder (override via $SCALED_SUBDIR)
# - resume capability derives its state directly from the streaming results file (comparisons__superShrunkRc6d__cols.txt): each completed pair appears there as a "metric|i|j" line, and on resume any pair whose "i|j" tail already appears in that file is filtered out via a single awk pass. No separate state file is written.


# CODE
PROGNAME=$(basename "$0")

print_help() {
	cat <<EOF
$PROGNAME - Produce list of images in current directory arranged by next most similar

Usage: $PROGNAME [-f FORMAT] [-m FLOAT]

Optional:
  -f, --format FORMAT           File extension to compare (e.g. 'png', no dot).
                                Omit to compare ALL supported image formats in
                                the current directory (uses printAllIMGfileNames.sh).
  -m, --multiprocess-percent-cores FLOAT
                                Fraction of available CPU cores for parallel work
                                (default: 0.6). Job count is floor(nproc × fraction),
                                min 1. Pass -m0 for sequential.
  -h, --help                    Show this help

Environment:
  SCALED_SUBDIR                 Directory for downscaled comparison proxies
                                (default: _imgsGetSimilarDownscales). Point at
                                tmpfs for faster re-runs. NOTE this is not available
								on MSYS2 (Windows). tmpfs is memory-backed where
								available. For Windows, use a RAMdrive like imdisk.
								If you have an R:\ ramdrive, set, then run:
								    SCALED_SUBDIR=R:/imgsGetSimilarDownscales
									./imgsGetSimilar.sh -f png

Examples:
  $PROGNAME -f png              # all pngs, default 0.6 of cores
  $PROGNAME                     # all supported formats
  $PROGNAME -f jpg -m0.75       # 75% of cores
  $PROGNAME -f jpg -m0          # sequential
EOF
}

# === PARSE ARGUMENTS ===
FORMAT=""
PARALLEL_FRACTION="0.6"

OPTS=$(getopt -o hf:m: --long help,format:,multiprocess-percent-cores: -n "$PROGNAME" -- "$@")
if [ $? != 0 ]; then
	echo "Failed parsing options." >&2
	exit 1
fi
eval set -- "$OPTS"

while true; do
	case "$1" in
		-h|--help) print_help; exit 0 ;;
		-f|--format) FORMAT="$2"; shift 2 ;;
		-m|--multiprocess-percent-cores) PARALLEL_FRACTION="$2"; shift 2 ;;
		--) shift; break ;;
		*) echo "Internal error!" >&2; exit 1 ;;
	esac
done

# === PARALLEL JOB COUNT ===
# Job count = floor(nproc × fraction), min 1. Introduce a
# cap here if gm oversubscription proves to be an issue in practice.
total_cores=$(nproc 2>/dev/null || echo 1)
parallel_jobs=$(awk "BEGIN {printf \"%d\", $PARALLEL_FRACTION * $total_cores}")
[ "$parallel_jobs" -lt 1 ] && parallel_jobs=1
echo "Using $parallel_jobs parallel job(s) (${PARALLEL_FRACTION} of ${total_cores} cores; nproc=${total_cores})"

# Downscale folder is overridable via env, e.g. SCALED_SUBDIR=/dev/shm/... to put
# the proxies on tmpfs. Each downscale is read N-1 times during comparison, so
# moving them off real disk removes read amplification.
SCALED_SUBDIR="${SCALED_SUBDIR:-_imgsGetSimilarDownscales}"
# The streaming results file. Each completed comparison appends one "metric|i|j"
# line here; on an interrupted run this file is the resume state.
# It is renamed to imageDifferenceRankings.txt on successful completion.
# Kept in the current directory (NOT under $SCALED_SUBDIR) so it survives a reboot
# when $SCALED_SUBDIR points at tmpfs.
COLS_FILE="comparisons__superShrunkRc6d__cols.txt"

if [ -f IMGlistByMostSimilar.txt ]; then echo "NOTE: information target file IMGlistByMostSimilar.txt already exists. To recreate it, rename or delete it and run this script again. Exit."; exit 1; fi

# Check dependencies before proceeding
command -v gm >/dev/null 2>&1 || { echo "ERROR: GraphicsMagick (gm) not found in PATH. Please install GraphicsMagick and ensure 'gm' command is available. Exit."; exit 1; }

allIMGs=()
if [ ! "$FORMAT" ]
then
	# this calls a script which prints a preset collection of image extensions
	if ! command -v printAllIMGfileNames.sh >/dev/null 2>&1; then
		echo "ERROR: printAllIMGfileNames.sh not found in PATH. Please provide file extension via -f (e.g., '-f png') or install this dependency. Exit."
		exit 1
	fi
	allIMGs=( $(printAllIMGfileNames.sh) )
else
	allIMGs=( $(find . -maxdepth 1 -type f -iname "*.$FORMAT" -printf '%f\n') )
fi

# OPTIONAL wipe of all leftover files from previous run; comment out the next line if you don't want or need that:
# NOTE: With resume capability enabled, wiping these files will prevent resuming. Only uncomment if you want a fresh start.
# rm -rf "$SCALED_SUBDIR"/__superShrunkRc6d__*

# Create subfolder for scaled images
mkdir -p "$SCALED_SUBDIR"

# calculate number of comparisons to be done as reference for feedback print; re https://www.calculator.net/permutation-and-combination-calculator.html?cnv=8&crv=2&x=55&y=16
allIMGsArrLen=${#allIMGs[@]}
numComparisonsToDo=$(( allIMGsArrLen * (allIMGsArrLen - 1) / 2 ))

# Create heavily shrunken image copies to run comparison on.
# This is very parallel (per-file, idempotent), so it runs via xargs -P.
# Element names are passed null-delimited so filenames with spaces/quotes survive;
# the exported do_convert function quotes them at the gm invocation.
# do_convert loops over its arguments so each bash fork handles a chunk of files,
# not one file, amortizing the fork cost across thousands of inputs.
echo Generating severely shrunken image copies to run comparisons against . . .
do_convert() {
	local element scaled_path
	for element in "$@"; do
		scaled_path="$SCALED_SUBDIR/__superShrunkRc6d__$element"
		gm convert "$element" -scale 48 "$scaled_path"
	done
}
export -f do_convert
export SCALED_SUBDIR

elements_to_convert=()
for element in "${allIMGs[@]}"
do
	scaled_path="$SCALED_SUBDIR/__superShrunkRc6d__$element"
	if [ ! -f "$scaled_path" ]; then
		echo converting $element to new shrunken image "$scaled_path" to make image comparison much faster . . .
		elements_to_convert+=("$element")
	fi
done
if [ ${#elements_to_convert[@]} -gt 0 ]; then
	# Chunk the downscale work: a bash fork per chunk rather than per file.
	# Same chunking heuristic as the comparison workers (~2 chunks per worker).
	down_chunk=$(( ${#elements_to_convert[@]} / (parallel_jobs * 2) ))
	[ "$down_chunk" -lt 1 ] && down_chunk=1
	printf '%s\0' "${elements_to_convert[@]}" | \
		xargs -0 -r -P "$parallel_jobs" -n "$down_chunk" bash -c 'do_convert "$@"' _
fi

# Ensure the streaming results file exists (empty on a fresh run, preserved on resume).
# The file itself is the resume state.
if [ ! -f "$COLS_FILE" ]; then
	: > "$COLS_FILE"
fi

# Resume detection: if the results file already has content, extract the completed
# pair set from it (columns 2-3 of each "metric|i|j" line) and filter the pair list.
if [ -s "$COLS_FILE" ]; then
	existing_done=$(awk -F'|' 'NF>=3 && $2 && $3' "$COLS_FILE" | wc -l)
	echo "Found existing partial results in $COLS_FILE ($existing_done completed pair record lines)."
	echo "Resuming: pairs already present in that file will be skipped."
else
	echo "No partial results yet in $COLS_FILE; starting fresh comparison run."
fi

# === PAIR GENERATION & IN-MEMORY RESUME FILTER ===
# Generate the full ordered pair list on the fly via a function (no on-disk file).
# List all possible pairs of the file set, order is not important, repetition is not
# allowed (math algorithm n pick 2). Pair identity is deterministic; the list is
# consumed through process substitution so nothing is written to disk.
generate_pairs() {
	local i_count=0
	local i j
	for i in "${allIMGs[@]}"
	do
		i_count=$(( i_count + 1 ))
		# Remove element i from a copy of the array so that we only iterate through the remaining in the array which have not already been compared; re http://Unix.stackexchange.com/a/68323 :
		local -a allIMGs_innerLoop=("${allIMGs[@]:$i_count}")
		for j in "${allIMGs_innerLoop[@]}"
		do
			printf '%s|%s\n' "$i" "$j"
		done
	done
}

# Build the remaining-pairs array entirely in memory. On resume, a single awk pass
# filters out pairs whose "i|j" tail already appears in the results file. (This
# replaces both the on-disk pair list and the O(pairs × state) repeated-grep cost
# of the earlier state-file implementation.) The awk uses the robust
# FILENAME==ARGV[1] idiom so an empty done-set does not cause the second input to
# be misclassified as the first (the NR==FNR gotcha).
if [ -s "$COLS_FILE" ]; then
	mapfile -t remaining_pairs < <(
		awk 'FILENAME==ARGV[1] { seen[$0]; next } !($0 in seen)' \
			<(awk -F'|' 'NF>=3 && $2 && $3 {print $2"|"$3}' "$COLS_FILE" | sort -u) \
			<(generate_pairs)
	)
else
	mapfile -t remaining_pairs < <(generate_pairs)
fi

num_to_do=${#remaining_pairs[@]}
skipped_count=$(( numComparisonsToDo - num_to_do ))
if [ "$skipped_count" -gt 0 ]; then
	echo "Resumed: skipped $skipped_count already-completed comparisons."
fi
echo "$skipped_count already-completed comparison(s) skipped; $num_to_do new comparison(s) to perform."

# === RUN PAIR COMPARISONS IN PARALLEL ===
# Each worker receives a chunk of "i|j" items, runs gm compare on each, and emits
# one self-contained "metric|i|j" line per pair to stdout. xargs appends all
# workers' stdout to the results file; >> opens with O_APPEND, so small writes from
# concurrent children land atomically at EOF and do not interleave. This replaces
# the previous per-pair shard files (which caused O(N²) file create/write/unlink
# churn and eventually blew past ARG_MAX when globbing shard names) and eliminates
# the per-pair bash fork by batching pairs per chunk.
compare_worker() {
	local pair i j comp1 comp2 raw m
	for pair in "$@"; do
		i="${pair%%|*}"
		j="${pair#*|}"
# Template GraphicsMagick compare command, re: http://www.ImageMagick.org/Usage/compare/
# compare -metric MAE img_11.png img_3.png null: 2>&1
		comp1="$SCALED_SUBDIR/__superShrunkRc6d__$i"
		comp2="$SCALED_SUBDIR/__superShrunkRc6d__$j"
		raw=$(gm compare -metric MAE "$comp1" "$comp2" null: 2>&1)
		# Extract the "Total: <metric>" value via bash string ops (no grep fork).
		# If gm emitted no Total: line, leave the metric empty; the downstream
		# pipeline treats an empty first column as zero, matching the original
		# behavior when grep 'Total' produced no line.
		if [[ "$raw" == *"Total: "* ]]; then
			m="${raw##*Total: }"
			m="${m%%[[:space:]]*}"
			m="${m//$'\r'/}"
		else
			m=""
		fi
		printf '%s|%s|%s\n' "$m" "$i" "$j"
	done
}
export -f compare_worker
export SCALED_SUBDIR

if [ "$num_to_do" -gt 0 ]; then
	# Chunk size: aim for ~2 chunks per worker so work load-balances while
	# amortizing the per-chunk bash fork; floor at 1 for small workloads.
	chunk_size=$(( num_to_do / (parallel_jobs * 2) ))
	[ "$chunk_size" -lt 1 ] && chunk_size=1
	# Measure the results file length before launch so we can (a) compute how many
	# comparisons actually landed (resume-safe: the file already has rows on resume),
	# and (b) drive the periodic progress report.
	lines_before=$(wc -l < "$COLS_FILE")
	printf '%s\0' "${remaining_pairs[@]}" | \
		xargs -0 -r -P "$parallel_jobs" -n "$chunk_size" bash -c 'compare_worker "$@"' _ >> "$COLS_FILE" &
	xargs_pid=$!
	# Periodic progress: poll the results file every 2s and report the completed
	# count. Progress goes to stderr so it doesn't pollute the results file, which
	# the pipeline's stdout is redirected to. (There is no cheap cross-process
	# atomic counter with xargs children, so polling the append target is the
	# simplest robust approach.)
	while kill -0 "$xargs_pid" 2>/dev/null; do
		sleep 2
		done_now=$(( $(wc -l < "$COLS_FILE") - lines_before ))
		echo "progress: $done_now/$num_to_do comparisons done" >&2
	done
	wait "$xargs_pid"
	lines_after=$(wc -l < "$COLS_FILE")
	num_performed=$(( lines_after - lines_before ))
	# num_performed reflects lines actually appended (safer than num_to_do if a
	# worker was killed mid-chunk), so the past-tense message stays accurate even on
	# partial failure.
	echo "Performed $num_performed new comparisons."
fi

# NOTE: A post-hoc dos2unix on $COLS_FILE was removed: workers strip
# CR and emit LF via printf, so lines are already clean. If a platform-specific gm
# ever leaks CR through the in-process parse, re-enable with:  dos2unix "$COLS_FILE"
# (Historical note: an earlier col1/col2 + paste approach required dos2unix because
# gm occasionally emitted windows-style line endings that printf commands did not. in
# a new streaming implementation the worker parses in-process and normalizes.)

# Sort the comparison list. The columns are comparison float (lower is closer / image
# is least different), file name pair A, file name pair B.
# UNCOMMENT ONLY ONE of the SORT_ARGS lines below:
# DEFAULT: sort by first column, lowest value first:
SORT_ARGS=(-n -b -t'|' -k1)
# Sort by third column reversed, then first column:
# SORT_ARGS=(-n -b -t'|' -k3r -k1)
# etc:
# SORT_ARGS=(-n -b -t'|' -k2r -k1r -k3)
# SORT_ARGS=(-n -b -t'|' -k1r -k2)
# SORT_ARGS=(-n -b -t'|' -k3r -k1)

# Combined pipeline: sort > strip numeric column > split the two filenames per line
# > keep only the first appearance of each filename > format each line for ffmpeg's
# concat file syntax. The single-pass form below keeps the first occurrence of each exact
# line. Sort flags --parallel and -S speed the sort on large inputs; -S 25% caps the sort
# buffer at 25% of RAM, and --parallel uses the same worker count as the comparison
# stage.
sort --parallel="$parallel_jobs" -S 25% "${SORT_ARGS[@]}" "$COLS_FILE" \
	| cut -d'|' -f2- \
	| tr '|' '\n' \
	| awk '!seen[$0]++' \
	| sed "s/^/file '/; s/\$/'/" \
	> IMGlistByMostSimilar.txt

# Rename comparison results list that has numeric image similarity rankings, and keep it around (don't delete it), so we can make further use of it via other scripts:
mv "$COLS_FILE" imageDifferenceRankings.txt

# Delete the other temp files
# (No state file, no shard files, no on-disk pair list, and no sort/tr/sed
# intermediates — the streamed results file was renamed above, pair generation and
# resume filtering were done in memory, and the historical tmp_fx49V6cdmuFp.txt /
# comparisons__superShrunkRc6d__cols_sorted.txt / per-filename sed -i intermediates
# were all folded into the single-pass pipeline above.)

echo ~-~-~-~-~-~-~-~-~-~-~-~-~-~-~-~-~-
echo "FINIS! You may discard the downsized image comparison folder ${SCALED_SUBDIR} (default _imgsGetSimilarDownscales; use SCALED_SUBDIR=/dev/shm/... to put proxies on tmpfs). Results are in IMGlistByMostSimilar.txt and imageDifferenceRankings.txt. The former is a list sorted by nearest most similar image. The latter is a list of all image comparison values. NOTE: A value approaching (or actually at!) zero (0) in the list means the compared images are near identical or are identical. A value approaching 1 (or at 1!) means they are nearly totally different (or actually opposite!) Scripts which may process these result lists: mkNumberedCopiesFromFileList.sh, ffmpegCrossfadeIMGsToVideoFromFileList.sh, ffmpegAnimFromFileList.sh, and maybe others."