# Вспомогательные изображения — чиби слои v2

2026-09-14. Built-in imagegen, edit mode. Вход в обоих запросах:
`../chibi_live2d_v1/mira_chibi_compact_front_v2.png` (1254×1254).
Исходная внешность не заменяется результатами генерации.

## Маска материалов

Результат: `aux_material_labels.png`.
Исходный output: `C:/Users/novos/.codex/generated_images/01a0852e-1fc2-7732-8f97-60714fa57b9d/exec-9609e316-fb6d-46fd-acc0-be53bdadfa2c.png`.

```text
Use case: precise-object-edit. Asset type: technical material segmentation mask, NOT new character art. Image 1 is the edit target: approved Mira chibi full-body front. Keep EXACT square framing, silhouette, position, face and every boundary. Repaint visible material areas in absolutely flat label colors: all blonde hair including thin flyaway strands = pure magenta #FF00FF; facial skin and ears including under eye/brow/mouth areas = pure green #00FF00, facial features absorbed into that green label; whole witch hat including trim, buckle, tip charm = pure blue #0000FF; every other body/costume/hand/boot area below head = pure red #FF0000; background = pure white #FFFFFF. No outlines, no gradients, no shading, no texture, no text. Important: preserve precise boundary between forehead bangs and facial skin, curled blonde hair and teal collar; do not simplify these silhouettes. This image will only be used to label original pixels, original artwork stays unchanged. Exactly one material mask full-body image matching input placement and aspect ratio.
```

## Скрытая основа лица

Результат: `aux_head_underpaint.png`. В слои перенесена только область головы
под исходными видимыми частями. Регенерированные одежда/тело не используются.
Исходный output: `C:/Users/novos/.codex/generated_images/01a0852e-1fc2-7732-8f97-60714fa57b9d/exec-fa9a5feb-aff6-4ea4-8a80-0397086254f8.png`.

```text
Use case: precise-object-edit. Asset type: hidden facial skin foundation for a layered chibi character. Image 1 is the approved Mira edit target. Keep exact 1254 square full-body framing, scale, face placement, upright front head, expression and all costume/body pixels. Change ONLY HEAD SKIN plate: remove the entire witch hat and all blonde hair from the head, and remove all eyes/eyebrows/nose/mouth facial marks. Show a smooth bald rounded chibi head in the SAME location, with continuous natural pale peach skin filling the forehead previously covered by bangs and both side cheek areas, complete rounded skull. Eyeless featureless face/head plate, small ears; soft same warm cel-shading with light front centre and subtle darker side edges. The bald skull crown should occupy the former hair area approximately x410..845, y282..619, eyes normally centred near y490. Do not shift jaw/chin/neck; preserve the original visible jaw at y610. Keep the clothing below collar unchanged including teal cape/gold fastener and all pose proportions. Solid white background, no text, no transparency checkerboard. This is technical underpainting behind original hair/eyes; do NOT redesign the character or add features.
```

Закрытые веки и прежняя подложка под глаза скопированы из v1 без изменений.
Их происхождение: `../chibi_layers_v1/PROMPTS.md`.

