# The Last Thread — App Store Connect

Every field as App Store Connect asks for it, ready to paste. The limits are Apple's; the counts are of the text below.

## App Information

| Field | Value |
| --- | --- |
| Name (30) | `The Last Thread` (15) |
| Subtitle (30) | `A marionette puzzle theatre` (27) |
| Bundle ID | `io.github.hjj96.lastthread` |
| SKU | `lastthread-ios` (any text of your own; never shown) |
| Primary language | English (U.S.) |
| Primary category | Games — Puzzle |
| Secondary category | Games — Casual (optional) |
| Content rights | No third-party content needing rights beyond the bundled fonts (SIL Open Font License) |

If the name is taken (names on the App Store are unique), use `The Last Thread: Marionettes` (28).

## Version 1.0

### Promotional text (170)

```
One swipe cuts a thread. Time it right and the puppet swings, flies and lands in the lit doorway. Ten acts, 120 scenes, and a puppeteer who won’t let go.
```

### Description (4000)

```
The puppets hang on red threads above a dark stage. Swipe across a thread to cut it — that is all there is to it. Cut too soon and she falls short; too late and she swings past. Find the moment, and she sails through the dark into the lit doorway, free.

A puzzle game in a marionette theatre: ten acts of twelve scenes.

EVERY ACT BRINGS A NEW MACHINE
Hooks and trapezes. Trampolines, and golden strings that throw. Sandbags, seesaws, buttons and gates. Elastic, balloons, bellows and the wings of the stage. Carriages and wheels you lead by hand. Pulleys, winches and water. Scissors, and threads that turn to grey cable. A stage in darkness, where only a lamp, a lantern or a spotlight you lead shows the way. And at last the puppeteer’s own hand.

ONE GESTURE, MANY USES
Each act shows its new idea plainly, then sets it against what came before, and ends with trials. No lives to lose: try again as often as you like, rewind to see where it went wrong, and let the ghost of your last try show the way you went. Three sparks hang in every scene: catch them all on the way.

A SMALL THEATRE IN THE DARK
Black velvet, white puppets, red threads and one follow-spot. Every thread has its own note and every act its own key: the right solution sounds like a short phrase, and a whole act adds up to one melody. Under each act’s name is a page from the puppeteer’s diary — his answer to every escape you make.

• 120 scenes in ten acts
• For iPhone and iPad
• Plays offline; no ads, no account
• No data collected
```

### Keywords (100)

```
puppet,strings,rope,cut,swipe,physics,swing,theater,stage,brain,logic,timing,noir,minimal,offline
```

(97; the words of the name and the subtitle count already and are not repeated.)

### URLs

| Field | Value |
| --- | --- |
| Support URL (required) | `https://hjj96.github.io/verbario/lastthread/support.html` |
| Privacy Policy URL (required) | `https://hjj96.github.io/verbario/lastthread/privacy.html` |
| Marketing URL | — |

Both pages are in `niti/appstore/site/lastthread/`; they answer at these addresses once they are on the `gh-pages` branch.

### Copyright

```
© 2026 <your name>
```

### App Review information

- Sign-in required: no.
- Notes:

```
No account or sign-in. The game opens on its first scene: swipe across the red thread to cut it, and the puppet swings into the lit doorway. The button at the top left opens the programme: the acts, their scenes, the cast and props, sound and other settings. Progress is kept on the device only.
```

## Screenshots

Portrait, PNG, from the simulators at the sizes App Store Connect asks for (`niti/native/tools/storeshots.sh`, or the
artifact `niti-store-shots` of a CI run `niti-native` for a commit marked `[store]`):

- iPhone 6.9" — `iphone/*.png`, 1320 × 2868
- iPad 13" — `ipad/*.png`, 2064 × 2752

In this order: 1-title, 2-dark, 3-wheel, 4-hand, 5-water, 6-wind, 7-finale, 8-programme (up to 10 are allowed; the
first three show in search results).

## App Privacy

- Data collection: **Data Not Collected** (as `PrivacyInfo.xcprivacy` declares).
- Tracking: no.

## Age rating

Every question of the questionnaire: None / No. The result is 4+. (A glass puppet can shatter in a fall — a prop
breaking, not violence.)

## Pricing and availability

The price is the owner’s choice; the game has no in-app purchases and no ads. Availability: all countries.

## Export compliance

`ITSAppUsesNonExemptEncryption` is `NO` in the app’s Info.plist, so App Store Connect asks no questions about
encryption.
