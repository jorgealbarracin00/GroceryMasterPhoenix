# GroceryMaster Functional Specification

**Scope:** observed implementation in the `GamaGroceries` iOS codebase.
**Purpose:** a rebuild reference for Grocery Master Next. This document records implemented behaviour and compatibility contracts, not design intent. Where source contains an unused prototype or a missing capability, it is labelled accordingly.

## 1. Product summary

GroceryMaster is a light-theme, real-time shared household grocery application for iPhone and iPad. A signed-in user gets a permanent personal **Home Group**, which is also usable as a solo list. Users can share a current household by invitation, then maintain a continuously reused grocery list, shop-specific views, selected pantry reminders, and live “currently shopping” presence.

The production application is a single iOS SwiftUI target. Firebase Authentication, Cloud Firestore, StoreKit 2, and Apple Sign In are active dependencies. Firebase Analytics and Crashlytics are linked but have no app-level calls in this source.

```mermaid
flowchart TD
  A[Launch] --> B{Firebase user exists?}
  B -- no --> C[Apple Sign In]
  C --> D[Create/update users/{uid}]
  D --> E[Create or restore permanent Home Group]
  B -- yes --> D
  E --> F[Home]
  F --> G[Shopping session]
  F --> H[Pantry]
  F --> I[Household / membership]
  F --> J[Settings]
```

## 2. Application lifecycle and authentication

### Startup and session restoration

* `UIApplicationDelegate` configures Firebase before the SwiftUI scene is shown. The sole `WindowGroup` forces light appearance.
* The root shows **Sign In** unless Firebase Auth reports a user; otherwise it shows **Home**. The legacy `ContentView` is a Hello World placeholder and is not navigated to.
* StoreKit configuration runs as an asynchronous root-view task. It loads products/current entitlements and begins transaction monitoring.
* On every Firebase auth-state change, the app writes/merges the user document and restores or creates a Home Group. If the authenticated UID differs from the previously active UID, locally persisted group state is cleared before restoration.
* Sign out, auth disappearance, account deletion preparation, and explicit local-session clearing terminate live shopping presence, clear StoreKit context, reset profile values, and clear all persisted group-selection aliases.

### Apple Sign In workflow

1. The sign-in screen explains that an account-linked Home Group will be created.
2. Tapping the standard black **Sign in with Apple** control requests full name and email, with a 32-character random nonce SHA-256 hashed for Firebase.
3. The Apple identity token and raw nonce are exchanged for a Firebase Apple OAuth credential.
4. On success, the Apple name (when Apple supplies it) updates Firebase Auth’s profile and the local/Firestore display name. On later sign-ins Apple may not resupply the name; the app restores `displayName`/legacy `name` from Firestore.
5. A new `users/{uid}` document receives the account-owned 14-day trial start timestamp. Existing documents are merged without resetting the trial.
6. If the user lacks `homeGroupId`, an owner Home Group, owner member document, and invite-code document are created. If it exists, the stored current group is restored, defaulting to Home Group.
7. Errors show beneath the sign-in button; a spinner replaces normal idle feedback while the operation is active.

### First launch and authentication edge cases

* The app is **not** anonymous-auth despite an old internal rules document mentioning it; actual entry requires Apple Sign In.
* A Firebase/Firestore error during user-document existence checking falls back to a merge write. Failure to look up/construct a home group logs an error and leaves the screen without an explicit recovery UI.
* Cached names are used only when their stored UID matches the new auth UID, avoiding cross-account name leakage on the same device.
* A Home Group is intended as permanent: users who leave someone else’s group return to it.

## 3. Navigation and screen hierarchy

Home presents the main surface. Buttons/sheets push or present Pantry, shopping, users/household, shops editor, paywall, and settings; navigation is SwiftUI `NavigationStack`-based. Phone has a condensed home experience and iPad provides an adaptive multi-column dashboard.

```mermaid
flowchart LR
  Home -->|shop / Start shopping| Shopping[Shopping View]
  Home -->|Pantry| Pantry
  Home -->|people| Users[Household]
  Users --> Group[Group detail]
  Users --> Join[Join by code or QR]
  Users --> Invite[QR invite]
  Home --> Shops[Edit shops]
  Home --> Paywall[HOME+ paywall]
  Home --> Settings
  Settings --> Game[Hidden Grocery Invaders]
```

## 4. Home: continuous household list

### Purpose

Home is the planning surface: add items, select the intended shop, see the shared living list, monitor household status, and launch shopping.

### User workflow

1. Home loads the selected-country shop catalogue, visible shops, group shopping items, group members, pantry magnets, Buy Again statistics, recent purchases, active sessions, and entitlement state through Firestore snapshot listeners.
2. The user chooses **Any** or a selected shop from the shop row/wheel. The selected shop determines the destination for a new item.
3. The user taps the add field/card or its add sheet, enters an item or chooses a supplied dictionary suggestion, then submits.
4. The app trims whitespace, resolves a catalog anchor/category, checks for an unfinished semantic duplicate, and either displays a duplicate alert or writes the item.
5. The living list updates in real time. Users can mark an item bought, alter quantity, toggle option pills, move it to a shop, or delete it.
6. Tapping a shop action launches Shopping for the selected real shop and starts/publishes the caller’s live shopping session.

### List UI and interactions

* The home header provides household/user access, shop selection, Pantry, start-shopping, and status actions appropriate to group access.
* Shop bubbles show names/symbols/colours and a badge for unfinished assigned items. **Any** is always present and cannot be deselected.
* Each list row shows completion checkbox, name, owner initial/colour, shop context, relative age, quantity stepper, and condition pills. Completed rows are visually softened. Rows are sorted with unfinished items before completed items, then by their existing Firestore order/client ordering; the older generic engine has a separate old-needed-first algorithm but is not the active list implementation.
* Row actions include delete, quantity increment/decrement, move to an available shop, and options menu toggles: **Not urgent**, **On sale only**, **Favourite**, and **Bulk buy**. Toggling/quantity/move writes a merged Firestore update immediately. Delete removes the document; no user-facing undo implementation exists in the current Home UI.
* An item begins at quantity 1, unfinished, and all option flags false. It contains creator name/initial/stable palette colour and an automatically resolved grocery category.
* Completing an item writes `isDone=true`, `boughtByUserId`, and update time. Home detects transitions after its first snapshot and plays the bundled checkout beep for other/new completion events. A successful buy also records Buy Again/recent-purchase data.
* Pantry magnets form a quick strip; adding a magnet’s item avoids duplicate list insertion when an unfinished equivalent exists.
* Buy Again/recently bought panels are shown prominently on iPad. Buy Again items are ranked from statistics and have a compact re-add path.

### Duplicate prevention

Duplicate prevention applies when adding on Home and Shopping. It considers only unfinished items. Both requested and existing names are normalized to lowercase alphanumeric words, with simple trailing `s` singularisation. If **any word** overlaps, the app blocks the add and shows who added the matching item, when, and which shop. This is deliberately broad: e.g. shared words can cause a warning. The code presents a warning rather than silently merging items.

### Home access states

Shared data is accessible only when the current group is sponsored or its trial is active. Solo/owner states retain local/current-user list behaviour; locked shared groups stop shared listeners and show a lock/solo notice and paywall route. Home derives user-visible owner/member trial/expired/sponsored labels from group owner and entitlement data.

## 5. Shopping: execution at a shop

### Purpose and entry

Shopping is a focused execution view. The user explicitly selects a shop; no location/GPS capability exists. Starting from Home publishes their live presence and opens Shopping.

### Workflow

1. Shopping selects the persisted active shop when possible, otherwise a valid real shop; it never continues with the synthetic **Any** shop as its active selection.
2. The selected shop strip displays available shops and unfinished-item counts. Switching shop updates the caller’s active presence document.
3. The list filters to items assigned to that shop plus **Any** items. It can group by inferred category.
4. The user checks items off, adjusts quantity, toggles the same options, deletes, moves an item, adds typed/suggested items, or adds a pantry magnet item.
5. Completed items are briefly represented as done and recorded in Buy Again statistics. If a bought item matches a pantry magnet, the pantry state is changed to “needs restock”; unchecking restores its previously held pantry estimate for that Shopping-session memory.
6. **Stop Shopping** deletes the caller’s active-session document and dismisses/returns from the focused workflow.

### UI, empty and error states

* A broadcast banner reports active co-shoppers for the group. It has a visually animated/pulsing presentation.
* The header/controls include stop shopping, add item, shop picker, grouping toggle, pantry magnets, and adding-to indicator.
* Empty text is randomly selected when a formerly populated focused list becomes empty; it is not a persistence contract.
* Add input uses the same duplicate detection. Suggestions come from the static grocery anchor catalogue, not remote AI/voice processing.
* Firestore listener/write errors are printed to console; normal shopping UI does not present a general offline/error banner or retry control.

## 6. Pantry

### Purpose

Pantry is a curated “running out” reminder system, not stock inventory. Only catalogue items deliberately selected by the household become magnets.

### Workflow and UI

1. Pantry displays a searchable, grouped static visual catalogue (sections and items) in a responsive grid.
2. Tapping an item creates/refreshes a selected pantry magnet. Selected magnets appear separately with remove/restock controls and decrement/increment day controls.
3. A magnet has an item title/icon/emoji/colour, either a depletion estimate/date or `needsRestock`, and visual status. It can be added to Shopping from Home/Shopping using the corresponding quick chip.
4. Pantry listens to `groups/{groupId}/pantryMagnets` when a current group is available. It also maintains a local UserDefaults copy and recognizes legacy local/group key aliases.

### Pantry business rules and migration

* New magnets are given a negative timestamp-derived `sortIndex`, so newly created magnets sort first without rewriting peers. Updates deliberately omit `sortIndex` to avoid disturbing another member’s ordering.
* The legacy `daysLeft` field remains written/read. A document without modern flags derives `needsRestock` from `daysLeft < 0`, and derives a depletion date from `lastUpdatedAt + legacy days` when possible. This is an in-place compatibility migration, not a batch migration.
* A missing/no-group environment falls back to locally stored magnets; local and remote changes emit `groceryMaster.pantryMagnetsDidChange`.
* Pantry itself has no camera scanning, expiry OCR, barcode scanning, automatic decrement, or free-form text/voice state entry.

## 7. Shops and country catalogues

### Purpose and workflow

The shops system lets a household choose which country-specific catalog shops appear, retain **Any** as a catch-all, and create/delete custom shops.

* Settings’ country picker offers AU, US, GB, CA, ES, PE, DE, FR, IT, and IN. Changing country reloads the remote catalogue.
* `countries/{countryCode}/shops` is live-read ordered by `sortOrder`. Each document supplies `name`, `color`, `symbol`, optional `imageURL`, and ordering.
* The Shop Editor has sections for always available Any, country shops (toggle selection), and custom shops (swipe-delete), plus **Add custom shop**. Custom creation requires a nonblank name and lets the user select a colour; an ID combines normalized name and a six-character UUID suffix, with an initials-like symbol.
* On first catalogue load with no selected IDs, all country catalogue shops are selected; `Any` is then prepended to visible shops.
* Local selections/custom shops are scoped by country key and mirrored to the current group document. If the shared group preferences do not exist, the current device uploads its preferences. Remote updates replace local selections/custom shops. This is last-write-wins; concurrent preference edits can overwrite one another.
* Shop images, if supplied, are externally sourced URLs, but the known static seeds use empty image URLs and generic symbol rendering.

## 8. Household, groups, invitations and membership

### Home Group and membership model

Each user has a `homeGroupId` and a `currentGroupId`. The user’s own Home Group is permanent. A user may join another group, changing current group only; leaving returns them home. User and group listeners self-heal a missing/deleted current group by reverting to Home Group and updating local aliases/Firestore where possible.

### Users / Household screen

The people button opens the household screen. It provides current group name/code/member avatars, group context (“Home Group” versus joined household), entitlement/status card, edit-first-name alert, join-by-code/QR actions, invite access, leave action where permitted, subscription/paywall routing, and loading placeholders while group/member data is resolving. Member/profile changes write both `users/{uid}` and group member data. A person’s display is reduced to first name for list ownership and avatar labels.

### Group detail

Group detail listens live to its group and members. It shows owner/member state, access status, an editable group-name text entry (owner only), and member rows. Owners can remove other members after confirmation; members can leave after confirmation. Owners cannot leave their own Home Group. Group deletion is owner-only and is exposed as a destructive workflow (including account deletion handling).

### Join by code and QR

1. A user opens **Join with code** or **Join with QR**.
2. Text codes are normalized (trimmed/lowercased); QR scanning uses AVFoundation camera metadata scanning. The scanner accepts a code directly or extracts a code from a URL/query payload.
3. The app reads `inviteCodes/{code}` to resolve a `groupId`, checks active subscription restrictions, then adds the user to the group’s members collection and changes their `users/{uid}.currentGroupId`.
4. Success persists both legacy and namespaced group ID/code keys. Bad/empty QR, unknown code, authentication absence, duplicate membership, and network/Firestore failure surface inline messages/alerts.

### Invitation display

Owners can show a generated QR image and copy/share the invite code. The helper text tells recipients to scan/enter then tap Join. QR creation uses Core Image; it does not create a universal/deep link contract in this target.

### Membership rules

* Only the Home Group owner may delete that group, edit group name, remove members, or sponsor it.
* Owner cannot leave the Home Group. A member leaving a joined group returns to their own Home Group.
* A user holding an active Apple subscription cannot join another group, because their subscription sponsors their own group; the UI directs them to invite people instead (or cancel subscription first).
* A member of another owner’s group cannot purchase for that group; only the group owner can subscribe.
* Joining an already joined group is rejected. A deleted/unavailable current group triggers Home Group fallback.
* The actual Firestore-backed code has no approval queue: join is immediate. `Helpers/Groups.swift` contains an in-memory model/prototype for join requests, trial/paid states and human codes, but no production UI uses it and it is not the source of truth.

```mermaid
stateDiagram-v2
  [*] --> HomeGroup: first Apple sign-in
  HomeGroup --> JoinedGroup: resolve invite code + membership write
  JoinedGroup --> HomeGroup: leave / removed / group missing
  HomeGroup --> HomeGroup: owner cannot leave
  JoinedGroup --> JoinedGroup: existing member / invalid invitation rejected
```

## 9. HOME+ subscription and entitlements

### Purpose

HOME+ unlocks sharing/sponsored household access beyond the account’s 14-day trial. StoreKit transactions are reconciled to Firestore so member devices receive group access in real time.

### Paywall and StoreKit workflow

* Paywall can be opened for group sharing locked, expired owner, or related access reasons. It offers monthly and yearly plans with StoreKit-provided display prices, benefits, Apple standard EULA, privacy link, loading/purchasing/restore/error/recovery status, and a close control.
* Product identifiers are `grocerymaster.monthly` and `grocerymaster.yearly`. A verified purchase is finished, local entitlements refresh, then the user’s owned current group is sponsored in Firestore.
* Restore invokes `AppStore.sync()`, refreshes entitlement state, and performs the same Firestore synchronization. Transaction updates are continuously listened to.
* If StoreKit succeeds but Firestore sync fails, the app persists a pending sync record in UserDefaults and retries when context/configuration allows. It surfaces a recovery-needed state rather than treating the transaction as lost.

### Subscription rules

* Trial duration is 14 calendar days, calculated from Firestore’s `trialStartedAt` at day boundaries—not device installation time nor local defaults.
* A subscription is account-held but sponsors exactly one group: normally the subscriber’s Home Group. When the sponsored group changes, the old group is set inactive.
* Owner paid state has a StoreKit safety net: future `paidUntil` prevents an erroneous Firestore expiry while stores/Firestore briefly disagree.
* Group members inherit owner/group active/trial state and are blocked after it ends; they do not buy a plan for that joined group.
* Expiration removes subscription metadata from user/group, marks group inactive, and returns a subscriber who was somehow current in a sponsored non-home group to their Home Group.

```mermaid
sequenceDiagram
  participant O as Group owner
  participant SK as StoreKit 2
  participant E as Entitlement manager
  participant FS as Firestore
  participant M as Member
  O->>SK: buy monthly/yearly or restore
  SK-->>E: verified active entitlement
  E->>FS: users/{owner} active + sponsoredGroupId
  E->>FS: groups/{home} active + payer/plan/expiry
  FS-->>M: group listener update
  M-->>M: shared household becomes available
```

## 10. Live Shopping and Buy Again

### Live Shopping

Live Shopping is Firestore-backed presence, not ActivityKit Live Activities. Start creates/updates a document keyed by user ID under the active group. It records user/shop display data, server heartbeat/update timestamps, start timestamp, and an `expiresAt` field intended for a Firestore TTL policy. The client heartbeats every 45 seconds, locally filters sessions older than 135 seconds, and runs a 15-second freshness timer. Stopping/signing out deletes the document. Documents are displayed newest-started first. There is no GPS tracking or server on-disconnect primitive.

### Buy Again

When an item is bought, the app records normalized item name, display name, inferred emoji/category, total count and 30-day count increments, plus last-bought/update timestamps. A matching `recentlyBought` document is maintained for suggestions. Purchases are thereby visible as recommendation data, not a formal purchase-history screen.

## 11. Settings and hidden feature

### Settings

Phone uses a list; iPad uses an in-place sidebar with Household, Subscription, Country, Account, Danger Zone, About (and Debug only in debug builds). It includes country selection, household/subscription information/routes, website and privacy links, sign out confirmation, reset confirmation, and account deletion confirmation/error alert.

**Reset list & preferences** is destructive and expressly says it cannot be undone. It deletes known current-group list/pantry/preference/stat subcollections, legacy root/default list paths, then clears local grocery/shop/pantry aliases. It preserves `selectedCountry` and `selectedBackground`, then seeds all shop selection aliases to `["any"]`. The deletion helper is best-effort asynchronous, so reset completion is not atomically confirmed to the user.

**Delete account** requires an authenticated user. If the user owns a group, members are removed/fallback to their home groups, invite code and group/member documents are deleted, then user/account state is cleared. Errors are shown in an alert.

### Grocery Invaders

Repeatedly tapping the app/logo area is a hidden trigger for a full-screen `GroceryInvadersGameView`, a local arcade mini-game. It is unrelated to grocery synchronization and has no Firestore contract.

## 12. Data model

### Firestore collections

| Path | Observed fields / meaning |
|---|---|
| `users/{uid}` | `id`, `email`, `provider: apple`, `displayName`, legacy `name`, `homeGroupId`, `currentGroupId`, `trialStartedAt`, `subscriptionStatus`, `paidUntil`, `sponsoredGroupId`, `subscriptionProductId`, `subscriptionPlanName`, `updatedAt` |
| `groups/{groupId}` | `name`, `ownerUserId`, `inviteCode`, subscription fields including `payerUserId`, `subscriptionStatus`, `subscriptionProductId`, `subscriptionPlanName`, `sponsoredUntil`, preferences `countryCode`, `selectedShopIDs`, `customShops`, `updatedAt` |
| `groups/{groupId}/members/{uid}` | `userId`, `name`, `colorHex`, owner/member metadata and timestamps |
| `groups/{groupId}/shoppingItems/{uuid}` | `id`, `name`, nullable `anchorName`, `categoryName`, creator name/initial/UID/colour and `colorSource`, shop ID/name/colour, `createdAt`, `updatedAt`, `isDone`, optional `boughtByUserId`, `quantity`, `isNotUrgent`, `isOnSaleOnly`, `isFavourite`, `isBulkBuy` |
| `groups/{groupId}/pantryMagnets/{uuid}` | nested `item{name,icon,emoji,color,kind}`, legacy `daysLeft`, `needsRestock`, nullable `estimatedDepletionDate`, `createdAt`, `lastUpdatedAt`, `sortIndex` |
| `groups/{groupId}/activeShoppingSessions/{uid}` | `userId`, `userName`, shop fields, `startedAt`, `lastHeartbeatAt`, `updatedAt`, `expiresAt` (configure TTL externally) |
| `groups/{groupId}/buyAgainStats/{normalizedName}` | `name`, `normalizedName`, `emoji`, `categoryName`, `totalBoughtCount`, `boughtCount30Days`, `lastBoughtAt`, `updatedAt` |
| `groups/{groupId}/recentlyBought/{normalizedName}` | `name`, `normalizedName`, `emoji`, `categoryName`, `lastBoughtAt`, `updatedAt` |
| `inviteCodes/{normalizedCode}` | `groupId`, owner/group references and creation metadata |
| `countries/{countryCode}/shops/{shopId}` | `name`, `color`, `symbol`, `sortOrder`, `imageURL`, `updatedAt` |
| `pantryCatalog/{id}` | debug-seeded name/icon/emoji/colour data; runtime Pantry UI is static catalogue data |

Relationship diagram:

```mermaid
erDiagram
  USERS ||--|| GROUPS : "owns Home Group"
  USERS }o--|| GROUPS : "currentGroupId"
  GROUPS ||--o{ MEMBERS : contains
  GROUPS ||--o{ SHOPPING_ITEMS : contains
  GROUPS ||--o{ PANTRY_MAGNETS : contains
  GROUPS ||--o{ ACTIVE_SESSIONS : contains
  GROUPS ||--o{ BUY_AGAIN_STATS : aggregates
  INVITE_CODES }o--|| GROUPS : resolves_to
  COUNTRIES ||--o{ SHOPS : catalogues
```

### Local storage keys and aliases

Compatibility includes the current and legacy aliases: `currentUserId`, `currentUserName`, `selectedCountry`, `currentGroupId`, `currentGroupCode`, `groceryMaster.homeGroupID`, `groceryMaster.currentGroupID`, `groceryMaster.currentGroupCode`, `groceryMasterCurrentGroupId`, `groceryMasterCurrentGroupCode`, `groceryMaster.lastUsersViewUserId`, `groceryMaster.hasDismissedSoloModeNotice`, `groceryMaster.pendingSubscriptionSync.v1`, selected shop/custom-shop country keys, `pantryMagnets`, and `groceryMasterPantryMagnets`. Reset also recognizes listed historical list/pantry/shop aliases. New code should preserve the namespaced keys and read the aliases during migration.

## Production Compatibility Contracts

The following identifiers, schemas, and integrations must be preserved by Grocery Master Next unless a separately planned production migration is performed.

### External and platform contracts

* Firebase project configuration is supplied by `GoogleService-Info.plist`; Firebase Auth and Firestore collection/field names above are production contracts.
* StoreKit subscription identifiers are exactly `grocerymaster.monthly` and `grocerymaster.yearly`; their subscription group is App Store configuration, not present in source.
* Apple Sign In entitlement is `com.apple.developer.applesignin = Default`.
* App Bundle/Info has no custom URL schemes, `CFBundleURLTypes`, URL handlers, App Group entitlement, or shared-suite UserDefaults. There is **no deep-link contract**, App Group identifier, widget target, WidgetKit usage, ActivityKit usage, or Live Activity implementation in this repository.
* There are no `UNUserNotificationCenter` registrations/identifiers, remote-notification handling, or push configuration in source. The checkout sound is a local bundled `beep.wav`, not a notification.
* Voice input uses neither Speech framework nor audio transcription. iOS keyboard dictation may populate normal text fields, but it is OS behaviour rather than a dedicated feature.

## 13. Platform, layout, state, and synchronization behaviour

### iPhone and iPad

* iPhone uses a compact/scrollable home layout with special responsive handling for smaller phone heights, overlays/bottom add area, sheets, and standard navigation/list settings.
* iPad detects `.pad`, uses supplied background assets on sign-in, and Home switches to a wide dashboard with shops, living list, household/live status, Buy Again, pantry, and action panels. The iPad list supports category grouping and the same row actions. Settings becomes split sidebar/detail layout.
* Orientation is handled through geometry/responsive layout calculations; there are no separate landscape-only features or Mac/Catalyst target settings in the project.

### Loading, empty, and errors

* Firestore snapshot listeners are the dominant synchronisation mechanism; updates are eventually reflected live on all current group devices.
* Listener failures mainly print diagnostic messages. A few screens show explicit loading/progress states (sign-in, member preparation, StoreKit/paywall, join), but there is no app-wide offline state or retry queue for ordinary list writes.
* Missing/incomplete Firestore fields use visible fallbacks such as `Item`, `User`, `Someone`, `Any`, `Other`, and stable default colours. Failed UUID parsing creates a new UUID in-memory, which can make a malformed document unstable across refreshes.
* Group deletion/missing access attempts to return the affected user to Home Group. Active Shopping hides stale documents client-side even if TTL cleanup has not yet occurred.

### Implemented animations/sensory feedback

The UI uses spring and opacity transitions, pulsing/breathing avatars/broadcast cards, glass/gradient presentation and a purchased-item sound. Adding a duplicate produces soft haptic feedback. These are visual treatments; none add data behaviour.

## 14. Known limitations observed

* No production widgets, Live Activities, push/local notifications, dedicated voice input, app groups/shared extension storage, deep links, URL scheme, GPS, barcode/OCR, attachments, chat, or visible history.
* No network/offline UI, conflict resolution UI, transaction/batch guarantee for ordinary list edits, or explicit retry for generic Firestore writes.
* Duplicate prevention is word-overlap based and can flag unrelated items; it does not offer a “add anyway” path in the observed flow.
* Country change is stored locally and group shop preferences are shared last-write-wins; catalog availability depends on Firestore and has no user-visible fallback other than Any/local preferences.
* Pantry catalogue is static in the app, while the remote `pantryCatalog` seeding utility is debug-oriented and does not drive the displayed catalogue.
* The source contains legacy models/rules and reset paths for earlier schemas (`lists/default`, root lists, alternative group collections). They should be retained/migrated thoughtfully but are not active feature screens.
* Account/group destructive work is asynchronous and errors are not consistently aggregated; reset particularly may report no overall outcome.

## 15. Feature matrix

- [x] Apple Sign In and Firebase session restoration
- [x] Permanent Home Group and current-group switching
- [x] Shared live grocery list
- [x] Add item suggestions and category anchoring
- [x] Duplicate warning/prevention
- [x] Item completion, quantity, priorities/options, move and delete
- [x] Country-specific shop catalogues, selection and custom shops
- [x] Focused Shopping mode
- [x] Live shopping presence/heartbeats
- [x] Pantry magnets and restock estimates
- [x] Buy Again/recent purchases suggestions
- [x] QR code invitation generation, copy/share and camera scanning
- [x] Join/leave/remove/delete group workflows
- [x] HOME+ monthly/yearly StoreKit subscriptions and restore
- [x] 14-day Firestore-owned trial and owner/member entitlement gating
- [x] Account sign-out, reset, and delete account
- [x] iPhone responsive layouts and iPad dashboard/settings layouts
- [x] Hidden Grocery Invaders mini-game
- [ ] Widgets / widget communication
- [ ] Live Activities (ActivityKit)
- [ ] Local or push notifications
- [ ] Dedicated speech/voice recognition
- [ ] App Groups/shared extension storage
- [ ] Deep links/custom URL schemes
- [ ] Mac application target

## Appendix A — Ideas for Grocery Master Next

The following are intentionally **not** current-product requirements and must not be confused with the compatibility specification.

* Add richer, accessibility-considered motion and clearer offline/sync feedback.
* Introduce a deliberately designed minor/guest account model.
* Improve widgets and an actual Live Activity for an active shop trip.
* Add privacy-safe, rate-limited smarter notifications.
* Offer AI-assisted multi-item entry while retaining deterministic manual parsing.
* Build guided onboarding for country, shops and household invitation.
* Enhance collaboration with safe conflict resolution, activity visibility, and optionally controlled comments—not unbounded chat.
* Improve iPad with real multiwindow/landscape workflows and an explicitly supported Mac experience.
