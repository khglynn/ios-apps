# The monthly tip

Every app can take a tip that renews each month until the person stops it: three amounts, sold by Apple, unlocking nothing. While one is on, the app shows a thank-you line with the month it started. The code is the same in all of them. What differs is one file of words and ids, and the site's own colours.

**How far it's got (December 24, 2026).** The rules and the sheet pass every check on a Mac with a made-up Apple, and another company's model has reviewed all of it once. Apple's half is type-checked against its frameworks and **has never run**, not in the Simulator, not on a phone. Change this line when you've seen it.

## What a site adds

One tag, wherever its Settings are:

```html
<tip-jar></tip-jar>
```

There's no file to include. The app carries the sheet (`Shell/tips.js`) and puts it in its own page. In a browser the tag is empty and takes no room. In the app it becomes a button, and while a tip is on, the thank-you line and a way back to the sheet. If the row around it has a heading or a border, hide that too: `.tip-row:has(tip-jar:empty) { display: none }`.

It's tidy with no CSS. To dress it, set any of these on `:root`:

| | |
|---|---|
| `--tip-ground`, `--tip-ink` | the sheet, and the words on it |
| `--tip-accent`, `--tip-on-accent` | the buttons, and the words on those |
| `--tip-face`, `--tip-round` | the typeface, and how round the corners are |

Any rule of the site's beats the sheet's own. In the page: `.tip-open`, `.tip-line`, and `tip-jar[data-on]` while one is on. In the sheet: `.tip-sheet`, `.tip-title`, `.tip-words`, `.tip-amount`, `.tip-name`, `.tip-price`, `.tip-terms`, `.tip-status`, `.tip-manage`, `.tip-said`, `.tip-links`, `.tip-restore`, `.tip-close`. **Leave `.tip-terms`, `.tip-links`, `.tip-price` and `.tip-restore` easy to see and read:** Apple's agreement asks for what they say.

Three things to know:

- **In React,** put the tag in once the page is up (from an effect), since the app fills it in and React would find children it didn't draw.
- **The button waits for a price from Apple.** With no signal on a first open, with purchases turned off, or before the tips exist at Apple, there's no button. That includes the Simulator.
- **Put the tag in before the build goes to Apple.** Apple turns down features that show up after it has looked (2.5.19).

## What an app adds

`App/products.json`: the sheet's words and what's for sale. Copy another app's. The ids are `com.kevinhg.<app>.tip.monthly.small`, `.medium` and `.large`, and an id is for good once Apple has it. Then `node kit/store/products.mjs <app>` writes `store/Products.storekit`, the copy Xcode's test store reads, and prints what to type into App Store Connect. In `project.yml`, add the `ShopChecks` target the way `apps/lift` has it. The price in the file is only for those two; what people see always comes from Apple.

Never take a line out of `products.json` once it's been sold. Take it off sale at Apple instead, so whoever has it keeps it.

### An app that isn't on this kit (Festival, on Capacitor)

Copy `Shop.swift`, `ShopDoor.swift`, `AppleTill.swift` and `tips.js` from `Shell/`, and the app's `products.json`, into the app's target. Then, in its view controller:

```swift
class AppViewController: CAPBridgeViewController {
    private let tips = ShopDoor(till: AppleTill(), home: URL(string: "capacitor://localhost")!)

    override func capacitorDidLoad() {
        super.capacitorDidLoad()
        guard let tips, let page = webView?.configuration.userContentController else { return }
        tips.dress(page)
        page.add(tips, name: "kevinhg")
        tips.start()
    }
}
```

Capacitor calls that before the first page opens (read in its source, 8.7.1). This much type-checks; nobody has built it. The page needs nothing else, and it's the same tag. It works back to iOS 15.4; the few phones before that get no button.

## What the page and the app say

Only `tips.js` uses this today. The page posts to `webkit.messageHandlers.kevinhg`; the app answers with the window event `kevinhg:shop`. Like every message in this kit, these get added to and never change what they mean.

| The page posts | |
|---|---|
| `{shop: {do: "look", ask: 1}}` | What's for sale, and what's theirs? Answered twice: `here` at once from what the phone remembers, then `prices` or `no-prices` |
| `{shop: {do: "buy", id: "…", ask: 2}}` | Put Apple's sheet up for this |
| `{shop: {do: "manage", ask: 3}}` | Put up Apple's own sheet for changing the amount or stopping |
| `{shop: {do: "restore", ask: 4}}` | Fetch everything from Apple again. It may ask for a password |

Every answer carries everything, so the last one is always the truth:

| In the event's `detail` | |
|---|---|
| `did`, `ask`, `id` | What it answers, or `did: "news"` for something that happened by itself |
| `answer` | `bought`, `waiting` (a parent or a bank has to say yes), `closed`, `managed`, `restored`, `refused`, `failed`. For news: `came`, `changed`, `gone` |
| `why` | With `refused`: `unknown`, `owned`, `off`, `busy`, `wait`, `not-on-sale`. With `failed`: `signal`, `unsure`, `apple` |
| `monthly` | The tip that's on: `{id, since, until, renews, next}`. Dates are milliseconds. No `renews` means Apple hasn't said. Not there at all when none is on |
| `items` | `[{id, kind, name, price, owned}]`, and `kind` is always `monthly` so far. No `price` means it can't be bought now |
| `canBuy`, `sheet` | Whether this phone allows purchases, and the words from `products.json` |

An answer you don't know means nothing was bought.

## What a page can't do, however it asks

A page is the site's code, and a site can have a mistake or a stranger's script in it. So the page only asks, and the app decides (`Shop.swift`):

- **Sell something else, or change a price.** Only the ids inside the app are for sale, and Apple's sheet shows Apple's name and price before anyone pays.
- **Take money by itself.** Only Apple's sheet does, with the person's face, finger or password.
- **Nag.** One of Apple's sheets at a time, and after three in a minute that sold nothing, a minute's rest.
- **Start a second monthly tip.** While one is on, changing it is Apple's sheet's job.
- **Say something was paid, finish a sale or undo one.** There's no message for any of those.
- **Ask from anywhere else.** Not from a frame inside the page, and not from another site.

It can still lie on its own screen: show a thank-you nobody earned, or hide the button. Nothing is lost by either. **The day a purchase unlocks something that costs money to give, a server has to check it with Apple.** The page's word won't do, and neither will the phone's.

## What the app looks after

- **A sale is finished with Apple only after it's been written down.** If the app dies in between, Apple hands the sale back at the next open.
- **Sales that come from somewhere else:** the next month's, a parent's yes, another phone, a refund. It listens from the moment the app opens, and asks for anything it missed.
- **No signal.** The phone remembers a tip until the day it's paid up to. Apple's list of what someone has can come back empty by mistake, so only a refund or that day passing takes a tip away.
- **Something set up wrong at Apple isn't sold.** A "monthly" tip that Apple charges every week never gets a price.

## Why there's a thank-you line

Apple's rule for anything that renews is "you must provide ongoing value to the customer" (3.1.2(a), read December 24, 2026). It names no exception for tips, so a tip that gave nothing back would be asking to be refused. The line is small, honest, true on every phone they own, and it's only there while they pay. Apps doing the same, read on the App Store that day:

- [Cartily](https://apps.apple.com/us/app/id6814720766), updated December 23: a $5 monthly tip. "Tips unlock no features; supporters get a Supporter badge."
- [Lens](https://apps.apple.com/us/app/id6817076945), updated December 23: four monthly sizes that unlock app icons and nothing else.
- [posting2](https://apps.apple.com/us/app/id6762965370): monthly support at $2.99, $4.99 and $9.99.

That's good precedent, not a promise. A reviewer can still say no. If one does, the smallest step up is a second small thing that's there only while the tip is on.

Tell the reviewer, in the version's notes: *"The tip is in Settings. It's an auto-renewing monthly subscription that unlocks no features. While it's active the app shows a thank-you line with the month it started. Change or stop it is on the same sheet."*

## Setting it up at Apple

1. **The Paid Apps Agreement, the tax form and the bank account.** Until all three are done Apple returns no products, in TestFlight too ([Apple's list of reasons](https://developer.apple.com/documentation/technotes/tn3186-troubleshooting-in-app-purchases-availability-in-the-sandbox)). Only the account holder can do them.
2. A subscription group called "Monthly tip" in each app, and the three tips in it, as `products.mjs` prints them. The bigger tip is the higher level, so moving up starts at once and moving down waits for the month to end. Family Sharing stays off: it can't be turned off later. No free trials: the sheet doesn't describe one.
3. The first subscription goes to review together with a new version of the app.
4. The App Store page needs a Terms of Use link and a privacy policy. Apple's standard license agreement does for the first.
5. **Put the tip in an app's first version if you can.** Some states' age laws count new ways to pay as a change that parents have to hear about.

## Apple directly, or RevenueCat

Apple directly, decided December 24, 2026 with both companies' current docs open. RevenueCat is a good service for something a server has to know about. This tip isn't: Apple does the charging, the renewing, the stopping and the refunds, and the phone can see all of it. Going through RevenueCat would add a company to every purchase, and its docs say every app using it must [tell Apple it collects purchase history](https://www.revenuecat.com/docs/platform-resources/apple-platform-resources/apple-app-privacy). It would also be the kit's first dependency.

The case for it was that nobody here can check payment code by eye. So all the judgement is in `Shop.swift`, which has no Apple in it and is tested by breaking it on purpose; `AppleTill.swift` only translates.

**Change to it when** something bought gets spent or checked on a server, or there's an Android app. Write a second `Till` (the protocol at the end of `Shop.swift`) and hand that to `ShopDoor`. No page changes. RevenueCat can also sit beside this code and only watch, which its docs call [your app completing purchases](https://www.revenuecat.com/docs/migrating-to-revenuecat/sdk-or-not/finishing-transactions).

## Later

Only the monthly tip is built. Something else for sale is a new `kind` in `products.json` and `Shop.swift`, and new words on the sheet; what's there keeps its meaning.

- **A one-off tip** is the smallest step: nothing to remember, finish it and say thanks.
- **Something bought once and kept** has to survive a new phone and be taken back on a refund, and needs a line above its button: in the US, Apple's agreement (Attachment 2, 3.2) says to state that they're buying a license, with a link to its terms.
- **Something that gets used up** needs a server, and so a decision about RevenueCat.

## The checks

| | |
|---|---|
| `kit/test/shop` | The rules, against a made-up Apple. Any Mac |
| `kit/test/tips [folder]` | A page, the sheet, the door and the rules together in real WebKit, with pictures if you name a folder. Any Mac |
| `node --test kit/test/products.test.mjs` | Every app's ids, words and Xcode copy |
| `kit/test/types [app …]` | All of an app's Swift against Apple's frameworks, with no Xcode |
| `kit/ShopChecks` | Apple's half, against Apple's own test store. Needs Xcode, and `kit/bin/simulator` runs it. **Never run yet** |

Then a real phone, from TestFlight, where nothing is charged: start one, see the line, stop it from the sheet, and delete the app and put it back. In TestFlight a month lasts one day and the tip stops by itself after six ([Apple](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testing-subscriptions-and-in-app-purchases-in-testflight)), so left alone for a week it shows every renewal and the end.
