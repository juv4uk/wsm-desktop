# SPDX-License-Identifier: LicenseRef-Volnist
#!/usr/bin/env python3
"""Render WSM Terra from georeferenced vector data using Equal Earth."""
from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path

import cartopy.crs as ccrs
import geopandas as gpd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from pyproj import CRS, Transformer
from shapely.affinity import translate


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, help="Local geospatial vector dataset")
    parser.add_argument("--output-dir", default="output")
    parser.add_argument("--layer", help="Optional layer name for multi-layer datasets")
    parser.add_argument("--center-lon", type=float, default=None)
    parser.add_argument("--center-lat", type=float, default=None)
    args = parser.parse_args()
    args.center_lon = args.center_lon if args.center_lon is not None else float(os.environ["CENTER_LON"])
    args.center_lat = args.center_lat if args.center_lat is not None else float(os.environ["CENTER_LAT"])
    return args


def main() -> None:
    args = parse_args()
    if not (-180 <= args.center_lon <= 180 and -90 < args.center_lat < 90):
        raise SystemExit("Reference point is outside valid longitude/latitude bounds")

    source = Path(args.source)
    if not source.is_file():
        raise SystemExit(f"Vector dataset does not exist: {source}")

    world = gpd.read_file(source, layer=args.layer)
    if world.empty:
        raise SystemExit("Vector dataset contains no features")
    if world.crs is None:
        raise SystemExit("Vector dataset has no CRS; refusing to guess coordinates")
    if world.geometry.isna().any() or world.geometry.is_empty.any():
        raise SystemExit("Vector dataset contains null or empty geometries")

    world = world.to_crs("EPSG:4326")
    invalid = ~world.geometry.is_valid
    if invalid.any():
        raise SystemExit(f"Vector dataset contains {int(invalid.sum())} invalid geometries")

    eqearth = CRS.from_proj4(
        f"+proj=eqearth +lon_0={args.center_lon:.12f} "
        "+datum=WGS84 +units=m +no_defs +type=crs"
    )
    transformer = Transformer.from_crs("EPSG:4326", eqearth, always_xy=True)
    center_x, center_y = transformer.transform(args.center_lon, args.center_lat)
    if not (math.isfinite(center_x) and math.isfinite(center_y)):
        raise SystemExit("Reference point could not be projected")
    if abs(center_x) > 1e-6:
        raise SystemExit("Configured central meridian did not map to the projection origin")

    projection = ccrs.EqualEarth(central_longitude=args.center_lon)
    geographic_crs = ccrs.PlateCarree()
    # Cartopy cuts geometries at the projection seam before they are shifted.
    # This avoids drawing a false segment across the map at the antimeridian.
    projected_geometries = [
        translate(projection.project_geometry(geometry, geographic_crs),
                  xoff=-center_x, yoff=-center_y)
        for geometry in world.geometry
    ]

    fig = plt.figure(figsize=(16, 9), dpi=180, facecolor="#f5f3ed")
    ax = fig.add_subplot(1, 1, 1, projection=projection)
    ax.add_geometries(
        projected_geometries,
        crs=projection,
        facecolor="#d9e2d0",
        edgecolor="#52645a",
        linewidth=0.28,
        antialiased=True,
    )
    ax.set_xlim(projection.x_limits[0] - center_x,
                projection.x_limits[1] - center_x)
    ax.set_ylim(projection.y_limits[0] - center_y,
                projection.y_limits[1] - center_y)
    ax.set_facecolor("#f5f3ed")
    ax.set_title("WSM Terra", fontsize=22, pad=18, color="#26352d")
    ax.set_axis_off()

    output = Path(args.output_dir)
    output.mkdir(parents=True, exist_ok=True)
    fig.savefig(output / "wsm-terra.png", dpi=180, bbox_inches="tight",
                facecolor=fig.get_facecolor())
    fig.savefig(output / "wsm-terra.svg", bbox_inches="tight",
                facecolor=fig.get_facecolor())
    plt.close(fig)

    metadata = {
        "map": "WSM Terra",
        "projection": "Equal Earth",
        "proj_method": "PROJ eqearth",
        "reference_point": "Zboriv, Ternopil Oblast, Ukraine",
        "central_meridian": "longitude of the WGS84 reference point",
        "viewport_center": "projected WGS84 reference point",
        "source_format": source.suffix.lower() or "provider-supported vector dataset",
        "feature_count": int(len(world)),
        "source_crs": "EPSG:4326 (normalized from dataset CRS)",
        "validation": {
            "all_geometries_nonempty": True,
            "all_geometries_valid": True,
            "input_crs_present": True,
        },
    }
    (output / "render-metadata.json").write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Rendered WSM Terra: {len(world)} vector features")


if __name__ == "__main__":
    main()
