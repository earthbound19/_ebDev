#!/bin/bash
# DESCRIPTION
# makeRNDtestFilesTree.sh - Makes random test file tree with exclude files for testing cascade behavior
#
# Makes a directory tree of randomly named folders and subfolders, and random files of certain types.
# Optionally adds rename_excludes.txt files at random depths to test both upward and downward cascade
# of exclude patterns. The result random directory tree is in a subfolder named testFiles.
# The script deletes that directory tree and re-creates it on each run.
#
# DEPENDENCIES
# find, shuf, tr, fold, bc, seq
#
# USAGE
# Run with an optional parameter:
# - $1 OPTIONAL. Any string (such as 'POLSDERF'), which will cause the script to allow terminal-unfriendly 
#   characters in file names. If omitted, the character set used to generate file names is a-km-z2-9 
#   (which excludes characters that can be confused for each other such as lowercase L and 1).
#
# EXAMPLES:
#    makeRNDtestFilesTree.sh                    # Without terminal-unfriendly characters
#    makeRNDtestFilesTree.sh POLSDERF           # With terminal-unfriendly characters
#    makeRNDtestFilesTree.sh --no-exclude-files # Skip adding renameByMetadata.sh exclude files
#
# NOTES
# - To alter the characteristics of the randomly generated directory tree, see the global variables 
#   immediately under the "CODE" comment.
# - This script makes multiple randomly named files of given types with the same base file name.
# - Exclude files test both upward and downward cascade behavior for renameByMetadata.sh
#
# SCRIPTS THIS IS DESIGNED TO CREATE TEST DATA FOR:
#    renameByMetadata.sh
#    renameAllTypeByMetadata.sh

# CODE
PROGNAME=$(basename "$0")

# Parse arguments
NO_EXCLUDE_FILES=false
if [ "$1" == "--no-exclude-files" ]; then
    NO_EXCLUDE_FILES=true
    shift
fi

if [ "$1" ]; then includeTerminalUnfriendlyCharacters="True"; fi

howManyBaseDirectories=$(shuf -i 2-5 -n 1)
subfolderDepth=3
rangeOfRNDfilesPerFolder='1-4'
fileTypesToMake='png tif cgp hexplt mp4 avi JPG MP4 MOV CR2'
rndSTR=''

# Relative character weights (any non-negative numbers; normalized automatically)
WEIGHT_SPACE=50          # literal ' '
WEIGHT_ASCII_ROMAN=135    # plain A-Z and a-z
WEIGHT_EXT_ROMAN=12      # extended Roman / diacritic letters
WEIGHT_ASCII_DRAW=20     # custom ASCII draw pool (digits, punctuation, etc.)
WEIGHT_TROUBLE=35        # troublemakers (when includeTerminalUnfriendlyCharacters == "True")

# ALTERS the global variable rndSTR; requires a positional switch $1 which is a length range of characters to make e.g. '6-18' or 14-23:
set_rndSTR () {
	local len="${rndLen:-}"
	if [ -z "$len" ] || [ "$len" -le 0 ] 2>/dev/null; then
		len=$(shuf -i $1 -n 1)
	fi

	local tmp_out
	tmp_out=$(mktemp) || return 1

	perl - "$len" "${includeTerminalUnfriendlyCharacters:-False}" "$tmp_out" \
		"${WEIGHT_SPACE:-20}" "${WEIGHT_ASCII_ROMAN:-25}" "${WEIGHT_EXT_ROMAN:-25}" \
		"${WEIGHT_ASCII_DRAW:-15}" "${WEIGHT_TROUBLE:-40}" <<'PERL'
use strict;
use warnings;
use Encode qw(decode encode);

my ($len, $include_trouble, $out_path, $w_space, $w_ascii_roman, $w_ext_roman, $w_ascii_draw, $w_trouble) = @ARGV;
$len = 1 if !defined($len) || $len !~ /\A\d+\z/ || $len < 1;

open my $fh, "<:raw", "/dev/urandom" or die "Cannot open /dev/urandom: $!";
my $buf;
read($fh, $buf, 4) == 4 or die "Short read from /dev/urandom";
close $fh;
srand(unpack("L", $buf));

# 1) Plain ASCII Roman letters
my @ascii_roman = split //, q{abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ};

# 2) Extended Roman / diacritic letters
my $ext_roman_raw = encode("UTF-8",
	"\x{00E0}\x{00E1}\x{00E2}\x{00E3}\x{00E4}\x{00E5}\x{00E6}\x{00E7}\x{00E8}\x{00E9}\x{00EA}\x{00EB}\x{00EC}\x{00ED}\x{00EE}\x{00EF}\x{00F0}\x{00F1}\x{00F2}\x{00F3}\x{00F4}\x{00F5}\x{00F6}\x{00F8}\x{00F9}\x{00FA}\x{00FB}\x{00FC}\x{00FD}\x{00FE}\x{00FF}"
	. "\x{00C0}\x{00C1}\x{00C2}\x{00C3}\x{00C4}\x{00C5}\x{00C6}\x{00C7}\x{00C8}\x{00C9}\x{00CA}\x{00CB}\x{00CC}\x{00CD}\x{00CE}\x{00CF}\x{00D0}\x{00D1}\x{00D2}\x{00D3}\x{00D4}\x{00D5}\x{00D6}\x{00D8}\x{00D9}\x{00DA}\x{00DB}\x{00DC}\x{00DD}\x{00DE}"
);
my @ext_roman = split //, decode("UTF-8", $ext_roman_raw);

# 3) Custom ASCII draw pool
my @ascii_draw = split //, q{0123456789_-+=.,@#%^&*~};

# 4) Troublemaker pool (no '/' so single-segment names don't split into missing subdirs)
my $trouble_raw = q{$`\!*?[]{}|&;<>():"} . "\x27" . q{\\}
	. "\x01\x07\x09\x0B\x1B\x7F"
	. encode("UTF-8", "\x{00A0}\x{2003}\x{200B}\x{FEFF}");
my @trouble = split //, decode("UTF-8", $trouble_raw);

my @buckets;
push @buckets, [0 + $w_space,       sub { " " }]                               if defined $w_space       && $w_space > 0;
push @buckets, [0 + $w_ascii_roman, sub { $ascii_roman[int(rand(@ascii_roman))] }] if defined $w_ascii_roman && $w_ascii_roman > 0;
push @buckets, [0 + $w_ext_roman,   sub { $ext_roman[int(rand(@ext_roman))] }]     if defined $w_ext_roman   && $w_ext_roman > 0;
push @buckets, [0 + $w_ascii_draw,  sub { $ascii_draw[int(rand(@ascii_draw))] }]   if defined $w_ascii_draw  && $w_ascii_draw > 0;
if ($include_trouble eq "True" && defined $w_trouble && $w_trouble > 0) {
	push @buckets, [0 + $w_trouble,   sub { $trouble[int(rand(@trouble))] }];
}

if (!@buckets) {
	@buckets = ([1, sub { $ascii_roman[int(rand(@ascii_roman))] }]);
}

my $total_weight = 0;
$total_weight += $_->[0] for @buckets;

my $out = "";
for (1 .. $len) {
	my $pick = rand($total_weight);
	my $acc = 0;
	for my $b (@buckets) {
		$acc += $b->[0];
		if ($pick < $acc) {
			$out .= $b->[1]->();
			last;
		}
	}
}

open my $ofh, ">:raw", $out_path or die "Cannot write $out_path: $!";
print $ofh encode("UTF-8", $out);
close $ofh;
PERL

	rndSTR=$(<"$tmp_out")
	rm -f "$tmp_out"
}


# Create file with random timestamp between 1 hour and 1 week ago
create_file_with_random_date() {
    local file="$1"
    
    # Generate random seconds between 3600 (1 hour) and 604800 (1 week)
    local random_seconds=$(( RANDOM % 604800 + 3600 ))
    
    # Calculate target date
    local target_date=$(date -d "-$random_seconds seconds" "+%Y%m%d%H%M.%S" 2>/dev/null)
    
    # Fallback for systems where date -d doesn't work (like MSYS2/Windows)
    if [ $? -ne 0 ]; then
        target_date=$(date --date="-${random_seconds} seconds" "+%Y%m%d%H%M.%S" 2>/dev/null)
    fi
    
    # Create file with that timestamp
	# TO DO: fix that this fails many times:
	# On Windows/MSYS2, date -d or date --date can fail or return an empty string (or target_date can end up empty), and passing an empty "" or bad string to touch -t causes touch to fail with No such file or directory (especially when combined with tricky filenames on MSYS2). Also note that on MSYS2/Windows, touch -t doesn't always set timestamps the way GNU touch does on Linux, and touch "$file" alone is much safer when you just need the test file to exist.1.Check What $target_date Actually Contains:1 min.Temporarily remove 2>/dev/null or print "$target_date" right before touch -t to see if $target_date is empty or invalid.Verification: You see a non-empty timestamp like 202612030115.42 (or you catch that $target_date is empty when date fails).2.Guard Against an Empty $target_date:1 min.Only pass -t "$target_date" when [ -n "$target_date" ]; otherwise fall back directly to touch "$file".Verification: touch no longer receives an empty -t "" argument when date returns nothing.3.Simplify to touch "$file" If Timestamps Aren't Needed:1 min.If your ftun.sh and renameByMetadata.sh tests only care that the files exist (and not their mtime), replace the touch -t block in create_file_with_random_date with touch "$file".Verification: Re-running makeRNDtestFilesTree.sh creates the files without touch: cannot touch ...: No such file or directory errors.
    touch -t "$target_date" "$file" 2>/dev/null
    
    # Fallback: just create with current time if touch -t fails
    if [ $? -ne 0 ]; then
        touch "$file"
    fi
}

printf "\n~\nTest random folder tree generation in progress . . .\n~\n"
# wipe test files subdir tree:
if [ -a testFiles ]; then
    rm -rf testFiles
fi
mkdir testFiles

cd testFiles

# Array to track all directories created
declare -a all_directories=()

# make new test files subdir tree:
for i in $(seq 1 $howManyBaseDirectories)
do
    set_rndSTR 7-19
    subDirName="$rndSTR"
    mkdir -p "$subDirName"
    all_directories+=("$subDirName")
done

nSubDirs=$(echo "scale=0; $howManyBaseDirectories / 2" | bc)
# get random selection of directories and make random subdirectories in them, $subfolderDepth times:
for i in $(seq 1 $subfolderDepth)
do
    subsetOfDirectories=$(find . -type d -printf '%P\n' 2>/dev/null | shuf | head -n $nSubDirs)
    # Make randomly named subdirectories in those:
    for directoryName in ${subsetOfDirectories[@]}
    do
        set_rndSTR 7-12
        subDirName="$rndSTR"
        mkdir -p "$directoryName/$subDirName"
        all_directories+=("$directoryName/$subDirName")
    done
done

printf "\n~\nTest random files generation in progress . . .\n~\n"
# populate the new random test files tree with random files:
for directory in "${all_directories[@]}"
do
    howManyFilesToCreate=$(shuf -i $rangeOfRNDfilesPerFolder -n 1)
    for i in $(seq 0 $howManyFilesToCreate)
    do
        set_rndSTR 7-19
        constructedFileName="$rndSTR"
        # make files of multiple types with that same base name
        for fileType in ${fileTypesToMake[@]}
        do
		case "$constructedFileName" in
			*/*) printf 'DEBUG SLASH IN constructedFileName: [%s]\n' "$constructedFileName" >&2 ;;
		esac
            create_file_with_random_date "$directory/$constructedFileName.$fileType"
        done
    done
done

# Add random exclude files to test cascade behavior
if [ "$NO_EXCLUDE_FILES" = false ]; then
    printf "\n~\nAdding random exclude files to test cascade behavior . . .\n~\n"
    
    # Collect all directories for random selection
    dir_list=()
    while IFS= read -r dir; do
        dir_list+=("$dir")
    done < <(find . -type d 2>/dev/null | sed 's|^\./||' | grep -v '^\.$')
    
    # Randomly select 20-40% of directories to receive exclude files
    num_exclude_dirs=$(echo "scale=0; ${#dir_list[@]} * (20 + RANDOM % 21) / 100" | bc)
    [ "$num_exclude_dirs" -lt 1 ] && num_exclude_dirs=1
    
    printf "Adding exclude files to %d of %d directories\n" "$num_exclude_dirs" "${#dir_list[@]}"
    
    # Shuffle directory list and take first num_exclude_dirs
    shuffled_dirs=($(printf "%s\n" "${dir_list[@]}" | shuf))
    exclude_dirs=("${shuffled_dirs[@]:0:$num_exclude_dirs}")
    
    # For each selected directory, create a rename_excludes.txt with random files from that directory
    for exclude_dir in "${exclude_dirs[@]}"; do
        exclude_file="$exclude_dir/rename_excludes.txt"
        
        # Find all files in this directory (not subdirectories)
        mapfile -t files_in_dir < <(find "$exclude_dir" -maxdepth 1 -type f 2>/dev/null | sed 's|.*/||' | grep -v "rename_excludes.txt" | head -5)
        
        if [ ${#files_in_dir[@]} -gt 0 ]; then
            # Randomly select 1-3 files to exclude
            num_to_exclude=$((RANDOM % 3 + 1))
            [ "$num_to_exclude" -gt ${#files_in_dir[@]} ] && num_to_exclude=${#files_in_dir[@]}
            
            selected_files=($(printf "%s\n" "${files_in_dir[@]}" | shuf | head -$num_to_exclude))
            
            # Write exclude file with header comment
            {
                echo "# Exclude file at depth: $(echo "$exclude_dir" | tr -cd '/' | wc -c) levels deep"
                echo "# This exclude applies to: $exclude_dir and ALL children (downward cascade)"
                echo "# Files listed here should be skipped in this directory and ALL subdirectories"
                echo ""
                for selected_file in "${selected_files[@]}"; do
                    echo "$selected_file"
                done
            } > "$exclude_file"
            
            printf "  Created exclude file: %s (excluding %d file(s))\n" "$exclude_file" "$num_to_exclude"
        fi
    done
    
    # Also add a root-level exclude file that excludes some generated filenames
    root_exclude_file="rename_excludes.txt"
    
    # Pick 3 random files from different depths to exclude globally
    {
        echo "# ROOT-LEVEL EXCLUDE FILE - Affects ENTIRE TREE"
        echo "# Files listed here will be excluded regardless of their location"
        echo "# This tests UPWARD cascade (parent affects children)"
        echo ""
    } > "$root_exclude_file"
    
    find . -type f \( -name "*.jpg" -o -name "*.png" \) 2>/dev/null | shuf | head -5 | while read -r file; do
        basename_file=$(basename "$file")
        echo "$basename_file  # From: $file"
    done >> "$root_exclude_file"
    
    printf "\n  Created root exclude file: %s\n" "$root_exclude_file"
    
    # Create a special downward cascade test: exclude a file in a mid-level directory
    mid_depth_dirs=()
    for dir in "${dir_list[@]}"; do
        depth=$(echo "$dir" | tr -cd '/' | wc -c)
        if [ "$depth" -ge 2 ] && [ "$depth" -le 3 ]; then
            mid_depth_dirs+=("$dir")
        fi
    done
    
    if [ ${#mid_depth_dirs[@]} -gt 0 ]; then
        test_dir="${mid_depth_dirs[0]}"
        test_exclude_file="$test_dir/rename_excludes.txt"
        
        # Create a test file in a child directory to verify downward cascade
        child_dir=$(find "$test_dir" -mindepth 1 -type d 2>/dev/null | head -1)
        if [ -n "$child_dir" ]; then
            # Create a file with a distinctive name that will be excluded
            touch "$child_dir/downward_cascade_test.jpg"
            echo "downward_cascade_test.jpg" >> "$test_exclude_file"
            printf "  Added downward cascade test: %s excludes downward_cascade_test.jpg in %s\n" "$test_exclude_file" "$child_dir"
        else
            echo "downward_cascade_test.jpg" >> "$test_exclude_file"
            printf "  Added downward cascade test: %s excludes downward_cascade_test.jpg\n" "$test_exclude_file"
        fi
    fi
fi

cd ..

printf "\n~\nDONE. Random folder and files tree is in the testFiles directory.\n~\n"

# Print summary
if [ "$NO_EXCLUDE_FILES" = false ]; then
    printf "\nExclude file summary:\n"
    printf "==================\n"
    find testFiles -name "rename_excludes.txt" -type f 2>/dev/null | while read -r f; do
        rel_path="${f#testFiles/}"
        depth=$(echo "$rel_path" | tr -cd '/' | wc -c)
        printf "  %s (depth: %d)\n" "$rel_path" "$depth"
    done
    printf "\n"
    printf "To test cascade behavior:\n"
    printf "  1. cd testFiles\n"
    printf "  2. renameAllTypeByMetadata.sh -t jpg -s -m0.8 --dry-run\n"
    printf "  3. Check which files were skipped\n"
    printf "  4. Verify parent excludes affect children (downward)\n"
    printf "  5. Verify root excludes affect all files (upward from root)\n"
fi

printf "\n~\n"