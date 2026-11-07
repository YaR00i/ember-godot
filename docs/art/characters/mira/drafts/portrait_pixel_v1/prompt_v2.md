# Mira face v2 — simplification study

Built-in imagegen, 2026-09-13. Input: `mira_face_pixel_v1.png`.
Output: `mira_face_pixel_v2.png`. Version 1 and user Aseprite drafts preserved.
Visual check: larger hair clusters, face still recognizable; generated raster retains smooth tonal variation and irregular grid details, so it is NOT a verified native low-resolution or limited-palette asset. Needs visual approval and manual pixel adaptation before production use.

## Prompt

Use case: identity-preserve pixel-art simplification.
Image 1 is the EDIT TARGET and identity anchor: the approved close-up face study of Mira. Create one next-step simplified version, not a redesign.
Preserve the centered frontal upright head, softly rounded young face (approximately 16), calm tiny smile, round amber eyes with normal dark pupils and a restrained highlight, cream-blonde hair, bangs and cheek-covering front locks, tiny ivory collar with teal neckline, plain black background. No hat, no visible braid in front: her single braid originates centrally at the back.
Change ONLY the complexity and pixel treatment. Redraw the same recognizable face with visibly larger uniform square pixels: approximately 32 logical pixels across the entire hair silhouette and roughly 20 across the face, enlarged with nearest-neighbor appearance. This is an intermediate portrait study toward a small game sprite, not a full body or a sprite sheet.
Merge the many fine hair fragments into 6–8 coherent curved stepped locks. Preserve natural uneven bangs and front cheek locks; eliminate small detached strands, isolated pixel speckles and decorative hair texture. Hair should still feel soft and tied at the back, not a smooth helmet or new short bob. Use just four solid hair tones: pale cream light, warm blonde base, honey transition, muted warm-brown overlap shade. Skin only three solid peach tones with a broad light frontal plane and modest edge/under-bang shadows. Eyes clean compact dark upper lashes, ivory sclera and saturated amber iris, same forward gaze on both sides. Keep the expression sweet and quiet, not stern or an excited child.
All color regions must be flat solid pixel clusters. Show volume via small stepped neighboring clusters, not smooth gradients, blur, soft blending, antialiasing, dithering or noisy texture. Fewer tones, fewer clusters, clear silhouette, consistent coarse pixel grid. Do not increase realism, detail, eye sparkle or contrast of internal face shadows. No severe dark cheek stripes, pointy chin, exaggerated blush, new accessories, torso, panels, text or watermark. Output one square portrait with the complete hair silhouette visible.
