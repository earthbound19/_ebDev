# DESCRIPTION
# Generates two-tone SVG variants from a source SVG ($1) using the first and last
# colors (lines) of every .hexplt file found in the current directory (or
# recursively across subdirectories if $2 is passed). (Re)creates an
# <SVG_file_base_name>_colorSwaps directory and writes two copies per .hexplt
# file: *_AB.svg (first color replacing #000000, last color replcaing #ffffff) and
# *_BA.svg (last color replacing #000000, first color replacing #ffffff).

# USAGE
# From a directory with `.hexplt` files in it, run with:
# - $1 REQUIRED. an SVG file name that you want to create SVG color variants from.
# - $2 OPTIONAL. Any non-empty argument (e.g. `recursive`, `STRUONCY`, or `1`), which causes the script to search subdirectories recursively for `.hexplt` files. If omitted, only the current directory is searched.
# EXAMPLES
# To do color swaps from the first and last color of every .hexplt palette in the current directory against design.svg (alternating replacing white / black / black / white), and place the color swap variants in a subfolder named <SVG_file_base_name>_colorSwaps, run:
#    BWsvgColorSwaps.sh design.svg
# To do the same with every .hexplt file in the base directory AND all subdiretories, run:
#    BWsvgColorSwaps.sh design.svg recursive


# CODE
if [ ! "$1" ]; then printf "\nNo parameter \$1 (SVG file name) passed to script. Exit."; exit 1; else srcSVG=$1; fi
# If no parameter two, maxdepthParameter will be left at default, which causes find to search only the current directory:
maxdepthParameter='-maxdepth 1'
# But if parameter two is passed to script, that changes maxdepthParameter to nothing, and find's default recursive search will be used (as no maxdepth switch will be passed) :
if [ "$2" ]; then maxdepthParameter=''; fi
srcSVGnoExt=${srcSVG%.*}
SVG_colorSwapsSubdirName="$srcSVGnoExt"_colorSwaps

# wipe rendered options dir if it exists:
if [ -d $SVG_colorSwapsSubdirName ]; then rm -rf $SVG_colorSwapsSubdirName; fi
# recreate it if it doesn't exist:
if [ ! -d $SVG_colorSwapsSubdirName ]; then mkdir $SVG_colorSwapsSubdirName; fi

hexplts=($(find . $maxdepthParameter -type f -iname \*.hexplt -printf "%P\n"))
for hexpltFileName in ${hexplts[@]}
do
	colorOne=$(sed -n '1p' $hexpltFileName)
	colorTwo=$(sed -n '$p' $hexpltFileName)
	echo ""
	echo $hexpltFileName colorOne is $colorOne
	echo $hexpltFileName colorTwo is $colorTwo
	hexpltFileNameNoExt=${hexpltFileName%.*}
# ==== BEGIN RENDER OPTION A: colorOne, colorTwo ====
# HACK HERE: target file name template A:
	# targetFileA="svg_opts/color_growth_logo_opt_""$hexpltFileNameNoExt"_A.svg
	
	targetFileA="$SVG_colorSwapsSubdirName/$srcSVGnoExt"__"$hexpltFileNameNoExt"_AB.svg
	echo "Creating target file $targetFileA . . ."
	# copy src file to target to enable sed text repl. operations for it:
	cp -f $srcSVG $targetFileA
# REPLACE BLACK with colorOne; note that the variable includes "#" so no need to put that:
	sed -i -E "s/(fill[=:]\s*[\"']?)#?(000000)([\"']?)/\1$colorOne\3/g" "$targetFileA"
# REPLACE WHITE with colorTwo:
	sed -i -E "s/(fill[=:]\s*[\"']?)#?(ffffff)([\"']?)/\1$colorTwo\3/g" "$targetFileA"
# ==== END RENDER OPTION A: colorOne, colorTwo ====
# -~-~
# ==== BEGIN RENDER OPTION B: colorOne, colorTwo ====
# HACK HERE: target file name template A:
	targetFileB="$SVG_colorSwapsSubdirName/$srcSVGnoExt"__"$hexpltFileNameNoExt"_BA.svg
	echo "Creating target file $targetFileB . . ."
	# copy src file to target to enable sed text repl. operations for it:
	cp -f $srcSVG $targetFileB
# REPLACE BLACK with colorTwo:
	sed -i -E "s/(fill[=:]\s*[\"']?)#?(000000)([\"']?)/\1$colorTwo\3/g" "$targetFileB"
# REPLACE WHITE with colorOne:
	sed -i -E "s/(fill[=:]\s*[\"']?)#?(ffffff)([\"']?)/\1$colorOne\3/g" "$targetFileB"
# ==== END RENDER OPTION B: colorOne, colorTwo ====
done