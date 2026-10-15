# Central icons

The app uses Central round corners with radius 3 / stroke 2.
Functional pages use outlined glyphs; hub cards use official filled glyphs.
Both variants come from the same Central system.
`central_mapping.json` is the semantic inventory. The five navigation PNGs are
intentionally independent and are not replaced by this importer.

Create a separate Python environment and install `requirements.txt`. Run:

```sh
python tools/icons/import_central_icons.py --license-file /path/to/local.env
dart format apps/pad/lib/design_system/tokens/icons.dart
```

The file contains `CENTRAL_LICENSE_KEY=...`; it must remain outside the repository.
An environment variable with that name is also supported. The importer validates
the key with the official server, checks the official package SHA-512 integrity,
selects only the used geometry, expands strokes, and generates a Flutter font.
It fails on unsupported geometry and retains the official license and source hashes
in `apps/pad/assets/icons`. It does not execute the downloaded React modules.

The font is local at runtime; the app never contacts Central or includes a key.
Keep the included license. These are licensed application assets, not a public
icon library for redistribution.
