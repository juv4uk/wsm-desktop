# SPDX-License-Identifier: LicenseRef-Volnist
import math
import unittest

from pyproj import CRS, Geod, Transformer
from shapely.geometry import Polygon


class EqualEarthProjectionTests(unittest.TestCase):
    def test_configured_central_meridian_projects_to_x_zero(self):
        lon0, lat = 25.0, 49.0
        crs = CRS.from_proj4(
            f"+proj=eqearth +lon_0={lon0} +datum=WGS84 +units=m +no_defs +type=crs"
        )
        x, y = Transformer.from_crs("EPSG:4326", crs, always_xy=True).transform(lon0, lat)
        self.assertTrue(math.isfinite(x) and math.isfinite(y))
        self.assertAlmostEqual(x, 0.0, delta=1e-6)

    def test_equal_area_scale_is_consistent_at_different_latitudes(self):
        crs = CRS.from_proj4(
            "+proj=eqearth +lon_0=0 +datum=WGS84 +units=m +no_defs +type=crs"
        )
        project = Transformer.from_crs("EPSG:4326", crs, always_xy=True)
        geod = Geod(ellps="WGS84")
        ratios = []
        for lat in (-50.0, 0.0, 50.0):
            ring = [(0, lat), (0.1, lat), (0.1, lat + 0.1), (0, lat + 0.1)]
            geographic_area, _ = geod.polygon_area_perimeter(
                [p[0] for p in ring], [p[1] for p in ring]
            )
            projected_ring = [project.transform(*point) for point in ring]
            projected_area = Polygon(projected_ring).area
            ratios.append(projected_area / abs(geographic_area))
        self.assertLess(max(ratios) - min(ratios), 0.002 * sum(ratios) / len(ratios))


if __name__ == "__main__":
    unittest.main()
