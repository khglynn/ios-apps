# Kevin's iPhone apps: for agents

Start with `README.md`: how the apps open, what is shared, and how a change reaches his phone. Keep it true when you change what it describes.

- What every app needs goes in `kit/`; what one app needs stays in its folder. A second app wanting the same thing is when it moves.
- Never check in an Xcode project, a certificate, a profile or a key. The first is made by `kit/bin/project`, and nothing here needs the others.
- A bundle id is for good once Apple has it. Ask Kevin before you register one.
- The app and the site change apart: a phone can have an old app and a new page, or the other way round for a moment. Both have to work.
- Money is `kit/SHOP.md`. Judgement goes in `Shop.swift`, where `kit/test/shop` can break it; `AppleTill.swift` only translates. Nothing a page says may unlock, finish or refund anything.
- Look at the pictures of a Check run before you say an app works. Only a real phone shows a buzz, a sign-in or a link opening the app.
