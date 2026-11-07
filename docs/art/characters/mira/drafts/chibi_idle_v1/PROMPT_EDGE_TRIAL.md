# Попытка очистки края

2026-09-14. Встроенный imagegen, edit mode; вход —
`../chibi_layers_v2/preview_open.png`.

```text
Use case: background-extraction. Image 1 is the approved Mira chibi edit target. Produce a genuinely transparent RGBA PNG cutout of exactly this existing character in exactly the same square full-body framing and placement, no black/white/checkerboard painted background. Change ONLY outside silhouette edge matting: remove the thin white halo from the pre-existing white-background anti-aliasing, preserve fine blonde flyaway hair strands as clean naturally coloured antialiased alpha edges. Keep the entire visible face, eyes, pupil size, smile, hair, hat silhouette, pose, outfit, colour palette, shading, hands and boots unchanged. Do not redraw or improve the character. The existing transparency may display black in the reference but it is background only, not a request for black background. Output same 1254x1254 square framing, single unchanged character on TRUE transparency, no text, no floor/shadow, no extra objects.
```

Результат `rejected_edge_cleanup_rgb.png` проверен: PNG colorType=2 (RGB),
1254×1254, все пиксели непрозрачные. Шахматный фон нарисован. Поэтому изображение
НЕ использовано ни для внешности Миры, ни как альфа-маска анимации.

Проба движения построена нативно Aseprite из ранее согласованных частей v2,
не из новой генерации. Белая кайма остаётся отдельной задачей.

