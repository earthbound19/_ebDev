# DESCRIPTION
# calls SVGrandomColorReplace.sh for every .svg file in the current directory, replacing color(s) $2 with random colors from .hexplt file $1. Each .svg file is passed as $1 for that script, while $1 from this is passed as $2 for that, and $2 from this as $3 for that. Note that script is named SVGrandom~ where this script is SVGsRandom~, and this script repeatedly calls that one. NOTE per that script that it does permanent changes to file $1.

# USAGE
# Run with these parameters:
# - $1 REQUIRED. A flat text file list of hexadecimal RGB color codes, from which to choose random colors for this fill. NOTE: hex colors can be organized any which way in the source file, but must all be preceded by #.
# - $2 OPTIONAL. One or more RGB hex color codes (quoted if multiple, e.g. "ffffff 919191") in format f800fc (six hex digits, no starting # symbol) to search and replace with random colors from $1. If omitted, the called script uses a default (at this writing ffffff). Note that this is $3 in the called script.
# An example that will randomly replace the color 919191 with a randomly chosen color from palette bg_rnd_fills.hexplt, for every .svg file in the current directory:
#    SVGsRandomColorReplace.sh bg_rnd_fills.hexplt 919191
# An example that will randomly replace the colors ffffff and 919191 with randomly chosen colors from palette bg_rnd_fills.hexplt, for every .svg file in the current directory:
#    SVGsRandomColorReplace.sh bg_rnd_fills.hexplt "ffffff 919191"
# NOTE
# Again, the called script SVGrandomColorReplace.sh does permanent changes to a source svg (see WARNING therein).

# CODE
if [ "$1" ]; then paletteFile=$1; else printf "\nNo parameter \$1 (source .hexplt file name) passed to script. Exit."; exit 1; fi

if [ "$2" ]; then replaceThisHexColors="$2"; fi

SVGfilesList=( $(find . -maxdepth 1 -type f -iname "*.svg" -printf "%P\n" ) )
for SVGfile in ${SVGfilesList[@]}
do
	echo "calling command:"
	echo "SVGrandomColorReplace.sh $SVGfile $paletteFile \"$replaceThisHexColors\""
	SVGrandomColorReplace.sh "$SVGfile" "$paletteFile" "$replaceThisHexColors"
done