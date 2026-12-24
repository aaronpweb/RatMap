# RatMap — Design Tokens Reference

Cached from Figma (`stHKipuWiwojaZxSSNoZKL`, node `1:44`). Flutter app (Android). All tokens live in `lib/theme/tokens.dart`. Do not hardcode hex colors in widgets. Light theme only.

## Typography
- **Sans:** `Inter` (bundled in the app so it works offline)
- **Mono:** `Geist Mono` (bundled; times and coordinates)
- `heading/page`: `20sp / 26sp`, weight `600`, tracking `-0.02em`
- `heading/section`: `16sp / 22sp`, weight `600`, tracking `-0.015em`
- `body/base`: `14sp / 21sp`, weight `400`
- `label/button`: `14sp / 18sp`, weight `600`
- `caption/status`: `12sp / 16sp`, weight `500`
- `mono/data`: `12sp / 16sp`, weight `500` (`Geist Mono`)

## Colors (Token -> Value)
- **Brand:** `brandOlive` (`#A3B565`), `brandOliveDeep` (`#56662A`), `brandOliveTint` (`#F1F4E4`), `onBrand` (`#1F2416`)
- **Surfaces:** `bgElevated` (`#FFFFFF`), `bgSurface` (`#F7F7F3`), `bgWarningTint` (`#FFFBEB`), `bgDangerTint` (`#FEF2F2`)
- **Text:** `textPrimary` (`#1F2416`), `textSecondary` (`#4A4F41`), `textMuted` (`#6B6F63`), `textWarning` (`#78350F`), `textDanger` (`#B53B39`)
- **Borders:** `borderSubtle` (`#E6E7DF`), `borderStrong` (`#D0D2C6`), `borderWarning` (`#FDE68A`), `borderDanger` (`#FECACA`)
- **Map:** `mapPath` (`#56662A`), `mapPathCasing` (`#FFFFFF`), `mapDot` (`#A3B565`), `mapDotRing` (`#1F2416`), `mapAccuracy` (`#A3B565` at 20%)
- **Status Chips:**
  - `Recording`: bg `#F1F4E4`, border `#A3B565`, text `#56662A`
  - `Still (slow)`: bg `#F7F7F3`, border `#D0D2C6`, text `#4A4F41`
  - `Paused`: bg `#FFFBEB`, border `#FDE68A`, text `#78350F`
  - `Sync failed`: bg `#FEF2F2`, border `#FECACA`, text `#B53B39`

## Radii, Spacing & Sizes
- `radiusSm: 6dp`, `radiusMd: 8dp`, `radiusFull: 999dp`
- `spaceXs: 4dp`, `spaceSm: 8dp`, `spaceMd: 12dp`, `spaceLg: 16dp`, `spaceXl: 24dp`
- `touchMin: 48dp`, `buttonHeight: 56dp`, `pathWidth: 4dp`, `dotSize: 16dp`

## Components
- **Map screen:** full-screen map, no menus or tabs.
- **Status chip:** top center, `radiusFull`, shows state and last sync.
- **Pause / Resume button:** bottom center. Pause: `brandOlive` with `onBrand`. Resume: `textPrimary` with `#FFFFFF`.
- **Notification:** title `RatMap`, text shows the current state.
