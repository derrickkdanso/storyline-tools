#!/bin/bash

# This script converts hourly IFS-FESOM GRIB data to NetCDF and
# automatically organises files into directories by variable and experiment.
#
# Run this script from the directory containing the downloaded GRIB files.
# Converted files are automatically saved in the repository's data directory,
# regardless of the directory from which the script is run.
# Output directory structure: data/IFS-FESOM/hourly/variable/experiment/filename.nc
#
# Requirements: Climate Data Operators (CDO).
# Each GRIB file must contain only one variable.
# This script must be located in the repository's scripts/ directory.
# Original GRIB files are deleted only after successful conversion.

# Locate the output data directory relative to the script
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data_dir="$script_dir/../data/IFS-FESOM"

shopt -s nullglob

for gribfile in *.grib; do

    # Identify the variable using CDO
    variable=$(cdo -s showname "$gribfile" | xargs)

    # Extract the experiment from the filename
    experiment=$(echo "$gribfile" | cut -d'_' -f2)

    # Check that the file contains a single variable
    if [ -z "$variable" ] || [[ "$variable" == *" "* ]]; then
        echo "ERROR: Unable to identify a single variable in $gribfile. Skipping."
        continue
    fi

    # Check that the experiment is valid
    if [[ "$experiment" != "hist" && "$experiment" != "cont" ]]; then
        echo "ERROR: Unrecognised experiment in $gribfile. Skipping."
        continue
    fi

    # Create the output directory
    outdir="$data_dir/hourly/$variable/$experiment"
    mkdir -p "$outdir" || continue

    ncfile="$outdir/${gribfile%.grib}.nc"

    # Avoid overwriting existing files
    if [ -e "$ncfile" ]; then
        echo "WARNING: $ncfile already exists. Skipping."
        continue
    fi

    echo "Converting $gribfile -> $ncfile"

    if cdo -f nc copy "$gribfile" "$ncfile"; then
        if [ -s "$ncfile" ]; then
            echo "Conversion successful. Deleting $gribfile"
            rm "$gribfile"
        else
            echo "ERROR: Output file is empty. Keeping $gribfile."
            rm -f "$ncfile"
        fi
    else
        echo "ERROR: Conversion failed. Keeping $gribfile."
        rm -f "$ncfile"
    fi

done

