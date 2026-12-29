# Kevin's iPhone apps

One place for how his iPhone apps are made, apart from the code of the sites they come from. This repo is public, so GitHub's Macs build it for free: no keys, prices, plans or unreleased art go in it. Those live in a private repo, khglynn/app-hub. Each app is a small folder here; everything they share is in `kit/`.

**A site stays the product.** An app is a window onto it, plus the few things only an app can do. So a change to a site reaches his phone with no new build and nothing for him to do, and a feature that could be on the site belongs on the site.

| App | Site, and its repo | How it opens | At Apple |
|---|---|---|---|
| **Lift** (`apps/lift`) | lift.kevinhg.com, khglynn/wkt `site/` | the live site | `com.kevinhg.lift`, Apple ID 6851961466 |
| **The Voting App** (`apps/voting`) | vote.kevinhg.com, khglynn/voting-guide | carries the site | `com.kevinhg.voting`, Apple ID 6846545178 |
| **Gut** (`apps/gut`) | gut.kevinhg.com, khglynn/gut. Private: Kevin's own | the live site, from behind its sign-in | `com.kevinhg.gut`, Apple ID 6851961793. TestFlight for him alone, so no tip and no App Store page |
| **Eachie** (`apps/eachie`) | eachie.ai, khglynn/eachie `iphone/` | carries one page made for it, at eachie.ai/iphone. The live site's sign-in sends a first visit to another address and back, which an app can't follow | `com.kevinhg.eachie`, Apple ID 6851961354 |
| **Record OS** (`apps/recordos`) | record-os.kevinhg.com, khglynn/recordOS | the live site, held between the clock and the home bar (`KHGInset`) | `com.kevinhg.recordos`, not registered yet, and `check.yml` doesn't list it yet. TestFlight only: Spotify lets five people sign in |
| Festival Navigator | fest.kevinhg.com, khglynn/festival-navigator `native/` | carries the site, on a kit of its own (Capacitor) | `com.kevinhg.festival`, Apple ID 6846544319 |

Festival came first and has a kit of its own, with a build in front of Apple's reviewers. It could move here after that.

## The two ways an app opens

- **The live site** (Lift). The app's page is the site's own address, so sign-ins, saves and links work as they do in a browser. No signal is the site's own service worker's job, after one open with signal. Pick this when the site has sign-ins or saves tied to its address.
- **Carrying the site** (`KHGCarries: true` in `project.yml`). The site ships inside the app, so even the very first open works with no signal. The app asks the live site for its list of files (`/app/release.json`, which the site's own build writes), fetches what changed, checks each file, and uses the new copy when someone next opens it. Pick this for a site whose pages stand alone, or one people need in a place with no signal.

**A site that doesn't know about the clock** (`KHGInset: true`). A page made without `viewport-fit=cover` would run under the clock and the home bar, so the app gives it the room between them and fills the rest with its own ground.

**A live site behind a sign-in** (`KHGDoor`). When Cloudflare Access stands in front of the whole site, its pages open in the app too, because the cookie they leave is what lets the site in. Its domain goes in `WKAppBoundDomains` as well. Only the emailed code works there: Google refuses to sign anyone in inside an app's web view, and a passkey made for the browser isn't offered to an app. So a door that stops offering the code locks the app out.

## What's here

| | |
|---|---|
| `kit/Shell/` | The app itself, in Swift, with nothing from npm. `App.swift` is what makes each one itself, `WebScreen.swift` the one screen and where taps go, `SignIn.swift` signing in on somebody else's site |
| `kit/Shell/Carried.swift`, `SiteStore.swift` | For an app that carries its site: the copy it opens, and how a newer one comes in. The site can be one folder of its address (`KHGSite: https://eachie.ai/iphone`) |
| `kit/Shell/Shop.swift`, `ShopDoor.swift`, `AppleTill.swift`, `tips.js` | The monthly tip every app can take, and the sheet for it. `kit/SHOP.md` is all about it |
| `kit/ShopChecks/` | The tip against Apple's own test store, in the Simulator |
| `kit/Shell/Files.swift` | A file a page offers to download, handed to the share sheet |
| `kit/Shell/Glances.swift`, `kit/Glance/` | What the page says for the app's widgets, and the folder the two share (below) |
| `kit/app.yml` | What every app's Xcode project has in common |
| `kit/bin/project <app>` | Makes the Xcode project. It's never checked in |
| `kit/bin/simulator <app>` | Opens the app in the Simulator, uses it, cuts the signal, and takes pictures, its icon on the Home Screen among them (`kit/test/Checks/`) |
| `kit/bin/carry <app>` | Puts the live site's files in an app that carries them. `project` runs it |
| `kit/bin/keeps-up` | Does such an app take a change from its live site? `simulator` runs it |
| `kit/test/site-store` | Tests `SiteStore.swift` on any Mac, with no Xcode |
| `kit/test/shop`, `tips`, `products.test.mjs` | Test the tip, the same way |
| `kit/test/spoken`, `round`, `rest` | How Eachie puts a spoken question together (`apps/eachie/App/Spoken.swift`), what its card says of one on its way (`Shared/Round.swift`), and whether Lift's bell rings (`apps/lift/Shared/Rest.swift`). `spoken` runs all three |
| `kit/test/types [app ...]` | Checks an app's Swift against Apple's frameworks on any Mac, with no Xcode. It builds nothing |
| `kit/store/push-listing.mjs <app>` | Sends an app's App Store page, `apps/<app>/store/listing.json` and its pictures, to Apple. Without `--write` it only says what would change, and it can't submit an app: that press is Kevin's |
| `kit/store/on-his-phone.mjs [app]` | Can Kevin open it in TestFlight? Reads every app's builds, testing groups and testers back from Apple, Festival's too. `testflight` runs it last |
| `kit/test/store.test.mjs` | Tests every listing and those two scripts, against a stand-in for Apple |
| `kit/bin/testflight <app>` | Builds, signs and sends it, then waits until he can open it. The top of the file says how signing works and why |
| `apps/<app>/project.yml` | That app's name, site, permissions and parts |
| `apps/<app>/App/` | Its icon (flat 1024 px squares: `icon.png`, and where there's one, `icon-dark.png` and `icon-tinted.png`), colours, and `AppFeatures`: what it does that its page can't. `products.json`: what it sells, and the words on that sheet |
| `apps/<app>/Widgets/`, `Shared/` | Its widgets, and its card on the lock screen and in the Dynamic Island. `Shared` is in the app as well: typefaces, and what's on the card |
| `apps/<app>/Checks/` | What the Simulator run does with it. `kit/test/Checks/Glances.swift` puts a widget on the Home Screen, locks the phone and holds the Dynamic Island open |
| `apps/<app>/made-up/site.py` | For a site nobody can sign in to from here: a made-up one at its address, for the checks named `MadeUp` |
| `apps/<app>/store/` | Its App Store page: the words, the age rating answers, the reviewer's notes, the pictures, and the privacy answers Kevin types in by hand |

A page talks to its app with `window.webkit?.messageHandlers?.kevinhg?.postMessage({...})`, and there's nothing there in a browser. The kit answers four in every app: `{buzz: …}` vibrates, `{print: "a title"}` opens the phone's print sheet, `{ready: …}` says a carried page painted, so its copy is good, and `{shop: …}` is the tip sheet's (`kit/SHOP.md`; a site only adds `<tip-jar></tip-jar>`). The rest are an app's own: Lift's are written down at the top of `site/public/app.js` in khglynn/wkt, and Eachie's in `apps/eachie/App/Features.swift`. An app answers its page with `Page.tell("an-event", [...])`, a window event. A phone can have an older app than the page it opens, so messages get added to and never change what they mean.

## Widgets, and the card on the lock screen

Each is a small program inside the app that iOS runs without it, so it can't open the page or ask it anything. **The page says it all ahead of time**, and the app puts it in a folder the two share:

- `{glance: {…}}` is a few facts, in whatever words that app's widgets read. When something will change by itself (rest today, ready on Wednesday), the page sends a list of what's true and from when, and iOS turns the page of it with nothing running. `{glance: null}` takes them back.
- `{pictures: {"a-name": "data:image/…"}}` goes first. A page's own engine prints them, so a workout somebody made up last night has its animal on the lock screen, and no artwork has to be in this repo.
- An app that has widgets says `Glance/1` in its user agent. A page makes pictures only for that.
- **iOS doesn't tell a card whether the phone is locked,** and hides what's marked `privacySensitive` only for someone who has turned that on in Settings. So what's private is never on the lock screen: Eachie's card says how many have answered there, and what was asked only in the Dynamic Island. That opens by itself for an update with an alert, and Apple doesn't say whether it can over a lock screen, so Eachie takes the words off it when the phone locks (`protectedDataWillBecomeUnavailable`, which a running app hears). The Simulator has no passcode, so only a phone shows that.

| | Widget | On the lock screen and in the Dynamic Island |
|---|---|---|
| Lift | The workout that's next (`NextWorkout.swift`) | The rest between sets, from `{rest}` (`App/RestClock.swift`, `Widgets/RestCard.swift`) |
| Eachie | Ask out loud, or type (`AskWidget.swift`) | Who has answered so far, from `{round}` (`App/RoundCard.swift`, `Widgets/RoundCard.swift`) |
| Gut | What's left today, and how a meal sat (`Left.swift`) | No card |
| Record OS | A record a day from the wall, to look at or play (`Today.swift`). Its page picks three weeks of them at a time | No card |

A widget has a bundle id of its own, `<the app's>.widgets`, and shares an App Group, `group.<the app's>`. Both are in `project.yml`, and the first TestFlight build after they're merged registers them at Apple for good. So that merge waits for Kevin.

## From a change to his phone

1. A pull request that touches `kit/` or an app runs `check.yml` on GitHub's Macs. Its pictures are the run's download, one per app. On a public repo these cost nothing.
2. Merging it builds the app and sends it to TestFlight by itself (`<app>-testflight.yml`). His phone updates it from there. **Green means Apple says he can open that build**, not only that Apple took it. Red says what's missing on the run's own page. An app's first build stays red until he accepts Apple's invite, once.
3. `keep-fresh.yml` sends every app again on the 1st of each month, because a TestFlight build stops opening after 90 days.

It takes one Apple key for all the apps, in this repo's secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`. It's the team's Admin key, the one khglynn/festival-navigator uses too.

## A new app

1. Copy `apps/recordos`, the plainest one. Change the name, the site, the bundle id (`com.kevinhg.<name>`; it can't change later) and the permission wording. For an app with no widget, leave out `Widgets/`, its target, the App Group and `Glances()`; for one that signs in nowhere else, the `KHGSignIn` lines and the associated domains. Its tip is `App/products.json` and one tag on its site: `kit/SHOP.md`.
2. Add it to the lists in `check.yml` and `keep-fresh.yml`, and copy `lift-testflight.yml`.
3. Its record in App Store Connect is made by hand, by Kevin or in his Chrome: register the bundle id, then New App. The first build makes its testing group with him in it, and Apple emails him the invite.
4. Add its row to the table above.
5. Its site's half. For an app that carries its site, khglynn/voting-guide has all of it to copy: `scripts/app-release.mjs` (the list of files, at the end of the site's build), `src/native.ts` (what the page does differently in the app), `tests/app.mjs` with `tests/iphone-edges.mjs` (is anything drawn under the clock or the home bar?), `tests/app-shots.mjs` (the App Store pictures), the `apple-app-site-association` file, and the `/privacy` and `/help` pages Apple asks for.
6. Its App Store page: copy `apps/voting/store/listing.json`, rewrite every line, and run `node --test kit/test/store.test.mjs`.

## What surprised us

These came from Apple's and WebKit's own pages and code. The first and third haven't been seen on a phone or in the Simulator yet: say so here once they have.

- **A service worker only runs in an app** on a site listed under `WKAppBoundDomains`, with `limitsNavigationsToAppBoundDomains` on. That also keeps every other site out of the app's own view, so those open in the browser.
- **Signing in somewhere else** has to come back into the app, where the cookie is that says who began it. The site names the app in `/.well-known/apple-app-site-association`: `applinks` for coming back from the other site's own app, `webcredentials` for Apple's sign-in sheet. That file has to be live before the build that needs it is installed. Record OS is the first to use it, for Spotify, and nobody has signed in on a phone yet. Lift leaves Connect Hevy out until Hevy has approved it.
- **A lock screen card can't be changed by an app that isn't running.** A clock on it runs by itself, and it's drawn once more at its stale date: that's how Lift's says LIFT when the rest is over. Eachie's follows a question for the half minute iOS gives an app after it's put away, and then says to tap. Anything more needs a server that sends Apple's push messages, and there's none.
- **A running clock can be set in pictures.** Lift's is in a typeface whose letters are pictures (`sbix`, as an emoji's are), made from the liquid metal on its glasses. In it `0:00` is written LIFT (`calt`, which Apple's clocks do, and not `liga`), because developers report iOS drawing a card late when its stale date is under two minutes away, and most rests are shorter.
- **`alert()`, `confirm()` and `window.print()` do nothing** in an app's web view, and choosing a photo closes the app unless its `project.yml` says why it wants the camera.
- **The archive is signed ad hoc** and Apple signs it at the export. Xcode's automatic signing would want a phone registered with Apple.
