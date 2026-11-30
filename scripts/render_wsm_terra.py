# SPDX-License-Identifier: LicenseRef-Volnist
#!/usr/bin/env python3
"""Render WSM Terra with a Zboriv-oriented, WGS84-authalic Equal Earth projection."""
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
import numpy as np
from pyproj import Geod
from shapely.ops import transform as transform_geometry

AUTHALIC_RADIUS_M = 6_371_007.1809
WGS84_E2 = 6.6943799901413165e-3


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


def authalic_latitude(latitude_degrees):
    """Convert WGS84 geodetic latitude to authalic-sphere latitude."""
    phi = np.radians(latitude_degrees)
    e = math.sqrt(WGS84_E2)

    def q(value):
        sin_phi = np.sin(value)
        return (1.0 - WGS84_E2) * (
            sin_phi / (1.0 - WGS84_E2 * sin_phi * sin_phi)
            - np.log((1.0 - e * sin_phi) / (1.0 + e * sin_phi)) / (2.0 * e)
        )

    qp = q(np.asarray(math.pi / 2.0))
    return np.degrees(np.arcsin(np.clip(q(phi) / qp, -1.0, 1.0)))


def rotate_geometry_to_center(geometry, center_lon, center_lat):
    """Rotate WGS84 coordinates on the authalic sphere so the chosen point is (0, 0)."""
    lon0 = math.radians(center_lon)
    beta0 = math.radians(float(authalic_latitude(center_lat)))
    sin_lon0, cos_lon0 = math.sin(lon0), math.cos(lon0)
    sin_beta0, cos_beta0 = math.sin(beta0), math.cos(beta0)

    def rotate(x, y, z=None):
        lon = np.radians(np.asarray(x, dtype=float))
        beta = np.radians(authalic_latitude(np.asarray(y, dtype=float)))
        cos_beta, sin_beta = np.cos(beta), np.sin(beta)
        vx = cos_beta * np.cos(lon)
        vy = cos_beta * np.sin(lon)
        vz = sin_beta
        east = -sin_lon0 * vx + cos_lon0 * vy
        north = (-sin_beta0 * cos_lon0 * vx
                 - sin_beta0 * sin_lon0 * vy + cos_beta0 * vz)
        toward = (cos_beta0 * cos_lon0 * vx
                  + cos_beta0 * sin_lon0 * vy + sin_beta0 * vz)
        rotated_lon = np.degrees(np.arctan2(east, toward))
        rotated_lat = np.degrees(np.arcsin(np.clip(north, -1.0, 1.0)))
        if np.ndim(x) == 0:
            return float(rotated_lon), float(rotated_lat)
        return rotated_lon, rotated_lat

    return transform_geometry(rotate, geometry)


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

    # Equal Earth is equal-area on a sphere. WGS84 geodetic latitudes are first
    # converted to authalic latitudes, then the sphere is rigidly rotated so the
    # configured reference point is exactly the projection origin.
    rotated = world.geometry.apply(
        lambda geometry: rotate_geometry_to_center(
            geometry, args.center_lon, args.center_lat
        )
    )
    globe = ccrs.Globe(
        semimajor_axis=AUTHALIC_RADIUS_M,
        semiminor_axis=AUTHALIC_RADIUS_M,
    )
    projection = ccrs.EqualEarth(central_longitude=0, globe=globe)
    geographic_crs = ccrs.PlateCarree(globe=globe)
    projected_geometries = [
        projection.project_geometry(geometry, geographic_crs)
        for geometry in rotated
    ]

    # Verify the configured reference point independently of the renderer.
    center_geometry = rotate_geometry_to_center(
        __import__("shapely").geometry.Point(args.center_lon, args.center_lat),
        args.center_lon,
        args.center_lat,
    )
    center_lon_rot, center_lat_rot = center_geometry.x, center_geometry.y
    if abs(center_lon_rot) > 1e-10 or abs(center_lat_rot) > 1e-10:
        raise SystemExit("Configured reference point is not the Equal Earth origin")

    fig = plt.figure(figsize=(12, 7), dpi=180, facecolor="#f5f3ed")
    ax = fig.add_subplot(1, 1, 1, projection=projection)
    ax.set_global()
    ax.add_geometries(
        projected_geometries,
        crs=projection,
        facecolor="#d9e2d0",
        edgecolor="#52645a",
        linewidth=0.35,
        antialiased=True,
    )
    ax.set_facecolor("#b8d3df")
    ax.set_title("WSM Terra", fontsize=18, pad=16, color="#26352d")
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
        "projection_surface": "WGS84 authalic sphere",
        "authalic_radius_m": AUTHALIC_RADIUS_M,
        "geodetic_datum": "WGS84",
        "reference_point": "configured projection origin (not labelled)",
        "projection_origin_rotated_degrees": [center_lon_rot, center_lat_rot],
        "source_format": source.suffix.lower() or "provider-supported vector dataset",
        "feature_count": int(len(world)),
        "source_crs": "EPSG:4326 (normalized from dataset CRS)",
        "validation": {
            "all_geometries_nonempty": True,
            "all_geometries_valid": True,
            "input_crs_present": True,
            "reference_point_at_projection_origin": True,
            "equal_area_basis": "WGS84 geodetic latitude converted to authalic latitude",
        },
    }
    (output / "render-metadata.json").write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Rendered WSM Terra: {len(world)} vector features; Equal Earth; WGS84 authalic sphere")


if __name__ == "__main__":
    main()
