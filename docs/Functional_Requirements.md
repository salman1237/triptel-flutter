# Functional Requirements — Triptel User App (Flutter)
**Read when:** building a feature. Every FR maps to one `feature_list.json` item
(same ID), sized to about one session. Endpoint details live in `docs/API.md`;
screen patterns live in `docs/Design_System.md`.

Sources, in priority order: the live beta backend → the web storefront
(`D:\eSim\frontend`) → the React Native app's FR doc (`D:\eSim\Triptel-MobileApp`),
which predates eSIM Access. If they disagree, the backend wins.

**Scope: customers only (USER role).** No admin, merchant, agent or partner screens.

---

## A. App shell & bootstrap
- **FR-001 Theme & design system.** Triptel purple/white theme tokens, typography,
  the shared components listed in `Design_System.md` §4. No screen ships with ad-hoc colours.
- **FR-002 Bootstrap.** On launch: `GET /settings/public`, `/settings/rates`,
  `/settings/languages`; cache for offline start; splash while loading.
- **FR-003 Maintenance gate.** `maintenance_mode == true` → blocking screen with
  support contacts and a retry button.
- **FR-004 Bottom navigation.** *(Superseded by FR-R03: 5 tabs with Support.)* 4 tabs: **Home · My eSIMs · Wallet · Account**
  (Eskimo uses 3; Triptel needs My eSIMs as a first-class tab). Refer lives inside
  Wallet/Account; Support inside Account.
- **FR-005 Currency display & switcher.** Convert EUR → selected currency with rates;
  pill switcher in headers (Eskimo "USD $" pill). Persist via `PUT /auth/me/preferences`
  when signed in, locally otherwise.
- **FR-006 Language switcher & RTL.** Admin-controlled languages, translations from
  `/settings/translations/{code}`, RTL for `is_rtl`.
- **FR-007 Deep links.** `triptel://payment-callback?...` (payments) and incoming
  `https://triptel.co/track/<token>` / `?ref=CODE` links (best effort; universal
  links need backend `.well-known` files — logged gap).

## B. Auth & account access
- **FR-101 Register.** Email, username, password (≥ 8), optional phone/full name,
  optional referral code (pre-filled from a ref link, live-validated, FR-803).
- **FR-102 Login.** Email-or-username + password. Persist `must_change_password`.
- **FR-103 Google Sign-In.** ID token with `serverClientId = /settings/public.google_client_id`
  → `POST /auth/google`. Needs an Android OAuth client for `co.triptel.app` + SHA-1 (user action).
- **FR-104 Forgot / reset password.** Request link in-app; the email link opens the
  web reset page (no app link infra) — say so on screen.
- **FR-105 Forced password change.** `must_change_password` or the 403 "set your own
  password" → Set Password screen. Doesn't block viewing My eSIMs.
- **FR-106 Resume purchase after auth.** Persist `{productId, discountCode}` before
  sending a guest to login; resume checkout after login/register/Google.
- **FR-107 Session restore.** Token in secure storage → `GET /auth/me`; 401 → login.
- **FR-108 Sign out.** Delete token + cached user data.
- **FR-109 Suspended account screen.** On 403 "Account suspended".

## C. Discover
- **FR-201 Home.** Hero (Eskimo dark-hero pattern, Triptel deep purple), "Find your
  destination" search entry, quick actions (Buy data · My eSIMs · Top up), promo cards
  (referral, compatibility check), popular destinations (`popular_only=true`).
  Signed-in users with an active eSIM see a usage summary card instead of the empty hero.
  *(Superseded by FR-R05 Home v2, 2026-12-07: no dark hero or quick actions; the
  usage card sits under the greeting; the compatibility promo is on the Support tab.)*
- **FR-202 Destination search sheet.** Full-height sheet: search pill (debounced
  `GET /catalog/countries?search=`), **Country | Regional** segmented toggle
  (`region == "Regional"`), popular chips with round flags, A–Z sectioned list.
  *(Superseded by FR-R06 Browse, 2026-12-07: a full screen `/browse` replaced the
  sheet; FR-202b's featured card became FR-R05's Home banner.)*
- **FR-203 Regional list.** Globe icon rows, name, "N countries" link → coverage list sheet.
- **FR-204 Destination plans screen.** `GET /catalog/destinations/{slug}`. Curved
  purple header (flag, name, currency pill). Plan-type toggle **Data · Day Pass ·
  Unlimited** (only types that exist). Wheel picker over data sizes (fixed) or days
  (Day Pass/Unlimited). Below: radio list of matching plans (title, validity,
  per-day label, coverage, price), "Recommended" badge for `is_featured`, sticky
  **Continue** CTA.
- **FR-205 Plan detail / coverage sheet.** Coverage countries for regional plans,
  plan facts (validity starts on install, hotspot, data type), disambiguating title.
  *(2026-12-07, FR-R07: the hotspot fact was removed because the API doesn't say
  whether tethering is allowed; the sheet shows the validity instead.)*
- **FR-206 Shareable destination.** Share `https://triptel.co/explore/<slug>`.

## D. Checkout
State machine (port of web `PackageBrowser.tsx`):
`compat-check → review → (auth) → choose-payment → working | redirecting → success | preparing | error`.
- **FR-301 Pre-checkout compatibility gate.** Run FR-950; if not supported show the
  "Buy now, use later" dialog (Continue · View supported devices · Cancel); if
  unknown, a softer note. Never hard-blocks purchase.
- **FR-302 Checkout review screen.** Plan header, voucher row (opens code entry),
  price breakdown card (subtotal, discount, total), sticky total bar with
  "You save …", "Continue to payment" CTA.
- **FR-303 Discount code — guest estimate.** `POST /discounts/check`; scoped codes say
  "confirmed after sign-in".
- **FR-304 Discount code — authoritative.** `POST /discounts/preview` before charging;
  invalid → show `reason`, keep the user on review.
- **FR-305 Payment method chooser.** Bottom sheet: Wallet (shows balance & balance
  after) vs ShurjoPay. Wallet offered only if DEFAULT+REWARD ≥ total; otherwise go
  straight to ShurjoPay.
- **FR-306 Wallet checkout.** `POST /orders/checkout` → poll `GET /orders/{id}`
  (Rules: PROCESSING is not failure).
- **FR-307 ShurjoPay checkout.** `order-initiate` with `mobile:true` → WebView →
  `triptel://payment-callback` → poll the order.
- **FR-308 Provisioning progress.** Step list "Payment confirmed → Reserving your
  eSIM → Preparing QR"; then success.
- **FR-309 Still-preparing state.** After the poll window: "We're still setting up
  your eSIM — it will appear in My eSIMs and arrive by email." Not an error.
- **FR-310 Purchase success.** QR (FR-401), 1-tap install (gated by FR-950), copy
  codes, "Go to My eSIMs".
- **FR-311 Purchase failure.** Only on explicit `FAILED`; states the refund to wallet.

## E. My eSIMs
- **FR-401 eSIM QR component.** Error correction **H**, logo 22 % width on a white
  circular disc, app mark (not wordmark). Matches web `EsimQr.tsx` / backend `qr_branding.py`.
- **FR-402 My eSIMs list.** Cards (`GET /orders/my-esims`): plan title, status chip,
  data/validity, "starts on install" or expiry; pull to refresh; empty state → explore.
  Include "Bought for me" vs "Bought by me" (`is_beneficiary`).
- **FR-403 eSIM detail — usage.** `GET /esims/{id}/status`: usage ring/bar
  (allowance incl. top-ups; none for unlimited), remaining, validity countdown or
  "starts on install" note, status label, telemetry-stale banner, manual refresh
  (`POST /refresh`, 30 s cooldown).
- **FR-404 eSIM detail — install.** QR reveal, 1-tap install (iOS 17.4+/Android),
  manual SM-DP+ + matching ID + LPA (copy), "install only once" warning, link to
  setup guide. Install hidden on unsupported handsets (FR-950) with explanation.
- **FR-405 eSIM detail — lifecycle status.** Banners for `SUSPENDED`, `REVOKED`,
  `CANCELLED`, `EXPIRED`; disable install and top-up for them.
- **FR-406 eSIM detail — history.** Daily breakdown & install history when present (VivaPe).
- **FR-407 Top-up options.** `GET /esims/{id}/topup-options`; section hidden when empty.
- **FR-408 Top-up purchase.** Same chooser as FR-305: wallet `POST /esims/{id}/topup`,
  or ShurjoPay `esim-topup-initiate` → WebView → intercept
  `.../my-esims/<id>?topup=` → reload status.
- **FR-409 Share / receipt.** Share tracking link (`share_url`) via share sheet;
  printable/shareable receipt as PDF/image (order no, ICCID, QR, plan, price).
- **FR-410 Get help for this eSIM.** "Report a problem" → new ticket prefilled with
  category ESIM and `order_id`.

## F. Public tracking
- **FR-501 Track without login.** Open a `/track/<token>` link or paste it →
  `GET /esims/public/{token}`; read-only detail view; invalid → error + Support.

## G. Wallet
- **FR-601 Wallet overview.** Balance hero card (Eskimo Rewards card style):
  Main balance (DEFAULT), Reward credit (REWARD, "not withdrawable"),
  Commission only if > 0; actions Top up · Withdraw · Refer.
- **FR-602 Transaction history.** `GET /wallets/ledger` with filter by wallet type,
  human labels for `reference_type`, credit/debit colouring.
  *(2026-12-07, FR-R13: the wallet-type filter is superseded by entry-type chips;
  see DECISIONS.md.)*
- **FR-603 Top up via ShurjoPay.** Amount in the user's currency, presets + custom,
  EUR limits from settings; WebView → intercept `.../wallet?topup=` → reload wallets.
- **FR-604 Manual deposit.** Choose a configured method (shows account name/number,
  instructions, Bangla QR image), amount + currency + transaction ID →
  `POST /wallets/manual-deposit`; "pending admin approval" result.
- **FR-605 Top-up result states.** Success / failed / cancelled with reason.

## H. Withdrawals
- **FR-701 Payout accounts.** List, add (bank/mobile), set default, delete (max 5).
- **FR-702 Withdrawal request.** Config + blockers, amount with fee/net preview,
  account, category, note.
- **FR-703 Withdrawal history.** Status chips, cancel while pending.
- **FR-704 Withdrawal receipt.** Reference, amounts, frozen rate, payout, account line; share.

## I. Referrals
- **FR-801 Refer & earn screen.** Eskimo "Free data" card pattern: code chip + Invite
  (share `share_url`), how it works (event amounts), stats (reward balance, total
  earned, people joined), referred people and rewards list.
- **FR-802 Claim a referrer.** Visible while `can_claim`; `POST /referrals/claim`.
- **FR-803 Referral pre-fill.** From `?ref=CODE` links; `GET /referrals/validate` shows
  "Invited by @user, you get X".

## J. Handset compatibility (requested feature)
- **FR-950 Detect handset eSIM support.** Native channel `co.triptel.app/esim`:
  Android `FEATURE_TELEPHONY_EUICC` + `EuiccManager.isEnabled()` (API 28+),
  brand/model; iOS `CTCellularPlanProvisioning.supportsEmbeddedSIM` (16+) /
  `supportsCellularPlan()`, machine identifier → marketing name map. Verdict:
  **supported / not supported / unknown** (unknown = old OS, API error, or feature
  present but disabled/locked). Decision logic in pure Dart, unit-tested.
- **FR-951 Compatibility result screen.** Eskimo pattern: result-tinted header
  (green / red / amber), device chip ("vivo V2344"), verdict, explanation, carrier-
  lock info box, "View supported devices".
- **FR-952 Supported devices list.** Curated list by brand (Apple · Samsung ·
  Google · Other) ported from web `guides/compatible-phones`, searchable; `*#06#`
  EID check tip; settings-path fallback per OS.
- **FR-953 Compatibility everywhere it matters.** Home promo card, Account → "Check
  device compatibility", checkout gate (FR-301), install gating (FR-404/FR-310).
  *(2026-12-07, FR-R03/FR-R05: the promo card and the devices row live on the
  Support tab now, not Home/Account. FR-R17: both became the Support tab's
  "Device compatibility" tile → /compatibility; the card widget is gone.)*
  Cache the verdict per app session.

## K. Guides & help
- **FR-901 eSIM setup guide.** iOS/Android steps, install-once warning,
  troubleshooting checklist (port of web `guides/esim-setup-guide`).
- **FR-902 "New to eSIM?" sheet.** Short explainer + links to guide, compatibility, support.

## L. Account & KYC
- **FR-1001 Account screen.** Eskimo Account pattern: greeting card (name, wallet
  balance, reward credit), Invite CTA; groups **Account** (Profile, Identity
  verification status), **Settings** (Language, Currency), **Support** (Check device
  compatibility, Setup guide, Help/Support tickets, Track an eSIM), **About**
  (legal docs, version), Sign out.
- **FR-1002 Profile.** Avatar, name, username, email + verified badge, Google badge,
  phone edit (`PUT /auth/me/preferences`), change password.
- **FR-1003 KYC.** `GET /kyc/me` status (none/pending/approved/rejected+reason);
  submit NID number + front (required) + back photo.

## M. Support
- **FR-1101 Ticket list.** Reference, subject, status chip, last activity.
- **FR-1102 New ticket.** Category (no PARTNER), subject, body, optional eSIM link,
  up to 5 attachments ≤ 5 MB.
- **FR-1103 Ticket thread.** Messages (You/Support), attachments via authenticated
  download, reply with files, close, resolved banner.
- **FR-1104 Contact shortcuts.** WhatsApp / phone / email from public settings (hidden if null).

## N. Legal
- **FR-1201 Legal documents.** List + reader (markdown-lite).

## O. Real-time support chat — unblocked 2026-11-19
Was blocked on web shipping the chat backend first; all of it
(FR-C101–C107, FR-C201–C206, FR-C301/C302) is now built and confirmed
**genuinely live** on `beta.triptel.co` — not just "deployed," actually
proven end-to-end with a real connect + a real broadcast received by a
real second socket (see `D:\eSim\claude-progress.md`'s 2026-11-18
entries, especially "Real production bug" — the first live check found
WS connect/auth worked but broadcast delivery silently didn't, root-
caused to a datetime-serialization bug, fixed and reverified live
before this was called done). `docs/API.md`'s §12 WS section now
documents the real, exercised contract — read that before FR-C901,
not this paragraph. Replaces FR-1101–1103 above with a live version
(same `SupportTicket`/`SupportMessage` backend, not a new system).
- **FR-C901 WS client wiring.** `wss://.../ws/support/tickets/{id}?token=`,
  reconnect with backoff, falls back to the existing REST fetch while
  disconnected. See `D:\eSim\docs\Rules.md` — WS auth is `?token=`, never a
  header (mobile WS clients can set headers, but match the web contract
  exactly rather than diverging).
- **FR-C902 Live thread screen.** Avatars (`author_avatar_url`), typing
  indicator (animated dots, never persisted — matches web), auto-scroll.
- **FR-C903 Share an order or package.** Picker over the user's own
  `GET /orders/my-esims`-backed orders or the catalog; sends
  `shared_order_id`/`shared_product_id`; renders a rich card.
- **FR-C904 Home "Chat with Support" button.** Visible on Home (FR-201),
  opens FR-C902's thread (new ticket if none open). *(2026-12-07, FR-R05: the
  button lives on the Support tab, same behaviour.)*

### O2. Support chat v2 — fix, AI assistant, package cards, guest chat (added 2026-12-06)
The web backend shipped, **live on beta and verified there**: an AI
assistant that answers in the thread (finds packages, reads the
customer's own orders, hands off to staff), multi-package card
messages, and guest (signed-out) chat. Backend source of truth:
`D:\eSim\docs\Functional_Requirements.md` §H/§I/§I.2, `D:\eSim\docs\Rules.md`.
The exact contract is in `docs/API.md` §12 — read that before coding,
not this summary. Build in this order (FR-C905 is a live bug):

- **FR-C905 Fix: "Chat with Support" fails when no ticket is open.**
  Confirmed live on beta 2026-12-06: `_openSupportChat`
  (`home_screen.dart`) creates the ticket with `body: ''`, and the
  backend answers **400 "Write a message or attach a file."** — so any
  customer without an open ticket gets an error instead of a chat. Fix:
  open the thread screen in a compose-first "new chat" state with no
  ticket yet; the customer's first send creates it (`POST
  /support/tickets`, `subject` = the first line of the message cut to
  60 chars, or "Chat with Support" when that's under 3 chars; `body` =
  the message, never empty) and the screen then continues as the live
  thread for the new id. A customer who already has an open ticket still
  lands on it directly. Test must fail against the old empty-body call.
- **FR-C906 AI assistant messages.** `SupportMessage` gains
  `senderType` (`sender_type`: `CUSTOMER`|`STAFF`|`AI`; default
  `CUSTOMER` when absent). An AI message renders on the support side
  (same side as staff), author "AI Assistant", with a visible "AI" badge
  and its own bubble colour — **never identical to a staff reply**
  (backend Rules.md trust rule). Add the colour as a theme token (no raw
  colours). A body that is exactly `"(attachment only)"` is never shown
  as text (card-only messages). The AI's reply arrives over the ticket
  WebSocket a few seconds after the customer's message, preceded by
  `typing` events `from:"staff"` — the existing indicator covers it;
  don't add polling. The AI may post several messages in a row (e.g.
  up to 5 order cards) — each renders with FR-C903's existing order card.
- **FR-C907 Package lists + Buy Now from chat.** `SupportMessage` gains
  `sharedProducts` (`shared_products`, `[]` default); `SharedProduct`
  gains `countryName` (`country_name`, nullable). A
  `message_type: "PRODUCT_LIST"` message renders its body text, then its
  cards inside the bubble: the first 5, then "Show all N" / "Show fewer".
  **Every** package card (PRODUCT_LIST items and the existing
  PRODUCT_SHARE card) gets a **Buy now** button: `catalogApi.getProduct(id)`
  → `/checkout/review` with `CheckoutReviewArgs(product, countryName)`,
  exactly as `DestinationPlansScreen._goToCheckout` does; signed-out goes
  through the existing `pendingPurchaseProvider` + login resume. Card tap
  (outside the button) keeps opening `/explore/{country_slug}`. Prices
  stay EUR, formatted with `formatMoney` like the current card.
- **FR-C908 Guest (signed-out) chat.** Mirrors web FR-C401–C406. A
  signed-out user opening support chat gets guest mode instead of a login
  wall: `POST /support/guest/session` once → `guest_token`, stored in
  `flutter_secure_storage` (it is bearer-equivalent for its tickets — same
  handling as the JWT, never logged), plus the one active guest ticket id.
  Compose-first like FR-C905 → `POST /support/guest/tickets` (multipart:
  `guest_token`, `subject`, `body`, `category`, optional `guest_email`);
  replies `POST /support/guest/tickets/{id}/messages`; load `GET
  /support/guest/tickets/{id}?guest_token=`; live updates on the same
  ticket WebSocket with `?token=<guest_token>`. The guest token travels in
  the form/query only — never an `Authorization` header (only `ApiClient`
  adds that, and only for the JWT). Guests can share a package but not an
  order (hide the order tab in the share picker for guests; the backend
  refuses it anyway). An "email (optional)" field on the first message.
- **FR-C909 Move the guest chat into the account on sign-in.** In
  `navigateAfterAuth` (the one post-auth hook — login, register, Google
  all pass through it): if a guest token is stored, `POST
  /support/guest/claim` (authed, multipart `guest_token`) fire-and-forget —
  never block or fail sign-in on it — then clear the guest token and
  ticket id either way. The claimed conversation then shows up in the
  normal ticket list / Home chat button.

## P. eSIM adapter — write a profile to a USB CCID reader (added 2026-11-19, awaiting go-ahead)
**Why:** a traveller whose phone has no eUICC (e.g. the vivo test device)
can still use a Triptel plan by writing the profile to a **removable eSIM
card inside a USB smart-card (CCID) reader/adapter**. The user asked for
two tiers from `docs/OpenEUICC_Reference.md`: the pure-Dart pieces and the
native USB + profile-download engine. Read that reference doc and
`DECISIONS.md`'s 2026-11-19 "eSIM adapter" entry before any FR here.

**The model is EasyEUICC (unprivileged), never OpenEUICC.** This app can't
manage the phone's *internal* eSIM (privileged permissions Google never
grants a normal app), so every FR below talks only to a chip behind a USB
CCID reader. **Android only**: iOS hides every entry point (no USB CCID
access for a third-party Flutter app). **No backend changes needed**: the
activation code comes from data this app already gets (`lpa_string`,
`smdp_address`, `matching_id`, API.md §7–8).

**Gates (all must be cleared by the user before the loop starts this
section; tracked as `blocked` in `feature_list.json`):**
1. **Go-ahead.** The user asked to review this scoping first.
2. **License (ask before deciding).** lpac isn't one license: its `src/`
   and `driver/` are **AGPL-3.0-only**; only its `euicc/` core library is
   **LGPL-2.1-only OR a commercial ESTKME license** (per lpac's
   `REUSE.toml`). The plan links **only `euicc/`** as a separate shared
   library, with this app's own APDU and HTTP drivers (no AGPL code). The
   user confirms this, or chooses the commercial license.
3. **Hardware** (FR-L910 onward): a CCID USB reader, a removable eUICC
   card (e.g. 9eSIM/eSTK.me class), and a test phone with USB host/OTG
   (`pm has-feature android.hardware.usb.host`). The phone is covered: the
   Pinehurst test device reports USB host = true (2026-11-19). Still needed:
   the reader and the card.
4. **Test profile** (FR-L917): a free/test activation code. Downloading a
   real Triptel order's profile uses up that code (real money), so it
   needs an explicit OK per CLAUDE.md.

### P1. Pure Dart, no native work, testable now
- **FR-L901 Activation-code parser.** Pure Dart `ActivationCode` value type
  + `parseActivationCode(String)` for SGP.22's
  `LPA:1$<smdp-address>$<matching-id>[$<smdp-oid>[$<conf-code-required>]]`
  (`$`-delimited; `1` = format version; empty matching ID allowed; flag
  `1` means a confirmation code is required). Also accepts the
  lowercase `lpa:` URI form, the string wrapped in a URL query parameter
  (e.g. Android's `esimsetup.android.com/...?carddata=<urlencoded>`),
  and surrounding whitespace. Returns a typed error (not a throw) for
  wrong prefix/version, a missing/invalid SM-DP+ host, or too many fields.
  `toLpaString()` round-trips. Also builds one from this app's own data
  (`lpa_string`, else `smdp_address` + `matching_id`). Unit tests only.
- **FR-L902 Activation-code input.** One screen, four sources, all feeding
  FR-L901's parser: (a) live QR camera scan, (b) decode a QR from a
  gallery image (existing `image_picker`), (c) paste from clipboard,
  (d) manual form (SM-DP+ address, matching ID, optional confirmation
  code). Shows a parsed, masked preview ("smdp.io · ABC…") and the
  "confirmation code required" hint. New dependency `mobile_scanner`
  (camera + image decode), pinned to a version supporting Flutter 3.27 /
  Dart 3.6 and recorded in DECISIONS.md. Camera permission denial is a
  normal state with a path to the other three sources. Widget tests with
  a faked scanner seam; device screenshot of the screen.

### P0. OMAPI removable-SE spike (added 2026-11-19, pivot — see DECISIONS.md)
- **FR-L905 OMAPI ARA-M access probe.** The user has a removable eUICC card
  already in a test phone's physical SIM tray (not a USB CCID reader) and
  asked to proceed on that path. §1.2 of `docs/OpenEUICC_Reference.md` is
  explicit that this only works if the *card's own* ARA-M access-control
  list grants *this app's* signing certificate hash — not something
  configurable from this repo, and not guessable without a real device.
  FR-L905 is the cheap, reversible way to get a real answer: a minimal
  Kotlin `OmapiProbe` (new `android.se.omapi.SEService` → list readers →
  the UICC reader → `openSession()` → `openLogicalChannel(ISD-R AID)`)
  behind a new MethodChannel `co.triptel.app/omapi`, with a tiny Dart
  diagnostic screen that shows the raw result (API available?, reader
  names, channel opened or denied, raw error). API 28+ only (guarded);
  below that, reports `omapi_requires_api28` rather than crashing. No
  permission needed beyond what OMAPI itself requires on stock Android.
  **This FR's own result decides what happens next**, not a judgment call:
  - **Channel opens** → the ARA-M allows us. FR-L910–L913 get rewritten
    from USB-CCID framing to OMAPI (`Reader`/`Session`/`Channel` replace
    `UsbManager`/`UsbDeviceConnection`; no CCID bulk-transfer protocol
    needed at all — OMAPI already speaks APDU). FR-L914 onward (lpac
    `euicc/`, profile list/download/manage) are transport-agnostic per
    the reference doc's §1.4 `EuiccChannel` abstraction and apply either
    way with no changes.
  - **`ara_m_denied`/`SecurityException`** → confirmed dead end for *this*
    card with *this* app's certificate. Falls back to the originally
    scoped USB-CCID path (gate 3: still needs an actual reader).
  - **No UICC reader / no SE present** → this phone+slot combination
    doesn't expose what was expected; report findings, no silent retry.
  Device evidence (the raw probe result, screenshotted) is the whole
  point of this FR — there's nothing to unit-test beyond the Dart
  result-parsing, which still gets a test with a faked channel.
  **Result, confirmed live 2026-11-19: `ara_m_denied`** (real
  `AccessControlException`, see DECISIONS.md) — the Pinehurst test
  phone's in-tray card's ARA-M does not list this app's certificate.
  The in-tray path is a confirmed dead end for this specific card; P2
  (USB-CCID) is the live path again, still gated on a real reader.
- **FR-L906 `lpa:` deep-link handoff.** No OMAPI/ARA-M access needed at
  all — SGP.22's `lpa:` scheme (FR-L901 §2.2, FR-L902) is a standard
  Android deep link; any LPA app (EasyEUICC, 9eSIM's NekokoLPA, JMP SIM
  Manager, …) can register as its handler, and does. Triptel can build
  the real activation-code URI from an order's own data
  (`buildActivationCodeFromOrderData` + `ActivationCode.toLpaString()`,
  both already built for FR-L901) and hand it to
  `Intent.ACTION_VIEW` via the existing `urlLauncherProvider` seam
  (same one FR-404's 1-tap install button already uses for
  `esimsetup.{apple,android}.com` links) — the already-installed,
  already-ARA-M-trusted app does the actual card write. One
  `AndroidManifest.xml` change: a `<queries>` entry for the `lpa`
  scheme (Android 11+ package-visibility rule — without it,
  `launchUrl`/`canLaunchUrl` can't see a real handler even when one is
  installed). No native Kotlin code, no NDK, no `lpac`, no license
  question. **Confirmed live 2026-11-19** that this device's resolver
  already points `lpa:` at an installed handler (`adb shell pm
  resolve-activity -a android.intent.action.VIEW -d
  'lpa:1$...'` → `isDefault=true`); both NekokoLPA and JMP SIM Manager
  independently opened the same real card through it (DECISIONS.md).
  On "My eSIM" detail (FR-404), a secondary button next to the 1-tap
  install button ("Install to a removable eSIM adapter" or similar);
  if `launchUrl` returns `false` (no handler installed), a clear
  message explains that an eSIM-manager app is needed, not a silent
  failure. This is a second, equally ARA-M-independent path alongside
  P2's native USB-CCID engine below — much less engineering, but
  depends on *some* compatible app being on the user's phone, and
  Triptel doesn't own the install UX once handed off. Both may ship;
  neither replaces the other. Widget tests with a faked
  `urlLauncherProvider` (no real Intent in tests, same pattern as
  FR-404's own install-button tests); device evidence on a real phone
  with a real handler installed.

### P2. Native engine (Android): USB CCID transport + profile operations
**Confirmed live (2026-11-19): FR-L905 came back `ara_m_denied`** — the
in-tray card doesn't grant this app access, so FR-L910–FR-L913 stay as
written below (USB CCID, not OMAPI) and remain gated on gate 3: an
actual USB CCID reader, which the Pinehurst test phone's SIM tray does
not substitute for.
- **FR-L910 Reader detection & hot-plug.** Kotlin in the app module:
  enumerate `UsbManager.deviceList`, keep devices with an interface of
  class `USB_CLASS_CSCID` (0x0B); register attach/detach receivers while
  the app is foregrounded (no manifest auto-launch). EventChannel
  `co.triptel.app/ccid/readers` streams `[{id, name, vendorId, productId,
  hasPermission}]`. Dart: `CcidReader` model, `ccidReadersProvider`
  (stream), empty/unsupported states (iOS, or no USB host feature).
  Dart tests via a faked channel; device evidence needs a real reader.
- **FR-L911 USB permission.** `requestPermission(device, PendingIntent)`
  with an app-private broadcast action; the Dart result is
  granted | denied | detached-meanwhile. A denial can be retried and
  never crashes.
- **FR-L912 CCID transceiver.** USB-CCID (rev 1.0) over bulk endpoints:
  `PC_to_RDR_IccPowerOn` (voltage fallback 5V → 3V → 1.8V),
  ISO/IEC 7816-3 ATR parsing, T=0/T=1 selection
  (`PC_to_RDR_SetParameters`), `PC_to_RDR_XfrBlock` with sequence
  numbers, slot-status/error mapping, and a TPDU-mode quirk list. All
  bulk I/O off the main thread. JVM unit tests on the framing and ATR
  parser with recorded byte transcripts (no hardware needed).
- **FR-L913 APDU layer.** `MANAGE CHANNEL` open/close, `SELECT` ISD-R by
  AID, Terminal Capabilities, response chaining (`61xx` → `GET
  RESPONSE`; `6Cxx` → resend with corrected Le). Exposed to the euicc
  library as its APDU interface (FR-L914). JVM unit tests with recorded
  transcripts.
- **FR-L914 euicc library integration.** Vendor lpac's `euicc/` (LGPL)
  under `third_party/lpac-euicc/` with its license files, build it with
  the NDK via **`ndk-build`** (`externalNativeBuild { ndkBuild {...} }`
  + a `.mk` file — not CMake; confirmed against a real, shipping
  reference implementation, `gitea.angry.im/jmp-sim/jmp-sim-manager`'s
  `libs/lpac-jni`, see DECISIONS.md's 2026-11-19 entry) as a separate
  shared library for `arm64-v8a`, `armeabi-v7a` and `x86_64`, and write
  the app's own JNI glue for **its own** APDU driver (→ FR-L913) and
  HTTPS driver (Kotlin `HttpsURLConnection`; TLS validated, no
  cleartext) — exactly that reference's own pattern: its `.mk` compiles
  only `euicc/*.c` + `cjson-ext/*.c` into the `.so`, never the AGPL
  `src/`/`driver/` files its submodule checkout also contains but never
  builds. No AGPL `src/` or `driver/` code here either. **The first
  step is a spike** that confirms the library's real driver-interface
  shape and API from its headers before any glue is written (that
  reference's `lpac-jni.c`/`lpac-jni.h` is a second, independent source
  to check the shape against, not just `euicc/`'s own headers). Done =
  a real EID read from a real card.
- **FR-L915 Adapter screen + chip info.** New screen (Account → "eSIM
  adapter (USB)", Android only): connected reader, permission CTA, EID
  (masked, tap to reveal/copy; never sent to any API), EuiccInfo2
  summary (free memory, SGP.22 version), with empty, error and
  "unplugged mid-read" states.
- **FR-L916 List profiles on the card.** ICCID (masked), provider,
  profile name/nickname, enabled/disabled, profile class. Refreshes
  after every mutation (FR-L917–L920).
- **FR-L917 Download a profile (SGP.22 ES9+).** Input = an
  `ActivationCode` from FR-L902, plus a confirmation code when the flag
  requires it. An explicit "This uses up the activation code" confirm
  step, then a progress screen driven by the library's download states,
  with the screen kept awake and a cancel option only before the
  point of no return. Failures go through a pure-Dart error-mapping table
  (raw SGP.22/library code → plain message; unknown codes fall back to a
  generic message + the raw code for support). IMEI is not sent. Tested
  with a faked engine; real-card evidence uses a test profile (gate 4).
- **FR-L918 Enable / disable a profile.** One enabled profile at a time,
  per SGP.22; disabling the active one asks for confirmation. Uses the
  library's refresh flag; the list re-reads afterwards.
- **FR-L919 Delete a profile.** Destructive and irreversible, so a typed
  confirmation; an enabled profile has to be disabled first (or the
  library's own error is shown verbatim through the mapping table).
- **FR-L920 Nickname a profile.** Local on-card metadata only, length-
  validated; never sent to Triptel.
- **FR-L921 SGP.22 notifications.** List pending notifications (seq
  number, operation, SM-DP+), send one or all, discard with confirmation.
  Auto-send right after FR-L917–L919 operations when online; queue
  otherwise and show a badge on the adapter screen. Required for spec
  correctness: carriers use them to confirm provisioning.
- **FR-L922 Triptel integration.** On My eSIM detail (FR-403/404), an
  "Install to USB adapter" action appears only when a reader is
  connected and the eSIM's lifecycle allows install (Rules.md: not
  SUSPENDED/REVOKED/CANCELLED/EXPIRED). It pre-fills FR-L917 with that
  eSIM's real activation code (FR-L901's builder) and the same
  use-it-up confirmation.

**Out of scope for P (documented so it isn't re-proposed):** the phone's
internal eSIM (OMAPI, privileged); removable eSIMs in the phone's own SIM
tray (only works if the chip vendor allowlists this app's certificate —
not plannable); registering as Android's `EUICC_UI`/`EuiccService`;
multiple chips/ISD-Rs at once; eUICC memory reset (destructive, test-lab
only); iOS; the `lpa:` deep-link handler (Android's own LPA owns that
scheme).

---

## Q. Screenbook redesign (added 2026-12-07)
**Why:** the client sent a 34-page UI/UX screenbook
(`docs/design-reference/Triptel_UI_UX_Screenbook.pdf`, "concept mockup,
illustrative content") and a branded splash video
(`assets/branding/splash_screen.mp4`, 4.5 s, 720×1560, H.264, no audio), and
asked for the app's screens and widgets to be redesigned to match. The
screenbook **supersedes** the Eskimo-derived patterns in
`Design_System.md` §2/§5 wherever they conflict (see §7 there).

**Rules still win over the mockups.** Every name, number, price, status and
contact comes from the real API. Mockup copy that asserts a fact the API
doesn't back is **omitted, not faked**: bonus/top-up promo banners, carrier
network names and hotspot support on package pages, a fixed "$2.00" referral
reward, sample phone numbers, a per-row data-usage bar on My eSIMs, 8 chat
languages, star ratings. Marketing headlines that state no fact ("Travel
Anywhere. Stay Connected.", "Need help? We're here 24/7") are the client's own
copy and are used verbatim.

**Illustrations** are composed in code from icons and token shapes
(`SpotIllustration`): the PDF's embedded art is ~220 px per whole phone screen,
unusable on a 1080 px device, and Design_System.md §6 forbids third-party art.

**Rested (user, 2026-12-07):** adapter / SIM-manager screens — p09 "Activate
eSIM" (scan/paste an activation code) and p20's "Use a Triptel eSIM Adapter"
row. Existing adapter entry points stay where they are, unstyled.

Page refs (pNN) are screenbook pages. Build in this order:

- **FR-R01 Video splash.** *(Clip and fit superseded by FR-G01, 2026-12-18.)* `splash_screen.mp4` plays centred at its own aspect
  ratio on a white surface (the clip's background is white, so nothing is
  cropped and there's no visible letterbox), muted, once, on cold start. The app moves on when **both** the video has
  finished **and** bootstrap (FR-002) has resolved — whichever is later. If the
  video can't initialise, fall back to the static logo splash with no added
  delay. Android launch theme uses the video's first-frame colour so there's no
  white flash. New dependency `video_player` (DECISIONS.md).
- **FR-R02 Design system v2.** Tokens + shared widgets the screenbook needs, in
  `core/widgets/`, each with a widget test: gradient primary `PillButton`;
  `FilterChips` (selected chip filled `primary`, white label — p03/p06/p11);
  `GradientBanner` (p02); `CategoryTile` (tinted icon square + label, p02/p15);
  `DestinationCard` (flag, name, optional "From" price, p02); `SectionHeader`
  (title + "See All"); `IconTileRow` (tinted icon square, title, subtitle,
  chevron — p10/p13/p16/p22); `StepIndicator` (numbered stepper with labels,
  p08/p18); `SpotIllustration` (composed icon art). Design_System.md §7.
- **FR-R03 Navigation v2.** Five tabs **Home · My eSIMs · Wallet · Support ·
  Account** (p15/p25 — the screenbook's support pages add Support as a tab;
  the earlier pages show four because they predate it). The Support tab hosts
  FR-R17; Support/help rows leave Account.
- **FR-R04 Welcome (p01).** *(Superseded by FR-G02, 2026-12-18: a video welcome on every signed-out launch.)* First launch only: 3 swipeable slides (logo,
  headline, subtitle, illustration, page dots) with "Get Started" on every
  slide (as on p01, so no separate Skip) → Home. Copy is the screenbook's own
  (p01, p17, p25). Persisted locally, never shown twice; only a cold start
  landing on Home redirects to it, so a deep link (`/track`) opens straight
  through.
- **FR-R05 Home v2 (p02).** Logo row with the currency pill (FR-005) on the
  right (no bell — no notifications backend). Greeting "Hi, {first name} 👋"
  from `/auth/me` (`full_name`, else `username`), "Hi there 👋" signed out;
  "Where are you traveling next?"; search pill → Browse (FR-R06).
  `GradientBanner` from `GET /catalog/featured`: "Global eSIMs for
  {country_count}+ countries" / "Instant activation · Great prices", tap → that
  destination; hidden when the list is empty or `country_count` is null.
  Category tiles **Countries · Regional · Global** → Browse on that tab (no
  "Day Pass" tile: there's no catalog-wide day-pass listing). "Popular
  Destinations" + "See All" → Browse; horizontal `DestinationCard`s with
  "From {min retail_price}" computed from that destination's real products
  (shown once loaded, omitted on error). Signed-in users with an active eSIM
  keep FR-201b's usage card, restyled compact under the greeting. Home's
  "Chat with Support" button and compatibility promo move to the Support tab.
- **FR-R06 Browse packages (p03).** Full screen `/browse?tab=` replacing the
  explore bottom sheet. `FilterChips` tabs **Countries · Regional · Global**
  (Global = `region == "Regional"` rows whose name starts with "Global";
  Regional = the other regionals), search field, and on the Countries tab
  continent chips **All · Asia · Europe · Americas · Africa · Oceania** from a
  static ISO 3166 → continent table (geography, not invented data). Rows: flag
  (globe for regionals) + name → destination. **No "From" price per row** —
  `CountryResponse` has none and fetching ~200 destinations is not acceptable.
- **FR-R07 Package details v2 (p04).** Gradient hero (back button, large flag
  or globe — the API has no destination photos), "{Country} eSIM", plan-shape
  chips (Data / Day Pass / Unlimited, only shapes that exist), horizontal
  selectable plan cards (data label, days, price in display currency), info
  rows **Coverage** (country, or "{n} countries" → list sheet), **Validity**,
  **Plan type**; sticky "Buy Now" → FR-301 compatibility gate → checkout.
  **No Network/Hotspot rows** (`coverage_networks` isn't carrier names, API.md
  §3; hotspot isn't in the API).
- **FR-R08 Checkout v2 (p05).** Product card (flag, title, plan), "Order
  summary" card (price, discount, total in display currency), voucher row,
  "Pay with" list of the **real** methods only (Triptel Wallet with its live
  balance; ShurjoPay — cards & mobile banking), "Pay {total}" CTA, "Secure
  payment by Triptel" footer. All FR-302–FR-311 behaviour unchanged.
- **FR-R09 My eSIMs v2 (p06).** `FilterChips` **All · Active · Upcoming ·
  Expired** (derived from `activated_at`/`expires_at`/status, same rules as
  FR-401). Cards: flag, "{Country} eSIM", "{data} · {days} days", status chip,
  footer "Ready to install" / "{n} days left" / "Expired on {date}". **No
  usage bar** (the list endpoint carries no telemetry — Design_System.md §5).
- **FR-R10 eSIM details v2 (p07).** Header card (flag, name, plan, status),
  usage card (ring with % used, "{left} left of {total}" from
  `/esims/{id}/status`), validity card (start – end, days left), ICCID with
  copy, primary "Install / View eSIM", secondary "Refill Data" (FR-405 top-up);
  receipt / report problem / share move to an overflow menu.
- **FR-R11 Install guide v2 (p17, p18).** `/guides/install`: overview of 4 steps
  (Buy · Install · Activate & set up · Connect) → step-by-step with
  `StepIndicator` (Install · Activate · Setup · Done), iPhone/Android toggle,
  numbered sub-steps, Back / "n of 4" / Next. Content is FR-901's existing
  ported web copy (`esim_setup_guide_content.dart`), re-chunked into steps —
  no new instructions. Replaces `/guides/esim-setup-guide` (route redirects).
- **FR-R12 Wallet v2 (p10).** Main balance card with show/hide (eye) and a
  "Top Up" pill, Reward Credit card, quick actions **Top Up · Withdraw ·
  History · Rewards** (→ Refer), rows "Payout accounts" (FR-702) and "Referral
  earnings" (FR-801's real figure). **No top-up bonus promo** (no campaign data).
- **FR-R13 Transactions v2 (p11).** Ledger with `FilterChips` by real entry
  type (All · Purchase · Top Up · Reward, plus any other type present),
  grouped Today / Yesterday / date, type icon, signed amount (+success /
  −danger), time.
- **FR-R14 Refer & Earn v2 (p12).** Illustration, "Invite friends, earn
  rewards!", subtitle with the **real** reward terms from the referrals API
  (omitted if the API doesn't state an amount), code box with copy, "Share
  Invitation", Referral earnings row.
- **FR-R15 Account v2 (p13).** "My Account": avatar (`avatar_url`, else
  initials — no camera badge, there's no avatar upload endpoint), name, email;
  `IconTileRow` list: Identity Verification (real KYC chip), Personal
  Information, Language, Currency, Security & Password, Legal, version, Sign
  out. The wallet greeting card leaves Account (Wallet tab has it).
- **FR-R16 Identity verification intro (p14).** Illustration, "Verify your
  identity (KYC)", the **real** steps of FR-1003 (NID number, ID front, ID back
  (optional), review — no selfie, the backend doesn't take one), "Start
  Verification", "Your data is secure and encrypted." Status variants for
  pending / approved / rejected.
- **FR-R17 Support tab (p25, p15, p16).** Hero "Need help? We're here 24/7"
  with illustration, "Chat with Support" CTA (FR-C904/C908 routing, guest
  included), help search (filters the topics below), topic tiles **Install
  eSIM · Troubleshoot · Device compatibility · Check data (→ My eSIMs) · My
  conversations · Contact us**, "Ask our AI Support Agent" card → chat. A
  FAQs tile appears only once FR-R23 is unblocked. The **Troubleshoot tile
  ships with FR-R18** (its screen); no tile without a destination.
- **FR-R18 Troubleshooting (p19).** `FilterChips` (All · Installation ·
  Connection · Data), issue rows with tinted icons → issue detail with fix
  steps. Content: FR-901's troubleshooting copy plus the backend AI
  assistant's own published fix list (data roaming, select the eSIM for data,
  airplane mode/restart, compatible & carrier-unlocked) — nothing new invented. Adds the Support tab's **Troubleshoot** tile (deferred from FR-R17).
- **FR-R19 Device compatibility v2 (p20).** Intro (illustration, "Does your
  device support eSIM?", "Check My Device" → FR-951 result, "Browse Compatible
  Devices" → FR-952). Adapter row omitted (rested).
- **FR-R20 Contact support (p22).** Cards "Chat with AI Assistant" (Instant ·
  24/7) and "Chat with a Support Agent" (opens the chat and asks for a person —
  see FR-R21); "Other ways to reach us": Email (`support_email`), WhatsApp
  (`support_whatsapp`), Phone (`support_phone`) from `/settings/public`, each
  hidden when null.
- **FR-R21 Chat v2 (p23, p24, p26–p31).** Header: avatar, "Triptel Support",
  "AI Assistant • Online" while `ai_enabled`, else "Human Support"; human-mode
  banner "You're now chatting with a real support agent." Restyled bubbles
  (customer: filled `primary`, white text, right; support/AI: light, left; time
  inside the bubble), composer (+ attach, pill field, round send). Compose-first
  state (FR-C905/C908) becomes the AI welcome (p26): illustration, "Hi! I'm
  Triptel AI 👋", 6 quick-reply rows whose text is sent as the first message.
  "Talk to a human" (header menu) → handover dialog (p30) → sends "I'd like to
  talk to a human agent." — the backend's AI guardrail hands off on exactly
  this kind of request (`ai_svc` HAND OFF rules); no fake button state.
  Package cards keep FR-C907 behaviour, restyled (p27) **without** a
  "Recommended" badge (the API doesn't mark one).
- **FR-R22 Conversation history (p32).** Ticket list restyled: AI or agent icon
  (by `ai_enabled`), subject, "With Triptel AI" / "With Support", date, status
  chip.
- **FR-R23 FAQs (p21).** Searchable accordion with category chips over the
  staff-authored `FaqArticle` set, from the public `GET /support/faq`
  (backend FR-M04, unblocked 2026-12-08). The chips come from tags, because
  the API has no categories.

**Out of scope for Q (not in the API, would be fabricated):** p33 support
language picker (the AI already replies in the customer's language; app
language is FR-006), p34 star rating and p23 "Was this helpful?" (no feedback
endpoint), notifications bell, avatar upload, Network/Hotspot rows, top-up
bonus banner, per-row usage bars, a "Day Pass" home tile.

---

## R. Feedback round 1 (added 2026-12-08)
Source: the user's WhatsApp "self robi" chat, 17 forwarded notes (with
screenshots) from 2026-12-08 01:18. Same rules as §Q: real data only; where the
backend has no field, build the honest part and mark the rest `blocked`.

- **FR-F01 Recommended for you (destination).** A "Recommended for you"
  section on the destination plans screen shows that country's admin-featured
  product (`is_featured`, API.md §3: the per-country recommended pick). The
  section is hidden when the destination has none.
- **FR-F02 Plan cards carousel.** Package cards scroll horizontally. The
  focused (selected) card is wider than the others, and the selected card
  turns deep (primary background, light text) so it stands apart.
- **FR-F03 Destination photo header.** Replace the purple top section with a
  photo of the destination, falling back to the purple section when there is
  none. Uses `CountryResponse.image_url` (backend FR-M01, unblocked
  2026-12-08).
- **FR-F04 Pinned top actions.** The destination screen's Share and currency
  switcher stay fixed at the top while the page scrolls.
- **FR-F05 Fixed Data filter & sort.** For Fixed Data packages: data (GB) and
  day filter chips built from the real products, plus sort by price, days or
  data.
- **FR-F06 Day Pass builder.** Pick GB/day first, then a (− days +) stepper
  that shows total days, total GB and price, and buys the matching product.
  The stepper steps through the real day variants of that GB/day (beta syncs
  7 and 15, `DAY_PASS_VARIANT_DAYS`). *Arbitrary day counts are blocked:*
  checkout prices only a synced product's own `supplier_period_num`.
- **FR-F07 Sign-in / sign-up redesign.** A more attractive look: a bold hero
  in the style of the shared reference (big headline over imagery, short
  subline), icons in the fields, and the same Google and email flows.
- **FR-F08 Back navigation & exit confirm.** Back on sign-in/sign-up (and
  every pushed screen) returns to the previous page instead of closing the
  app. Back on a root tab goes to Home first, then asks "Exit Triptel?"
  before closing.
- **FR-F09 Wallet when signed out.** An attractive guest state (illustration,
  benefit icons) that encourages creating an account, instead of the "We
  couldn't load your wallet" error.
- **FR-F10 My eSIMs when signed out.** The same treatment: a guest state
  with icons and Sign in / Create account, never the load error.
- **FR-F11 Support tab: hide Contact us.** Drop the Contact us tile; it
  repeats Chat with Support. Contact Support stays reachable from the chat
  and Account flows.
- **FR-F12 Chat realtime fix.** When the customer replies, an earlier AI
  message must not reappear. Messages show live, in order, once.
- **FR-F13 My eSIMs dates & data.** Each list card shows the bought date,
  activation date, end date and remaining data (real fields; "Not activated
  yet" when null).
- **FR-F14 QR code design.** A nicer QR: rounded modules and eyes, the
  Triptel logo disc kept. Still error correction H with the full payload, so
  no data is lost (Rules: QR).
- **FR-F15 KYC upload preview & document type.** Thumbnails of the chosen
  front and back photos, with replace and remove. The document-type choice
  shipped as **FR-F15b** once backend FR-M03 added `document_type`.
- **FR-F16 Floating navbar.** *(Superseded by FR-G11's curved navbar, 2026-12-18.)* A modern floating, rounded bottom navbar with
  an animated selected-tab indicator.
- **FR-F06b Day Pass for any number of days.** Unblocked by backend FR-M02.
  The Day Pass days stepper goes over any 1–365 days. Totals and price come
  from `GET /catalog/products/{id}/day-pass-quote` (debounced, never computed
  in the app, because the price is not monotonic at band edges). Checkout
  sends `days` on the wallet and ShurjoPay paths, and My eSIMs shows the days
  and GB bought. Proving it live needs one real purchase: ask first.
- **FR-F15b KYC document type.** Unblocked by backend FR-M03. A picker offers
  Passport, National ID, Driving licence, Birth certificate and Other, and
  the choice is sent as `document_type`. The number field is labelled for
  the chosen type, and the status view shows the saved type from `GET
  /kyc/me`.
- **FR-F17 Chat opens at the newest message.** Shipped 2026-12-07
  (`41fed21`); recorded for traceability.
- **FR-F18 PillButton labels scale down.** Found in the FR-F07 review. A
  pill's label (e.g. "Continue with Google" inside the narrow auth card at
  text scale 1.3) shrinks to fit instead of overflowing. Today the
  `FittedBox` sits in a `Row` without `Flexible`, so it never scales.
- **FR-F19 Plans page, decluttered.** Added 2026-12-09 from the user's
  review of the Bangladesh page on their phone ("too much on the page"). The
  plans start on the first screen. Supersedes the layout parts of F01, F02
  and F05, keeping their behaviour.
  - A short photo hero with the flag, the name and "eSIM plans from
    {cheapest}". Back, Share and currency stay pinned; the name fades into
    the toolbar when the hero scrolls away. No duplicate title row, and no
    raw supplier title on the page (it stays in the details sheet, FR-205).
  - A Data / Day Pass / Unlimited segmented switch (only the shapes that
    exist).
  - Fixed Data: one "How long is your trip?" chip row, then "N plans" and a
    Sort button. The Sort sheet holds Sort by (price, days, data), Order
    (Ascending, arrow down; Descending, arrow up) and the data-size filter.
    An active size shows as a pill beside the count; tapping it clears it.
  - Plans are a vertical list. Each row shows data · days and the price;
    the selected row has a purple border and a tick.
  - "Recommended" (F01's `is_featured` pick) is a badge on its own row.
    When the pick is on another tab or filtered out, one line links to it
    and selects it.
  - "Best value": the Fixed plan with the lowest price per GB (a tie goes
    to the bigger plan; none when there is nothing to compare). Fixed plans
    over 1 GB show their price per GB under the price.
  - The coverage / validity / plan-type card becomes one "Plan details" row
    that opens the FR-205 sheet (which now shows the plan type and a custom
    Day Pass day count).
  - The sticky bar names what Buy Now buys ("1 GB · 7 days") above the
    total.

## S. Feedback round 2 (added 2026-12-18)
Source: the user's message of 2026-12-18 with five videos (saved under
`assets/videos/`, which video is which in DECISIONS.md 2026-12-18) and an
update list. Same rules as §Q/§R: real data only; nothing invented.

- **FR-G01 New splash video.** The splash plays `assets/videos/splash.mp4`
  (the client's 5 s "Triptel_Splash_Light_5s_v2": plane, confetti, "triptel
  / Anytime. Anywhere."), muted, once, filling the screen (cover, no
  letterbox bars), on a background matching the clip's light sky. FR-R01's
  rules stay: it ends on the clip's end, a failed player hands straight to
  the static splash, and an 8 s guard stops a stalled player.
- **FR-G02 Video welcome (Eskimo style).** After the splash, a customer who
  is not signed in sees a full-screen welcome: the traveller clip
  (`assets/videos/welcome.mp4`) loops muted behind a dark gradient, with the
  Triptel logo, a headline, "Create account", "Log in" and "Continue as
  guest". It shows on every cold start while signed out (not only the first
  launch), once per launch: after "Continue as guest" it doesn't come back
  until the next cold start. A deep link opens straight through, and a
  signed-in customer never sees it. The signed-out Account tab uses the same
  looping clip as its header above the Create account / Sign in buttons.
- **FR-G03 Default currency BDT.** With no stored choice, prices show in BDT
  when the backend publishes a BDT rate (else the backend's
  `default_currency`). A stored choice still wins. Display only: amounts stay
  EUR underneath (Rules: Money).
- **FR-G04 First support message gets its reply.** The first message of a
  new chat (signed in or guest) shows the AI's (or an agent's) reply without
  leaving and reopening the chat. Root cause (found 2026-12-18): after the
  first message created the ticket, the screen subscribed to a socket that
  Riverpod's autoDispose threw away a frame later, then kept listening to
  the dead one, so no live message reached a brand-new chat. Fix: subscribe
  with `listenManual` (keeps the socket alive, follows a new instance); show
  "Triptel AI is typing" while a reply is due; and re-read the ticket at 3,
  8, 15 and 30 s after a send until a reply arrives, in case a broadcast is
  missed (the socket says "connected" before its handshake finishes).
- **FR-G05 Contact buttons on Support.** The Support tab shows WhatsApp, Call
  and Email buttons for the support team, from `GET /settings/public`'s
  `support_whatsapp` / `support_phone` / `support_email` (a missing field
  hides its button; never an invented number).
- **FR-G06 eSIM support on Home.** Home shows, near the top, whether this
  phone supports eSIM, from the on-device verdict (§J): supported (green
  tick, device name), not supported (with "Get the Triptel eSIM adapter"),
  or "We couldn't confirm" (opens the compatibility check). Never blocks a
  purchase (Rules: Compatibility).
- **FR-G07 Order an eSIM adapter.** A phone without eSIM is offered the
  Triptel eSIM adapter. The adapter screen explains it and offers: an
  in-app order form (name, phone, email, delivery address, quantity, note),
  "Order on website" (the web storefront's `/adapter` page), WhatsApp, Call
  and Email. A submitted order goes to backend `POST /adapter-orders`
  (backend FR-A01 in `D:\eSim`), which stores it, shows it in the web admin
  console, and emails the team. No price is shown or charged in the app:
  the team confirms price and delivery (none is set in the backend).
- **FR-G08 Video tutorials in Support.** A "Video tutorials" section on the
  Support tab lists the tutorials with title, length and a poster frame;
  tapping one plays it full screen with play/pause and a seek bar. Bundled
  (they work offline, when a traveller most needs them): "How to buy and
  install your eSIM", "Install with the Triptel eSIM adapter", "Troubleshooting:
  no data abroad". The list is data, so more videos are one entry each.
- **FR-G09 Network timeouts.** The shared `ApiClient` sets the NFR timeouts
  (connect 10 s, receive 30 s), so the splash/bootstrap can't wait forever on
  a stalled connection: it ends in the retry screen instead. (The cause of
  the "release APK stuck on the splash" report.)

- **FR-G10 Point the app at production.** Added 2026-12-18 by the user
  ("point app to triptel.co"). The default `API_BASE_URL` becomes
  `https://triptel.co/api/v1` (beta stays available via
  `--dart-define=API_BASE_URL=https://beta.triptel.co/api/v1`); the harness
  run/verify commands and the release-APK workflow follow. Supersedes the
  "beta API only" constraint. Real customers and real money: on-device
  checks browse only, never buy.
- **FR-G11 Curved navigation bar.** Added 2026-12-18 by the user: the bottom
  navbar uses the `curved_navigation_bar` package (pub.dev), replacing
  FR-F16's floating bar. Same five tabs and routes, Triptel colours, the
  selected tab raised in the curve, labels kept for clarity, 48 dp targets.

## T. Store release round (added 2026-12-19)

The user's list: swipe between tabs, Play Store auto-update, push
notifications (package alerts + admin-sent, managed from the web admin),
package name `co.triptel.app`, keystore/passwords saved with GitHub so they
can be retrieved, an optimized `.aab`, and Google sign-in working on release.

- **FR-G12 16 KB page alignment.** Every 64-bit native library is 16 KB
  aligned (Android 15+ devices with 16 KB pages; Google Play requirement):
  the JNI library links with `-z max-page-size=16384` and ships no C++
  runtime (`APP_STL := none`, it's plain C). Flutter 3.27's own engine
  libraries were already aligned -- no Flutter upgrade needed.
- **FR-G13 Release signing + key custody.** A Play upload key (RSA 4096,
  valid to 2056) signs release builds via the git-ignored
  `android/key.properties`. Retrievable copy: private repo
  `salman1237/triptel-secrets`; write-only copies: this repo's
  `ANDROID_*` Actions secrets for CI. The package name is `co.triptel.app`
  on Android and iOS (already, since FR-001).
- **FR-G14 Optimized AAB.** CI builds a signed `.aab` (and APK) with R8 code
  + resource shrinking, split Dart debug info (symbols kept as a CI
  artifact), versionCode = 100 + run number; keep rules for the JNI bridge
  and Credential Manager. Published on the rolling "latest" release.
- **FR-G15 Google sign-in on release builds.** The release-only failure
  modes are covered in code (R8 keep rule for Credential Manager's Play
  Services provider); the rest is Google Cloud config: an Android OAuth
  client for `co.triptel.app` + the upload key's SHA-1, and later one for
  Play App Signing's SHA-1 (user action, see DECISIONS.md).
- **FR-G16 Swipe between tabs.** Swiping left/right on a tab moves to the
  next/previous navbar tab; the navbar follows; a navbar tap jumps directly;
  each tab keeps its state; off-screen tabs' tickers (videos) stop.
- **FR-G17 Play in-app updates.** On launch (Play-installed release builds),
  a newer Play version downloads in the background and a "Restart" snackbar
  installs it; a release with update priority >= 4 updates immediately.
- **FR-G18 Push notifications.** Firebase Cloud Messaging: the install's
  token is registered to the signed-in account (backend FR-N01) and
  invalidated on sign-out; foreground pushes show as local notifications on
  the `triptel_alerts` channel; tapping a package alert opens that eSIM,
  anything else the inbox. Inbox screen (`/notifications`, Home bell for
  signed-in customers) lists the backend's notifications. Package alerts
  (backend FR-N03: <= 3 days / 1 day left, <= 20 % data) and staff pushes
  from the web admin (backend FR-N02). Firebase client config comes from
  `--dart-define-from-file=firebase.json`; without it push is off and the
  inbox still works.

---

## Traceability: web customer routes → FRs (nothing left out)
| Web route / component | FRs |
|---|---|
| `/` (home, search, popular) | FR-201, FR-202 |
| `/destinations` | FR-202, FR-203 |
| `/explore/[slug]` + `PackageBrowser` (fixed/day-pass tabs, filters, discount box) | FR-204, FR-205, FR-206, FR-301–FR-311 |
| `PaymentMethodChooser` | FR-305, FR-408 |
| `/auth/login`, `/register`, `/forgot-password`, `/reset-password`, `/set-password` | FR-101–FR-107 |
| `/my-esims`, `/my-esims/[id]`, `EsimLiveStatus`, `TopupPanel`, `EsimQr` | FR-401–FR-410 |
| `/my-esims/[id]/print` | FR-409 |
| `/track/[token]` | FR-501 |
| `/wallet` (balances, ledger, top-up, manual deposit) | FR-601–FR-605 |
| `/wallet/withdraw`, `/wallet/withdraw/[id]` | FR-701–FR-704 |
| `/refer` | FR-801, FR-802 |
| `/profile` (+ KYC) | FR-1001–FR-1003 |
| `/support`, `/support/[id]` | FR-1101–FR-1104 |
| `/guides/compatible-phones` | FR-950–FR-953 |
| `/guides/esim-setup-guide` | FR-901 |
| `/legal/[slug]` | FR-1201 |
| `MaintenanceGate`, currency/language switchers | FR-003, FR-005, FR-006 |
| `/partners`, `/reseller`, `/agent`, `/admin`, `/api-docs` | **Out of scope** |
| *(no web equivalent: app-only, Android-only)* eSIM adapter / USB CCID | FR-L901–FR-L922 (§P) |

## Explicitly out of scope
Merchant "buy for a customer" (`is_buy_for_user`), merchant/agent applications,
COMMISSION transfers, partner API, admin tools, push notifications (no backend).
