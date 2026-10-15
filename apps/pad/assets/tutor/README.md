# Tutoring response panel decoration

Source: user-provided Figma file Xm2tCldSMBiV64OemyXI2f, node 8273:17784.

The SVGs are the four original exported glow assets. PNGs preserve transparency and SVG root proportions at 2x, rendered with the bundled sharp/librsvg runtime. No design screenshot is used as an application asset.

| File | Figma node | SVG root size |
|---|---|---|
| glow-right | 8273:17808 | 858.4 x 248.4 |
| glow-center-left | 8273:17809 | 666.819 x 248.804 |
| glow-center | 8273:17810 | 1180.45 x 247.872 |
| glow-left | 8273:17811 | 1269.4 x 248.4 |

Runtime: AppTutorResponsePanel clips them to the top-round sheet. Their original positions are normalized against the 1280-dp reference width. Decorative assets are excluded from semantics and pointer handling. A dark-theme opacity reduction retains text contrast.

Icons use the existing Central font as requested by the user. This iteration keeps text input and send, replacing the reference's voice and camera slots with working keyboard and send controls.
