# Design reference — Eskimo eSIM (Android v3.7.3)
Captured 2026-11-12 from the connected vivo V2344 (Android 14, 720×1612, 300 dpi).
**Layout reference only:** build Triptel screens with a similar layout and flow,
in Triptel purple/white (`../Design_System.md`). Don't reuse Eskimo artwork,
mascot, copy or colours. These are internal references; don't ship them in the app.

| File | Screen | Triptel FR |
|---|---|---|
| `01-home-promo-modal.png` | First-purchase promo modal over home | FR-201 (optional promo) |
| `02-home.png` | Home: dark hero, pill CTA, floating 3-action card, promo cards, chat bubble, 3-tab nav | FR-201, FR-004 |
| `03-explore-country.png` | Explore sheet: search pill, Global card, Country/Regional toggle, popular flag chips, A–Z rows | FR-202 |
| `04-explore-regional.png` | Regional tab: globe rows + "N countries" | FR-203 |
| `05-plans-data-wheel.png` | Country plans: curved header, data wheel picker, plan-type toggle, radio plan list, Checkout CTA | FR-204 |
| `06-plans-unlimited-days.png` | Same screen in Unlimited mode: wheel over days | FR-204 (Day Pass / Unlimited) |
| `07-checkout-compatibility-dialog.png` | "Buy now, use later" dialog on an unsupported phone | FR-301 |
| `08-checkout-review.png` | Checkout: voucher row, credit toggle, breakdown, sticky total bar | FR-302–FR-305 |
| `09-rewards-cashback.png` | Balance hero card + Earned/Pending/Used stats | FR-601 |
| `10-rewards-referral.png` | Referral card: code chip + Invite, How it works / My referrals | FR-801 |
| `11-notifications.png` | Notification list (no push backend in Triptel — style only) | — |
| `12-account-top.png` | Account hero: greeting card, split stats, Invite CTA, grouped list with "Not verified" | FR-1001 |
| `13-account-settings.png` | Account lower groups: Settings, Support (Check device compatibility), About, collapsing header | FR-1001, FR-953 |
| `14-device-compatibility.png` | Compatibility result: tinted top, device chip, verdict, info box, brand chips + list | FR-951, FR-952 |
| `15-help-sheet.png` | Support bottom sheet: title, text, primary CTA, text link | FR-1104 |

Note: the device owner's name (`12-account-top.png`) and referral code (`10-rewards-referral.png`)
are blurred out; this repo is public.

## Client UI refresh reference (2026-11-17)
Unlike the Eskimo references above (layout/flow only, different brand), this one
**is** Triptel's own branding and was sent by the client as direct visual-polish
guidance -- applied project-wide, see `../Design_System.md`'s "2026-11-17 UI
refresh" section for exactly what was extracted and implemented vs. deliberately
left alone.

| File | Screen | Notes |
|---|---|---|
| `16-client-ui-refresh-reference.png` | 8-panel app mockup (Home, Dashboard, eSIM Packages, AI Recommendations, My eSIMs, Install Guide, Support, Wallet) | Palette/card/shadow/typography already matched closely; see Design_System.md for the concrete deltas applied (hero tagline, `StatusDot`, `PromoBanner`) and the ones explicitly NOT applied (AI chat assistant, Adapter Store, Compare Plans, bottom-nav relabel, per-row usage bars where the API has no live data) and why. |

## Screenbook (2026-12-07) — current design source
`Triptel_UI_UX_Screenbook.pdf` (34 pages, the client's own concept mockups)
**supersedes** the Eskimo layouts above wherever they conflict. Build against it
per `../Design_System.md` §7 and `../Functional_Requirements.md` §Q. Its people,
names, prices and numbers are illustrative — always show real API data.

| Pages | Screen | FR |
|---|---|---|
| 01 | Welcome | FR-R04 |
| 02 | Home dashboard | FR-R05 |
| 03 | Browse packages | FR-R06 |
| 04 | Package details | FR-R07 |
| 05 | Checkout | FR-R08 |
| 06 | My eSIMs | FR-R09 |
| 07 | eSIM details | FR-R10 |
| 08, 17, 18 | Install guide | FR-R11 |
| 09 | Activate eSIM (adapter) | rested |
| 10 | Wallet | FR-R12 |
| 11 | Transactions | FR-R13 |
| 12 | Refer & earn | FR-R14 |
| 13 | My Account | FR-R15 |
| 14 | Identity verification | FR-R16 |
| 15, 16, 25 | Support center / help topics / support home | FR-R17 |
| 19 | Troubleshooting | FR-R18 |
| 20 | Device compatibility | FR-R19 |
| 21 | FAQs | FR-R23 (blocked) |
| 22 | Contact support | FR-R20 |
| 23, 24, 26–31 | AI / human chat | FR-R21 |
| 32 | Conversation history | FR-R22 |
| 33, 34 | Support language, feedback | out of scope (no backend) |

Splash: `../../assets/videos/splash.mp4` (FR-G01; FR-R01's older clip was replaced 2026-12-18).
