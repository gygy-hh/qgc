#!/usr/bin/env bash
set -euo pipefail

: "${SEARCHDIR:=./Qt}"
: "${RPATHDIR:="${SEARCHDIR}/libs"}"

find "${SEARCHDIR}" \
    -type f \
    \( -iname '*.so' -o -iname '*.so.5' \) \
    -executable \
    2>/dev/null |
while IFS='' read -r library; do

    if [ ! -e "$library.stamp" ] || [ "$library" -nt "$library.stamp" ]; then

        set +o pipefail
        current_rpath="$(
            readelf -d "${library}" |
            grep -P '^ 0x[0-9a-f]+ +\(RUNPATH\) ' |
            sed -r 's/^ 0x[0-9a-f]+ +\(RUNPATH\) +Library runpath: \[(.*)\]$/\1/g'
        )"
        set -o pipefail

        library_dir="$(dirname "${library}")"
        our_rpath="$(realpath --relative-to "${library_dir}" "${RPATHDIR}")"
        new_rpath='$ORIGIN/'"${our_rpath}"

        if [ -n "${current_rpath}" ]; then
            new_rpath="${new_rpath}:${current_rpath}"
        fi

        patchelf --set-rpath "${new_rpath}" "${library}"
        touch "$library.stamp"
    fi
done
