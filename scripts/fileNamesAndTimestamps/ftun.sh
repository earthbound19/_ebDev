#!/usr/bin/env bash
# DESCRIPTION
# Replaces terminal-unfriendly characters in all files of a given type (via -e / --extension) in the current directory, via rename.pl. If no extension is provided (or ALL is passed), does this to ALL files in the current directory, and optionally in all sub-directories (-r / --recursive). In the case of subdirectories, first renames subdirectories themselves, lowest depth first, to not have terminal-unfriendly folder names. So as a warning, it can change paths too.
# Why ftun.sh? FTUN stands for "Fix Terminal Unfriendly [folder and file] Names." Terminal-unfriendly characters in file names are any character that may make a script choke if you attempt to pass a file name (or folder name) containing them to a script. See NOTES under USAGE.

# DEPENDENCIES
# Perl and `rename.pl` (from http://plasmasturm.org/code/rename/rename) in your PATH, and a Unix or emulated Unix environment (such as MSYS2 with GNU getopt).

# USAGE
# From a terminal, in a folder with terminal-unfriendly file or folder names, execute with these options:
# - -h, --help             OPTIONAL. Print usage/help message and exit.
# - -e, --extension        OPTIONAL. File extension without . in it, for example png (e.g. -epng or --extension=png). Causes script to rename all file names with that extension. To rename all files of every type (`.txt`, `.png`, `.hexplt`, `.ttf`, or whatever -- everything found), omit -e / --extension or pass 'ALL'. NOTE that targeting all files will cause renaming of directories also.
# - -a, --ascii            OPTIONAL. Restrict allowed characters strictly to ASCII [A-Za-z0-9_.-] (plus space if -s/--spaces-allowed is passed). Default mode preserves Unicode letters and numbers (\p{L}, \p{N}) plus _.- and replaces true troublemaker characters with '_'.
# - -s, --spaces-allowed   OPTIONAL. Preserve literal spaces (' ') instead of replacing them with '_', in both default mode and -a/--ascii mode.
# - -r, --recursive        OPTIONAL. Recurse into all subdirectories. Default is non-recursive (current directory only).
# - -y, --yes              OPTIONAL. Bypass a YARSH passphrase / security confirmation, and rename files without warning or prompt.
# - -n, --dry-run          OPTIONAL. Show what renames would happen without actually renaming files or folders.
# EXAMPLES
# To rename all files with the .png extension to terminal-friendly names:
#    ftun.sh -epng
# To rename all files (regardless of extension):
#    ftun.sh
#    ftun.sh -eALL
# To operate on all png files in the current directory and all subdirectories:
#    ftun.sh -epng -r
# To operate on all files of every type found in the current directory and all subdirectories:
#    ftun.sh -r
# OR:
#    ftun-sh -extension=ALL -r
# To operate on all files of every type found in the current directory and all subdirectories, and bypass prompt to be sure you want to do this:
#    ftun.sh -r -y
# To preview renaming all files in all subdirectories without making changes (sorry, yes the -y is still needed) :
#    ftun.sh -r -n -y
# To keep Unicode letters / numbers and spaces while replacing troublemaker characters with '_':
#    ftun.sh -r --spaces-allowed -y
#
# NOTES
# - Characters I consider unfriendly (but which may not all actually cause problems) are:
#   $ backtick \ ! * ? [ ] { } | & ; < > ( ) : ' " and control / format / non-ASCII-space characters. (Note that I have written a character name instead of a literal here, because -- total meta irony! -- having it in the comment screwed up script execution apparently.
#   (with maybe more problematic ones first) 
# - Also, in my opinion it is undesirable to have a . character in the basename of a file (before the extension), but this script allows such an intra-basename . as a "friendly" character.
# - Without -a / --ascii (default Unicode-friendly mode), this preserves Unicode letters (\p{L}) and numbers (\p{N}) plus _.- (and space if -s/--spaces-allowed is set), while replacing runs of true troublemakers (shell syntax / expansion characters, quotes / control / whitespace quirks, and Windows-hostile filename characters) with '_'.
# - With -a / --ascii (strict ASCII mode): restricts names to explicit ASCII [A-Za-z0-9_.-] (plus space if -s / --spaces-allowed is set), replacing runs of any other characters with '_' and avoiding locale-dependent \w surprises.
# - Single-pass sanitization & post-rules:
#   Replaces runs of disallowed / troublemaker characters with '_' on the target name only, leaving file extensions protected.
#   Repeated underscores / spaces are NOT collapsed, and leading / trailing underscores or dashes are NOT trimmed. (A filename with __-__ etc. will retain that.)
#   If the stem becomes empty, the script names it with a fallback in the format: overcollapsed_filename_<8 random ascii alphabet characters>.
#   Case-insensitive collisions are resolved with a file name format of <basename>_1.<ext>, <basename>_2.<ext>, etc.


# CODE
function print_halp {
	cat <<'EOF'
Usage: ftun.sh [-h] [-eEXT | --extension=EXT] [-r] [-y] [-n] [-a] [-s]

Options:
  -h, --help             Show this help message and exit.
  -e, --extension=EXT    Target files with extension EXT (without leading dot),
                         or 'ALL' / omitted for all files (and directories).
                         Note: for optional short -e, pass without space (e.g. -epng)
                         or use --extension=png / --extension png.
  -r, --recursive        Operate on subdirectories recursively.
  -y, --yes              Bypass the YARSH confirmation prompt.
  -n, --dry-run          Print planned renames without changing anything.
  -a, --ascii            Strict ASCII mode ([A-Za-z0-9_.-]) instead of default
                         Unicode-friendly mode (\p{L}\p{N}_.- minus troublemakers).
  -s, --spaces-allowed   Preserve spaces (' ') instead of replacing them with '_'
                         (applies in both default mode and -a/--ascii mode).
EOF
}

function check_space_in_opt_arg {
	if [ "$2" == "" ]; then
		echo "ERROR: No value or a space (resulting in empty value) passed after optional switch $1. Pass a value without any space after $1 (for example: $1""png""), or if a default is available, don't pass $1, and the default will be used. Exit." >&2
		exit 4
	fi
}

# Notify of use of defaults if no parameters passed:
if [ ${#@} == 0 ]; then
	echo "No options provided. Continuing with default settings."
fi

PROGNAME=$(basename "$0")
OPTS=$(getopt -o he::rynas --long help,extension::,recursive,yes,dry-run,ascii,spaces-allowed -n "$PROGNAME" -- "$@")

if [ $? != 0 ]; then
	echo "Failed parsing options." >&2
	exit 1
fi

eval set -- "$OPTS"

# Defaults:
EXT_ARG=""
RECURSIVE=0
SKIP_CONFIRM=0
DRY_RUN=0
ASCII_ONLY=0
SPACES_ALLOWED=0

while true; do
	case "$1" in
		-h | --help )
			print_halp
			exit 0
			;;
		-e | --extension )
			check_space_in_opt_arg "$1" "$2"
			EXT_ARG="$2"
			shift; shift
			;;
		-r | --recursive )
			RECURSIVE=1
			shift
			;;
		-y | --yes )
			SKIP_CONFIRM=1
			shift
			;;
		-n | --dry-run )
			DRY_RUN=1
			shift
			;;
		-a | --ascii )
			ASCII_ONLY=1
			shift
			;;
		-s | --spaces-allowed )
			SPACES_ALLOWED=1
			shift
			;;
		-- )
			shift
			break
			;;
		* )
			break
			;;
	esac
done

if [ -n "$EXT_ARG" ] && [ "$EXT_ARG" != "ALL" ]; then
	extension="*.$EXT_ARG"
	RENAME_FOLDERS=0
else
	extension="*"
	RENAME_FOLDERS=1
fi

pathToRenamePerl=$(command -v rename.pl)
if [ -z "$pathToRenamePerl" ]; then
	echo "ERROR: rename.pl not found in PATH." >&2
	exit 1
fi

if ! command -v perl >/dev/null 2>&1; then
	echo "ERROR: perl not found in PATH." >&2
	exit 1
fi

# if -y / --yes passed, bypass check. Otherwise do check.
if [ "$SKIP_CONFIRM" -ne 1 ]; then
	PASS_STRING="YARSH"

	echo ""
	echo "WARNING: this script will rename every file in the current"
	echo " directory, and which has the extension:"
	echo ""
	echo "$extension"
	echo ""
	if [ "$ASCII_ONLY" -eq 1 ]; then
		echo " --so that the file name only contains ASCII characters in"
		echo " [A-Za-z0-9_.-]$( [ "$SPACES_ALLOWED" -eq 1 ] && echo " (plus spaces)" ) (with empty stems replaced by"
	else
		echo " --so that the file name preserves Unicode letters/numbers"
		echo " (\\p{L}\\p{N}_.-$( [ "$SPACES_ALLOWED" -eq 1 ] && echo " + space" )) and replaces runs of troublemaker"
		echo " characters with '_' (with empty stems replaced by"
	fi
	echo " overcollapsed_filename_<8 random alpha> and case-insensitive"
	echo " collisions suffixed with _1, _2, ...). If the extension"
	echo " this printout reported is an asterisk * it will ALSO do"
	echo " this to folder names in this directory. If this is what"
	echo " you want, type:"
	echo ""
	echo "$PASS_STRING"
	echo ""
	echo "--and then press ENTER (or return, as the case may be)."
	echo "If that is NOT what you want to do, press CTRL+z or CTRL+c,"
	echo " or type something else and press ENTER, to terminate this"
	echo "script."

	read -p "TYPE HERE: " USERINPUT

	if [ "$USERINPUT" != "$PASS_STRING" ]; then
		echo "User input does not equal $PASS_STRING. Script will exit without doing anything."
		exit 1
	else
		echo "User input equals pass string. Will proceed."
	fi
fi

# Helper: transform a single entry name ($1 = old_name, $2 = is_dir [0|1], $3 = dir_path)
# Outputs the final collision-free target name to stdout.
compute_target_name() {
	local old_name="$1"
	local is_dir="$2"
	local dir_path="$3"

	perl - "$old_name" "$is_dir" "$dir_path" "$ASCII_ONLY" "$SPACES_ALLOWED" <<'PERL'
		use strict;
		use warnings;
		use Encode qw(decode encode);

		my ($raw_name, $is_dir, $raw_dir, $ascii_only, $spaces_allowed) = @ARGV;

		my $name = decode("UTF-8", $raw_name, Encode::FB_DEFAULT);
		my $dir  = decode("UTF-8", $raw_dir,  Encode::FB_DEFAULT);
		my $orig = $name;

		my ($stem, $ext) = ("", "");
		if (!$is_dir && $name =~ /\A(.+)(\.[^.]+)\z/s) {
			$stem = $1;
			$ext  = $2;
		} else {
			$stem = $name;
			$ext  = "";
		}

		if ($ascii_only) {
			my $disallowed = $spaces_allowed ? qr/[^A-Za-z0-9_.\- ]/ : qr/[^A-Za-z0-9_.\-]/;
			$stem =~ s/$disallowed+/_/g;
		} else {
			my $troublemaker = $spaces_allowed
				? qr/(?:[\$\`\\!\*\?\[\]\{\}\|&;<>():'"\x00-\x1F\x7F\p{Cc}\p{Cf}]|[\p{Zs}&&[^ ]])/
				: qr/(?:[\$\`\\!\*\?\[\]\{\}\|&;<>():'"\x00-\x1F\x7F\s\p{Cc}\p{Cf}])/;

			$stem =~ s/$troublemaker+/_/g;
		}

		if ($stem eq "") {
			my @alpha = ("a".."z", "A".."Z");
			my $rand = "";
			$rand .= $alpha[int(rand(@alpha))] for 1..8;
			$stem = "overcollapsed_filename_" . $rand;
		}

		my $candidate = $stem . $ext;

		my %existing_lc;
		if (opendir(my $dh, encode("UTF-8", $dir))) {
			while (my $raw_entry = readdir($dh)) {
				my $entry = decode("UTF-8", $raw_entry, Encode::FB_DEFAULT);
				next if $entry eq "." || $entry eq "..";
				$existing_lc{lc($entry)} = $entry;
			}
			closedir($dh);
		}

		if (lc($candidate) ne lc($orig) && exists $existing_lc{lc($candidate)}) {
			my $idx = 1;
			while (1) {
				my $try = $stem . "_" . $idx . $ext;
				if (lc($try) eq lc($orig) || !exists $existing_lc{lc($try)}) {
					$candidate = $try;
					last;
				}
				$idx++;
			}
		}

		print encode("UTF-8", $candidate);
PERL
}

perform_rename() {
	local dir="$1"
	local old_name="$2"
	local new_name="$3"

	if [ -z "$new_name" ]; then
		echo "ERROR: Empty target name computed for '$dir/$old_name'; skipping." >&2
		return 1
	fi

	if [ "$old_name" = "$new_name" ]; then
		return 0
	fi

	if [ "$DRY_RUN" -eq 1 ]; then
		echo "[DRY-RUN] '$dir/$old_name' -> '$dir/$new_name'"
		return 0
	fi

	(
		cd "$dir" || exit 1
		perl "$pathToRenamePerl" -e '$_ = $ARGV[0];' "$new_name" "$old_name"
	)
}

perform_rename() {
	local dir="$1"
	local old_name="$2"
	local new_name="$3"

	if [ "$old_name" = "$new_name" ]; then
		return 0
	fi

	if [ "$DRY_RUN" -eq 1 ]; then
		echo "[DRY-RUN] '$dir/$old_name' -> '$dir/$new_name'"
		return 0
	fi

	# Use rename.pl for the actual rename operation
	(
		cd "$dir" || exit 1
		perl "$pathToRenamePerl" -e '$_ = $ARGV[0];' "$new_name" "$old_name"
	)
}

# make a paths array which is of all subdirectories if -r was passed, or only the current directory if -r was _not_ passed:
OIFS="$IFS"
IFS=$'\n'
if [ "$RECURSIVE" -eq 1 ]; then
	# reverse the print so that it lists children directories before parents, to avoid the problem that renaming parent paths first would alter the path to children:
	paths=($(find . -type d | tac))
else
	paths=($(pwd))
fi

workingBaseDir=$(pwd)

if [ "$RENAME_FOLDERS" -eq 1 ]; then
	echo "RENAMING FOLDERS first . . ."
	# back up current working dir path:
	pushd . &>/dev/null
	# rename folders first:
	for path in "${paths[@]}"; do
		if [ "$path" = "." ] || [ "$path" = "$workingBaseDir" ]; then
			continue
		fi
		echo ""
		echo "full path is '$path'"
		parentPath="${path%/*}"
		echo "parent path is $parentPath"
		subPath="${path##*/}"
		echo "sub path in that is $subPath"
		cd "$workingBaseDir/$parentPath" || continue
		echo "Working in directory: $path"
		echo "Renaming subfolder $path if necessary . . ."
		targetSubPath=$(compute_target_name "$subPath" 1 ".")
		perform_rename "." "$subPath" "$targetSubPath"
	done
	# change back to saved (then current) working dir path:
	popd . &>/dev/null
fi

# REMAKE a paths array (since we may have renamed folders!) which is of all subdirectories if -r was passed, or only the current directory if -r was _not_ passed:
IFS=$'\n'
if [ "$RECURSIVE" -eq 1 ]; then
	# don't reverse the print (no tac) here:
	paths=($(find . -type d))
else
	paths=($(pwd))
fi

thisRootDir=$(pwd)
for path in "${paths[@]}"; do
	cd "$path" || continue
	echo "Working in directory: $path"

	for match in $extension; do
		[ -e "$match" ] || continue
		baseName="${match##*/}"
		if [ -d "$baseName" ]; then
			if [ "$RENAME_FOLDERS" -eq 1 ]; then
				targetName=$(compute_target_name "$baseName" 1 ".")
				perform_rename "." "$baseName" "$targetName"
			fi
		else
			targetName=$(compute_target_name "$baseName" 0 ".")
			perform_rename "." "$baseName" "$targetName"
		fi
	done

	cd "$thisRootDir" || exit 1
done
IFS="$OIFS"