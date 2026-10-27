# Changelog

All notable changes to RegionExplorer.jl are documented here, newest first.

Every landing that adds or changes public API (an export, a keyword, a method,
or documented behaviour a dependant can call) bumps the patch digit in
`Project.toml` and adds its entry under a new heading at the top of this file.
An entry that breaks something a dependant relies on says **Breaking:** and
what to change. A package or app that calls that API states the version as its
floor, for example `[compat] RegionExplorer = "0.1.1"`, so an environment that
pins an older RegionExplorer commit is refused when it resolves instead of
failing at run time.

## 0.1.1

- `merge_features_by_key(features, key; dissolve = true)` draws each key as the
  union of its parts: borders between parts disappear, an area no part covers
  stays a hole, and islands and exclaves stay separate polygons. The union is
  GeometryOps' exact OverlayNG overlay, so the parts need not share their
  border vertices. Rings come out closed, outer counter-clockwise and holes
  clockwise (RFC 7946). The default, `dissolve = false`, still concatenates
  the parts' polygons unchanged. New dependencies: GeometryOps 0.1.47 and
  GeoInterface 1. Snag `dissolve-a-finer-089b1cdd`.

## 0.1.0

- Everything before this changelog started.
