# Triptel User API — Mobile Reference (beta)
**Read when:** writing any API call, model class, or error handling.

Verified 2026-11-12 against the **live beta OpenAPI spec**
(`https://beta.triptel.co/openapi.json`) and the backend source in
`D:\eSim\backend\app\api\v1\*`. If this doc and the running backend disagree, the
backend wins — fix this doc in the same commit, and note it in `claude-progress.md`.

Scope: **customer (USER role) endpoints only.** Admin, merchant, agent, partner,
finance, `reseller-orders`, `apply-merchant`, support staff queue and the supplier
webhook exist but are **out of scope** for this app (see `docs/Rules.md`).

---

## 0. Conventions

| Item | Value |
|---|---|
| Base URL (beta, the only one this app uses) | `https://beta.triptel.co/api/v1` |
| Host for relative asset paths | `https://beta.triptel.co` (logos, uploads, support attachments come back as `/api/v1/...` paths) |
| Health | `GET https://beta.triptel.co/health` |
| Auth header | `Authorization: Bearer <access_token>` |
| Token lifetime | 7 days. **No refresh endpoint.** On `401` clear the session → login |
| Content type | JSON, except KYC + support (multipart/form-data) |
| Money | Strings like `"2.1000"`. Treat **every amount as EUR** (see §0.2). Parse with a decimal type, never `double` for arithmetic |
| Dates | ISO-8601. Some are naive (no `Z`); treat naive as UTC |
| IDs | UUID strings (countries use integer `id`) |
| Errors | `{"detail": "<human message>"}` for 4xx; `422` = `{"detail":[{"loc":[...],"msg":"...","type":"..."}]}` |
| Rate limits | `429` (slowapi). Limits noted per endpoint |

Configure the base URL through `--dart-define=API_BASE_URL=...` (default to beta).
Never hardcode it in a screen.

### 0.1 Error codes that change app flow
| Status | `detail` | App behaviour |
|---|---|---|
| 401 | `Could not validate authentication credentials` | Clear token, go to Login, keep the route to resume |
| 403 | `Account suspended` | Sign out, show a suspended screen with Support contact |
| 403 | `Please set your own password before buying or moving money.` | Route to Set Password (FR-105). Returned by every `require_password_changed` endpoint |
| 404 | `eSIM not found` / `Ticket not found` / ... | Same 404 for "doesn't exist" and "not yours" by design — show "not found" |
| 429 | rate limited | Show "Too many attempts, wait a minute" — never auto-retry in a loop |

### 0.2 Currency — KNOWN BACKEND INCONSISTENCY
The platform base currency is **EUR** (`settings.BASE_CURRENCY`). Wallets, ledger,
orders, discounts, referral rewards and withdrawal limits are EUR.

**But** `ProductResponse.currency` reads `"USD"` for eSIM Access products
(`catalog_parsing.py:235`), while checkout debits `retail_price` 1:1 from the EUR
wallet and converts it to BDT as EUR. So the number is charged as EUR regardless of
the label. **Rule for the app: ignore `product.currency`; treat `retail_price` as EUR,**
exactly like the web storefront's `formatPrice()` does. (Flagged to the backend owner
— see `DECISIONS.md`. If the backend starts converting, this rule still holds because
the backend will then store EUR.)

Display conversion: `amount_eur * rate_to_base` from `GET /settings/rates`
(rates are "units per 1 EUR"). Zero-decimal currencies (JPY) render with 0 decimals.

---

## 1. App bootstrap (public)

### `GET /settings/public` → `PublicSettingsResponse`
Call on launch; cache. Real beta response:
```json
{
  "platform_name": "Triptel",
  "tagline_en": "Instant Global eSIM Data in 200+ Destinations",
  "tagline_bn": "২০০+ দেশে ...",
  "logo_light": "/api/v1/uploads/branding/logo_light-....png",
  "logo_dark": "/api/v1/uploads/branding/logo_dark-....png",
  "favicon": "/api/v1/uploads/branding/favicon-....png",
  "support_phone": "+8801979891996",
  "support_email": "support@triptel.co",
  "support_whatsapp": "+8801979891996",
  "default_currency": "EUR",
  "maintenance_mode": false,
  "social_links": {},
  "seo_title": "...", "seo_description": "...", "og_image": "/api/v1/uploads/...",
  "bangla_qr_image": "/api/v1/uploads/branding/bangla_qr_image-....png",
  "payment_methods": [
    {"id": "...", "name": "bKash Account", "kind": "mobile", "account_name": "...",
     "account_number": "...", "branch": null, "instructions": "...", "is_active": true}
  ],
  "topup_min": "0.01",
  "topup_max": "2000.00",
  "google_client_id": "1095507553767-hkuh44db04q1lvrnptill6frtckcb42t.apps.googleusercontent.com"
}
```
- `maintenance_mode: true` → blocking maintenance screen (FR-1203).
- Any contact field may be `null` → hide that contact, never invent one.
- `payment_methods` = manual-deposit destinations (only active ones are returned).
- `topup_min/max` are **EUR**.

### `GET /settings/rates` → `CurrencyRateResponse[]`
```json
[{"currency_code":"BDT","rate_to_base":"141.656046","is_manual_override":false,"manual_rate":null,"source":"..."}]
```
Beta currencies: AED, INR, JPY, MYR, SAR, SGD, THB, USD, BDT, EUR, GBP.
Use `manual_rate` when `is_manual_override` is true, else `rate_to_base`.

### `GET /settings/languages` → `LanguageResponse[]`
`{code, name, native_name, flag_emoji, is_active, is_rtl}`. Beta: en, bn, ar (RTL),
es, fr, de, zh, ja, ru, hi, tr, pt, it.

### `GET /settings/translations/{language_code}` → `{language_code, namespaces: {ns: {key: value}}}`
Missing keys are already back-filled with English server-side.

### `GET /settings/legal` → `[{slug, title, updated_at}]`
### `GET /settings/legal/{slug}` → `{slug, title, body, updated_at}`
`body` is admin-edited markdown-lite. 404 `Document not found`.

---

## 2. Auth

### `POST /auth/register` (5/min) → `Token`
```json
{"email":"a@b.co","username":"alice","password":"min8chars","phone":null,"full_name":null,"referral_code":"ABC123"}
```
- `400 Email or username already exists`.
- Unknown `referral_code` is **silently ignored** (never blocks sign-up).
- Password length isn't validated here (only on change/reset) — enforce ≥ 8 client-side.

`Token`:
```json
{"access_token":"...","token_type":"bearer","role":"USER","user_id":"uuid","username":"alice","must_change_password":false}
```

### `POST /auth/login` (10/min) → `Token`
`{"email": "<email OR username>", "password": "..."}` — the `email` field accepts a
username too. `401 Invalid email/username or password`, `403 Account suspended`.

### `POST /auth/google` (20/min) → `Token`
`{"credential": "<Google ID token>"}`. Server verifies `aud` against the **web** client
ID returned in `/settings/public.google_client_id`. On Android/iOS request the ID
token with that value as `serverClientId`, otherwise verification fails.
Errors: `401` could not verify · `400` Google email unverified · `409` email linked
to a different Google account · `503` unavailable.
Google sign-ups carry no referral → offer FR-802 (claim) afterwards.

### `GET /auth/me` (auth)
```json
{
  "id":"uuid","email":"...","username":"...","role":"USER","status":"ACTIVE",
  "phone":null,"full_name":null,"is_kyc_verified":false,
  "preferred_currency":"EUR","avatar_url":null,"email_verified":false,"has_google":false,
  "wallets":[{"type":"DEFAULT","wallet_type":"DEFAULT","balance":0.0,"currency":"EUR"}],
  "merchant_profile":null,"agent_profile":null
}
```
- **Does NOT return `must_change_password`.** Only the `Token` responses do. Persist
  the flag from login/register in secure storage, and also treat the 403 in §0.1 as
  the source of truth.
- `wallets[].balance` here is a float; prefer `/wallets/my-wallets` (string).
- Ignore `merchant_profile`/`agent_profile` (out of scope).

### `PUT /auth/me/preferences` (auth)
`{"preferred_currency":"BDT"}` and/or `{"phone":"+880..."}` (`""` clears phone).
→ `{"status":"success","preferred_currency":"BDT","phone":"..."}`.
`400 XXX isn't a currency we hold a rate for`.

### `POST /auth/change-password` (auth, 10/min)
`{"current_password":"...","new_password":"..."}` → `{"status":"success","message":"Password updated."}`.
Clears `must_change_password`. 400s: wrong current password · `< 8` chars · same as current.

### `POST /auth/forgot-password` (5/min)
`{"email":"..."}` → always the same generic success (no enumeration).
### `POST /auth/reset-password` (10/min)
`{"token":"...","new_password":"..."}`. Token comes from the emailed link, which
points to the **web** (`/auth/reset-password?token=`). 400: invalid/used/expired/short.

### `GET /auth/me/deletion` (auth) — FR-U01 / app FR-G19
→ `{"can_delete":bool,"blockers":[{"code","message"}],"requires_password":bool,"confirm_word":"DELETE"}`.
Blocker codes: `BUSINESS_ACCOUNT` (staff/merchant/agent — support closes it) · `WALLET_BALANCE`
(DEFAULT wallet > 0) · `PENDING_WITHDRAWAL` · `ORDER_IN_PROGRESS` (PAID/PROCESSING). Show `message` as-is.
`requires_password` is false for Google sign-up accounts (their password is random).
### `POST /auth/me/delete` (auth, 5/min)
`{"confirm":"DELETE","password":"..."}` (password only when required) → `{"status":"deleted"}`.
400: wrong word / wrong or missing password · 409 `{"detail":{"message","blockers":[...]}}`.
After success every token for the account is rejected with 401. Personal data is scrubbed; orders,
payments and withdrawals are kept. Web equivalent: `https://triptel.co/account/delete`.

---

## 3. Catalog (public)

### `GET /catalog/countries?search=&popular_only=false` → `CountryResponse[]`
Only countries with at least one active, visible product. Sorted by name
(popular: by `popular_order`).
```json
{"id":107,"iso2":"JP","iso3":"JPN","name_en":"Japan","name_bn":null,
 "flag_url":"https://flagcdn.com/w80/jp.png","region":null,"is_popular":true,
 "popular_order":2,"is_active":true,"slug":"japan"}
```
**Regional / multi-country packages are pseudo-countries** (beta: 244 rows =
202 countries + 42 with `region == "Regional"`), e.g.
`{"iso2":"AUKUS-3","name_en":"AUKUS(3 countries)","region":"Regional","flag_url":null,"slug":"aukus-3-countries"}`.
- Country tab = `region != "Regional"`; Regional tab = `region == "Regional"` (Eskimo
  Country/Regional toggle maps 1:1). `flag_url` is `null` for regionals → globe icon.
- A regional that *includes* China (e.g. "China (mainland HK Macao)") is **not**
  listed on China's page — by design.
- `search` matches `name_en` or `iso2` (ILIKE).

### `GET /catalog/featured` (public) → `FeaturedPackageResponse[]` — NEW, added 2026-11-18
Home's featured banner (FR-R05; until 2026-12-07 the destination-search sheet's top
"Global" card). **Does not exist on `CountryResponse`
or `ProductResponse`** — added as its own cheap endpoint rather than extra fields on
`GET /catalog/countries`, because there is no automatic way to derive "the one global
package": `is_featured` is a *per-country* "recommended pick" (235 different products
on beta as of 2026-11-18, essentially one per destination, not a single global
selector), and beta actually has **three separate "Global"-named pseudo-countries**
(a plain VivaPe "Global" with no coverage list, and two eSIM Access ones —
"Global139"/127 countries and "Global (120+ areas)"/117 countries — each with several
data/validity variants). An admin now explicitly flags which product(s) this endpoint
returns (`Product.is_storefront_highlight`, set via the admin catalog editor). Usually
returns 0 or 1 item; shaped as a list in case more than one is ever highlighted at once.

Real example (beta, `Global139 10GB 30Days` flagged as the highlight):
```json
[
  {
    "product_id": "d291e871-d86b-47bb-b372-e8bef1eb8ed7",
    "title": "Global139 10GB 30Days",
    "retail_price": "111.7200",
    "currency": "USD",
    "data_amount_gb": "10.00",
    "validity_days": 30,
    "is_unlimited": false,
    "country_count": 127,
    "country_iso2": "GL-139",
    "country_name": "Global139",
    "country_slug": "global139",
    "flag_url": null
  }
]
```
- Empty array `[]` is a normal response (nothing currently highlighted) — hide the
  card, don't show an error.
- `currency` has the same "treat as EUR" caveat as everywhere else (§0.2).
- `country_count` is `null` when the product has no coverage list at all (true for a
  plain VivaPe "Global" row — that supplier never reports one). **Don't show "0
  countries"** in that case; omit the coverage line instead.
- Tap-through target: `GET /catalog/destinations/{country_slug}` (or `{country_iso2}`),
  same as any other destination card — this is a real `Country` row, not a one-off.
- Respects the same active-supplier visibility switch as every other catalog endpoint.

#### `CountryResponse.image_url` — NEW, live on beta 2026-12-08 (backend FR-M01, `7aafe3a`)
- `"image_url": "<https URL>" | null` — the destination's photo for the header (FR-F03).
- **Upload: NEW 2026-12-08 (backend `63e2c73`).** Admins can now upload a photo
  instead of pasting a URL. The server compresses it (max 1600px, WebP, metadata
  stripped) and stores a full https URL on the site's own domain, e.g.
  `https://beta.triptel.co/api/v1/uploads/destinations/bd-<hex>.webp`. Same field,
  same shape. Flutter's `Image.network` reads WebP.
  On every `CountryResponse`: `GET /catalog/countries` items **and** the `country` object
  of `GET /catalog/destinations/{slug}`.
- Set only by an admin, per destination (admin console → Destination photos). Always a
  full `https://` URL when present. **Never derived or generated** — `null` means "no
  photo": keep the purple header then. Many/most destinations will be `null`.
- Load it like any remote image (cache it; on a load error fall back to the purple header).
- Real response on beta (2026-12-08; no photos set yet):
  `GET /catalog/countries?search=Bangladesh` →
  `[{"id":18,"iso2":"BD","iso3":null,"name_en":"Bangladesh","name_bn":null,"flag_url":"https://flagcdn.com/w80/bd.png","image_url":null,"region":null,"is_popular":true,"popular_order":0,"is_active":true,"slug":"bangladesh"}]`
  and `GET /catalog/destinations/bangladesh` → `"country": {…, "image_url": null, …}` (same object).

### `GET /catalog/destinations/{slug}` → `{country: CountryResponse, products: ProductResponse[]}`
`slug` = name slug (`japan`) **or** ISO2 (`jp`). 404 `Country not found`.

### `GET /catalog/countries/{iso2}/products` → `ProductResponse[]`
### `GET /catalog/products/{product_id}` → `ProductResponse`
Products are ordered: featured first, then price ascending, then data ascending.
```json
{"id":"uuid","country_id":107,"title_en":"Japan 1GB 7Days","title_bn":null,
 "data_amount_gb":"1.00","validity_days":7,"retail_price":"2.1000","currency":"USD",
 "is_unlimited":false,"is_active":true,"is_featured":false,
 "coverage_networks":"HK","supplier_period_num":null,"coverage_countries":null}
```
Plan shapes (all three exist on beta Japan, 75 products):
| Shape | How to detect | Data label |
|---|---|---|
| Fixed data | `supplier_period_num == null && !is_unlimited` | `"{data_amount_gb} GB"` (0.10 → "100 MB") |
| Day Pass | `supplier_period_num != null` | `data_amount_gb` is the **total over all days** → show `data_amount_gb / validity_days` + `" GB/day"` |
| Unlimited | `is_unlimited == true` (`data_amount_gb` = "0.00") | `"Unlimited"` |

- `coverage_countries` is a list of country names for regional products, else `null`.
- `coverage_networks`: for eSIM Access products this currently holds the IP-export
  region (e.g. `"HK"`), **not** carrier names — don't render it as "Network".
- Several products can share data+validity (e.g. "Japan 1GB 7Days" vs "(IIJ)" vs
  "(nonhkip)") — show `title_en` to disambiguate.

#### `GET /catalog/products/{product_id}/day-pass-quote?days=N` (public) — NEW, live on beta 2026-12-08 (backend FR-M02, `0131647`)
Prices a Day Pass for **any** number of days, 1–365, not only the synced 7/15-day
rows. For the FR-F06 days stepper.
- Works for eSIM Access Day Pass rows (`supplier_period_num != null`). Pass the id of
  any Day Pass row of the package; the server prices from the package's daily terms.
- → `{"product_id","days","total_data_gb","retail_price","currency":"EUR"}`. Money and
  GB are strings with 2 decimals. EUR, like every price (§0.2): convert for display only.
- The client never computes or sends a price; checkout re-prices on the server (§6).
- Errors: `400 "Choose between 1 and 365 days."` · `400 "This package isn't a Day Pass,
  so it can only be bought as listed."` (fixed-data row) · `400 "This package can only
  be bought for its own N days."` (VivaPe row) · `400 "This Day Pass can't be priced for
  other durations yet. Please try again later."` (row not re-synced yet; rare) ·
  `404 "Product not found"` · `422` if `days` isn't an integer.
- **The price is not monotonic.** The supplier's discount bands (1–4, 5–9, 10–19, 20–29,
  30–365 days) make 29 days cost more than 30 (Japan below). Always show the quote and
  never extrapolate on the client.
- Real responses on beta (2026-12-08, row "Japan 3.42GB 7Days", id `df4f5c5b-7152-4252-91b0-f623f44330b5`):
  ```json
  {"product_id":"df4f5c5b-7152-4252-91b0-f623f44330b5","days":30,"total_data_gb":"14.65","retail_price":"36.90","currency":"EUR"}
  ```
  | days | 1 | 4 | 5 | 9 | 10 | 19 | 20 | 29 | 30 | 365 |
  |---|---|---|---|---|---|---|---|---|---|---|
  | total_data_gb | 0.49 | 1.95 | 2.44 | 4.39 | 4.88 | 9.28 | 9.77 | 14.16 | 14.65 | 178.22 |
  | retail_price | 1.44 | 5.76 | 6.90 | 12.42 | 13.35 | 25.37 | 25.50 | 36.98 | 36.90 | 448.95 |

  `days=0` and `days=366` → `400 {"detail":"Choose between 1 and 365 days."}`;
  "Japan 100MB 7Days" with `days=10` → `400 {"detail":"This package isn't a Day Pass, so it can only be bought as listed."}`.
- Checked on beta: every Day Pass row (152 across JP, BD, TH, US, GB, AE), quoted
  for its own `validity_days`, returns exactly its `retail_price` and `data_amount_gb`.

---

## 4. Discounts

### `POST /discounts/check` (public) — pre-login estimate
`{"code":"WELCOME"}` →
```json
{"valid":true,"code":"WELCOME","description":"...","discount_type":"PERCENT","value":"10",
 "max_discount_amount":"5.00","scoped":false}
```
or `{"valid":false,"reason":"That code has expired."}` (always 200).
`scoped:true` → say "exact saving confirmed when you sign in". Estimate:
PERCENT → `min(price*value/100, max_discount_amount, price)`; else `min(value, price)`.

### `POST /discounts/preview` (auth) — authoritative per product
`{"code":"WELCOME","product_id":"uuid"}` →
```json
{"valid":true,"code":"WELCOME","description":"...","discount_type":"PERCENT","value":"10",
 "discount_amount":"0.21","list_price":"2.1000","total":"1.8900","currency":"EUR"}
```
or `{"valid":false,"reason":"..."}`. `404 Product not found or inactive`.

---

## 5. Wallets

### `GET /wallets/my-wallets` (auth) → `WalletResponse[]`
`{"id","wallet_type":"DEFAULT|REWARD|COMMISSION","balance":"12.5000","currency":"EUR","is_frozen":false}`
- **Spendable at checkout = DEFAULT + REWARD** (reward spent first).
- REWARD is never withdrawable. COMMISSION is merchant/agent — show only if > 0.
- Order is not guaranteed — select by `wallet_type`.

### `GET /wallets/ledger?limit=50&wallet_type=` (auth) → `LedgerEntryResponse[]`
`{"id","tx_type":"CREDIT|DEBIT","amount","balance_before","balance_after","reference_type","description","created_at"}`
`reference_type`: DEPOSIT_GATEWAY, DEPOSIT_MANUAL, ORDER_PURCHASE, COMMISSION_EARNED,
ADMIN_ADJUSTMENT, REFUND, COMMISSION_TRANSFER, WITHDRAWAL_HOLD, WITHDRAWAL_REVERSED,
REWARD_EARNED, REWARD_REVERSED, AGENT_COMMISSION_EARNED, ESIM_TOPUP_PURCHASE.

### `POST /wallets/manual-deposit` (auth) → `ManualDepositResponse`
`{"amount":"1000","currency":"BDT","bank_name":"bKash Account","transaction_id":"TX123","receipt_url":null}`
- `bank_name` must equal one of `/settings/public.payment_methods[].name`.
- `currency` defaults BDT; must be a supported rate.
- Response `{"id","amount","currency","bank_name","transaction_id","status":"PENDING","created_at"}`.
- There is no customer upload endpoint for a receipt image — leave `receipt_url` null.
- **No endpoint lists my past manual deposits** — show the submission result only;
  credited deposits appear in the ledger as `DEPOSIT_MANUAL`.

### `POST /payments/shurjopay/topup?amount=500&currency=BDT` (auth, password-changed)
Query params, empty body. `amount` in `currency` (default EUR); limits checked in EUR.
→ ShurjoPay payload incl. `checkout_url` (also try `checkoutUrl`).
400s: unsupported currency · `<= 0` · outside `topup_min..topup_max EUR` · gateway gave no link.
⚠️ **Return goes to the web**, not the app: the callback redirects to
`https://triptel.co/wallet?topup=success|failed&reason=` (see §9).

---

## 6. Orders & checkout

### `POST /orders/checkout` (auth, password-changed) — **wallet only**, 202
`OrderCreateRequest`:
```json
{"product_id":"uuid","payment_method":"WALLET","discount_code":null}
```
Never send `is_buy_for_user`, `beneficiary_*`, `auto_create_user` (merchant-only →
403). → `OrderResponse` with `status:"PROCESSING"`, `esim_profile:null`.
400s: `Use POST /payments/shurjopay/order-initiate for gateway checkout` (non-wallet
method) · discount error text · `This wallet is frozen...` · `Insufficient wallet balance. Please top up.`
404 `Product not found or inactive`.

Provisioning runs in the background (10–30 s, sometimes longer). **Poll**
`GET /orders/{id}`: every 2 s for ~12 s, then every 5 s up to ~170 s. Stop on
`COMPLETED` (eSIM ready) or `FAILED`. Anything else, including timeout, = "Setting up
your eSIM" — **never a failure** (backend auto-refunds real failures to the wallet and
emails the eSIM when ready).

#### `days` on checkout — NEW, live on beta 2026-12-08 (backend FR-M02, `0131647`)
- Optional `"days": N` in `OrderCreateRequest`, on both `POST /orders/checkout` and
  `POST /payments/shurjopay/order-initiate`. The server re-prices with the quote's own
  function, so `total_amount` = the quote's `retail_price` (before any discount code).
  Leave it out to buy the row as listed (unchanged behaviour).
- The same 400s as the quote, checked before anything is charged.
- `OrderResponse` gains `day_pass_days` (int or null) and `day_pass_total_gb` (string or
  null), which are null for ordinary orders. For such an order, `GET /orders/my-esims` shows
  the bought `validity_days`, `data_amount_gb` and `product_title` (e.g.
  `"Japan 14.65GB 30Days"`). This is covered by backend tests but not yet seen live:
  no real Day Pass order has been placed on beta yet.
- Real responses on beta (2026-12-08, new throwaway account, €0 wallet), `POST /orders/checkout`:
  `days:0` → `400 {"detail":"Choose between 1 and 365 days."}` · fixed-data row with
  `days:10` → `400 {"detail":"This package isn't a Day Pass, so it can only be bought as listed."}` ·
  Day Pass with `days:30` → `400 {"detail":"Insufficient wallet balance. Please top up."}`
  (priced fine and stopped at the wallet; no order was created).

### `GET /orders/{order_id}` (auth) → `OrderResponse`
```json
{"id","order_no":"ORD-20261112-AB12CD","buyer_id","beneficiary_id","product_id",
 "total_amount":"1.8900","discount_amount":"0.2100","currency":"USD","payment_method":"WALLET",
 "status":"PENDING|PAID|PROCESSING|COMPLETED|FAILED|CANCELLED","created_at",
 "esim_profile":{"id","order_id","iccid","lpa_string","qr_code_data","smdp_address",
                 "status":"ALLOCATED|RELEASED|INSTALLED|ACTIVE|EXPIRED|SUSPENDED|REVOKED|CANCELLED",
                 "is_mock_fallback":false,"created_at"} }
```
`order.currency` mirrors the product label — treat `total_amount` as EUR (§0.2).

### `POST /payments/shurjopay/order-initiate` (auth, password-changed)
Body = `OrderCreateRequest` with **`"mobile": true`**:
```json
{"product_id":"uuid","payment_method":"SHURJOPAY","discount_code":"WELCOME","mobile":true}
```
→ ShurjoPay payload + `"order_id"`, `"order_no"`. Open `checkout_url` (§9). Order is
`PENDING` until the callback confirms payment, then `PROCESSING` → poll as above.
502 `Could not start ShurjoPay checkout: ...` (no order left behind).

### `GET /orders/my-esims` (auth) → list (newest first)
Every profile where I'm buyer **or** beneficiary:
```json
{"id":"<esim profile id>","order_id":"<order id>","order_no","product_title","data_amount_gb":1.0,"is_unlimited":false,
 "validity_days":7,"iccid","lpa_string","qr_code_data","smdp_address",
 "status":"ALLOCATED","is_mock_fallback":false,"created_at",
 "activated_at":null,"expires_at":null,"is_beneficiary":true}
```
- `order_id` added 2026-11-18 for the chat "share an order" feature
  (FR-C903) — the field the WS section's `shared_order.esim_profile_id`
  effectively maps back to; confirmed live.
- Orders still provisioning (no profile yet) are **not** in this list.
- `data_amount_gb/validity_days` are the **original purchase** — after a top-up they
  are stale. Use `/esims/{id}/status` for real totals.
- `activated_at/expires_at` stay null until installed: say "Validity starts on install".
- No `share_token` here — get `share_url` from the status endpoint.

---

## 7. eSIM status, tracking & top-up

### `GET /esims/{esim_id}/status` (auth)
Cached 5 min server-side; never fails because the supplier is down (returns last
snapshot + error).
```json
{
  "esim_id":"uuid","order_no":"ORD-...","purchased_at":"...",
  "product":{"title":"Japan 1GB 7Days","validity_days":7,"is_unlimited":false,"data_amount_gb":"1.00"},
  "iccid":"8985...","lpa_string":"LPA:1$smdp.io$ABC","qr_code_data":"LPA:1$...",
  "smdp_address":"smdp.io","matching_id":"ABC","supplier_reference":"<supplier txn id>",
  "supplier":"esimaccess|vivape","esim_status":"ALLOCATED",
  "status":{"label":"Not installed yet","code":0,"is_installed":false,"is_activated":false,"device_model":null},
  "usage":{"used_mb":"0","used_bytes":0,"formatted":"0.00 MB","allowance_mb":"3072.00",
           "remaining_mb":"3072.00","remaining_formatted":"3.00 GB","used_pct":0.0,"is_unlimited":false},
  "validity":{"days":21,"activated_at":null,"expires_at":null,
              "note":"Validity starts when you install this eSIM — 21 days from then."},
  "share_url":"https://triptel.co/track/<token>",
  "history":[], "daily_breakdown":[],
  "telemetry":{"fetched_at":"...","error":null,"available":true}
}
```
- **Use `usage.allowance_mb` and `validity.days` — they include top-ups.**
  `product.*` is the original plan.
- Unlimited: `allowance_mb`/`remaining_mb`/`used_pct` are `null` — no progress bar.
- `esim_status` drives actions: `SUSPENDED`/`REVOKED`/`CANCELLED`/`EXPIRED` → no
  install button, no top-up, show a status banner.
- `status.device_model`: only VivaPe supplies it; eSIM Access → always `null`.
- `history[]` (VivaPe only) items may contain `eid`; `daily_breakdown[]` VivaPe only.
- `telemetry.error` non-null → show "Live usage temporarily unavailable" + `fetched_at`.
- `share_url` points to the **web** tracking page.
- **eSIM Access status labels: CHANGED, live on beta 2026-12-08 (backend `10c8b05`).**
  `status.label` uses eSIM Access's own terms. `is_installed` means "on the phone";
  `is_activated` means "the plan's validity clock is running" (first network use):

  | `label` | `is_installed` | `is_activated` | Meaning |
  |---|---|---|---|
  | `Not installed yet` | false | false | ready to install |
  | `Onboard` | **true** | false | installed, no data used yet (validity hasn't started) |
  | `In use` | true | true | plan running |
  | `Data used up` | true | true | all data used |
  | `Expired` | true/false | true/false | past validity |
  | `Cancelled` / `Revoked` / `Suspended` | usually false | false | no longer usable |
  | `Removed from phone` | false | false | deleted from the handset before use |

  Before this, `Onboard` came back as `Not installed yet` / `is_installed:false`.
  For Onboard, `validity.note` = `"Installed. Validity starts when it first connects to a
  mobile network — N days from then."` and `expires_at` stays `null`. New fields
  `status.supplier_status` / `status.supplier_smdp_status` (raw eSIM Access
  esimStatus/smdpStatus, e.g. `"GOT_RESOURCE"`/`"ENABLED"`; `null` for VivaPe) are for
  support. Show `label`, not these. Checked against beta's real eSIM Access data: 3 of
  20 eSIMs are Onboard.

### `POST /esims/{esim_id}/refresh` (auth, 20/min) — same shape, forces a re-fetch
Server also enforces a per-eSIM cooldown; disable the button for ~30 s after use.

### `GET /esims/public/{token}` (public, 60/min) — same shape, `share_url:null`, no EIDs
404 `Not found` for unknown/short tokens. Token = last path segment of a
`https://triptel.co/track/<token>` link.

### `GET /esims/{esim_id}/topup-options` (auth) → `TopupOptionResponse[]`
`{"package_code","title","data_amount_gb":"1.00","validity_days":7,"retail_price":"2.10","currency":"..."}`
Live from the supplier, never cached. **Empty list = top-up not available** (any
non-eSIM-Access eSIM, or not delivered) → hide the section entirely.

### `POST /esims/{esim_id}/topup` (auth, 10/min) — pay from wallet → `EsimTopupResponse`
`{"package_code":"..."}` →
`{"id","esim_profile_id","package_code","title","data_amount_gb","validity_days","retail_price","currency","status":"PENDING|COMPLETED|FAILED","created_at","completed_at"}`
Synchronous. 400 with message for unavailable package / insufficient balance. On a
supplier failure the debit is refunded and status `FAILED`.

### `POST /payments/shurjopay/esim-topup-initiate?esim_id=<uuid>` (auth, password-changed)
Body `{"package_code":"..."}` → ShurjoPay payload + `"topup_id"`.
⚠️ Return goes to the **web**: `https://triptel.co/my-esims/{esim_id}?topup=success|failed`.
After the user returns, re-load `/esims/{id}/status` (allowance grows on success).

**Top-up payment choice** (same as first purchase): if DEFAULT+REWARD ≥ price → offer
Wallet vs ShurjoPay; else go straight to ShurjoPay.

### Install links (client-side, from `lpa_string`)
```
iOS 17.4+ : https://esimsetup.apple.com/esim_qrcode_provisioning?carddata=<urlencoded LPA>
Android   : https://esimsetup.android.com/esim_qrcode_provisioning?carddata=<urlencoded LPA>
```
Only when `lpa_string` starts with `LPA:`. Manual fallback: SM-DP+ address +
matching ID (copyable). QR = `qr_code_data` (or `lpa_string`).

---

## 8. Referrals

### `GET /referrals/validate?code=ABC` (public)
→ `{"valid":true,"referrer_username":"bob","joining_reward":"1.00","currency":"EUR"}` or `{"valid":false}`.
### `GET /referrals/me` (auth)
```json
{"code":"ALICE12","is_enabled":true,
 "events":{"JOINING":{"referrer":"1.00","referred":"1.00","enabled":true},
           "FIRST_PURCHASE":{...},"NEW_MERCHANT":{...}},
 "promo_balance":"2.00","total_earned":"3.00","referred_count":2,
 "referred":[{"username":"carol","joined_at":"...","role":"USER"}],
 "rewards":[{"event":"JOINING","referred_username":"carol","amount":"1.00","status":"GRANTED","created_at":"..."}],
 "currency":"EUR","share_url":"https://triptel.co/auth/register?ref=ALICE12",
 "can_claim":true,"referred_by":null}
```
Hide NEW_MERCHANT in this app (merchant feature). `is_enabled:false` → hide the programme.
### `POST /referrals/claim` (auth) `{"code":"BOB123"}` (3–16 chars)
→ same summary with `can_claim:false`. 400: already has a referrer · invalid · self · after first completed purchase.

---

## 9. ShurjoPay hand-off (all gateway flows)
The backend gives a `checkout_url`; ShurjoPay returns to the backend
`GET /payments/shurjopay/callback?order_id=...`, which then **redirects**:

| Flow | Initiated by | Final redirect |
|---|---|---|
| eSIM purchase | `order-initiate` with `mobile:true` | `triptel://payment-callback?order=<order_id>` or `triptel://payment-callback?payment=failed&reason=<r>` |
| Wallet top-up | `shurjopay/topup` | `https://triptel.co/wallet?topup=success` / `?topup=failed&reason=` |
| eSIM top-up | `esim-topup-initiate` | `https://triptel.co/my-esims/<id>?topup=success|failed` |

Open checkout in an in-app **WebView** and intercept navigation: stop on any
`triptel://` URL, or on a URL starting with `https://triptel.co/wallet` /
`https://triptel.co/my-esims` (beta's `FRONTEND_BASE_URL` may be `https://beta.triptel.co`
— match both hosts). Parse the query, close the WebView, then **re-read server state**
(order poll / wallets / eSIM status) — the redirect query is a hint, not proof.
Also let `intent://`/bKash/Nagad app links open externally. Backend gap (logged):
wallet and eSIM top-ups have no `-M-` mobile variant yet.

---

## 10. Withdrawals (KYC-gated)

### `GET /withdrawals/config` (auth)
```json
{"min_amount":"5","max_amount":"500","fee_type":"PERCENT|FLAT","fee_value":"1.5",
 "payout_currency":"BDT","processing_time":"1-3 business days","is_enabled":true,
 "base_currency":"EUR","note_categories":["withdrawal","commission","refund","renew","business","other"],
 "balance":"12.00","can_withdraw":false,"blockers":["..."],"kyc_verified":false,
 "kyc_status":null,"account_count":0}
```
Show `blockers` verbatim; if KYC is a blocker offer "Verify now" (FR-1002).
### Payout accounts
- `GET /withdrawals/accounts` → `[{"id","account_type":"BANK|MOBILE","bank_name","holder_name","account_number","branch_name","routing_number","is_default"}]`
- `POST /withdrawals/accounts` `{"account_type":"MOBILE","bank_name":"bKash","holder_name":"Alice","account_number":"017...","branch_name":null,"routing_number":null,"is_default":false}` (bank_name 2–120, holder 2–160, number 4–64). Max 5; duplicate → 400. First account becomes default.
- `POST /withdrawals/accounts/{id}/default` → `{"status":"success"}`
- `DELETE /withdrawals/accounts/{id}` → `{"status":"success"}`; 400 if a pending withdrawal uses it.
### Requests
- `GET /withdrawals?limit=50`, `GET /withdrawals/{id}`, `POST /withdrawals/{id}/cancel` (pending only)
- `POST /withdrawals` (password-changed) `{"amount":"10","bank_account_id":"uuid","note_category":"withdrawal","note":"..."}` (note ≤ 500)

Withdrawal object:
```json
{"id","reference_no","amount","fee_amount","net_amount","note_category","note",
 "account":{...snapshot},"account_line":"bKash · 017… · Alice","status":"PENDING|PAID|REJECTED|CANCELLED",
 "payout_currency":"BDT","conversion_rate":null,"payout_amount":null,"payment_reference":null,
 "has_proof":false,"rejection_reason":null,"reviewed_at":null,"created_at"}
```
`amount/fee/net` are EUR; `payout_amount` is in `payout_currency`, frozen at approval.

---

## 11. KYC

- `GET /kyc/me` → `{"submitted":false,"status":null}` or `{"submitted":true,"status":"PENDING|APPROVED|REJECTED","document_type":"NID|PASSPORT|DRIVING_LICENSE|BIRTH_CERTIFICATE|OTHER","rejection_reason":null,"submitted_at":"..."}`
- `POST /kyc/submit` multipart: `nid_number` (text), `document_type` (optional — see below), `document_front` (file, required), `document_back` (file, optional). PNG/JPEG/WEBP/PDF, ≤ 5 MB each. Resubmitting resets to PENDING (and replaces the document type). → `{"status":"success","submission_status":"PENDING"}`

### KYC `document_type` — NEW, live on beta 2026-12-08 (backend FR-M03, `c34608b`)
- `document_type` is one of `PASSPORT`, `NID`, `DRIVING_LICENSE`, `BIRTH_CERTIFICATE`, `OTHER`
  (exact uppercase strings). **Optional; omitted = `NID`**, so builds that don't send it keep working.
- `nid_number` keeps its name but now means **"document number"** of whichever type was chosen.
- Any other value → **422** before anything is saved (nothing is submitted).
- Submissions from before this field existed read back as `"NID"`.
- Real responses on beta (2026-12-08, throwaway test account):
  - `document_type=LIBRARY_CARD` → `422 {"detail":[{"type":"enum","loc":["body","document_type"],"msg":"Input should be 'PASSPORT', 'NID', 'DRIVING_LICENSE', 'BIRTH_CERTIFICATE' or 'OTHER'",...}]}`
  - no `document_type` → `200`, then `GET /kyc/me` → `{"submitted":true,"status":"PENDING","document_type":"NID","rejection_reason":null,"submitted_at":"2026-12-08T03:41:28.359957+00:00"}`
  - `document_type=PASSPORT` (resubmit) → `200`, then `GET /kyc/me` → `{"submitted":true,"status":"PENDING","document_type":"PASSPORT",...}`
- Staff see the type in the admin KYC queue.

---

## 12. Support

- `GET /support/categories` (public) → `[{"value":"ESIM","label":"eSIM not working"},{"value":"PAYMENT",...},{"value":"REFUND"},{"value":"ACCOUNT"},{"value":"PARTNER"},{"value":"OTHER"}]` — hide PARTNER in this app.

### `GET /support/faq` (public) → FAQ article list — NEW, live on beta 2026-12-08 (backend FR-M04, `ddb8692`)
The staff-written help articles (the same ones the support AI answers from). No auth,
no `Authorization` header needed. Admins edit them at `/admin/faq` (not this app).
- Query params, both optional:
  - `q` — case-insensitive substring match on title, body or the tags text (≤ 200 chars).
  - `tag` — exact match on one whole tag, case-insensitive (`tag=data` does **not**
    match an article tagged `data-roaming`).
- Response: `200` with a JSON array, **active articles only**, ordered by `title`
  (there's no admin-set order). Each item:
  `{"id": "<uuid>", "title": "<str>", "body": "<str, plain text>", "tags": ["<str>", ...]}`
  — `tags` is already split and trimmed; `[]` when an article has none.
- No match / no articles → `200 []` (never 404). A `q`/`tag` over the length limit → `422`.
- Real response on beta (2026-12-08), which has **no FAQ articles yet**:
  `GET https://beta.triptel.co/api/v1/support/faq` → `[]`, and `?q=zzzz` / `?tag=activation` → `[]` (HTTP 200).
  Show a real empty state; never fall back to made-up FAQ text. The item shape above is
  the backend's tested contract (`backend/tests/test_support_faq_public.py`), e.g.
  `{"id":"…","title":"Installing your eSIM","body":"Scan the QR code from My eSIMs.","tags":["install","qr"]}`.
- No categories field exists: build FR-R23's category chips from `tags`.
- `GET /support/tickets` → up to 100, newest activity first:
  `{"id","reference","subject","category","status","order_id","created_at","last_message_at","resolved_at","closed_at"}`
- `POST /support/tickets` multipart: `subject`, `body` (optional now — see note below; ≤ 5000), `category` (default OTHER), `order_id` (optional, link an eSIM's order), `shared_order_id`/`shared_product_id` (optional, mutually exclusive with each other — FR-C903, see WS section below), `files` (repeatable, ≤ 5, ≤ 5 MB each; png/jpeg/webp/heic/pdf/txt) → ticket + `messages`
- `GET /support/tickets/{id}` → ticket + `messages:[{"id","body","is_staff","author_id","author":"You|Support","author_avatar_url":"<url>|null","message_type":"TEXT|ORDER_SHARE|PRODUCT_SHARE","shared_order":{...}|null,"shared_product":{...}|null,"created_at","attachments":[{"id","name","content_type","size_bytes","url":"/api/v1/support/attachments/<id>"}]}]`
  - `shared_order`: `{"id","order_no","status","total_amount","currency","product_title","esim_profile_id":"<id>|null"}` — `esim_profile_id` is the id `GET /orders/my-esims`/`GET /esims/{id}/status` use; null while the order hasn't provisioned an eSIM yet. `null` instead of a `shared_order` object at all means the shared order was deleted (`ON DELETE SET NULL`) — still a readable message, just nothing to link to.
  - `shared_product`: `{"id","title","data_amount_gb","validity_days","is_unlimited","retail_price","currency","country_slug"}` — `country_slug` is the same slug `GET /catalog/countries` computes, for building a destination link if this app ever wants one. Same null-on-delete behavior as `shared_order`.
  - `message_type` is explicit, never infer it from whether `shared_order`/`shared_product` is non-null.
  - **AI assistant (live on beta 2026-11-29, backend FR-C507/C513-C516):** every message also has `"sender_type":"CUSTOMER|STAFF|AI"`; an AI message has `author:"AI Assistant"`, `is_staff:false`, `author_avatar_url:null`. Render it on the support side of the thread with its own visible "AI" badge — never identical to a staff reply (backend Rules.md). Ticket objects carry `"ai_enabled": true|false` and `"is_guest"`.
  - **`message_type:"PRODUCT_LIST"`** (AI only, for now): `shared_products: [<same shape as shared_product>, ...]` in display order, up to 20 — one message, several package cards. `shared_products` is `[]` on every other type. Each card: tap → the package page; a Buy Now button → the same purchase flow as this app's package screen. The web folds lists longer than 5 behind "Show all N". `currency` on these is always `"EUR"` (§0.2 — convert for display).
  - `body` may be the literal `"(attachment only)"` on a card-only message — don't show it as text (same rule the web uses).
- `POST /support/tickets/{id}/messages` multipart `body` (optional — see note below), `shared_order_id`/`shared_product_id` (optional, mutually exclusive), `files` → updated ticket. Replying to a resolved ticket reopens it; a CLOSED ticket rejects replies (400). After a customer message, an AI reply may arrive a few seconds later over the ticket WebSocket (as a normal `message` event, preceded by `typing` events `from:"staff"`) — never poll for it.
  - ⚠️ **Real bug hit on web, fixed 2026-11-18, matters for this client's multipart encoder too:** sending `body` as an empty string used to 422 ("Field required") on both endpoints above — Starlette's multipart parser treated an empty-string value for a *required* `body` field as the field being absent entirely, not "present but empty." Fixed server-side (`body` now defaults to `""`), so sending an explicitly-empty `body` field (e.g. for a share-only message with no extra text) now works correctly — but if this client's multipart library ever *omits* a field entirely when its value is empty (several do, check the one in use), always send `body` as a field with value `""` rather than skipping it, to be safe either way.
- ⚠️ **Every message needs content** (confirmed live 2026-12-06): `POST /support/tickets` and `POST .../messages` with no text, no file and no share answer **400 `"Write a message or attach a file."`**. `body` may be `""` only when a file or a `shared_*_id` is sent. So a "new chat" must not create a ticket until the customer's first real message (FR-C905).
- `POST /support/tickets/{id}/close`
- **Guest chat — signed-out customers (live on beta since 2026-11-20, backend FR-C401–C405).** No JWT anywhere in these calls; the guest token goes in the form/query, never in an `Authorization` header:
  - `POST /support/guest/session` (no body) → `{"guest_token":"<uuid>"}`. Mint once, keep it (it's the guest's whole identity — store like the JWT, never log it). Nothing is created server-side until a ticket is.
  - `POST /support/guest/tickets` multipart: `guest_token` (required), `subject` (≥ 3 chars), `body`, `category` (default OTHER), `guest_email` (optional), `shared_product_id` (optional), `files` → ticket + `messages` (same shape as `GET /support/tickets/{id}`, with `"is_guest": true`). There is **no** `order_id`/`shared_order_id` for guests — order ownership can't be verified without an account.
  - `POST /support/guest/tickets/{id}/messages` multipart: `guest_token`, `body`, `shared_product_id` (optional), `files` → updated ticket.
  - `GET /support/guest/tickets/{id}?guest_token=<token>` → ticket + `messages`. A wrong token or someone else's ticket → **404** (same as "doesn't exist", deliberately).
  - There is no guest ticket *list* endpoint — keep the one active guest ticket id locally.
  - Live updates: the same ticket WS below, with `?token=<guest_token>` instead of the JWT. A token that doesn't own the ticket → close **4401**.
  - `POST /support/guest/claim` (**authed**, multipart `guest_token`) → `{"claimed": <n>}`: moves every ticket that guest token owns onto the signed-in account (messages untouched), after which that token owns nothing. Call it once right after sign-in; never block sign-in on it.
- `GET /support/attachments/{id}` (auth) → file bytes. Download with the Bearer header (image widgets can't add it by themselves).

### Real-time chat WebSocket — ✅ LIVE, confirmed end-to-end on beta (2026-11-18)
Replaces the earlier "planned" version of this section. Confirmed for real,
not just deployed: connect/auth, a real broadcast sent by one client and
received by a second real socket, reconnect behavior, and the datetime-
serialization bug that initially broke broadcast delivery in production
(found via live beta logs, fixed, reverified) — see
`D:\eSim\claude-progress.md`'s 2026-11-18 "Real production bug" entry for
the full account. `D:\eSim\docs\Architecture.md`/`Rules.md` have the
backend-side design; this is the client-facing contract.

- `WS wss://beta.triptel.co/api/v1/ws/support/tickets/{ticket_id}?token=<jwt>`
  — same ownership rule as the REST endpoints (ticket's `user_id` or staff).
  For a guest ticket (FR-C908) pass the `guest_token` as `token` instead; the
  server tries it as a JWT first, then as a guest token.
  A WS handshake can't carry an `Authorization` header from a browser, so
  the web client sends the token this way too — match it exactly, don't
  invent a header-based auth path for this one connection just because
  this client *can* set WS handshake headers.
  - **Rejected connections close immediately** with an app-level code, no
    response body (a WS handshake has none to put a reason in):
    `4401` = missing/invalid token, `4403` = valid token but not this
    ticket's owner and not staff. Neither is retryable with the same
    token — don't reconnect-with-backoff on these two codes specifically
    (see Reconnect below).
  - Inbound, you may send `{"type":"typing"}` — ephemeral, never
    persisted, no ack. Don't poll for its absence; the recipient clears
    its own typing indicator ~3s after the last one arrives.
  - Outbound, you'll receive:
    - `{"type":"message","message":{<exact same shape as
      GET /support/tickets/{id}'s messages[] entries, documented above>}}`
      — fired once per new message (yours too; the sender's own socket
      also receives its own message back over the ticket channel, so
      dedupe by `id` against whatever you already optimistically
      rendered or just-fetched via the REST POST's response).
    - `{"type":"typing","from":"customer"|"staff"}` — the *other* side
      only; your own typing events are never echoed back to you.
  - There is no `ticket_status`-only event — a status change (e.g. staff
    resolves the ticket) arrives as part of the next `message` event's
    ticket state via a REST re-fetch, or is picked up on reconnect. If a
    live-without-reconnecting status update turns out to matter for this
    app, that's new scope (not currently built on web either) — raise it
    rather than assuming the event exists.
- `WS wss://beta.triptel.co/api/v1/ws/support/queue?token=<jwt>` — **staff
  only** (`4403` for a non-staff token). Not relevant to this customer-only
  app; documented so it isn't confused with the ticket channel above if
  ever seen in backend logs.
- Writing a message is still `POST /support/tickets/{id}/messages` (REST,
  unchanged) — the WS only pushes what that endpoint already durably
  wrote. Never send a chat message over the WS connection itself.
- **Reconnect:** exponential backoff, e.g. 1s/2s/4s/8s/16s capped at 30s —
  not a tight retry loop. Skip reconnecting entirely on a `4401`/`4403`
  close (the same token will fail identically every time). On a
  successful *reconnect* (not the first connect), re-fetch
  `GET /support/tickets/{id}` to catch anything sent while disconnected —
  the socket is never the only source of truth. While disconnected, the
  thread still works via the existing REST fetch/reply, just not live —
  never a hard error blocking viewing or sending.
- **Known, accepted limitation, carried over from the backend design:**
  the connection manager is a single in-process registry — correct only
  because `esim-backend`/`esim-backend-beta` are single-instance
  containers today. If that ever changes, this client needs no changes;
  it's a backend-side concern only (flagged here so no one "fixes" a
  client symptom that's actually this).

---

## 13. Endpoints that do NOT exist (don't build against them)
- Refresh token, logout (logout = delete local token).
- Push-notification device registration (all notifications are email).
- Order history list (only `my-esims` + single order).
- List of my manual deposits; receipt upload.
- Handset/device-compatibility API — compatibility is detected **on the device**
  (see `docs/Functional_Requirements.md` FR-950..953) plus a curated list in the app.
- Account deletion endpoint (store policies require one — logged as backend gap).

## 14. Changes since the React Native app's docs (eSIM Access era)
- `ESIMStatus` gained `SUSPENDED`, `REVOKED`, `CANCELLED`.
- Status response gained `supplier`, `esim_status`; totals now include top-ups.
- New: top-up options / wallet top-up / gateway top-up endpoints.
- Products: Day Pass (`supplier_period_num`), unlimited fixed plans, regional
  pseudo-countries with `coverage_countries`, `region == "Regional"`.
- eSIM Access products are labelled `USD` (§0.2).
- 2026-11-18: new `GET /catalog/featured` for the destination-search sheet's top
  "Global" card (§3; Home's banner since FR-R05) — requested for this app, backed by a new
  `Product.is_storefront_highlight` admin flag, not `is_featured`.
- 2026-12-08: new public `GET /support/faq` (§12, backend FR-M04) — unblocks FR-R23.
- 2026-12-08: KYC `document_type` on `POST /kyc/submit` and `GET /kyc/me` (§11, backend FR-M03) — unblocks FR-F15b.
- 2026-12-08: `CountryResponse.image_url` (§3, backend FR-M01) — unblocks FR-F03.
- 2026-12-08: `/esims/{id}/status` labels follow eSIM Access (`Onboard` = installed, not yet used; `is_installed` now true for it) + `supplier_status`/`supplier_smdp_status` (§7); destination photos can be admin-uploaded, served as WebP from this site (§3).
- 2026-12-08: Day Pass for any days: `GET /catalog/products/{id}/day-pass-quote` (§3) + `days` on checkout (§6) (backend FR-M02) — unblocks FR-F06b.
- 2026-11-19: real-time chat WS (§12) went from "planned" to confirmed live;
  `GET /orders/my-esims` gained `order_id`; the support message shape gained
  `author_avatar_url`/`message_type`/`shared_order`/`shared_product`;
  `shared_order_id`/`shared_product_id` are new optional fields on both
  ticket-write endpoints.

## 15. eSIM adapter orders (backend FR-A01, added 2026-12-18)
`POST /adapter-orders` — public. With a valid user `Authorization` the order
is linked to the account (and a confirmation goes to the account email); a
missing or bad token is simply a guest order, never a 401.

Body: `{full_name (2-120), phone (>= 6 digits), email?, address (8-1000),
quantity (1-10), note?, source: "APP" | "WEB"}`. The app always sends `APP`.

`201` → `{id, order_no: "ADP-XXXXXX", status: "NEW", full_name, phone, email,
address, quantity, note, source, staff_note, user_id, created_at, updated_at}`.
`422` invalid field; `429` more than 5 orders an hour from one client.

No price or payment exists for the adapter: the team is emailed and calls the
customer to confirm price and delivery. Staff work the orders in the web
admin console (`/admin/adapter-orders`, staff-only, never called by the app).
The website's order form is `https://<host>/adapter`.

## 16. Push notifications (backend FR-N01..N03, added 2026-12-19)
All need the user's bearer token.

`POST /notifications/devices` `{token (FCM registration token), platform:
"android" | "ios", app_version?}` → `204`. Upsert by token: whoever registered
it last owns it. `DELETE /notifications/devices/{token}` → `204` (own only).

`GET /notifications?limit=50` → `[{id, kind: "ADMIN" | "EXPIRY" | "LOW_DATA",
title, body, data: {string: string}, created_at}]`, newest first: the user's
own plus broadcasts sent after they signed up.

Push payload (FCM): `notification {title, body}`, Android channel
`triptel_alerts`, `data` = the same `data` map. Package alerts send
`{"type": "esim", "esim_id": "<id>"}` → the app opens `/my-esims/<id>`.
Alerts fire once per eSIM per threshold: <= 3 days left, <= 1 day left,
<= 20 % data left (hourly job). Staff send from the web admin
(`/admin/push-notifications`, staff-only, never called by the app).

