# WSM Zboriv Equal Earth

## Purpose

WSM Zboriv Equal Earth is the WSM Desktop world-overview map profile that places
Zboriv, Ternopil Oblast, Ukraine, at the visual centre of the map while retaining
the equal-area mathematics of the Equal Earth projection.

This is a named configuration of the existing Equal Earth projection, not a new
mathematical projection and not an EPSG-assigned CRS.

## Reference point

The reference point is the GeoNames feature for Zboriv (GeoNames ID 687449):

- Latitude: 49.66493° N
- Longitude: 25.14019° E
- Datum: WGS 84

Source: [GeoNames — Zboriv](https://www.geonames.org/687449/zboriv.html).

The coordinates identify the settlement reference point, not a claim that every
point within the municipal boundary is the map centre.

## Projection definition

Use the Equal Earth projection with Zboriv's longitude as the central meridian:

```text
+proj=eqearth +lon_0=25.14019 +datum=WGS84 +units=m +no_defs +type=crs
```

The canonical Equal Earth projection remains available as EPSG:8857. The WSM
profile is custom because its central meridian differs from the authority
definition; do not label the custom profile itself as EPSG:8857.

## Centre the rendered map on Zboriv

A central meridian and a viewport centre are different concepts.

1. Transform the Zboriv reference coordinate (25.14019° E, 49.66493° N) through
   the configured Equal Earth CRS.
2. Use the resulting projected coordinate as the centre of the map viewport or
   calculate the map extent symmetrically around it.
3. Keep the projection's equal-area equations unchanged.
4. Choose the map seam at the antimeridian relative to the configured central
   meridian, so the Pacific is split near the outer edges rather than cutting
   through the central European view.

Do not treat `+x_0` or `+y_0` as a substitute for viewport centring. Those
parameters apply false easting/northing to coordinates; the renderer should
centre the view using the projected reference point.

## Intended use and limitations

- Default profile for WSM world-scale overview maps and visual identity.
- Not a replacement for local projected CRSs, cadastral work, routing, or
  navigation.
- Web Mercator and suitable regional projections remain available where their
  properties better fit the task.
- The source map artwork and geographic datasets retain their own attribution
  and licence requirements.

## Implementation status

This document specifies the profile and its coordinate semantics. It does not
claim that a WSM map renderer, interactive map application, or generated
Zboriv-centred map asset has already been implemented. Those require a separate
implementation and visual validation step.
