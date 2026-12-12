# DESCRIPTION
# Takes an .svg file and fills all regions of one or more colors (default ffffff, white) with randomly generated colors (not recommended -- random colors can be garish), OR from colors randomly selected from a .hexplt color list (recommended, optional). SEE ALSO SVGsRandomColorReplace.sh (which calls this repeatedly) AND SVGrandomColorReplaceCopies.sh.

# WARNING
# Changes (overwrites) input svg file without warning. You may wish to only operate on a copy of the svg file, or make many copies and alter them by calling this script from another script, such as `SVGrandomColorReplaceCopies.sh`.

# DEPENDENCIES
# If you use random palette selection, you need a local install of the _ebPalettes repository, and working copy of the the printContentsOfRandomPalette_ls.sh script, with its dependencies.

# USAGE
# Run with these parameters:
# - $1 REQUIRED. The file name of an .svg file in the current directory, which this script will directly modify (overwrite with changes).
# - $2 REQUIRED. A flat text file list of hexadecimal RGB color codes, from which to choose random colors for this fill. NOTE: hex colors can be organized any which way in the source file, but must all be preceded by #.
# - $3 OPTIONAL. One or more RGB hex color codes (quoted if multiple, e.g. "ffffff 919191") in format f800fc (six hex digits, no starting # symbol) to search and replace with random colors from $2. If omitted, defaults to ffffff. If you use this parameter, you must use $2.
# Example that will replace every color fill of ffffff (white) in input.svg with randomly generated sRGB colors:
#    SVGrandomColorReplace.sh input.svg
# Example that will replace every color fill of ffffff (white) in input.svg with randomly selected colors from `eb_favorites_v2.hexplt`:
#    SVGrandomColorReplace.sh input.svg eb_favorites_v2.hexplt
# Example that will replace every color fill of 000000 (black) in input.svg with randomly selected colors from `earth_pigments_dark.hexplt`:
#    SVGrandomColorReplace.sh input.svg earth_pigments_dark.hexplt 000000
# Example that will replace every fill of ffffff or 919191 in input.svg with randomly selected colors from `earth_pigments_dark.hexplt`:
#    SVGrandomColorReplace.sh input.svg earth_pigments_dark.hexplt "ffffff 919191"
# NOTES
# - This expects rgb hex color codes in six digits in your SVGs; ex. f800fc -- never abridged hex forms like fff. (To save *three bytes,* programmers confused the world and added a requirement of more complicated parsers.) If your svg is not this way, use potrace to scan the original black bitmap using BMPs2SVGs.sh, or use the SVGOMG service (convert your SVG file online) at: https://jakearchibald.github.io/svgomg/ -- or use SVGO re https://github.com/svg/svgo and https://web-design-weekly.com/2014/10/22/optimizing-svg-web/ -- It converts RGB values to hex by default. BUT NOTE: for our purposes, do not use the "minify colors" option (which can result in abridged hex codes).


# CODE
# START PARAMETER CHECKING AND GLOBALS SETTING
if [ ! "$1" ]; then printf "\nNo parameter \$1 (source SVG file name) passed to script. Exit."; exit 1; else svgFileName=$1; fi
if [ ! "$2" ]
then
	echo "\nNo parameter \$2 (source .hexplt file name) passed to script. Exit."; exit 2
else
	# Search for palette with utility script; exit with error if it returns nothing:
	paletteFile=$(findPalette.sh $2)
	if [ "$paletteFile" == "" ]
	then
		echo "!---------------------------------------------------------------!"
		echo "No file of name $2 found. Consult findPalette.sh. Exit."
		echo "!---------------------------------------------------------------!"
		exit 2
	fi
	echo "File name $paletteFile found! PROCEEDING. IN ALL CAPS."
	# assign retrievedPaletteFileName with just the file name (no path) :
	retrievedPaletteFileName="${paletteFile##*/}"
	rndHexColors=( $(grep -i -o '#[0-9a-f]\{6\}' $paletteFile) )
fi

# Set a default list that will be overridden in the next check if $3 was passed to script:
replaceThisHexColors=('ffffff')
if [ "$3" ]
then
	# check that $3 contains one or more valid 6-digit hex color codes; if so use them, if not exit with error.
	echo ""
	echo "Attempt RGB hex color code(s) from parameter \$3, $3 . . ."
	parsedColors=( $(echo "$3" | grep -i -o "[0-9a-f]\{6\}") )
	# The result of that operation will be that parsedColors will be empty if no match was found, and non-empty if matches were found. This check uses that fact:
	if [ "${#parsedColors[@]}" -gt 0 ]
	then
		replaceThisHexColors=("${parsedColors[@]}")
		echo "Will attempt to replace color(s) ${replaceThisHexColors[*]} in $svgFileName."
	else
		echo "PROBLEM: parameter \$3 nonconformant to sRGB hex color code format. Exit."
		exit 3
	fi
fi
# END PARAMETER CHECKING AND GLOBALS SETTING

# dev test prints -- comment out in production:
# for element in ${rndHexColors[@]}
# do
	# echo test $element
# done
# echo retrievedPaletteFileName is $retrievedPaletteFileName.

# MAIN FUNCTIONALITY
# remove # from start of every element of hex array:
counter=0
replArr=()
# build new array then copy it to old one, because my attempt to modify by index failed:
for element in ${rndHexColors[@]}
do
	newSTR="${element/\#/}"
	replArr+=($newSTR)
done
rndHexColors=("${replArr[@]}")

# NOTE: previously I had attempted to match "#[hexdigits], but we don't want that because SVGs can have fills defined as 'style="fill:[hexdigits]". (Also, maybe they can be defined as '#[hexdigits (starting with single quote mark). Just match six hex digits.

# Temporary pool array so we draw without repeating a color until all palette colors have been used once:
availableHexColors=()

# Using Python, read $svgFileName once, and replace each matching 6-digit
# hex color in the target SVG in place. Done in a single pass so newly
# inserted colors are never re-matched (if replaced colors happen to be in
# the source palette also). Pick colors from a shuffled copy of the source
# palette one by one, removing them from the palette copy to avoid color
# re-use. Once all colors in the palette copy are removed, repopulate the
# palette copy from the source pallete, and begin picks again.
# SKIPS XML COMMENTS AND <metadata> BLOCKS SO METADATA WITH MATCHING REPLACE
# SRGB HEX COLOR CODES (such as comments giving source colors) ARE NOT CLOBBERED.
python3 - "$svgFileName" "${replaceThisHexColors[*]}" "${rndHexColors[*]}" << 'EOF'
import random
import re
import sys

svg_path = sys.argv[1]
targets = {c.lower() for c in sys.argv[2].split() if c.strip()}
palette = [c.lstrip("#") for c in sys.argv[3].split() if c.strip()]

if not targets or not palette:
    sys.exit(0)

rng = random.SystemRandom()
pool = []

def next_color():
    global pool
    if not pool:
        pool = palette[:]
        rng.shuffle(pool)
    return pool.pop()

with open(svg_path, "r", encoding="utf-8") as f:
    content = f.read()

# Keep XML comments and <metadata> blocks untouched; match 6-digit hex codes
# (with optional leading # to match both #ffffff and ffffff in attributes/styles)
pattern = re.compile(
    r"(<!--[\s\S]*?-->|<metadata\b[\s\S]*?</metadata>)|(?<![0-9a-fA-F#])(#?)([0-9a-fA-F]{6})(?![0-9a-fA-F])",
    re.IGNORECASE,
)

def repl(match):
    if match.group(1) is not None:
        return match.group(1)
    prefix = match.group(2)
    token = match.group(3)
    if token.lower() in targets:
        chosen = next_color()
        print(f"Replaced {prefix}{token} -> {prefix}{chosen}")
        return f"{prefix}{chosen}"
    return match.group(0)

updated = pattern.sub(repl, content)

with open(svg_path, "w", encoding="utf-8") as f:
    f.write(updated)
EOF