# This script downloads hourly data from the DestinE IFS-FESOM storyline
# dataset for an entire month, for selected experiments and ensemble members.
#
# Modify the USER SETTINGS section to specify the year, month, experiments,
# ensemble members, parameter, geographical domain and spatial resolution.
#
# Download only one variable at a time to ensure compatibility with the
# subsequent GRIB-to-NetCDF conversion and data organisation workflow.
#
# Data are saved in GRIB format in the directory from which this script
# is run, with one file per experiment and ensemble member.
# Filename format: YYYYMM_experiment_rREALIZATION.grib (e.g., 202407_hist_r1.grib)
#
# Convert the downloaded GRIB files before downloading another variable
# to avoid filename conflicts.
#
# Requirements: A Python environment with the Polytope Python client
# installed and valid DestinE access credentials.

from polytope.api import Client
import calendar

# ============================================================ #
# USER SETTINGS
# ============================================================ #

year = 2019
month = 7

# Experiments: present-day (factual) = "hist"; 1950s climate (counterfactual) = "cont"
experiments = ["hist", "cont"]
realizations = ["1", "2", "3", "4", "5"]

parameter = ["235055"]    # 2 m temperature; adjust levtype and, if applicable, levelist in the request below according to the selected parameter
area = "61/-9/49.5/2"  # North/West/South/East; set to None for global data
grid = "0.1/0.1"       # Spatial resolution in degrees

# ============================================================ #
# DATA DOWNLOAD
# ============================================================ #

client = Client(address="polytope.mn5.apps.dte.destination-earth.eu")

# Determine the date range for the entire month
last_day = calendar.monthrange(year, month)[1]
date = f"{year}{month:02d}01/to/{year}{month:02d}{last_day:02d}"

for experiment in experiments:
    for realization in realizations:

        request = {
            "activity": "story-nudging",
            "class": "d1",
            "dataset": "climate-dt",
            "experiment": experiment,
            "generation": "2",
            "levtype": "sfc",
            "date": date,
            "model": "ifs-fesom",
            "expver": "0001",
            "param": parameter,
            "realization": realization,
            "resolution": "high",
            "stream": "clte",
            "type": "fc",
            "time": [f"{hour:02d}00" for hour in range(24)],
            "grid": grid,
        }
        # Include geographical area only for regional downloads
        if area is not None:
            request["area"] = area
        # Output filename format: YYYYMM_experiment_rREALIZATION.grib (e.g., 202407_hist_r1.grib)
        filename = f"{year}{month:02d}_{experiment}_r{realization}.grib"
        client.retrieve("destination-earth", request, filename)

