# SPDX-License-Identifier: LicenseRef-Volnist
import math
import unittest

import numpy as np
from shapely.geometry import Polygon
from shapely.ops import transform as transform_geometry

from scripts.render_wsm_terra import (
    AUTHALIC_RADIUS_M,
    authalic_latitude,
    rotate_geometry_to_center,
)

CENTER_LON = 25.14019
CENTER_LAT = 49.66493


class EqualEarthProjectionTests(unittest.TestCase):
    def test_reference_point_rotates_to_projection_origin(self):
        point = rotate_geometry_to_center(
            __import__("shapely").geometry.Point(CENTER_LON, CENTER_LAT),
            CENTER_LON,
            CENTER_LAT,
        )
        self.assertTrue(math.isfinite(point.x) and math.isfinite(point.y))
        self.assertAlmostEqual(point.x, 0.0, delta=1e-10)
        self.assertAlmostEqual(point.y, 0.0, delta=1e-10)

    def test_rotation_preserves_spherical_distances(self):
        a = rotate_geometry_to_center(
            __import__("shapely").geometry.Point(10.0, 20.0),
            CENTER_LON, CENTER_LAT,
        )
        b = rotate_geometry_to_center(
            __import__("shapely").geometry.Point(80.0, -15.0),
            CENTER_LON, CENTER_LAT,
        )
        def angular_distance(lon1, lat1, lon2, lat2):
            lon1, lat1, lon2, lat2 = map(math.radians, (lon1, lat1, lon2, lat2))
            dlon, dlat = lon2 - lon1, lat2 - lat1
            hav = (math.sin(dlat / 2) ** 2
                   + math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2) ** 2)
            return 2 * math.asin(math.sqrt(hav))

        before = angular_distance(
            10.0, float(authalic_latitude(20.0)),
            80.0, float(authalic_latitude(-15.0)),
        )
        after = angular_distance(a.x, a.y, b.x, b.y)
        self.assertAlmostEqual(before, after, delta=1e-10)

    def test_authalic_latitude_is_finite_and_monotonic(self):
        values = authalic_latitude(np.array([-80.0, -40.0, 0.0, 40.0, 80.0]))
        self.assertTrue(np.isfinite(values).all())
        self.assertTrue(np.all(np.diff(values) > 0))
        self.assertAlmostEqual(float(authalic_latitude(0.0)), 0.0, places=12)

    def test_equal_area_projection_area_ratio_is_stable(self):
        # Equal Earth has constant area scale on its authalic sphere. Check
        # equal-sized spherical patches at several latitudes using pyproj.
        from pyproj import CRS, Transformer
        crs = CRS.from_proj4(
            f"+proj=eqearth +lon_0=0 +R={AUTHALIC_RADIUS_M} +units=m +no_defs +type=crs"
        )
        project = Transformer.from_crs("EPSG:4326", crs, always_xy=True)
        geod = Geod(a=AUTHALIC_RADIUS_M, f=0)
        ratios = []
        for lat in (-60.0, -20.0, 20.0, 60.0):
            ring = [(10.0, lat), (10.1, lat), (10.1, lat + 0.1), (10.0, lat + 0.1)]
            area, _ = geod.polygon_area_perimeter(
                [p[0] for p in ring], [p[1] for p in ring]
            )
            projected = [project.transform(*p) for p in ring]
            ratios.append(Polygon(projected).area / abs(area))
        self.assertLess(max(ratios) - min(ratios), 0.003 * np.mean(ratios))


if __name__ == "__main__":
    unittest.main()
