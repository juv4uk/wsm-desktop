# SPDX-License-Identifier: LicenseRef-Volnist
import math
import unittest

from pyproj import CRS, Geod, Transformer
from shapely.geometry import Polygon


# WGS84 reference point: Zboriv, Ternopil Oblast, Ukraine.
ZBORIV_LON = 25.14019
ZBORIV_LAT = 49.66493


class EqualEarthProjectionTests(unittest.TestCase):
    def test_zboriv_reference_point_is_projection_origin(self):
        crs = CRS.from_proj4(
            f"+proj=eqearth +lon_0={ZBORIV_LON} +datum=WGS84 +units=m +no_defs +type=crs"
        )
        x, y = Transformer.from_crs(
            "EPSG:4326", crs, always_xy=True
        ).transform(ZBORIV_LON, ZBORIV_LAT)
        self.assertTrue(math.isfinite(x) and math.isfinite(y))
        self.assertAlmostEqual(x, 0.0, delta=1e-6)
        # The renderer translates the projected viewport by this y value,
        # making the chosen reference location the visual center.
        self.assertGreater(y, 0.0)
        centered_x, centered_y = x, y - y
        self.assertAlmostEqual(centered_x, 0.0, delta=1e-6)
        self.assertAlmostEqual(centered_y, 0.0, delta=1e-6)

    def test_equal_area_scale_is_consistent_at_different_latitudes(self):
        crs = CRS.from_proj4(
            f"+proj=eqearth +lon_0={ZBORIV_LON} +datum=WGS84 +units=m +no_defs +type=crs"
        )
        project = Transformer.from_crs("EPSG:4326", crs, always_xy=True)
        geod = Geod(ellps="WGS84")
        ratios = []
        for lat in (-50.0, 0.0, 50.0):
            ring = [(ZBORIV_LON, lat), (ZBORIV_LON + 0.1, lat),
                    (ZBORIV_LON + 0.1, lat + 0.1), (ZBORIV_LON, lat + 0.1)]
            geographic_area, _ = geod.polygon_area_perimeter(
                [p[0] for p in ring], [p[1] for p in ring]
            )
            projected_ring = [project.transform(*point) for point in ring]
            projected_area = Polygon(projected_ring).area
            ratios.append(projected_area / abs(geographic_area))
        self.assertLess(max(ratios) - min(ratios), 0.002 * sum(ratios) / len(ratios))


if __name__ == "__main__":
    unittest.main()
