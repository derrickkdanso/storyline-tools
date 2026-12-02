# Storyline Maps: IFS-FESOM (DestinE) and 20CRv3+ (ReBASE)

A simple workflow to **map and compare two sets of storyline simulations** of 2 m temperature and rainfall:

- **IFS-FESOM** from the DestinE Climate Digital Twin (https://platform.destine.eu/climate-dt/). A download and conversion workflow is included.
- **20CRv3+** from the ReBASE project (https://ed-hawkins.github.io/ReBASE/).

Each dataset has two experiments:
- Factual: present-day climate (IFS-FESOM `hist`, 20CRv3 `501_2009`)
- Counterfactual: 1950s-like climate (IFS-FESOM `cont`, 20CRv3 `502_2009`)

The **attribution** map shows factual minus counterfactual.

> **Data availability.** IFS-FESOM data can be downloaded by anyone with the right DestinE access (section 4). The **20CRv3+ (ReBASE) data are not yet publicly available.** Unless you run on a system that already hosts them (for example JASMIN), you can only run the 20CRv3 part with the **example files in this repository** (July 2019, UK).

Runs on an HPC system or a local machine. You need **R** for the maps, and **Python** only to download your own IFS-FESOM data.

---

## 1. Repository contents

```text
<repo>/
├── README.md
├── LICENSE                              
├── scripts/
│   ├── download_destine_storylines.py   downloads IFS-FESOM data from DestinE
│   ├── convert_grib2netcdf.sh           converts to NetCDF and sorts into folders
│   └── climate_maps.R                   functions used by the notebook
├── notebooks/
│   └── plot_maps.ipynb                  makes the maps (R kernel)
└── data/                                demonstration dataset (July 2019, UK only)
    ├── IFS-FESOM/hourly/2t/{hist,cont}/
    ├── IFS-FESOM/hourly/avg_tprate/{hist,cont}/
    └── 20CRv3/{501_2009,502_2009}/POSTPROC/201907/
```

---

## 2. Quick start

1. Install the requirements (section 3).
2. Open `notebooks/plot_maps.ipynb` with the **R** kernel, from the `notebooks/` folder (paths are relative).
3. Run the four cells in order. The defaults plot the daily maximum 2 m temperature attribution for the 25 July 2019 heatwave in Europe (only UK shown in the example), for both models.

---

## 3. Requirements and installation

You need **A** to make maps from the example data in this repository. You only need **B** if you want to download your own IFS-FESOM data.

### A. Making maps for the example data (everyone)

You need R, Jupyter with the R kernel (or RStudio), and these R packages: `ncdf4`, `ggplot2`, `RColorBrewer`, `sf`, `rnaturalearth`, `rnaturalearthdata`, `matrixStats` (optional, faster).

**Easiest: use conda** (installs R, Jupyter's R kernel and the packages in one go):
```bash
conda create -n storylines -c conda-forge r-base r-irkernel jupyterlab r-ncdf4 r-ggplot2 r-rcolorbrewer r-sf r-rnaturalearth r-rnaturalearthdata r-matrixstats
conda activate storylines
```

**Without conda:** install R yourself. The first cell of the notebook then installs any missing R packages (internet needed).

The same set-up is used for your own data once you have downloaded it (B) or if you have access to the 20CRv3+ files.

### B. Downloading your own IFS-FESOM data (optional)

You need:
- **A DestinE account with upgraded user status.** Basic accounts cannot access the storyline data. Apply at https://platform.destine.eu/
- **Polytope access.** For detailed instructions on getting and using Polytope access to DestinE data, see the [DestinE Polytope guide](https://platform.destine.eu/docs/climate-dt-user-guide/doc/data/polytope.html#polytope-access).
- **Polytope examples.** The DestinE [polytope-examples repository](https://github.com/destination-earth-digital-twins/polytope-examples) on GitHub shows how to access the data with Polytope.
- **Python** with the `polytope-client` package
- **CDO** (Climate Data Operators), used by the conversion script

If you use the conda environment from A, add these to it:
```bash
conda activate storylines
conda install -c conda-forge python cdo
pip install polytope-client
```

---

## 4. Getting your own IFS-FESOM data

Run both scripts from the folder where you want the data (for example `data/ifs/`).

**Step 1: download.** Edit the **USER SETTINGS** at the top of `scripts/download_destine_storylines.py`:

| Setting | Meaning | Default |
|---|---|---|
| `year`, `month` | one calendar month per run | 2019, 7 |
| `experiments` | `hist` (factual), `cont` (counterfactual) | both |
| `realizations` | ensemble members 1 to 5 | all five |
| `parameter` | parameter ID (167 = 2 m temperature) | `["167"]` |
| `area` | North/West/South/East; `None` = global | `"61/-9/49.5/2"` |
| `grid` | resolution in degrees | `"0.1/0.1"` |

```bash
python download_destine_storylines.py
```
This writes ten GRIB files per variable per month, named `YYYYMM_experiment_rN.grib`.

**Download one variable at a time.** The file names do not contain the variable, so convert (step 2) before downloading the next variable.

**Step 2: convert and organise.**
```bash
./convert_grib2netcdf.sh
```
Each file is converted to NetCDF and placed in `hourly/<variable>/<hist or cont>/YYYYMM_<experiment>_rN.nc`. The GRIB file is deleted only after a successful conversion; existing NetCDF files are never overwritten; files with several variables are skipped. To keep GRIB files, skip this step.

Folders used by the notebook: `2t` (2 m temperature), `avg_tprate` (rainfall rate).

---

## 5. Making maps

All settings are in **Cell 2** of the notebook. Cells 1, 3 and 4 need no editing.

| Setting | Options | Example |
|---|---|---|
| `field` | `'tas'` (2 m temperature), `'pr'` (rainfall) | `'tas'` |
| `statistic` | temperature (only max at this point for 20CRv3+): `'mean'`, `'max'`, `'min'`; rainfall: `'total'` | `'max'` |
| `models` | `'20CRv3'`, `'IFS-FESOM'` or both | both |
| `experiments` | `'attribution'`, or `c('factual', 'counterfactual')` | `'attribution'` |
| `start`, `end` | first and last day (YYYY-MM-DD) | `'2019-07-25'` |
| `region` | `c(west, east, south, north)`; `NULL` = whole data area | `c(-9, 2, 49.5, 61)` |
| `dir.ifs` | folder with the IFS-FESOM `hourly` data | `'../data/IFS-FESOM/hourly'` |
| `dir.20cr` | folder with the 20CRv3 data | `'../data/20CRv3'` |

Notes:
- The map shows the mean, over the chosen days, of the daily statistic (for example the average of the daily maxima). Rainfall is the daily total in mm/day; temperature is in °C.
- Attribution cannot be combined with factual or counterfactual in one plot.
- Region and dates must lie inside the data you have. If the end date is the last day of a month, 20CRv3 also needs the next month's file.
- Maps use each model's ensemble mean, with no significance stippling.
- If one model's data are missing, its panel shows "Data not available" and the other is still plotted.
- Own colour range: `plot.maps(maps, lim = 2, step = 0.5)` (attribution) or `brks = c(...)`.
- Add a variable with a new row in the `fields` table in `climate_maps.R`.

---

## 6. About the data

**IFS-FESOM (DestinE).** Hourly data, five members per experiment, from the Polytope API (activity `story-nudging`, dataset `climate-dt`, model `ifs-fesom`, generation 2). The notebook averages the members. https://platform.destine.eu/docs/climate-dt-user-guide/doc/data/data_catalogue.html

**20CRv3+ (ReBASE).** Three-hourly ensemble-mean files, **not yet publicly available** (hosted on JASMIN; July 2019 examples included here). Files needed per month and experiment: `TMP2m` (mean temperature), `TMAX2m` (daily maximum), `TMIN2m` (daily minimum), `PRATE` (rainfall). To use only IFS-FESOM, set `models <- 'IFS-FESOM'`.

---

## 7. Troubleshooting

| Message | Likely cause |
|---|---|
| A panel says "Data not available" | files for that model not found; see the message starting with `>>>` |
| `No IFS-FESOM files for ...` | `dir.ifs` is wrong, or the month is not downloaded |
| `File not found ...` (20CRv3) | `dir.20cr` is wrong, or a file is missing |
| `The chosen region does not overlap with the data` | `region` is outside the downloaded area |
| `... hourly values on ... (expected 24)` | incomplete file; download it again |
| `... is not on a regular longitude/latitude grid` | download on a regular grid (for example `grid = "0.1/0.1"`) |
| Maps without country outlines | `rnaturalearthdata` not available (offline); install it |

---

## 8. Limitations

- Fields: 2 m temperature and rainfall only.
- Ensemble means only: no member statistics, no stippling at this time.
- IFS-FESOM covers only what you download (demonstration: UK only, July 2019).
- 20CRv3+ (ReBASE) data are not publicly available yet.
- Tested on JASMIN with an R kernel.

---

## 9. Citation and contact

**If you use the IFS-FESOM data, please cite:**
John, A., Beyer, S., Athanase, M., Sánchez-Benítez, A., Goessling, H. F., Hossain, A., et al. (2026). Global kilometer-scale climate storylines using spectral nudging. *Journal of Advances in Modeling Earth Systems*, 18, e2025MS005326. https://doi.org/10.1029/2025MS005326

**If you use the 20CRv3+ (ReBASE) data, please cite:**
Thomas, R., Compo, G. P., George, S., Hegerl, G. C., Schurer, A., Shepherd, T. G., Slivinski, L. C., Thompson, V., and Hawkins, E. (2026). Everyday weather in a warmer world. *Earth System Dynamics*, 17, 1365-1380. https://doi.org/10.5194/esd-17-1365-2026

**Citation of this software:** 

**Funding:** C3S 

**Contact:** Derrick Danso (d.k.danso@reading.ac.uk), Ed Hawkins (e.hawkins@reading.ac.uk)

