# ================================================================ #
# climate_maps.R -> source('climate_maps.R')
# Maps of the IFS-FESOM (hourly, ensemble mean of the members) and 20CRv3 (3-hourly ensemble-mean files) simulations
# Fields: 'tas' (2 m temperature, degC; daily mean / max / min) and 'pr' (rainfall, mm/day = daily total)
# Map value = mean over the chosen days of the daily statistic.
# Experiments: either 'attribution' (F - CF) on its own, or 'factual' and/or 'counterfactual'
# If the data of one model are not available, that model gets an empty panel saying so.
# No parallel processing: the member files are read one after another.
# Packages needed: ncdf4, ggplot2, RColorBrewer, sf, rnaturalearth (matrixStats is optional and faster)
# ================================================================ #

# ---- Fields: add a row to add a field ----
# att.lim, att.step: default colour range of the attribution map (-lim to +lim in classes of width step; white middle class)
#                    leave them out to choose the range from the data
# ifs: folder (= variable name) of the hourly files, shift = seconds subtracted from the stamps (hourly means are stamped at the END of the hour)
# cr:  one entry per statistic: file prefix, variable name, window length in hours (0 = instantaneous values)
fields <- list(
    tas = list(label = '2 m temperature (degC)', stats = c('mean', 'max', 'min'), pal.abs = 'OrRd', pal.att = 'RdBu',
               att.lim = 3, att.step = 0.5,
               conv = function(x) x - 273.15,
               ifs = list(folder = '2t', vn = '2t', shift = 0),
               cr  = list(mean = list(prefix = 'TMP2m',  vn = '2t',    win = 0),
                          max  = list(prefix = 'TMAX2m', vn = 'mx2t6', win = 6),
                          min  = list(prefix = 'TMIN2m', vn = 'mn2t6', win = 6))),
    pr  = list(label = 'Rainfall (mm/day)', stats = 'total', pal.abs = 'YlGnBu', pal.att = 'BrBG',
               conv = function(x) x * 86400,
               ifs = list(folder = 'avg_tprate', vn = 'avg_tprate', shift = 3600),
               cr  = list(total = list(prefix = 'PRATE', vn = 'prate', win = 3))))

# ---- Helpers ----
has.ms <- requireNamespace('matrixStats', quietly = TRUE)

nc.times <- function(nc) {                                    # time stamps of a file as UTC date-times
    u <- ncatt_get(nc, 'time', 'units')$value
    p <- strsplit(u, ' since ')[[1]]
    secs <- switch(trimws(p[1]), seconds = 1, minutes = 60, hours = 3600, days = 86400, stop('Unknown time unit: ', u))
    origin <- as.POSIXct(sub('T', ' ', trimws(p[2])), tz = 'UTC')
    if (is.na(origin)) {
        stop('Cannot read the time origin: ', u)
    }
    as.POSIXct(round(as.numeric(origin) + ncvar_get(nc, 'time') * secs), origin = '1970-01-01', tz = 'UTC')
}

rstat <- function(m, s) {                                     # statistic over the columns of a [cell, time] matrix
    x <- switch(s,
                mean = rowMeans(m, na.rm = TRUE),
                max  = if (has.ms) matrixStats::rowMaxs(m, na.rm = TRUE) else apply(m, 1, max, na.rm = TRUE),
                min  = if (has.ms) matrixStats::rowMins(m, na.rm = TRUE) else apply(m, 1, min, na.rm = TRUE))
    x[!is.finite(x)] <- NA
    x
}

# n time steps from t1, reading ONLY the region from disk: list(a = [lon, lat, time] array, lon, lat)
# buffer = TRUE: also take the grid cell just outside each edge of the region, so coarse grids fill the map to the edge
read.box <- function(nc, vn, region, t1, n, buffer = FALSE) {
    vv <- nc$var[[vn]]
    if (is.null(vv)) {
        stop('Variable "', vn, '" not found in ', basename(nc$filename), '. Variables in the file: ', paste(names(nc$var), collapse = ', '))
    }
    nm <- vapply(vv$dim, function(d) d$name, '')
    if (!grepl('^lon', nm[1], ignore.case = TRUE) || !grepl('^lat', nm[2], ignore.case = TRUE)) {
        stop(basename(nc$filename), ' is not on a regular longitude/latitude grid (dimensions: ', paste(nm, collapse = ', '), ')')
    }
    lon <- as.numeric(vv$dim[[1]]$vals)
    lon <- ifelse(lon > 180, lon - 360, lon)
    lat <- as.numeric(vv$dim[[2]]$vals)
    xl  <- c(-180, 180)
    yl  <- c(-90, 90)
    if (!is.null(region)) {
        xl <- region[1:2]
        yl <- region[3:4]
    }
    if (buffer && !is.null(region)) {                         # also take the cell just outside each edge
        edge.lo <- function(v, x) {
            s <- v[v <= x + 1e-6]
            if (length(s) > 0) max(s) else min(v)
        }
        edge.hi <- function(v, x) {
            s <- v[v >= x - 1e-6]
            if (length(s) > 0) min(s) else max(v)
        }
        xl <- c(edge.lo(lon, xl[1]), edge.hi(lon, xl[2]))
        yl <- c(edge.lo(lat, yl[1]), edge.hi(lat, yl[2]))
    }
    lon.f  <- which(lon >= xl[1] - 1e-6 & lon <= xl[2] + 1e-6)   # longitudes inside the region, in file order
    lat.ix <- which(lat >= yl[1] - 1e-6 & lat <= yl[2] + 1e-6)
    if (length(lon.f) == 0 || length(lat.ix) == 0) {
        stop('The chosen region does not overlap with the data in ', basename(nc$filename))
    }
    if (any(diff(lat.ix) != 1)) {
        stop('Latitudes are not contiguous in ', basename(nc$filename))
    }
    four   <- vv$ndims == 4                                   # a single level (for example 2 m height) is read as it is
    runs   <- split(lon.f, cumsum(c(1, diff(lon.f) != 1)))    # blocks of consecutive longitudes (two if the region crosses the file seam)
    blocks <- lapply(runs, function(r) {
        a <- ncvar_get(nc, vn, start = c(min(r), min(lat.ix), if (four) 1, t1),
                       count = c(length(r), length(lat.ix), if (four) 1, n), collapse_degen = FALSE)
        dim(a) <- c(length(r), length(lat.ix), n)
        a
    })
    if (length(blocks) == 1) {
        a <- blocks[[1]]
    } else {
        a <- array(NA_real_, c(length(lon.f), length(lat.ix), n))
        p <- 0
        for (b in blocks) {
            a[p + seq_len(dim(b)[1]), , ] <- b
            p <- p + dim(b)[1]
        }
    }
    o <- order(lon[lon.f])
    list(a = a[o, , , drop = FALSE], lon = lon[lon.f][o], lat = lat[lat.ix])
}

# ---- IFS-FESOM: hourly files of every member, ensemble mean (member files read one after another) ----
# layout: <dir.ifs>/<folder>/<hist|cont>/YYYYMM_..._rN.nc
ifs.map <- function(cfg, stat, exp, dates, region, dir.ifs) {
    sp    <- cfg$ifs
    vdir  <- file.path(dir.ifs, sp$folder, c(factual = 'hist', counterfactual = 'cont')[[exp]])
    dstat <- if (stat == 'total') 'mean' else stat
    files <- character()
    for (m in unique(format(dates, '%Y%m'))) {
        fl <- list.files(vdir, pattern = sprintf('^%s.*_r[0-9]+\\.nc$', m), full.names = TRUE)
        if (length(fl) == 0) {
            stop('No IFS-FESOM files for ', m, ' in ', vdir, '. Check dir.ifs and the folder layout.')
        }
        files <- c(files, fl)
    }
    total <- NULL                                             # sum over files and days of the daily field
    n     <- 0                                                # number of (file, day) pairs
    grid  <- NULL
    for (f in files) {
        nc  <- nc_open(f)
        tl  <- nc.times(nc) - sp$shift
        day <- as.Date(format(tl, '%Y-%m-%d'))
        ok  <- which(day %in% dates)
        if (length(ok) == 0) {
            nc_close(nc)
            next
        }
        t1 <- min(ok)
        k  <- max(ok) - t1 + 1
        b  <- read.box(nc, sp$vn, region, t1, k)              # one read per file, covering all the chosen days
        nc_close(nc)
        grid <- b
        m  <- matrix(b$a, ncol = k)
        dd <- day[t1:(t1 + k - 1)]
        for (d in as.list(unique(dd[dd %in% dates]))) {
            cols <- which(dd == d)
            if (length(cols) != 24) {
                stop(basename(f), ': ', length(cols), ' hourly values on ', format(d), ' (expected 24)')
            }
            field <- rstat(m[, cols, drop = FALSE], dstat)
            total <- if (is.null(total)) field else total + field
            n     <- n + 1
        }
    }
    if (n == 0) {
        stop('The IFS-FESOM files do not contain the chosen days')
    }
    message('IFS-FESOM ', exp, ': ', round(n / length(dates), 2), ' members x ', length(dates), ' days')
    list(lon = grid$lon, lat = grid$lat, z = matrix(cfg$conv(total / n), length(grid$lon), length(grid$lat)))
}

# ---- 20CRv3: ensemble-mean files ----
# layout: <dir.20cr>/<501_2009|502_2009>/POSTPROC/YYYYMM/<prefix>_YYYYMM_<501_2009|502_2009>_ensmean.nc
cr.map <- function(cfg, stat, exp, dates, region, dir.20cr) {
    sp      <- cfg$cr[[stat]]
    exp.dir <- c(factual = '501_2009', counterfactual = '502_2009')[[exp]]
    window  <- sp$win > 0
    dstat   <- if (stat == 'total') 'mean' else stat
    last    <- if (window) max(dates) + 1 else max(dates)     # the 00:00 stamp of the next day closes the last window
    months  <- format(seq(as.Date(format(min(dates), '%Y-%m-01')), as.Date(format(last, '%Y-%m-01')), by = 'month'), '%Y%m')
    pieces  <- list()
    grid    <- NULL
    for (m in months) {
        f <- file.path(dir.20cr, exp.dir, 'POSTPROC', m, sprintf('%s_%s_%s_ensmean.nc', sp$prefix, m, exp.dir))
        if (!file.exists(f)) {
            stop('File not found: ', f, '. Check dir.20cr and the folder layout.')
        }
        nc <- nc_open(f)
        ts <- nc.times(nc)
        if (window) {
            d  <- as.Date(ts - sp$win * 3600)                 # day the window starts in
            ok <- d == as.Date(ts - 1) & d %in% dates         # windows lying entirely inside one chosen day
        } else {
            d  <- as.Date(ts)
            ok <- d %in% dates
        }
        if (any(ok)) {
            t1   <- min(which(ok))
            n    <- max(which(ok)) - t1 + 1
            b    <- read.box(nc, sp$vn, region, t1, n, buffer = TRUE)   # one extra cell on each side fills the map edges
            grid <- b
            mm   <- matrix(b$a, ncol = n)
            cols <- which(ok) - t1 + 1
            dk   <- as.character(d[ok])
            for (k in unique(dk)) {
                pieces[[k]] <- cbind(pieces[[k]], mm[, cols[dk == k], drop = FALSE])
            }
        }
        nc_close(nc)
    }
    if (!setequal(names(pieces), as.character(dates))) {
        stop('20CRv3 ', exp, ': data missing for some of the chosen days')
    }
    nrec <- vapply(pieces, ncol, 1L)
    if (length(unique(nrec)) != 1) {
        stop('20CRv3 ', exp, ': an uneven number of time steps per day (', paste(unique(nrec), collapse = ', '), ')')
    }
    daily <- lapply(pieces, rstat, s = dstat)
    list(lon = grid$lon, lat = grid$lat, z = matrix(cfg$conv(Reduce('+', daily) / length(daily)), length(grid$lon), length(grid$lat)))
}

# ---- Collect the maps: one data frame (Model, Experiment, Lon, Lat, Value) ----
# experiments: 'attribution' on its own, or 'factual' and/or 'counterfactual' (not mixed with attribution)
# models: '20CRv3' (or '20CRv3+') and/or 'IFS-FESOM'; the plots label 20CRv3 as 20CRv3+
# A model whose data cannot be read is skipped (the reason is printed) and shown as an empty panel
get.maps <- function(field, stat, models, experiments, start, end, region = NULL, dir.20cr = NULL, dir.ifs = NULL) {
    cfg <- fields[[field]]
    if (is.null(cfg)) {
        stop('Unknown field "', field, '". Choose one of: ', paste(names(fields), collapse = ', '))
    }
    if (!stat %in% cfg$stats) {
        stop('For ', field, ' the statistic must be one of: ', paste(cfg$stats, collapse = ', '))
    }
    models <- sub('^20CRv3\\+$', '20CRv3', models)               # accept both '20CRv3' and '20CRv3+'
    bad <- setdiff(models, c('20CRv3', 'IFS-FESOM'))
    if (length(bad) > 0) {
        stop('Unknown model: ', paste(bad, collapse = ', '), '. Choose from 20CRv3 and IFS-FESOM')
    }
    bad <- setdiff(experiments, c('factual', 'counterfactual', 'attribution'))
    if (length(bad) > 0) {
        stop('Unknown experiment: ', paste(bad, collapse = ', '), '. Choose from factual, counterfactual, attribution')
    }
    att <- 'attribution' %in% experiments
    if (att && length(experiments) > 1) {
        stop("Choose either experiments <- 'attribution' or experiments <- c('factual', 'counterfactual'), not both together")
    }
    dates <- seq(as.Date(start), as.Date(end), by = 'day')
    if (length(dates) == 0) {
        stop('The end date is before the start date')
    }
    need  <- if (att) c('factual', 'counterfactual') else experiments
    labs  <- c(factual = 'Factual', counterfactual = 'Counterfactual', attribution = 'Attribution (F - CF)')
    rows  <- labs[if (att) 'attribution' else experiments]       # the rows of the figure
    disp  <- ifelse(models == '20CRv3', '20CRv3+', models)       # model names as shown
    out   <- list()
    miss  <- list()
    for (i in seq_along(models)) {
        mod <- models[i]
        z <- tryCatch({
            zz <- list()
            for (e in need) {
                if (mod == 'IFS-FESOM') {
                    zz[[e]] <- ifs.map(cfg, stat, e, dates, region, dir.ifs)
                } else {
                    zz[[e]] <- cr.map(cfg, stat, e, dates, region, dir.20cr)
                }
            }
            if (att) {
                if (!isTRUE(all.equal(zz$factual$lon, zz$counterfactual$lon)) || !isTRUE(all.equal(zz$factual$lat, zz$counterfactual$lat))) {
                    stop('factual and counterfactual are on different grids')
                }
                zz <- list(attribution = list(lon = zz$factual$lon, lat = zz$factual$lat, z = zz$factual$z - zz$counterfactual$z))
            }
            zz
        }, error = function(e) {
            message('>>> ', disp[i], ': data not available, panel left empty. Reason: ', conditionMessage(e))
            NULL
        })
        if (is.null(z)) {
            miss[[length(miss) + 1]] <- data.frame(Model = disp[i], Experiment = unname(rows))
            next
        }
        for (e in names(z)) {
            out[[length(out) + 1]] <- data.frame(Model = disp[i], Experiment = labs[[e]], expand.grid(Lon = z[[e]]$lon, Lat = z[[e]]$lat),
                                                 Value = as.vector(z[[e]]$z))
        }
    }
    if (length(out) == 0) {
        stop('No data available for any of the chosen models. Check the dates, region and folders (see the messages above).')
    }
    d <- do.call(rbind, out)
    d$Model      <- factor(d$Model, levels = disp)
    d$Experiment <- factor(d$Experiment, levels = unname(rows))
    if (length(miss) > 0) {
        miss <- do.call(rbind, miss)
        miss$Model      <- factor(miss$Model, levels = disp)
        miss$Experiment <- factor(miss$Experiment, levels = unname(rows))
    } else {
        miss <- NULL
    }
    attr(d, 'field')   <- field
    attr(d, 'stat')    <- stat
    attr(d, 'att')     <- att
    attr(d, 'start')   <- as.Date(start)
    attr(d, 'end')     <- as.Date(end)
    attr(d, 'missing') <- miss
    attr(d, 'region')  <- region
    d
}

# ---- Plot: columns = models, rows = experiments, ONE colour bar (no legend title; the unit is in the main title) ----
# lim, step: for attribution maps, colours run from -lim to +lim in classes of width 'step'; the middle class spans
#            -step/2 to +step/2 and is white. Example: lim = 2.5, step = 0.5 (lim should be a multiple of step).
#            NULL = the default of the field (att.lim, att.step in 'fields'), or chosen from the data if the field has none
# brks:      your own colour breaks (overrides lim and step)
# base.size / axis.size: font sizes;  panel.space: space between the panels in cm;  n.ticks: axis labels per axis
# bar.width: length of the colour bar
plot.maps <- function(d, lim = NULL, step = NULL, brks = NULL, base.size = 16, axis.size = 15,
                      panel.space = 1.8, n.ticks = 4, bar.width = 36) {
    cfg   <- fields[[attr(d, 'field')]]
    att   <- attr(d, 'att')
    stat  <- attr(d, 'stat')
    miss  <- attr(d, 'missing')
    world <- tryCatch(rnaturalearth::ne_countries(scale = 'medium', returnclass = 'sf'), error = function(e) NULL)
    if (is.null(world)) {
        message('Country outlines not available (rnaturalearth needs its data package or internet access); plotting without them.')
    }
    if (is.null(brks)) {
        if (att) {
            if (is.null(lim) && is.null(step) && !is.null(cfg$att.lim)) {
                lim  <- cfg$att.lim
                step <- cfg$att.step
            }
            if (is.null(lim) || is.null(step)) {
                q <- max(abs(quantile(d$Value, c(0.02, 0.98), na.rm = TRUE)))
                if (is.null(step)) {
                    step <- pretty(c(0, q), n = 10)[2]
                }
                if (is.null(lim)) {
                    lim <- step * min(6, max(2, ceiling(q / step)))
                }
            }
            m    <- max(1, round(lim / step))
            brks <- (seq(-m, m - 1) + 0.5) * step
        } else if (!is.null(lim) && !is.null(step)) {
            brks <- seq(0, lim, by = step)                          # absolute maps: from 0 to lim
        } else {
            brks <- pretty(quantile(d$Value, c(0.01, 0.99), na.rm = TRUE), n = 10)
        }
    }
    message('Data range: ', paste(round(range(d$Value, na.rm = TRUE), 2), collapse = ' to '),
            ' | colour breaks: ', min(brks), ' to ', max(brks))
    if (att) {
        pal <- brewer.pal(11, cfg$pal.att)
        if (attr(d, 'field') == 'tas') {
            pal <- rev(pal)                                       # RdBu: reversed so that red = warmer
        }                                                         # BrBG (rainfall): brown = drier, green = wetter
    } else {
        pal <- brewer.pal(9, cfg$pal.abs)
    }
    col.brks <- c(-Inf, brks, Inf)
    cols <- colorRampPalette(pal)(length(col.brks) - 1)

    # main title: variable, unit and dates only
    units    <- sub('.*\\((.*)\\)$', '\\1', cfg$label)
    what     <- tolower(sub(' \\(.*$', '', cfg$label))
    stat.txt <- c(mean = 'daily mean', max = 'daily maximum', min = 'daily minimum', total = 'daily total')[[stat]]
    s1 <- format(attr(d, 'start'), '%d %b %Y')
    s2 <- format(attr(d, 'end'), '%d %b %Y')
    period <- if (s1 == s2) s1 else paste(s1, 'to', s2)
    main <- paste0(if (att) 'Attribution (F - CF): ' else '', stat.txt, ' ', what, ' (', units, '), ', period)

    rg <- attr(d, 'region')                                       # axes follow the requested region; buffered cells are clipped
    if (!is.null(rg)) {
        xr <- rg[1:2]
        yr <- rg[3:4]
    } else {
        xr <- range(d$Lon)
        yr <- range(d$Lat)
    }
    xb <- pretty(xr, n = n.ticks)
    yb <- pretty(yr, n = n.ticks)
    xb <- xb[xb >= xr[1] & xb <= xr[2]]
    yb <- yb[yb >= yr[1] & yb <= yr[2]]
    p <- ggplot() + geom_contour_filled(data = d, aes(Lon, Lat, z = Value), breaks = col.brks)
    if (!is.null(world)) {
        p <- p + geom_sf(data = world, fill = NA, colour = 'black', linewidth = 0.2, inherit.aes = FALSE)
    }
    if (!is.null(miss)) {                                         # empty panels: a text in the middle
        miss$x <- mean(xr)
        miss$y <- mean(yr)
        p <- p + geom_text(data = miss, aes(x = x, y = y), label = 'Data not available', size = base.size / 2.5, inherit.aes = FALSE)
    }
    p + scale_fill_manual(values = cols, drop = FALSE) +
        coord_sf(xlim = xr, ylim = yr, expand = FALSE, default_crs = sf::st_crs(4326)) +
        scale_x_continuous(breaks = xb, labels = function(x) paste0(abs(x), ifelse(x < 0, '\u00B0W', ifelse(x > 0, '\u00B0E', '\u00B0')))) +
        scale_y_continuous(breaks = yb, labels = function(y) paste0(abs(y), ifelse(y < 0, '\u00B0S', ifelse(y > 0, '\u00B0N', '\u00B0')))) +
        facet_grid(Experiment ~ Model, drop = FALSE) + labs(x = '', y = '', title = main) +
        guides(fill = guide_colorsteps(direction = 'horizontal', title = NULL, barwidth = bar.width, barheight = 0.8)) +
        theme_bw(base_size = base.size) +
        theme(legend.position = 'bottom', panel.grid = element_blank(),
              panel.spacing = unit(panel.space, 'cm'),
              plot.title = element_text(size = base.size + 1, face = 'bold'),
              axis.text = element_text(size = axis.size),
              strip.text = element_text(size = base.size),
              legend.text = element_text(size = base.size - 3))
}
