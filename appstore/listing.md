# QuietCatch — App Store Connect listing pack (PREPARED, not submitted)

Copy mirrors the Google Play listing record for the same app (source:
`/home/hatch/workspace/google-play-apps/fishing-log/release/listing/listing.md`),
with store wording adapted for the App Store and the feature lists matched
to the shipped v1.3.1 core. Pricing parity verified 2026-12-16 from the
filed core + BUILD-RECORD: FREE (25 catches, personal-best board, basic
stats) + $0.99 `pro_unlock` IAP (unlimited catches, photo journal, full
stats, CSV export, backup & restore).

## Identity
- **Name:** `QuietCatch: Private Fish Log` (28 — exact Play title parity)
- **Subtitle:** `Private fishing catch log` (25)
- **Bundle ID:** com.mergifystudios.quietcatch
- **SKU:** quietcatch-ios
- **Categories:** Sports (primary) — Play: Sports
- **Price:** Free app + one $0.99 non-consumable IAP `pro_unlock` (StoreKit product `quietcatch_pro_unlock`, submitted with the version; paywall screenshot in the review pack). No subscriptions.
- **Age rating:** expected 4+ (questionnaire at submission; no objectionable content). Play target audience was 18+ (a personal fishing logbook; not designed for children) — declare consistently at submission.

## Promotional text (170 chars)
A fishing log that can't leak your spots: no account, no feed, no spot-sharing, no internet permission at all. Pro is $0.99 once — never a subscription.

## Description
Your spots stay yours.

QuietCatch is a fishing catch log built for one job: remembering your fish — without telling anyone where you caught them.

The big fishing apps are social networks. They want an account, a profile, followers, and your spots on a map — and they charge a yearly subscription for the privilege. QuietCatch is the opposite:

• NO account, no sign-in, no profile
• NO feed, no followers, no spot-sharing — ever
• NO internet permission at all: the app physically cannot upload your log
• NO ads, no analytics, no trackers
• Your coordinates are captured only when YOU tap "Use my location," stored only on your phone, and never leave it

LOG EVERY CATCH
Species (you name it — the app never guesses or "identifies" fish), length, weight, lure or bait, date and time, spot name, conditions notes, kept or released, and a photo from your library.

PERSONAL BESTS
A per-species personal-best board — by weight, then length — plus your heaviest and longest fish overall. Land a new best and the app celebrates it.

FREE vs PRO — HONEST AND SIMPLE
Free, forever: up to 25 catches, the personal-best board, and basic stats.
Pro — $0.99, ONE time (not a subscription): unlimited catches, the photo journal, full stats (by month, spot, and lure, release rate, averages), CSV export, and backup & restore.

Your log is never held hostage: free catches stay readable and editable whether you upgrade or not, and a backup file is a plain file you own.

Built by an angler-friendly indie studio that thinks a logbook should be a logbook.

## Keywords (100 chars)
fishing log,catch log,fishing journal,fish logbook,angler journal,catch tracker,fish diary

## URLs
- **Privacy Policy URL:** https://mergifystudios.com/quietcatch/privacy.html
- **Support URL:** https://mergifystudios.com/ (fleet site; app page where published)

## App Privacy label
**Precise Location — App Functionality, not shared, not used for tracking.**
Verified against the filed v1.3.1 core: the Android build carries NO
INTERNET permission (BILLING + ACCESS_FINE_LOCATION only), the core
contains zero network transmission paths, and all state lives in
localStorage / the app-private photo store on-device. Coordinates are
captured ONLY when the user taps "Use my location" in the catch form,
are stored on-device attached to that catch, and never leave the device
(they can appear only inside a user-tapped CSV/backup export file).
Declare Precise Location at submission (App Functionality; linked to
the user's identity: No — no account or identity exists; used for
tracking: No) — do NOT declare "Data Not Collected": location is a
declared data type for this app, per the RuckLog/MileageOnce precedent.
Everything else: no other data types are collected.

## App Review Information
- **Sign-in required:** No.
- **Notes:** see the app's BUILD-RECORD-IOS.md for the bridge surface and
  the iOS cuts applied to the core (promo-code entry removed on iOS per
  the fleet ruling; the log itself is never paywalled beyond the honest
  25-catch free tier described above; Pro is the $0.99 non-consumable
  `pro_unlock`). Location is tap-initiated only from the catch form's
  "Use my location" button; the app works fully with it denied.
